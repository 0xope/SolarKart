extends SceneTree

## Shared toolbox for the map bakers (TropicalRingBuilder.gd, SunsetCanyonBuilder.gd).
## It knows how to follow a track curve, collect blocks into a few big meshes, scatter
## instances, put up corner signs and save everything as an ordinary scene.
## Build tool only: nothing here runs during a race.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const SIGN_POST := Color(0.16, 0.17, 0.24)

# set by each map before baking
var track_scene := ""
var assets := ""                      # folder with Textures/ and Materials/
var shaders := "res://Game/Shaders/Tropical/"
var wall := 17.5                      # outer face of the barriers
var area := 130.0                     # size of one plant / prop batch in metres
var many_area := 190.0                # same for repeated models (trees, cacti, cars)
var prop_view := 900.0                # props and plants further away than this are not drawn
var plant_view := 420.0
var sign_turn := 0.27                 # radians over 24 m that deserve a direction board

var _t: RefCounted                    # terrain
var _rng := RandomNumberGenerator.new()
var _mat := {}
var _root: Node3D
var _line := PackedVector2Array()
var _n := 0
var _solid := {}                      # area key -> VoxelMesh (fences, huts, rocks)
var _flora := {}                      # area key -> VoxelMesh (flowers, bushes, cloth)
var _signs := Vox.new()
var _taken: Array = []                # Vector3(x, z, radius): keep trees out of these
var _corner := PackedByteArray()      # 1 = this line point has a direction board

func _read_line() -> void:
	var scene := (load(track_scene) as PackedScene).instantiate()
	var path := scene.get_node("Track/TrackPath") as Path3D
	var length := path.curve.get_baked_length()
	_n = int(length / 2.0)
	for i in _n:
		var p := path.curve.sample_baked(length * i / _n, true)
		_line.append(Vector2(p.x, p.z))
	scene.free()

func _tangent(i: int) -> Vector2:
	return (_line[(i + 2) % _n] - _line[posmod(i - 2, _n)]).normalized()

## Right-hand side of the driving direction (the infield on this track).
func _right(i: int) -> Vector2:
	var t := _tangent(i)
	return Vector2(-t.y, t.x)

func _spot(i: int, side: float, d: float) -> Vector2:
	return _line[posmod(i, _n)] + _right(posmod(i, _n)) * side * d

func _v3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)

func _ground(p: Vector2) -> float:
	return _t.height_at(p)

func _free(p: Vector2, r: float) -> bool:
	for k in _taken:
		if p.distance_to(Vector2(k.x, k.y)) < k.z + r:
			return false
	return true

func _batch(store: Dictionary, p: Vector2) -> RefCounted:
	var key := Vector2i(floori(p.x / area), floori(p.y / area))
	if not store.has(key):
		store[key] = Vox.new()
	return store[key]

func _shader_mat(file: String, params: Dictionary, save_as: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shaders + file)
	for k in params:
		m.set_shader_parameter(k, params[k])
	ResourceSaver.save(m, assets + "Materials/" + save_as)
	return load(assets + "Materials/" + save_as)

func _tex(name: String) -> Texture2D:
	return load(assets + "Textures/" + name + ".png")

func _cutout(tex: String, save_as: String, billboard: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(tex)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS if tex == "chevron" else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if tex != "chevron":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.disable_fog = true
	m.billboard_mode = billboard
	ResourceSaver.save(m, assets + "Materials/" + save_as)
	return load(assets + "Materials/" + save_as)

## Meshes are stored inside the saved scene (binary .scn), not as loose files.
func _save_mesh(mesh: Resource, name: String) -> Resource:
	mesh.resource_name = name
	return mesh

func _group(name: String, parent: Node = null) -> Node3D:
	var g := Node3D.new()
	g.name = name
	(parent if parent != null else _root).add_child(g)
	return g

func _add(parent: Node, mesh: Mesh, mat: Material, name: String, view := 0.0, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if view > 0.0:
		mi.visibility_range_end = view
	parent.add_child(mi)
	return mi

func _save_scene(root_node: Node, path: String) -> void:
	for c in root_node.find_children("*", "", true, false):
		c.owner = root_node
	var ps := PackedScene.new()
	ps.pack(root_node)
	ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)

## Signed turn in radians over ~24 m ahead of line point i (+ = right).
func _turn(i: int) -> float:
	return _tangent(posmod(i - 6, _n)).angle_to(_tangent((i + 6) % _n))

func _build_signs() -> void:
	_corner.resize(_n)
	var last := -999
	for i in _n:
		var turn := _turn(i)
		if absf(turn) < sign_turn or i - last < 7:
			continue
		last = i
		_corner[i] = 1
		var side := -signf(turn)                                  # outside of the bend
		var p := _spot(i, side, wall + 2.2)
		var t := _tangent(i)
		var face := (-t * 0.85 - _right(i) * side * 0.55).normalized()   # towards oncoming karts
		var right := Vector2(-(-face).y, (-face).x)                      # driver's right
		var o := _v3(p)
		var u := _v3(right) * 2.5
		var rightward := turn > 0.0
		var l := 0.0 if rightward else 1.0
		var r := 1.0 - l
		_signs.quad([o - u + Vector3.UP * 1.5, o + u + Vector3.UP * 1.5, o + u + Vector3.UP * 4.0, o - u + Vector3.UP * 4.0], _v3(face), [Color.WHITE],
			[Vector2(l, 1), Vector2(r, 1), Vector2(r, 0), Vector2(l, 0)])
		var b := _batch(_solid, p)
		var basis := Basis(Vector3.UP, atan2(face.x, face.y))
		b.xf = Transform3D(basis, o)
		for x in [-1.8, 1.8]:
			b.box(Vector3(x, 1.9, -0.25), Vector3(0.32, 4.0, 0.32), SIGN_POST)
		b.box(Vector3(0, 2.75, -0.12), Vector3(5.2, 2.7, 0.14), SIGN_POST)
		b.xf = Transform3D.IDENTITY
		_taken.append(Vector3(p.x, p.y, 4.0))
	_add(_root, _save_mesh(_signs.build(), "corner_signs"), _mat["sign"], "CornerSigns")

func _place(model: Callable, p: Vector2, yaw: float, radius: float, y := NAN, s := 1.0) -> void:
	var gy := _ground(p) if is_nan(y) else y
	if is_nan(gy):
		push_warning("Landmark without ground at %s" % p)
		gy = 0.0
	var b := _batch(_solid, p)
	b.xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), _v3(p, gy))
	model.call(b)
	b.xf = Transform3D.IDENTITY
	_taken.append(Vector3(p.x, p.y, radius))

func _flat(p: Vector2) -> bool:
	var y := _ground(p)
	for o in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		var q := _ground(p + o)
		if is_nan(q) or absf(q - y) > 3.2:
			return false
	return true

func _store(store: Dictionary, kind: int, p: Vector2, xf: Transform3D, tint: Color) -> void:
	var key := Vector3i(kind, floori(p.x / many_area), floori(p.y / many_area))
	if not store.has(key):
		store[key] = []
	store[key].append([xf, tint])

func _multi(parent: Node, store: Dictionary, meshes: Array, mat: Material, name: String, begin: float, end: float) -> void:
	var k := 0
	for key in store:
		var list: Array = store[key]
		var c := Vector3.ZERO
		for e in list:
			c += (e[0] as Transform3D).origin
		c /= list.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[(key as Vector3i).x]
		mm.instance_count = list.size()
		for i in list.size():
			var xf: Transform3D = list[i][0]
			xf.origin -= c
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s%02d" % [name, k]
		mi.multimesh = _save_mesh(mm, "%s_%02d" % [name.to_lower(), k])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = c
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		parent.add_child(mi)
		k += 1

func _flush_batches() -> void:
	var g := _group("Trackside")
	var k := 0
	for key in _solid:
		_add(g, _save_mesh(_solid[key].build(), "props_%02d" % k), _mat["voxel"], "Props%02d" % k, prop_view)
		k += 1
	k = 0
	for key in _flora:
		_add(g, _save_mesh(_flora[key].build(true), "plants_%02d" % k), _mat["flora"], "Plants%02d" % k, plant_view)
		k += 1
