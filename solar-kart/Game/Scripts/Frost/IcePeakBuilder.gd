extends "res://Game/Scripts/Baking/TrackBaker.gd"

## Bakes Ice Peak's living parts (snow, banners, blowing snow, pines, start gantry).
## The landscape itself stays in FrostTrack.tscn. Nothing in the game calls this:
##
##   godot --path solar-kart -s res://Game/Scripts/Frost/IcePeakBuilder.gd
##
## Reads   Game/Scenes/FrostTrack.tscn  (track curve, trees, mountains)
## Writes  Game/Scenes/Frost/IcePeakLife.scn, IceGantry.scn
##         Game/Assets/enviroment/Frost/Life/{Materials,Models}

const Props := preload("res://Game/Scripts/Frost/IcePeakProps.gd")
const AirBits := preload("res://Game/Scripts/Environment/AirBitsMesh.gd")

const LIFE := "res://Game/Assets/enviroment/Frost/Life/"
const ISLAND := "res://Game/Assets/enviroment/Tropical/Island/"
const OUT := "res://Game/Scenes/Frost/"

var _props: Array = []                          # trees, rocks, cabins: x, z

func _ground(_p: Vector2) -> float:
	return 0.0

func _initialize() -> void:
	track_scene = "res://Game/Scenes/FrostTrack.tscn"
	assets = LIFE
	wall = 15.5
	area = 260.0
	prop_view = 420.0
	plant_view = 420.0
	_rng.seed = 20261219
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_read_line()
	_make_materials()
	# the two pines that Props/Frost/TreeA.tscn and TreeB.tscn show
	ResourceSaver.save(Props.pine(10.4, 6.0, 5, 4), LIFE + "Models/pine_a.res", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(Props.pine(8.4, 5.2, 4, 9), LIFE + "Models/pine_b.res", ResourceSaver.FLAG_COMPRESS)
	var scene := (load(track_scene) as PackedScene).instantiate()
	for g in ["Trees", "Bushes", "Rocks", "Structures", "Signs", "BrakeMarkers"]:
		for n in scene.get_node("Scenery/" + g).get_children():
			_props.append(Vector2(n.position.x, n.position.z))
	_root = Node3D.new()
	_root.name = "IcePeakLife"
	_root.set_script(load("res://Game/Scripts/Frost/IcePeakAmbient.gd"))
	_build_banners()
	_flush_batches()
	_build_distance(scene)
	_build_clouds()
	scene.free()
	var s := _add(_root, _save_mesh(AirBits.build(80, 420, 460, 8), "snowfall"), _mat["air"], "Snowfall")
	s.custom_aabb = AABB(Vector3(-2000, -100, -2000), Vector3(4000, 600, 4000))
	s.ignore_occlusion_culling = true
	var k := MultiMeshInstance3D.new()
	k.name = "KartSnow"
	k.set_script(load("res://Game/Scripts/Frost/KartSnow.gd"))
	_root.add_child(k)
	_root.set_meta("centre", Vector3(0, 0, 290))
	_root.set("air", _mat["air"])
	_root.set("sway", [_mat["flora"], _mat["pine"], _mat["flag"]] as Array[ShaderMaterial])
	_root.set("drift", _mat["drift"])
	_root.set("road", _mat["road"])
	_root.set("flag", _mat["flag"])
	_save_scene(_root, OUT + "IcePeakLife.scn")
	_build_gantry()
	print("Ice Peak baked.")
	quit()

func _make_materials() -> void:
	_mat["voxel"] = load(ISLAND + "Materials/mat_island_voxel.tres")          # shared with the other maps
	var c := StandardMaterial3D.new()
	c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c.disable_fog = true
	c.vertex_color_use_as_albedo = true
	c.vertex_color_is_srgb = true
	ResourceSaver.save(c, LIFE + "Materials/mat_ice_cloud.tres")
	_mat["cloud"] = load(LIFE + "Materials/mat_ice_cloud.tres")
	_mat["flora"] = _shader_mat("Flora.gdshader", {"atlas": _tex("cloth"), "wind": 0.7}, "mat_ice_cloth.tres")
	shaders = "res://Game/Shaders/Canyon/"
	_mat["drift"] = _shader_mat("Dust.gdshader", {"tint": Color(0.93, 0.97, 1.0), "amount": 0.6}, "mat_ice_drift.tres")
	shaders = "res://Game/Shaders/Environment/"
	_mat["air"] = _shader_mat("AirBits.gdshader", {"fall": 3.4}, "mat_ice_snow.tres")
	shaders = "res://Game/Shaders/Frost/"
	_mat["road"] = _shader_mat("IceRoad.gdshader", {"tex": load("res://Game/Assets/enviroment/Frost/Textures/asphalt.png")}, "mat_ice_road.tres")
	_mat["pine"] = _shader_mat("Pine.gdshader", {"paint": _tex("paint")}, "mat_ice_pine.tres")
	_mat["flag"] = _shader_mat("FlagWave.gdshader", {}, "mat_ice_flag.tres")

func _clear_of_props(p: Vector2, r: float) -> bool:
	for q in _props:
		if p.distance_to(q) < r:
			return false
	return true

func _build_banners() -> void:
	var at := [-5, 7, 24, 42, 62]
	var i := 120
	while i < _n - 20:
		at.append(i)
		i += 44
	for b in at.size():
		for side in [-1.0, 1.0]:
			for shift in [0, 2, -2, 4]:                  # step aside for a tree, never move the tree
				var p := _spot(at[b] + shift, side, wall + 2.6)
				var d := 1e9
				for q in _line:
					d = minf(d, p.distance_to(q))
				if d > wall + 2.0 and _clear_of_props(p, 3.6):
					var f := -_tangent(posmod(at[b] + shift, _n))
					Props.banner(_batch(_solid, p), _batch(_flora, p), _v3(p), atan2(f.x, f.y), b % 2, _rng.randf())
					break

## Blowing snow far from the road: low sheets over the fields and plumes off the peaks.
func _build_distance(scene: Node) -> void:
	var g := _group("Distance")
	var low := Vox.new()
	for k in 60:
		var c := Vector2(_rng.randf_range(-420, 440), _rng.randf_range(-150, 730))
		var d := 1e9
		var to := Vector2.ZERO
		for q in _line:
			if c.distance_to(q) < d:
				d = c.distance_to(q)
				to = q - c
		if d < 48.0 or low._i.size() > 13 * 6:
			continue
		var w := _rng.randf_range(34.0, 62.0)
		var hh := _rng.randf_range(3.5, 6.0)
		var a := atan2(to.x, to.y)
		var u := Vector3(cos(a), 0, -sin(a)) * w
		var o := _v3(c)
		low.quad([o - u, o + u, o + u + Vector3.UP * hh, o - u + Vector3.UP * hh], Vector3(sin(a), 0, cos(a)), [Color.WHITE],
			[Vector2(0, hh), Vector2(w * 2.0, hh), Vector2(w * 2.0, 0), Vector2(0, 0)], [Vector2(0.55, 6.0), Vector2(0.55, 6.0), Vector2(0.0, 6.0), Vector2(0.0, 6.0)])
	_add(g, _save_mesh(low.build(true), "ground_drift"), _mat["drift"], "Fields")
	var high := Vox.new()
	for n in scene.get_node("Scenery/Mountains").get_children():
		if not str(n.name).begins_with("Near") or int(str(n.name).trim_prefix("Near")) % 2 == 1:
			continue
		var t: Transform3D = n.transform
		var h := t.basis.y.length()
		var peak := t.origin + Vector3.UP * h * 0.46
		var c := Vector3(0, peak.y, 290)
		var to := (c - peak).normalized()
		var u := to.cross(Vector3.UP).normalized() * h * 0.75
		var v := Vector3.UP * h * 0.13
		var o := peak + to * h * 0.12
		# dense at the peak, gone at the far end
		high.quad([o - v * 0.4, o + u - v * 0.9, o + u + v * 1.2, o + v * 0.5], to, [Color.WHITE], [Vector2(0, h * 0.04), Vector2(h * 0.13, h * 0.04), Vector2(h * 0.13, 0), Vector2(0, 0)],
			[Vector2(0.85, 1.6), Vector2(0.0, 1.6), Vector2(0.0, 1.6), Vector2(0.85, 1.6)])
	_add(g, _save_mesh(high.build(true), "peak_plumes"), _mat["drift"], "Peaks")

## Three rings of block clouds, far to near. One mesh per ring; the ring turns.
func _build_clouds() -> void:
	var g := _group("Clouds")
	g.position = Vector3(0, 0, 290)
	var white := Color(1.0, 1.0, 1.0)
	var soft := Color(0.86, 0.94, 1.0)
	var under := Color(0.66, 0.82, 1.0)
	for q in [[9, 2300.0, 520.0, 900.0, 34.0], [8, 1750.0, 330.0, 620.0, 24.0], [6, 1250.0, 250.0, 420.0, 15.0]]:
		var b := Vox.new()
		for k in int(q[0]):
			var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / float(q[0])
			b.xf = Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * float(q[1]), _rng.randf_range(q[2], q[3]), sin(a) * float(q[1])))
			var u := float(q[4]) * _rng.randf_range(0.8, 1.2)
			var n := _rng.randi_range(7, 12)
			var top := _rng.randf_range(0.30, 0.70) * n                  # the highest puff is off centre
			for x in n:
				var mid := clampf(1.0 - absf(x - top) / (n * 0.62), 0.0, 1.0)
				var hh := roundf(1.0 + mid * _rng.randf_range(2.0, 4.6)) * u
				var at := Vector3((x - n * 0.5) * u * 1.25, 0, 0)
				b.box(at + Vector3(0, hh * 0.5, 0), Vector3(u * 1.26, hh, u * 2.2), soft, Vox.PLAIN, true)
				b.box(at + Vector3(0, hh - u * 0.1, 0), Vector3(u * 1.26, u * 0.9, u * 2.6), white, Vox.PLAIN, true)
			b.box(Vector3(-u * 0.6, 0, 0), Vector3(u * 1.25 * (n + 1.4), u * 0.7, u * 2.7), under, Vox.PLAIN, true)
		b.xf = Transform3D.IDENTITY
		_add(g, _save_mesh(b.build(), "clouds_%d" % g.get_child_count()), _mat["cloud"], "Ring%d" % g.get_child_count())

func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "IceGantry"
	g.set_script(load("res://Game/Scripts/Tropical/StartGantry.gd"))          # same countdown lights
	g.set("idle", Color(0.12, 0.58, 1.0))
	g.set("lit", Color(0.12, 0.60, 1.0))
	g.set("go", Color(0.36, 0.80, 1.0))                # all five flare up bright ice blue
	g.set("pulse", 0.45)
	var m := Vox.new()
	var c := Vox.new()
	Props.gantry(m, c, wall + 1.15)
	_add(g, _save_mesh(m.build(), "gantry"), _mat["voxel"], "Frame", 0.0, true)
	_add(g, _save_mesh(c.build(true), "gantry_cloth"), _mat["flora"], "Cloth")
	var l := Vox.new()
	load("res://Game/Scripts/Canyon/CanyonProps.gd").lamp(l)                  # same round lamps as the other maps
	var lamp := _save_mesh(l.build(), "gantry_lamp") as Mesh
	for k in 5:
		var mi := _add(g, lamp, null, "Lamp%d" % (k + 1))
		mi.position = Vector3(0, 8.75, -4.4 + k * 2.2)
	_save_scene(g, OUT + "IceGantry.scn")
