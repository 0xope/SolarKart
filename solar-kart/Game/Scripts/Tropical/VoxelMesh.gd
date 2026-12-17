extends RefCounted

## Small mesh builder for the Tropical Ring baker (TropicalRingBuilder.gd).
## Collects coloured boxes and quads, then returns one ArrayMesh.
## Editor / build tool only: nothing here runs during a race.

const GRASS := 0.0      # vertex alpha = pixel pattern in IslandVoxel.gdshader
const ROCK := 0.33
const WOOD := 0.66
const PLAIN := 1.0
const UV_M := 1.0 / 8.0 # the detail texture covers 8 m (8 pixels per metre)

var xf := Transform3D.IDENTITY
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()

func is_empty() -> bool:
	return _i.is_empty()

## Quad a-b-c-d facing `normal`, with explicit UVs and a colour per corner.
func quad(p: Array, normal: Vector3, cols: Array, uvs: Array, uv2s: Array = []) -> void:
	var base := _v.size()
	var wn := (xf.basis * normal).normalized()
	for k in 4:
		_v.append(xf * (p[k] as Vector3))
		_n.append(wn)
		_c.append(cols[k] if cols.size() == 4 else cols[0])
		_uv.append(uvs[k])
		_uv2.append(uv2s[k] if uv2s.size() == 4 else Vector2.ZERO)
	# Godot's front face is clockwise.
	var ccw := (_v[base + 1] - _v[base]).cross(_v[base + 2] - _v[base]).dot(wn) > 0.0
	if ccw:
		_i.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	else:
		_i.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var base := _v.size()
	var n := (c - a).cross(b - a).normalized()
	for p in [a, b, c]:
		_v.append(xf * (p as Vector3))
		_n.append((xf.basis * n).normalized())
		_c.append(col)
		_uv.append(Vector2.ZERO)
		_uv2.append(Vector2.ZERO)
	_i.append_array(PackedInt32Array([base, base + 1, base + 2]))

## Upright wall quad between two ground points, colour fades from top to bottom.
func wall(a: Vector3, b: Vector3, y0: float, y1: float, normal: Vector3, top: Color, bottom: Color) -> void:
	var u0 := (a.x if absf(normal.z) > 0.5 else a.z) * UV_M
	var u1 := (b.x if absf(normal.z) > 0.5 else b.z) * UV_M
	quad([Vector3(a.x, y0, a.z), Vector3(b.x, y0, b.z), Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z)], normal,
		[bottom, bottom, top, top], [Vector2(u0, -y0 * UV_M), Vector2(u1, -y0 * UV_M), Vector2(u1, -y1 * UV_M), Vector2(u0, -y1 * UV_M)])

func top(x0: float, z0: float, x1: float, z1: float, y: float, col: Color) -> void:
	quad([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)], Vector3.UP, [col],
		[Vector2(x0, z0) * UV_M, Vector2(x1, z0) * UV_M, Vector2(x1, z1) * UV_M, Vector2(x0, z1) * UV_M])

## Box by centre and full size. `pat` is the pixel pattern. The underside is optional.
func box(c: Vector3, s: Vector3, col: Color, pat := PLAIN, underside := false) -> void:
	var h := s * 0.5
	col.a = pat
	var dark := Color(col.r * 0.82, col.g * 0.82, col.b * 0.84, pat)
	var axes := [[Vector3.RIGHT, Vector3.BACK, Vector3.UP, h.x, h.z, h.y], [Vector3.LEFT, Vector3.BACK, Vector3.UP, h.x, h.z, h.y],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP, h.z, h.x, h.y], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, h.z, h.x, h.y],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK, h.y, h.x, h.z]]
	if underside:
		axes.append([Vector3.DOWN, Vector3.RIGHT, Vector3.BACK, h.y, h.x, h.z])
	for ax in axes:
		var n: Vector3 = ax[0]
		var u: Vector3 = ax[1] * ax[4]
		var v: Vector3 = ax[2] * ax[5]
		var o := c + n * float(ax[3])
		var uu := float(ax[4]) * UV_M
		var vv := float(ax[5]) * UV_M
		var lo := dark if absf(n.y) < 0.5 else col
		quad([o - u - v, o + u - v, o + u + v, o - u + v], n, [lo, lo, col, col],
			[Vector2(-uu, vv), Vector2(uu, vv), Vector2(uu, -vv), Vector2(-uu, -vv)])

## Slanted beam between two points (square section).
func beam(a: Vector3, b: Vector3, w: float, col: Color, pat := WOOD) -> void:
	var keep := xf
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	xf = keep * Transform3D(Basis.looking_at(d, up), (a + b) * 0.5)
	box(Vector3.ZERO, Vector3(w, w, d.length()), col, pat, true)
	xf = keep

## `packed` stores 16-bit positions and attributes: about half the download and GPU
## memory, with steps of ~2 mm on a 160 m piece. Good for big static rock.
func build(with_uv2 := false, packed := false) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_TEX_UV] = _uv
	if with_uv2:
		arr[Mesh.ARRAY_TEX_UV2] = _uv2
	arr[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if packed else 0)
	return m
