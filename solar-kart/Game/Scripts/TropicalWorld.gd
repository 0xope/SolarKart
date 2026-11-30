class_name TropicalWorld
extends Node3D

## Procedural "AAA pixel" tropical world built at runtime from the KartRing
## centre-line JSON. Every texture is generated in code (pixel-art, nearest
## filtered) and all scenery is GPU-instanced, so the scene stays tiny and fast.
##
## World = track-local JSON coords * world_scale, matching the "KartRing"
## reference node that RaceManager / bots use.

@export var json_path := "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"
@export var world_scale := 3.0
@export var world_seed := 1337

@export_group("Track")
@export var curb_width := 1.8
@export var verge_width := 3.0
@export var wall_height := 1.1
@export var wall_thickness := 0.7

@export_group("Scenery")
@export var palm_density := 0.6
@export var field_scatter_tries := 900
@export var ground_size := 4000.0

@export_group("Collectibles")
@export var spawn_collectibles := true
@export var coin_scene_path := "res://Game/Scenes/Collectibles/SolarCoin.tscn"
@export var nitro_scene_path := "res://Game/Scenes/Collectibles/NitroCell.tscn"
@export var coin_line_spacing := 24      # centre points between coin lines
@export var nitro_cells_per_lap := 3

const Y_ROAD := 0.06
const Y_CURB := 0.08
const Y_LINE := 0.1

var _rng := RandomNumberGenerator.new()
var _pts := PackedVector3Array()
var _nrm := PackedVector3Array()
var _tan := PackedVector3Array()
var _hw := PackedFloat32Array()
var _s := PackedFloat32Array()
var _centroid := Vector3.ZERO
var _wall_out := 0.0
var _vc_mat: StandardMaterial3D

func _ready() -> void:
	_rng.seed = world_seed
	if not _load_centerline():
		push_warning("TropicalWorld: could not load centre-line from %s" % json_path)
		return
	_vc_mat = _make_vc_mat(false)
	_build_ground()
	_build_track_surface()
	_build_walls()
	_build_signs_and_gantry()
	_build_scatter()
	_build_mountains()
	_build_sky_props()
	if spawn_collectibles:
		_spawn_collectibles()

# ------------------------------------------------------------------ data

func _load_centerline() -> bool:
	if not FileAccess.file_exists(json_path):
		return false
	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		return false
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return false
	var line: Variant = json.data.get("centerLine", [])
	if not line is Array or line.size() < 3:
		return false
	var sum := Vector3.ZERO
	for p in line:
		if p is Dictionary:
			var w := Vector3(float(p.get("x", 0.0)), 0.0, float(p.get("z", 0.0))) * world_scale
			_pts.append(w)
			_hw.append(float(p.get("width", 8.0)) * 0.5 * world_scale)
			sum += w
	var n := _pts.size()
	if n < 3:
		return false
	_centroid = sum / float(n)
	var acc := 0.0
	var max_hw := 0.0
	for i in n:
		var t := _pts[(i + 1) % n] - _pts[(i - 1 + n) % n]
		t.y = 0.0
		t = t.normalized() if t.length_squared() > 0.0001 else Vector3(1, 0, 0)
		_tan.append(t)
		_nrm.append(Vector3(-t.z, 0.0, t.x))
		_s.append(acc)
		acc += _pts[i].distance_to(_pts[(i + 1) % n])
		max_hw = maxf(max_hw, _hw[i])
	_wall_out = max_hw + curb_width + verge_width + wall_thickness
	return true

func _wo(i: int) -> float:
	return _hw[i] + curb_width + verge_width

func _off(i: int, k: float, c: float, y: float) -> Vector3:
	var p := _pts[i] + _nrm[i] * (k * _hw[i] + c)
	p.y = y
	return p

# ------------------------------------------------------------- textures

func _tex(img: Image, mips: bool) -> ImageTexture:
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _img_noise(w: int, h: int, base: Color, dark: Color, light: Color, pd: float, pl: float) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := _rng.randf()
			var c := base
			if v < pd:
				c = dark
			elif v < pd + pl:
				c = light
			img.set_pixel(x, y, c)
	return img

func _img_grass() -> Image:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var light := y < 16
			var c := Color(0.43, 0.74, 0.33) if light else Color(0.36, 0.65, 0.29)
			var v := _rng.randf()
			if v < 0.07:
				c = c.darkened(0.12)
			elif v < 0.12:
				c = c.lightened(0.1)
			img.set_pixel(x, y, c)
	return img

func _img_stripes(w: int, h: int, a: Color, b: Color, along_x: bool) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var first := (x < w / 2) if along_x else (y < h / 2)
			var c := a if first else b
			if along_x and y == 0:
				c = c.lightened(0.15)
			elif along_x and y == h - 1:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	return img

func _img_checker() -> Image:
	var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var on := ((x / 4) + (y / 4)) % 2 == 0
			img.set_pixel(x, y, Color(0.08, 0.08, 0.1) if on else Color(0.97, 0.97, 0.97))
	return img

func _img_chevron() -> Image:
	var img := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 32:
			var band := int(x + absf(float(y) - 7.5)) % 16
			var c := Color(0.97, 0.97, 0.95) if band < 5 else Color(0.86, 0.14, 0.14)
			if y == 0 or y == 15:
				c = Color(0.97, 0.97, 0.95)
			img.set_pixel(x, y, c)
	return img

func _img_cloud(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var blobs := []
	for i in 6:
		var r := _rng.randf_range(h * 0.28, h * 0.48)
		blobs.append(Vector3(_rng.randf_range(r, w - r), _rng.randf_range(h * 0.45, h - r), r))
	for y in h:
		for x in w:
			for bv in blobs:
				var b: Vector3 = bv
				if Vector2(x, y).distance_to(Vector2(b.x, b.y)) <= b.z:
					var c := Color(0.99, 0.99, 1.0) if y < int(h * 0.62) else Color(0.84, 0.88, 0.97)
					img.set_pixel(x, y, c)
					break
	return img

func _img_sun() -> Image:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(15.5, 15.5)
	for y in 32:
		for x in 32:
			var p := Vector2(x, y)
			var d := p.distance_to(c)
			if d <= 8.5:
				img.set_pixel(x, y, Color(1.0, 0.94, 0.45))
			elif d <= 10.5:
				img.set_pixel(x, y, Color(1.0, 0.78, 0.22))
			elif d >= 12.0 and d <= 15.0:
				var ang := fposmod(atan2(p.y - c.y, p.x - c.x), TAU / 8.0)
				if ang < 0.16 or ang > TAU / 8.0 - 0.16:
					img.set_pixel(x, y, Color(1.0, 0.86, 0.3))
	return img

# ------------------------------------------------------------ materials

func _tex_mat(tex: Texture2D, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_scale = uv_scale
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _col_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _make_vc_mat(unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _billboard_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add_mi(mesh: Mesh, mat: Material, node_name: String, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ------------------------------------------------------- mesh primitives

## Adds a triangle guaranteed to face UP (fixes the "dark green road" bug:
## Godot treats clockwise-from-above as the front face).
func _tri_up(st: SurfaceTool, a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var tv := b
		b = c
		c = tv
		var tu := ub
		ub = uc
		uc = tu
	st.set_normal(Vector3.UP); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(Vector3.UP); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(Vector3.UP); st.set_uv(uc); st.add_vertex(c)

func _tri_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col); st.add_vertex(a)
	st.set_color(col); st.add_vertex(b)
	st.set_color(col); st.add_vertex(c)

func _box(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	var p := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(-h.x, -h.y, h.z),
		c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
	for f in faces:
		_tri_c(st, p[f[0]], p[f[1]], p[f[2]], col)
		_tri_c(st, p[f[0]], p[f[2]], p[f[3]], col)

func _pyramid(st: SurfaceTool, base: Vector3, hx: float, hz: float, height: float, col: Color) -> void:
	var a := base + Vector3(-hx, 0, -hz)
	var b := base + Vector3(hx, 0, -hz)
	var c := base + Vector3(hx, 0, hz)
	var d := base + Vector3(-hx, 0, hz)
	var top := base + Vector3(0, height, 0)
	_tri_c(st, a, b, top, col)
	_tri_c(st, b, c, top, col.darkened(0.12))
	_tri_c(st, c, d, top, col)
	_tri_c(st, d, a, top, col.darkened(0.12))

func _blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, lat: int = 3, lon: int = 6, jitter: float = 0.12) -> void:
	var rings := []
	for a in range(lat + 1):
		var phi := PI * float(a) / float(lat)
		var ring := PackedVector3Array()
		for b in range(lon):
			var th := TAU * float(b) / float(lon)
			var j := 1.0
			if a > 0 and a < lat:
				j += _rng.randf_range(-jitter, jitter)
			ring.append(c + Vector3(sin(phi) * cos(th) * r.x * j, cos(phi) * r.y * j, sin(phi) * sin(th) * r.z * j))
		rings.append(ring)
	for a in range(lat):
		var r0: PackedVector3Array = rings[a]
		var r1: PackedVector3Array = rings[a + 1]
		for b in range(lon):
			var b2 := (b + 1) % lon
			_tri_c(st, r0[b], r1[b], r0[b2], col)
			_tri_c(st, r0[b2], r1[b], r1[b2], col)

# ----------------------------------------------------------- track build

func _strip_mesh(ka: float, ca: float, kb: float, cb: float, y: float, u_a: float, u_b: float, v_len: float, dashed: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := _pts.size()
	for i in n:
		if dashed and (i % 4) >= 2:
			continue
		var j := (i + 1) % n
		var seg := _pts[i].distance_to(_pts[j])
		var v0 := _s[i] / v_len
		var v1 := (_s[i] + seg) / v_len
		var ai := _off(i, ka, ca, y)
		var bi := _off(i, kb, cb, y)
		var aj := _off(j, ka, ca, y)
		var bj := _off(j, kb, cb, y)
		_tri_up(st, ai, Vector2(u_a, v0), bi, Vector2(u_b, v0), aj, Vector2(u_a, v1))
		_tri_up(st, bi, Vector2(u_b, v0), bj, Vector2(u_b, v1), aj, Vector2(u_a, v1))
	return st.commit()

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(ground_size, ground_size)
	var mi := _add_mi(plane, _tex_mat(_tex(_img_grass(), true), Vector3(ground_size / 16.0, ground_size / 16.0, 1.0)), "Ground", false)
	mi.position = Vector3(_centroid.x, 0.0, _centroid.z)

func _build_track_surface() -> void:
	var asphalt := _tex_mat(_tex(_img_noise(32, 32, Color(0.31, 0.32, 0.37), Color(0.25, 0.26, 0.31), Color(0.38, 0.39, 0.44), 0.10, 0.07), true))
	var curb := _tex_mat(_tex(_img_stripes(8, 8, Color(0.88, 0.16, 0.16), Color(0.97, 0.97, 0.97), false), true))
	var sand := _tex_mat(_tex(_img_noise(16, 16, Color(0.88, 0.8, 0.57), Color(0.79, 0.7, 0.48), Color(0.93, 0.87, 0.66), 0.14, 0.08), true))
	var white := _col_mat(Color(0.96, 0.96, 0.94))
	var yellow := _col_mat(Color(1.0, 0.82, 0.2))

	_add_mi(_strip_mesh(1.0, 0.0, -1.0, 0.0, Y_ROAD, 0.0, 1.0, 24.0), asphalt, "Road", false)
	# Rumble curbs (red/white blocks) on both edges.
	_add_mi(_strip_mesh(1.0, 0.0, 1.0, curb_width, Y_CURB, 0.0, 1.0, 6.0), curb, "CurbL", false)
	_add_mi(_strip_mesh(-1.0, 0.0, -1.0, -curb_width, Y_CURB, 0.0, 1.0, 6.0), curb, "CurbR", false)
	# Sandy verge between curb and barrier.
	_add_mi(_strip_mesh(1.0, curb_width, 1.0, curb_width + verge_width, Y_ROAD, 0.0, 1.0, 8.0), sand, "VergeL", false)
	_add_mi(_strip_mesh(-1.0, -curb_width, -1.0, -(curb_width + verge_width), Y_ROAD, 0.0, 1.0, 8.0), sand, "VergeR", false)
	# Solid white edge lines + yellow dashed centre line.
	_add_mi(_strip_mesh(1.0, -1.1, 1.0, -0.55, Y_LINE, 0.0, 1.0, 10.0), white, "EdgeLineL", false)
	_add_mi(_strip_mesh(-1.0, 1.1, -1.0, 0.55, Y_LINE, 0.0, 1.0, 10.0), white, "EdgeLineR", false)
	_add_mi(_strip_mesh(0.0, 0.3, 0.0, -0.3, Y_LINE, 0.0, 1.0, 10.0, true), yellow, "CenterDashes", false)

	# Checkered start/finish line across the road at point 0.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := _pts[0]
	var t := _tan[0] * 2.0
	var nn := _nrm[0] * _hw[0]
	var y := Y_LINE + 0.01
	var a := p + nn - t
	var b := p - nn - t
	var c := p + nn + t
	var d := p - nn + t
	a.y = y; b.y = y; c.y = y; d.y = y
	var u_max := _hw[0] * 2.0 / 6.0
	_tri_up(st, a, Vector2(0, 0), b, Vector2(u_max, 0), c, Vector2(0, 1))
	_tri_up(st, b, Vector2(u_max, 0), d, Vector2(u_max, 1), c, Vector2(0, 1))
	_add_mi(st.commit(), _tex_mat(_tex(_img_checker(), true)), "StartLine", false)

func _quad_uv(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u0: float, u1: float) -> void:
	# p0/p1 bottom, p2/p3 top
	st.set_uv(Vector2(u0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(u1, 1)); st.add_vertex(p1)
	st.set_uv(Vector2(u1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(u0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(u1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(u0, 0)); st.add_vertex(p3)

func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := _pts.size()
	var up := Vector3(0, wall_height, 0)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		for i in n:
			var j := (i + 1) % n
			var seg := _pts[i].distance_to(_pts[j])
			var u0 := _s[i] / 4.0
			var u1 := (_s[i] + seg) / 4.0
			var in_i := _pts[i] + _nrm[i] * sg * _wo(i)
			var in_j := _pts[j] + _nrm[j] * sg * _wo(j)
			var out_i := in_i + _nrm[i] * sg * wall_thickness
			var out_j := in_j + _nrm[j] * sg * wall_thickness
			_quad_uv(st, in_i, in_j, in_j + up, in_i + up, u0, u1)
			_quad_uv(st, out_j, out_i, out_i + up, out_j + up, u1, u0)
			_quad_uv(st, in_i + up, in_j + up, out_j + up, out_i + up, u0, u1)
	st.generate_normals()
	var mesh := st.commit()
	var barrier_tex := _tex(_img_stripes(16, 8, Color(0.88, 0.16, 0.16), Color(0.97, 0.97, 0.97), true), true)
	_add_mi(mesh, _tex_mat(barrier_tex), "Barriers")
	# Solid collision so karts bounce off the barriers.
	var body := StaticBody3D.new()
	body.name = "BarrierBody"
	var shape := CollisionShape3D.new()
	var tri := mesh.create_trimesh_shape()
	tri.backface_collision = true
	shape.shape = tri
	body.add_child(shape)
	add_child(body)

func _radius(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var bc := Vector2(b.x, b.z).distance_to(Vector2(c.x, c.z))
	var ca := Vector2(c.x, c.z).distance_to(Vector2(a.x, a.z))
	var cr := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))
	return 1e9 if cr < 1e-6 else ab * bc * ca / (2.0 * cr)

func _build_signs_and_gantry() -> void:
	var boards := SurfaceTool.new()
	boards.begin(Mesh.PRIMITIVE_TRIANGLES)
	var props := SurfaceTool.new()
	props.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post_col := Color(0.25, 0.25, 0.28)
	var n := _pts.size()
	var k := 4
	var count := 0
	for i in range(0, n, 4):
		var a := _pts[(i - k + n) % n]
		var b := _pts[i]
		var c := _pts[(i + k) % n]
		if _radius(a, b, c) > 55.0:
			continue
		var inner := (a + c) * 0.5 - b
		inner.y = 0.0
		if inner.length_squared() < 0.0001:
			continue
		var sg := 1.0 if _nrm[i].dot(inner) < 0.0 else -1.0   # outer side
		var pos := _pts[i] + _nrm[i] * sg * (_wo(i) + wall_thickness + 2.4)
		var axis := -_nrm[i] * sg   # points toward the inside of the turn
		var p0 := pos - axis * 2.2 + Vector3(0, 1.0, 0)
		var p1 := pos + axis * 2.2 + Vector3(0, 1.0, 0)
		var p2 := p1 + Vector3(0, 2.0, 0)
		var p3 := p0 + Vector3(0, 2.0, 0)
		_quad_uv(boards, p0, p1, p2, p3, 0.0, 1.0)
		_box(props, pos - axis * 1.6 + Vector3(0, 0.5, 0), Vector3(0.14, 0.5, 0.14), post_col)
		_box(props, pos + axis * 1.6 + Vector3(0, 0.5, 0), Vector3(0.14, 0.5, 0.14), post_col)
		count += 1
	if count > 0:
		boards.generate_normals()
		_add_mi(boards.commit(), _tex_mat(_tex(_img_chevron(), false)), "ChevronSigns")

	# Start/finish gantry over point 0.
	var p := _pts[0]
	var side := _nrm[0] * (_wo(0) + wall_thickness * 0.5)
	var pillar := Color(0.93, 0.93, 0.95)
	_box(props, p + side + Vector3(0, 4.0, 0), Vector3(0.6, 4.0, 0.6), pillar)
	_box(props, p - side + Vector3(0, 4.0, 0), Vector3(0.6, 4.0, 0.6), pillar)
	var beam_half := Vector3(absf(side.x) + 0.6, 0.45, absf(side.z) + 0.6)
	_box(props, p + Vector3(0, 8.3, 0), beam_half, Color(0.86, 0.17, 0.17))
	props.generate_normals()
	_add_mi(props.commit(), _vc_mat, "TrackProps")

	# Checkered banner hanging under the beam, facing oncoming karts.
	var ban := SurfaceTool.new()
	ban.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Vector3(0, 6.5, 0)
	var hi := Vector3(0, 7.8, 0)
	_quad_uv(ban, p - side + lo, p + side + lo, p + side + hi, p - side + hi, 0.0, side.length() * 2.0 / 4.0)
	ban.generate_normals()
	_add_mi(ban.commit(), _tex_mat(_tex(_img_checker(), false)), "StartBanner")

# -------------------------------------------------------------- scenery

func _trunk_c(y: float, h: float, bend: float) -> Vector3:
	return Vector3(bend * pow(y / h, 2.0), y, 0.0)

func _ring6(c: Vector3, r: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for j in 6:
		var a := TAU * float(j) / 6.0
		out.append(c + Vector3(cos(a) * r, 0.0, sin(a) * r))
	return out

func _palm_mesh(h: float, bend: float, fronds: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var bark_a := Color(0.5, 0.34, 0.19)
	var bark_b := Color(0.38, 0.25, 0.13)
	var prev := _ring6(_trunk_c(0.0, h, bend), 0.42)
	for k in range(1, segs + 1):
		var y := h * float(k) / float(segs)
		var cur := _ring6(_trunk_c(y, h, bend), lerpf(0.42, 0.2, y / h))
		var col := bark_a if k % 2 == 0 else bark_b
		for j in 6:
			var j2 := (j + 1) % 6
			_tri_c(st, prev[j], cur[j], prev[j2], col)
			_tri_c(st, prev[j2], cur[j], cur[j2], col)
		prev = cur
	var top := _trunk_c(h, h, bend)
	var leaf_a := Color(0.24, 0.68, 0.27)
	var leaf_b := Color(0.13, 0.5, 0.2)
	for f in fronds:
		var ang := TAU * float(f) / float(fronds) + _rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := dir.cross(Vector3.UP).normalized()
		var length := _rng.randf_range(3.6, 4.8)
		var lift := _rng.randf_range(0.5, 0.9)
		var droop := _rng.randf_range(2.2, 3.1)
		var steps := 5
		var prev_rib := top
		var prev_l := top
		var prev_r := top
		for t in range(1, steps + 1):
			var u := float(t) / float(steps)
			var rib := top + dir * (length * u) + Vector3(0.0, lift * u - droop * u * u, 0.0)
			var w := 0.95 * sin(PI * clampf(u * 0.9 + 0.1, 0.0, 1.0))
			var dn := Vector3(0.0, -0.3 * w, 0.0)
			var l := rib + side * w + dn
			var r := rib - side * w + dn
			_tri_c(st, prev_rib, rib, prev_l, leaf_a)
			_tri_c(st, prev_l, rib, l, leaf_a)
			_tri_c(st, prev_rib, prev_r, rib, leaf_b)
			_tri_c(st, prev_r, r, rib, leaf_b)
			prev_rib = rib
			prev_l = l
			prev_r = r
	for cn in 3:
		var a := TAU * float(cn) / 3.0
		_blob(st, top + Vector3(cos(a) * 0.32, -0.35, sin(a) * 0.32), Vector3(0.26, 0.26, 0.26), Color(0.42, 0.27, 0.1), 2, 5, 0.0)
	st.generate_normals()
	return st.commit()

func _bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blob(st, Vector3(0, 0.75, 0), Vector3(1.2, 1.0, 1.2), Color(0.2, 0.52, 0.23))
	_blob(st, Vector3(0.85, 0.5, 0.3), Vector3(0.8, 0.7, 0.8), Color(0.27, 0.62, 0.28))
	_blob(st, Vector3(-0.75, 0.5, -0.25), Vector3(0.85, 0.7, 0.85), Color(0.16, 0.44, 0.2))
	_blob(st, Vector3(0.3, 1.55, 0.6), Vector3(0.2, 0.2, 0.2), Color(0.95, 0.28, 0.38), 2, 4, 0.0)
	_blob(st, Vector3(-0.5, 1.4, 0.5), Vector3(0.18, 0.18, 0.18), Color(1.0, 0.85, 0.25), 2, 4, 0.0)
	st.generate_normals()
	return st.commit()

func _rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blob(st, Vector3(0, 0.45, 0), Vector3(1.3, 0.8, 1.1), Color(0.57, 0.56, 0.6), 3, 6, 0.25)
	_blob(st, Vector3(1.0, 0.25, 0.5), Vector3(0.6, 0.45, 0.6), Color(0.48, 0.47, 0.52), 3, 5, 0.2)
	st.generate_normals()
	return st.commit()

func _hut_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 1.1, 0), Vector3(1.8, 1.1, 1.6), Color(0.96, 0.93, 0.86))
	_pyramid(st, Vector3(0, 2.2, 0), 2.3, 2.1, 1.8, Color(0.86, 0.2, 0.18))
	_box(st, Vector3(0, 0.7, 1.62), Vector3(0.4, 0.7, 0.05), Color(0.42, 0.26, 0.12))
	_box(st, Vector3(1.05, 1.35, 1.62), Vector3(0.35, 0.3, 0.05), Color(0.4, 0.72, 0.95))
	_box(st, Vector3(-1.05, 1.35, 1.62), Vector3(0.35, 0.3, 0.05), Color(0.4, 0.72, 0.95))
	st.generate_normals()
	return st.commit()

func _clear(p: Vector3, min_d: float) -> bool:
	var md2 := min_d * min_d
	var q := Vector2(p.x, p.z)
	for i in range(0, _pts.size(), 2):
		if q.distance_squared_to(Vector2(_pts[i].x, _pts[i].z)) < md2:
			return false
	return true

func _xf(p: Vector3, s: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, 0.0, p.z))

func _mm(mesh: Mesh, xforms: Array, node_name: String) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _vc_mat
	add_child(mmi)

func _build_scatter() -> void:
	var palms_a := []
	var palms_b := []
	var bushes := []
	var rocks := []
	var huts := []
	var n := _pts.size()
	var edge := _wall_out

	# Palms lining the track, both sides.
	for i in range(0, n, 3):
		for si in 2:
			var sg := -1.0 if si == 0 else 1.0
			if _rng.randf() > palm_density:
				continue
			var d := edge + _rng.randf_range(2.5, 16.0)
			var p := _pts[i] + _nrm[i] * sg * d + _tan[i] * _rng.randf_range(-3.0, 3.0)
			if _clear(p, edge + 2.0):
				if _rng.randf() < 0.5:
					palms_a.append(_xf(p, _rng.randf_range(0.85, 1.35)))
				else:
					palms_b.append(_xf(p, _rng.randf_range(0.85, 1.35)))

	# Bushes hugging the barriers.
	for i in range(0, n, 2):
		for si in 2:
			var sg := -1.0 if si == 0 else 1.0
			if _rng.randf() > 0.45:
				continue
			var p := _pts[i] + _nrm[i] * sg * (edge + _rng.randf_range(0.9, 3.0))
			if _clear(p, edge + 0.6):
				bushes.append(_xf(p, _rng.randf_range(0.6, 1.0)))

	# Open-field scatter (infield + outfield).
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in _pts:
		mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.z))
		mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.z))
	mn -= Vector2(220, 220)
	mx += Vector2(220, 220)
	for t in field_scatter_tries:
		var p := Vector3(_rng.randf_range(mn.x, mx.x), 0.0, _rng.randf_range(mn.y, mx.y))
		var r := _rng.randf()
		if r < 0.3:
			if _clear(p, edge + 4.0):
				(palms_a if _rng.randf() < 0.5 else palms_b).append(_xf(p, _rng.randf_range(0.8, 1.4)))
		elif r < 0.75:
			if _clear(p, edge + 3.0):
				bushes.append(_xf(p, _rng.randf_range(0.7, 1.3)))
		elif r < 0.95:
			if _clear(p, edge + 3.0):
				rocks.append(_xf(p, _rng.randf_range(0.6, 1.8)))
		elif huts.size() < 8 and _clear(p, edge + 14.0):
			huts.append(_xf(p, _rng.randf_range(1.2, 1.6)))

	_mm(_palm_mesh(6.5, 1.3, 8), palms_a, "PalmsA")
	_mm(_palm_mesh(8.0, 0.6, 7), palms_b, "PalmsB")
	_mm(_bush_mesh(), bushes, "Bushes")
	_mm(_rock_mesh(), rocks, "Rocks")
	_mm(_hut_mesh(), huts, "Huts")

# ----------------------------------------------------------- background

func _range_mesh(radius: float, base_h: float, var_h: float, cols: Array, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ph := Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
	var heights := PackedFloat32Array()
	for j in segs:
		var a := TAU * float(j) / float(segs)
		var f := 0.5 + 0.35 * sin(a * 3.0 + ph.x) + 0.25 * sin(a * 7.0 + ph.y) + 0.15 * sin(a * 13.0 + ph.z) + 0.1 * sin(a * 29.0 + ph.x * 2.0)
		heights.append(base_h + var_h * clampf(f, 0.0, 1.2))
	var fracs := [0.0, 0.45, 0.75, 1.0]
	for j in segs:
		var j2 := (j + 1) % segs
		var a0 := TAU * float(j) / float(segs)
		var a1 := TAU * float(j2) / float(segs)
		var d0 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius) + Vector3(_centroid.x, 0.0, _centroid.z)
		var d1 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius) + Vector3(_centroid.x, 0.0, _centroid.z)
		for bnd in 3:
			var lo0 := -12.0 if bnd == 0 else heights[j] * float(fracs[bnd])
			var lo1 := -12.0 if bnd == 0 else heights[j2] * float(fracs[bnd])
			var hi0 := heights[j] * float(fracs[bnd + 1])
			var hi1 := heights[j2] * float(fracs[bnd + 1])
			var col: Color = cols[bnd]
			var p0 := d0 + Vector3(0, lo0, 0)
			var p1 := d1 + Vector3(0, lo1, 0)
			var p2 := d1 + Vector3(0, hi1, 0)
			var p3 := d0 + Vector3(0, hi0, 0)
			_tri_c(st, p0, p1, p2, col)
			_tri_c(st, p0, p2, p3, col)
	return st.commit()

func _build_mountains() -> void:
	var unshaded := _make_vc_mat(true)
	var far := _range_mesh(1150.0, 150.0, 170.0, [Color(0.36, 0.31, 0.6), Color(0.45, 0.39, 0.7), Color(0.56, 0.49, 0.8)], 140)
	var near := _range_mesh(820.0, 45.0, 95.0, [Color(0.18, 0.4, 0.3), Color(0.25, 0.5, 0.35), Color(0.33, 0.59, 0.41)], 120)
	_add_mi(far, unshaded, "MountainsFar", false)
	_add_mi(near, unshaded, "MountainsNear", false)

func _build_sky_props() -> void:
	var clouds := [_tex(_img_cloud(64, 28), false), _tex(_img_cloud(48, 24), false), _tex(_img_cloud(80, 30), false)]
	for i in 16:
		var tex: ImageTexture = clouds[i % clouds.size()]
		var w := _rng.randf_range(160.0, 300.0)
		var q := QuadMesh.new()
		q.size = Vector2(w, w * float(tex.get_height()) / float(tex.get_width()))
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(900.0, 1500.0)
		var mi := _add_mi(q, _billboard_mat(tex), "Cloud_%d" % i, false)
		mi.position = _centroid + Vector3(cos(ang) * dist, _rng.randf_range(220.0, 420.0), sin(ang) * dist)
	# Big pixel sun, ahead and to the right of the starting grid.
	var sq := QuadMesh.new()
	sq.size = Vector2(230, 230)
	var sun := _add_mi(sq, _billboard_mat(_tex(_img_sun(), false)), "PixelSun", false)
	sun.position = Vector3(1150.0, 430.0, 340.0)

# --------------------------------------------------------- collectibles

## Lines of 5 coins along the road (centre / left / right lanes so picking a
## line matters) plus a few nitro cells on the outside of the track.
func _spawn_collectibles() -> void:
	var coin := load(coin_scene_path) as PackedScene
	var cell := load(nitro_scene_path) as PackedScene
	var holder := Node3D.new()
	holder.name = "Collectibles"
	add_child(holder)
	var n := _pts.size()
	var lanes := [0.0, -0.45, 0.45]
	if coin != null:
		var pattern := 0
		var i := 12
		while i < n - 8:
			var lane: float = lanes[pattern % lanes.size()]
			for k in 5:
				var idx := (i + k * 2) % n
				var p := _pts[idx] + _nrm[idx] * (_hw[idx] * lane)
				var c := coin.instantiate() as Node3D
				holder.add_child(c)
				c.global_position = Vector3(p.x, 0.0, p.z)
			pattern += 1
			i += coin_line_spacing
	if cell != null and nitro_cells_per_lap > 0:
		for k in nitro_cells_per_lap:
			var idx := int(float(n) * (float(k) + 0.6) / float(nitro_cells_per_lap)) % n
			var side := 1.0 if k % 2 == 0 else -1.0
			var p := _pts[idx] + _nrm[idx] * side * _hw[idx] * 0.6
			var c := cell.instantiate() as Node3D
			holder.add_child(c)
			c.global_position = Vector3(p.x, 0.0, p.z)
