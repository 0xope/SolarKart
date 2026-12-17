extends Node3D

## Hand-authored landmarks that give the Tropical Ring circuit a sense of place:
## an overgrown temple gate, a fishing cove, and a lighthouse on the island rim.

const TRACK_DATA := "res://Game/Assets/enviroment/Tracks/KartRing/KartRing.json"
const HUT_SCENE := preload("res://Game/Scenes/Props/Hut.tscn")
const PALM_A_SCENE := preload("res://Game/Scenes/Props/PalmA.tscn")
const PALM_B_SCENE := preload("res://Game/Scenes/Props/PalmB.tscn")
const BUSH_SCENE := preload("res://Game/Scenes/Props/Bush.tscn")
const ROCK_SCENE := preload("res://Game/Scenes/Props/Rock.tscn")

var _line := PackedVector3Array()
var _center := Vector3(93.5781, 0.0, 183.2453)

func _ready() -> void:
	if not _load_line():
		push_warning("TropicalRingSetPieces: could not read the race line")
		return
	_build_jungle_borders()
	_build_spring_pools()
	_build_beach_clearings()
	_build_volcanic_ridge()
	_build_temple_gate()
	_build_fishing_cove()
	_build_lighthouse()

func _load_line() -> bool:
	var file := FileAccess.open(TRACK_DATA, FileAccess.READ)
	if file == null:
		return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or not data.get("centerLine", []) is Array:
		return false
	for item in data.centerLine:
		if item is Dictionary:
			_line.append(Vector3(float(item.get("x", 0.0)) * 3.0, 0.0, float(item.get("z", 0.0)) * 3.0))
	return _line.size() > 10

func _anchor(progress: float, side: float, clearance: float) -> Dictionary:
	var i := clampi(int(float(_line.size()) * progress), 0, _line.size() - 1)
	var before := _line[(i - 1 + _line.size()) % _line.size()]
	var here := _line[i]
	var after := _line[(i + 1) % _line.size()]
	var tangent := (after - before).normalized()
	var normal := Vector3(-tangent.z, 0.0, tangent.x)
	var yaw := atan2(tangent.x, tangent.z)
	return {"position": here + normal * side * clearance, "yaw": yaw, "tangent": tangent, "normal": normal}

func _outer_side(progress: float) -> float:
	var i := clampi(int(float(_line.size()) * progress), 0, _line.size() - 1)
	var before := _line[(i - 1 + _line.size()) % _line.size()]
	var tangent := (_line[(i + 1) % _line.size()] - before).normalized()
	var normal := Vector3(-tangent.z, 0.0, tangent.x)
	return 1.0 if (_line[i] - _center).dot(normal) >= 0.0 else -1.0

func _sprite_source(scene: PackedScene) -> Dictionary:
	var instance := scene.instantiate()
	var sprite := instance.get_node_or_null("Sprite") as MeshInstance3D
	if sprite == null:
		instance.free()
		return {}
	var result := {"mesh": sprite.mesh, "material": sprite.material_override}
	instance.free()
	return result

func _multimesh(mesh: Mesh, material: Material, transforms: Array[Transform3D], node_name: String) -> void:
	if transforms.is_empty():
		return
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.mesh = mesh
	data.instance_count = transforms.size()
	for i in transforms.size():
		data.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = data
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = 700.0
	instance.visibility_range_end_margin = 50.0
	add_child(instance)

func _build_jungle_borders() -> void:
	# The original scatter is intentionally open for readability. These grouped
	# groves add a lush near layer, while keeping their trunks behind the barriers.
	var a := _sprite_source(PALM_A_SCENE)
	var b := _sprite_source(PALM_B_SCENE)
	var shrub := _sprite_source(BUSH_SCENE)
	var rock := _sprite_source(ROCK_SCENE)
	if a.is_empty() or b.is_empty() or shrub.is_empty() or rock.is_empty():
		return
	var palms_a: Array[Transform3D] = []
	var palms_b: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 314159
	for section in 18:
		var progress := 0.025 + float(section) / 18.0
		var anchor := _anchor(progress, 1.0, 0.0)
		var base: Vector3 = anchor.position
		var tangent: Vector3 = anchor.tangent
		var normal: Vector3 = anchor.normal
		for side in [-1.0, 1.0]:
			var side_value := float(side)
			for tree in 4:
				var offset := (float(tree) - 1.5) * 9.0 + random.randf_range(-3.0, 3.0)
				var pos: Vector3 = base + tangent * offset + normal * side_value * random.randf_range(29.0, 42.0)
				var scale := random.randf_range(1.7, 2.25)
				var xform := Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * scale), pos)
				if random.randf() < 0.5:
					palms_a.append(xform)
				else:
					palms_b.append(xform)
			for shrub_index in 6:
				var offset := random.randf_range(-17.0, 17.0)
				var pos: Vector3 = base + tangent * offset + normal * side_value * random.randf_range(22.0, 29.0)
				var scale := random.randf_range(1.45, 2.1)
				bushes.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * scale), pos))
			for rock_index in 2:
				var pos: Vector3 = base + tangent * random.randf_range(-21.0, 21.0) + normal * side_value * random.randf_range(34.0, 47.0)
				rocks.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(1.2, 2.3)), pos))
			for flower_index in 8:
				var pos: Vector3 = base + tangent * random.randf_range(-19.0, 19.0) + normal * side_value * random.randf_range(46.0, 66.0)
				flowers.append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(0.8, 1.5)), pos))
	_multimesh(a.mesh, a.material, palms_a, "JunglePalmGroveA")
	_multimesh(b.mesh, b.material, palms_b, "JunglePalmGroveB")
	_multimesh(shrub.mesh, shrub.material, bushes, "JungleUnderstory")
	_multimesh(rock.mesh, rock.material, rocks, "JungleBasaltOutcrops")
	var flower_data := _flower_source()
	_multimesh(flower_data.mesh, flower_data.material, flowers, "HibiscusGroundcover")

func _flower_source() -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.0, 0.27, 0.0), Vector3(0.07, 0.27, 0.07), Color(0.16, 0.44, 0.21))
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var tangent := Vector3(-direction.z, 0.0, direction.x)
		var root := Vector3(0.0, 0.56, 0.0) + direction * 0.18
		var tip := Vector3(0.0, 0.56, 0.0) + direction * 0.78
		var left := root + tangent * 0.22
		var right := root - tangent * 0.22
		var color := Color(0.96, 0.22, 0.33) if i % 2 == 0 else Color(1.0, 0.69, 0.2)
		_push_tri(st, root, left, tip, color)
		_push_tri(st, root, tip, right, color)
	_box(st, Vector3(0.0, 0.59, 0.0), Vector3(0.13, 0.1, 0.13), Color(1.0, 0.87, 0.38))
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return {"mesh": st.commit(), "material": material}

func _build_spring_pools() -> void:
	# Freshwater pools and pale sand banks create small clearings in the jungle.
	var water := _material(Color(0.04, 0.64, 0.66), 0.25, Color(0.02, 0.3, 0.32))
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bank := _material(Color(0.84, 0.68, 0.43))
	bank.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var profiles := [0.12, 0.28, 0.43, 0.61, 0.77, 0.91]
	for i in profiles.size():
		var progress := float(profiles[i])
		var side := _outer_side(progress) * (1.0 if i % 2 == 0 else -1.0)
		var anchor := _anchor(progress, side, 75.0)
		var pos: Vector3 = anchor.position
		var radius := 24.0 + float((i * 7) % 13)
		_add_pool_surface(pos, 0.0, radius + 9.0, 0.0, bank, "SpringBank%d" % i)
		_add_pool_surface(pos, 0.0, radius, 0.04, water, "SpringWater%d" % i)

func _add_pool_surface(center: Vector3, inner_radius: float, outer_radius: float, y_offset: float, mat: Material, node_name: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := -0.04 + y_offset
	var center_point := center + Vector3(0.0, y, 0.0)
	for i in 72:
		var a0 := TAU * float(i) / 72.0
		var a1 := TAU * float(i + 1) / 72.0
		if inner_radius <= 0.0:
			var p0 := center + Vector3(cos(a0) * outer_radius, y, sin(a0) * outer_radius)
			var p1 := center + Vector3(cos(a1) * outer_radius, y, sin(a1) * outer_radius)
			_push_tri(st, center_point, p0, p1, Color.WHITE)
		else:
			var a := center + Vector3(cos(a0) * inner_radius, y, sin(a0) * inner_radius)
			var b := center + Vector3(cos(a1) * inner_radius, y, sin(a1) * inner_radius)
			var c := center + Vector3(cos(a1) * outer_radius, y, sin(a1) * outer_radius)
			var d := center + Vector3(cos(a0) * outer_radius, y, sin(a0) * outer_radius)
			_push_tri(st, a, b, c, Color.WHITE)
			_push_tri(st, a, c, d, Color.WHITE)
	st.generate_normals()
	_mesh_instance(self, st.commit(), mat, node_name)

func _build_beach_clearings() -> void:
	# Sandy coves run beside selected bends, with enough clearance for every kart.
	var zones := [[0.025, 0.19], [0.37, 0.50], [0.68, 0.81]]
	for zone_index in zones.size():
		var zone: Array = zones[zone_index]
		var start := int(float(_line.size()) * float(zone[0]))
		var finish := int(float(_line.size()) * float(zone[1]))
		var side := _outer_side((float(zone[0]) + float(zone[1])) * 0.5)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(start, finish):
			var before0 := _line[(i - 1 + _line.size()) % _line.size()]
			var after0 := _line[(i + 1) % _line.size()]
			var before1 := _line[i]
			var after1 := _line[(i + 2) % _line.size()]
			var normal0 := Vector3(-(after0 - before0).normalized().z, 0.0, (after0 - before0).normalized().x)
			var normal1 := Vector3(-(after1 - before1).normalized().z, 0.0, (after1 - before1).normalized().x)
			var inner0 := _line[i] + normal0 * side * 20.0 + Vector3(0.0, -0.025, 0.0)
			var inner1 := _line[i + 1] + normal1 * side * 20.0 + Vector3(0.0, -0.025, 0.0)
			var width0 := 58.0 + 12.0 * sin(float(i) * 0.43 + float(zone_index))
			var width1 := 58.0 + 12.0 * sin(float(i + 1) * 0.43 + float(zone_index))
			var outer0 := _line[i] + normal0 * side * width0 + Vector3(0.0, -0.025, 0.0)
			var outer1 := _line[i + 1] + normal1 * side * width1 + Vector3(0.0, -0.025, 0.0)
			var sand_color := Color(0.81, 0.66, 0.42) if i % 8 < 4 else Color(0.88, 0.73, 0.49)
			_push_tri(st, inner0, inner1, outer1, sand_color)
			_push_tri(st, inner0, outer1, outer0, sand_color)
		_colored_mesh(st, "BeachCove%d" % zone_index, self, false)

func _material(color: Color, roughness := 1.0, emission := Color.BLACK) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission != Color.BLACK:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = 0.8
	return mat

func _mesh_instance(parent: Node, mesh: Mesh, mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _push_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).y < 0.0:
		var swap := b
		b = c
		c = swap
	for p in [a, b, c]:
		st.set_color(color)
		st.add_vertex(p)

func _box(st: SurfaceTool, c: Vector3, h: Vector3, color: Color) -> void:
	var p := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z),
		c + Vector3(h.x, -h.y, h.z), c + Vector3(-h.x, -h.y, h.z),
		c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z),
		c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
	for face in faces:
		_push_tri(st, p[face[0]], p[face[1]], p[face[2]], color)
		_push_tri(st, p[face[0]], p[face[2]], p[face[3]], color)

func _colored_mesh(st: SurfaceTool, node_name: String, parent: Node, shading := true) -> MeshInstance3D:
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not shading:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _mesh_instance(parent, st.commit(), mat, node_name)

func _build_temple_gate() -> void:
	var anchor := _anchor(0.075, 0.0, 0.0)
	var gate := Node3D.new()
	gate.name = "OvergrownTempleGate"
	gate.position = anchor.position
	gate.rotation.y = anchor.yaw
	add_child(gate)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two chunky piers with a broken lintel form an unmistakable ruin silhouette.
	_box(stone, Vector3(-25.0, 10.4, 0.0), Vector3(3.2, 10.4, 4.0), Color(0.39, 0.36, 0.29))
	_box(stone, Vector3(25.0, 10.4, 0.0), Vector3(3.2, 10.4, 4.0), Color(0.34, 0.34, 0.29))
	_box(stone, Vector3(-25.0, 1.0, 0.0), Vector3(4.4, 1.0, 5.2), Color(0.48, 0.42, 0.31))
	_box(stone, Vector3(25.0, 1.0, 0.0), Vector3(4.4, 1.0, 5.2), Color(0.43, 0.4, 0.32))
	_box(stone, Vector3(0.0, 22.5, 0.0), Vector3(31.8, 2.8, 4.8), Color(0.45, 0.4, 0.31))
	_box(stone, Vector3(0.0, 25.8, 0.0), Vector3(22.0, 0.7, 4.0), Color(0.56, 0.46, 0.31))
	_colored_mesh(stone, "TempleStonework", gate)
	# A teal sun-disc and overgrown vines make the ruin legible at racing speed.
	var sun := TorusMesh.new()
	sun.inner_radius = 0.9
	sun.outer_radius = 1.6
	sun.rings = 8
	sun.ring_segments = 12
	var sun_mesh := _mesh_instance(gate, sun, _material(Color(0.95, 0.68, 0.27), 0.8), "TempleSun")
	sun_mesh.position = Vector3(0.0, 22.6, -5.0)
	sun_mesh.rotation.x = PI * 0.5
	var vines := SurfaceTool.new()
	vines.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(vines, Vector3(-27.2, 13.0, -4.1), Vector3(0.48, 7.2, 0.18), Color(0.17, 0.48, 0.25))
	_box(vines, Vector3(27.1, 11.5, -4.1), Vector3(0.45, 6.4, 0.18), Color(0.22, 0.58, 0.28))
	_box(vines, Vector3(-22.0, 17.0, -4.2), Vector3(1.7, 0.4, 0.2), Color(0.24, 0.55, 0.25))
	_box(vines, Vector3(23.0, 14.5, -4.2), Vector3(1.6, 0.35, 0.2), Color(0.17, 0.44, 0.22))
	_colored_mesh(vines, "TempleVines", gate, false)
	_build_tiki_guardians(gate)

func _build_tiki_guardians(parent: Node3D) -> void:
	# Bold carved faces turn the road arch into a recognizable island landmark.
	for side in [-1.0, 1.0]:
		var x := float(side) * 25.0
		var mask := _add_cylinder(parent, "TikiMask", 2.6, 3.4, 10.0, 5.0, _material(Color(0.16, 0.43, 0.4)))
		mask.position.x = x
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.62
		eye_mesh.height = 1.24
		eye_mesh.radial_segments = 8
		eye_mesh.rings = 4
		for eye_side in [-1.0, 1.0]:
			var eye := _mesh_instance(parent, eye_mesh, _material(Color(1.0, 0.73, 0.22), 0.25, Color(0.55, 0.31, 0.05)), "TikiEye")
			eye.position = Vector3(x + float(eye_side) * 1.0, 6.6, -3.05)
		var nose := BoxMesh.new()
		nose.size = Vector3(0.8, 1.5, 0.75)
		var nose_mi := _mesh_instance(parent, nose, _material(Color(0.73, 0.38, 0.19)), "TikiNose")
		nose_mi.position = Vector3(x, 5.2, -3.5)
		var mouth := BoxMesh.new()
		mouth.size = Vector3(1.9, 0.5, 0.25)
		var mouth_mi := _mesh_instance(parent, mouth, _material(Color(0.1, 0.19, 0.18)), "TikiMouth")
		mouth_mi.position = Vector3(x, 3.9, -3.3)
		var crown := BoxMesh.new()
		crown.size = Vector3(4.8, 1.0, 4.6)
		var crown_mi := _mesh_instance(parent, crown, _material(Color(0.86, 0.25, 0.17)), "TikiCrown")
		crown_mi.position = Vector3(x, 9.4, 0.0)

func _build_volcanic_ridge() -> void:
	# Three close, layered volcanic knolls break up the flat horizon and frame
	# the circuit. They sit outside the safety walls and are scenery only.
	var settings := [
		{"progress": 0.30, "height": 58.0, "radius": 52.0, "color": Color(0.2, 0.42, 0.29)},
		{"progress": 0.51, "height": 76.0, "radius": 64.0, "color": Color(0.18, 0.37, 0.28)},
		{"progress": 0.75, "height": 49.0, "radius": 46.0, "color": Color(0.27, 0.47, 0.3)},
	]
	for i in settings.size():
		var spec: Dictionary = settings[i]
		var progress := float(spec.progress)
		var anchor := _anchor(progress, _outer_side(progress), 104.0)
		var hill := Node3D.new()
		hill.name = "VolcanicRidge%d" % (i + 1)
		hill.position = anchor.position
		hill.rotation.y = anchor.yaw
		add_child(hill)
		var radius := float(spec.radius)
		var height := float(spec.height)
		_add_cylinder(hill, "LushBasaltSlope", radius * 0.22, radius, height, height * 0.5, _material(spec.color))
		_add_cylinder(hill, "DarkLavaRock", radius * 0.16, radius * 0.42, height * 0.28, height * 0.15, _material(Color(0.31, 0.3, 0.27)))
		if i == 1:
			var crater := CylinderMesh.new()
			crater.top_radius = radius * 0.2
			crater.bottom_radius = radius * 0.22
			crater.height = 1.4
			crater.radial_segments = 8
			var crater_mi := _mesh_instance(hill, crater, _material(Color(0.05, 0.18, 0.17)), "CraterLake")
			crater_mi.position.y = height + 0.2

func _build_fishing_cove() -> void:
	# A small stilt village gives the island an inhabited, resort feel.
	var progress := 0.58
	var side := _outer_side(progress)
	var anchor := _anchor(progress, side, 54.0)
	var base: Vector3 = anchor.position
	var outward: Vector3 = anchor.normal * side
	var cove := Node3D.new()
	cove.name = "FishermansCove"
	cove.position = base
	cove.rotation.y = anchor.yaw
	add_child(cove)
	for i in 3:
		var hut := HUT_SCENE.instantiate() as Node3D
		cove.add_child(hut)
		hut.position = Vector3((float(i) - 1.0) * 18.0, 0.0, -14.0 + float(i % 2) * 10.0)
		hut.rotation.y = float(i) * 0.65
		hut.scale = Vector3.ONE * (1.35 + 0.12 * float(i))
	_build_beach_umbrellas(cove)

	# Timber walkway crosses the beach, cliff shelf and shallows as one batched mesh.
	var pier_root := Node3D.new()
	pier_root.name = "CovePierRoot"
	pier_root.position = base + outward * 14.0
	pier_root.rotation.y = atan2(outward.x, outward.z)
	add_child(pier_root)
	var dock := SurfaceTool.new()
	dock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := Color(0.38, 0.23, 0.12)
	var timber_light := Color(0.59, 0.38, 0.2)
	_box(dock, Vector3(0, 0.2, 248.0), Vector3(7.0, 0.35, 248.0), timber)
	for i in 44:
		var z := 3.0 + float(i) * 11.2
		_box(dock, Vector3(0, 0.59, z), Vector3(6.8, 0.1, 0.24), timber_light if i % 3 == 0 else timber)
	for z in [18.0, 82.0, 146.0, 210.0, 274.0, 338.0, 402.0, 470.0]:
		for x in [-5.5, 5.5]:
			_box(dock, Vector3(x, -9.6, z), Vector3(0.45, 10.8, 0.45), timber)
	_colored_mesh(dock, "CovePier", pier_root)

	# A little sailboat makes the lagoon feel lived in, even from across the circuit.
	var boat_root := Node3D.new()
	boat_root.name = "LagoonSailboat"
	boat_root.position = base + outward * 535.0 + Vector3(0.0, -16.8, 0.0)
	boat_root.rotation.y = atan2(outward.x, outward.z)
	add_child(boat_root)
	var hull := BoxMesh.new()
	hull.size = Vector3(13.0, 2.8, 4.5)
	var hull_mi := _mesh_instance(boat_root, hull, _material(Color(0.83, 0.36, 0.17)), "Hull")
	hull_mi.position.y = -0.2
	var mast := CylinderMesh.new()
	mast.top_radius = 0.2
	mast.bottom_radius = 0.3
	mast.height = 14.0
	mast.radial_segments = 6
	var mast_mi := _mesh_instance(boat_root, mast, _material(Color(0.28, 0.2, 0.14)), "Mast")
	mast_mi.position = Vector3(0.0, 7.8, 0.0)
	var sail := SurfaceTool.new()
	sail.begin(Mesh.PRIMITIVE_TRIANGLES)
	_push_tri(sail, Vector3(0.35, 1.0, 0.0), Vector3(0.35, 13.8, 0.0), Vector3(7.8, 1.0, 0.0), Color(0.95, 0.84, 0.56))
	_push_tri(sail, Vector3(-0.35, 2.0, 0.1), Vector3(-0.35, 11.0, 0.1), Vector3(-5.0, 2.0, 0.1), Color(0.22, 0.72, 0.72))
	sail.generate_normals()
	var sail_mat := _material(Color.WHITE)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance(boat_root, sail.commit(), sail_mat, "CanvasSails")

func _build_beach_umbrellas(parent: Node3D) -> void:
	var colors := [Color(0.93, 0.28, 0.18), Color(0.98, 0.76, 0.24), Color(0.08, 0.67, 0.7)]
	for i in colors.size():
		var umbrella := Node3D.new()
		umbrella.name = "BeachUmbrella%d" % i
		umbrella.position = Vector3((float(i) - 1.0) * 9.0, 0.0, -5.0 - float(i % 2) * 7.0)
		parent.add_child(umbrella)
		_add_cylinder(umbrella, "Pole", 0.12, 0.18, 3.5, 1.75, _material(Color(0.38, 0.25, 0.14)))
		var canopy := CylinderMesh.new()
		canopy.top_radius = 0.0
		canopy.bottom_radius = 3.3
		canopy.height = 1.8
		canopy.radial_segments = 8
		var canopy_mi := _mesh_instance(umbrella, canopy, _material(colors[i]), "Canopy")
		canopy_mi.position.y = 3.55

func _build_lighthouse() -> void:
	# Place the tall navigation landmark on the outer island rim, clear of the road.
	var progress := 0.82
	var anchor := _anchor(progress, _outer_side(progress), 118.0)
	var tower := Node3D.new()
	tower.name = "CoralPointLighthouse"
	tower.position = anchor.position
	add_child(tower)
	_add_cylinder(tower, "StoneFooting", 5.8, 6.4, 2.4, 0.0, _material(Color(0.34, 0.34, 0.3)))
	_add_cylinder(tower, "WhiteTower", 3.2, 4.8, 28.0, 15.0, _material(Color(0.9, 0.85, 0.72)))
	_add_cylinder(tower, "RedBandLow", 3.95, 4.15, 2.0, 8.0, _material(Color(0.78, 0.22, 0.15)))
	_add_cylinder(tower, "RedBandHigh", 3.35, 3.55, 2.0, 20.0, _material(Color(0.78, 0.22, 0.15)))
	_add_cylinder(tower, "LanternRoom", 4.1, 4.1, 3.4, 29.7, _material(Color(0.22, 0.68, 0.72), 0.3, Color(0.1, 0.48, 0.55)))
	_add_cylinder(tower, "Roof", 0.0, 5.4, 3.4, 33.1, _material(Color(0.78, 0.22, 0.15)))
	_add_cylinder(tower, "RoofFinial", 0.0, 0.55, 2.0, 35.8, _material(Color(1.0, 0.75, 0.28)))

func _add_cylinder(parent: Node, node_name: String, top: float, bottom: float, height: float, y: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	var mi := _mesh_instance(parent, mesh, mat, node_name)
	mi.position.y = y
	return mi
