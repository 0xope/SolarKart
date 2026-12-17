extends "res://Game/Scripts/Baking/TrackBaker.gd"

## Bakes Ember Island (Volcano Rush) into ordinary scene files. Run it again after
## moving the track curve (nothing in the game calls this):
##
##   godot --path solar-kart -s res://Game/Scripts/Volcano/VolcanoRushBuilder.gd
##
## (A window opens for a moment. Do not add --headless: tree positions would be lost.)
##
## Reads   Game/Scenes/VolcanoTrack.tscn  (Track/TrackPath curve only)
## Writes  Game/Scenes/Volcano/EmberIsland.scn, EmberGantry.scn (meshes inside)
##         Game/Assets/enviroment/Volcano/Ember/Materials/*.tres

const Terrain := preload("res://Game/Scripts/Volcano/VolcanoTerrain.gd")
const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")
const Props := preload("res://Game/Scripts/Volcano/VolcanoProps.gd")
const AirBits := preload("res://Game/Scripts/Environment/AirBitsMesh.gd")

const EMBER := "res://Game/Assets/enviroment/Volcano/Ember/"
const ISLAND := "res://Game/Assets/enviroment/Tropical/Island/"     # shared pixel textures and materials
const OUT := "res://Game/Scenes/Volcano/"

const PEAK := Vector2(1060, 190)                # the volcano
const PEAK_R := 430.0
const PEAK_H := 368.0
const STEP := 16.0                              # size of its blocks

var _fire := Vox.new()
var _boards := Vox.new()
var _flows := Vox.new()

func _initialize() -> void:
	track_scene = "res://Game/Scenes/VolcanoTrack.tscn"
	assets = EMBER
	wall = 14.0
	sign_turn = 0.24
	area = 200.0                                # big batches: draw calls are what web players pay for
	many_area = 260.0
	prop_view = 440.0
	plant_view = 320.0
	_rng.seed = 20261218
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_read_line()
	_make_materials()
	_t = Terrain.new()
	_t.generate(_line)
	_root = Node3D.new()
	_root.name = "EmberIsland"
	_root.set_script(load("res://Game/Scripts/Volcano/VolcanoAmbient.gd"))
	_build_land()
	_build_signs()
	_build_causeways()
	_build_landmarks()
	_build_trackside()
	_build_plants()
	_flush_batches()
	_build_volcano()
	_build_distance()
	_add(_root, _save_mesh(_flows.build(true), "lava_falls"), _mat["lava"], "LavaFalls")
	_add(_root, _save_mesh(_fire.build(true), "torch_fire"), _mat["flame"], "TorchFire", 520.0)
	_add(_root, _save_mesh(_boards.build(), "warning_boards"), _mat["boards"], "WarningBoards", 300.0)
	_build_smoke()
	_build_air()
	_save_scene(_root, OUT + "EmberIsland.scn")
	_build_gantry()
	print("Ember Island baked.")
	quit()

func _make_materials() -> void:
	_mat["voxel"] = load(ISLAND + "Materials/mat_island_voxel.tres")          # shared with the other maps
	_mat["sign"] = load(ISLAND + "Materials/mat_island_sign.tres")
	_mat["palm"] = _shader_mat("Flora.gdshader", {"atlas": load(ISLAND + "Textures/flora.png"), "wind": 0.6, "brightness": 0.86}, "mat_ember_palm.tres")
	_mat["flora"] = _shader_mat("Flora.gdshader", {"atlas": _tex("flora"), "wind": 0.6}, "mat_ember_flora.tres")
	for s in ["road", "verge"]:
		_shader_mat("TrackSurface.gdshader", {"tex": _tex(s), "v_fill": true}, "mat_track_%s.tres" % s)
	_shader_mat("TrackSurface.gdshader", {"tex": _tex("barrier"), "v_fill": false}, "mat_track_barrier.tres")
	shaders = "res://Game/Shaders/Volcano/"
	_mat["lava"] = _shader_mat("Lava.gdshader", {"noise": _tex("lava")}, "mat_lava.tres")
	_shader_mat("Lava.gdshader", {"noise": _tex("lava"), "patch": true, "speed": 1.6}, "mat_lava_patch.tres")
	_mat["smoke"] = _shader_mat("Plume.gdshader", {}, "mat_smoke.tres")
	_mat["plume"] = _shader_mat("Plume.gdshader", {"height": 330.0, "cycle": 46.0, "width": 30.0, "lean": Vector2(0.30, -0.62)}, "mat_crater_smoke.tres")
	_mat["flame"] = _shader_mat("Flame.gdshader", {}, "mat_flame.tres")
	shaders = "res://Game/Shaders/Environment/"
	_mat["air"] = _shader_mat("AirBits.gdshader", {"tint_a": Color(1.0, 0.55, 0.10), "tint_b": Color(1.0, 0.82, 0.30), "fall": -1.1, "size": 0.8, "twinkle": 0.75}, "mat_embers.tres")
	shaders = "res://Game/Shaders/Canyon/"                                     # same banded sky as Sunset Canyon, other colours
	var d := Vector3(PEAK.x, 330, PEAK.y - 40.0).normalized()
	_shader_mat("SunsetSky.gdshader", {"sun_dir": d, "sun_size": 0.0005, "top": Color(0.20, 0.07, 0.30), "upper": Color(0.42, 0.10, 0.38), "middle": Color(0.80, 0.16, 0.24),
		"low": Color(0.98, 0.36, 0.10), "horizon": Color(1.0, 0.66, 0.20), "ground": Color(0.70, 0.22, 0.10)}, "mat_ember_sky.tres")
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex("signs")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ResourceSaver.save(m, EMBER + "Materials/mat_ember_signs.tres")
	_mat["boards"] = load(EMBER + "Materials/mat_ember_signs.tres")
	var c := StandardMaterial3D.new()
	c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c.vertex_color_use_as_albedo = true
	c.vertex_color_is_srgb = true
	c.disable_fog = true
	ResourceSaver.save(c, EMBER + "Materials/mat_ember_cloud.tres")
	_mat["cloud"] = load(EMBER + "Materials/mat_ember_cloud.tres")

func _shore(p: Vector2) -> float:                    # NAN where there is lava
	return _ground(p)

# ------------------------------------------------------------------ land and lava

func _build_land() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(7000, 7000)
	var sea := _add(_root, _save_mesh(plane, "lava_sea"), _mat["lava"], "LavaSea")
	sea.position = Vector3(130, Terrain.LAVA, 30)
	var g := _group("Rock")
	var chunks: Array = _t.build_chunks(48, true)
	for i in chunks.size():
		_add(g, _save_mesh(chunks[i], "rock_%02d" % i), _mat["voxel"], "Rock%02d" % i)
	# lava falls: a sheet laid over the steps that the terrain cut out for them
	const C := 4.0
	for f in _t.falls:
		var dir: Vector2i = f["dir"]
		var side := Vector2i(-dir.y, dir.x)
		var d3 := Vector3(dir.x, 0, dir.y)
		var hw := (int(f["half"]) + 0.5) * C
		var u := Vector3(side.x, 0, side.y) * hw
		var run := 0.0
		var path: Array = f["path"]
		var k := Vector2(1, 0)
		for s in path.size():
			var q: Array = path[s]
			var c := _v3(_t.centre(q[0], q[1]), float(q[2]) + 0.05)
			var a := c - d3 * C * 0.5
			var b := c + d3 * C * 0.5
			_flows.quad([a - u, a + u, b + u, b - u], Vector3.UP, [Color.WHITE], [Vector2(-hw, run), Vector2(hw, run), Vector2(hw, run + C), Vector2(-hw, run + C)], [k, k, k, k])
			run += C
			var low := Terrain.LAVA if s == path.size() - 1 else float(path[s + 1][2]) + 0.05
			if low < c.y - 0.1:
				var t := b + d3 * 0.12
				var drop := Vector3.UP * (c.y - low)
				_flows.quad([t - u - drop, t + u - drop, t + u, t - u], d3, [Color.WHITE], [Vector2(-hw, run + drop.y), Vector2(hw, run + drop.y), Vector2(hw, run), Vector2(-hw, run)], [k, k, k, k])
				run += drop.y

## Stone causeways: the road deck gets a side wall, pillars and fire posts where it crosses the lava.
func _build_causeways() -> void:
	for c in Terrain.CAUSEWAYS:
		var i0 := int(float(c[0]) * _n) - 2
		var i1 := int(float(c[1]) * _n) + 2
		for side in [-1.0, 1.0]:
			for i in range(i0, i1):
				var a := _v3(_spot(i, side, wall + 0.7), -0.5)
				var b := _v3(_spot(i + 1, side, wall + 0.7), -0.5)
				var m := _batch(_solid, _spot(i, side, wall + 0.7))
				m.xf = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
				var l := a.distance_to(b) + 0.15
				m.box(Vector3(0, 0, 0), Vector3(1.5, 1.7, l), Props.STONE.darkened(0.05 + 0.08 * float(i % 2)), Vox.ROCK, true)
				m.box(Vector3(side * 0.0, -0.1, 0), Vector3(1.62, 0.35, l), Color(0.92, 0.36, 0.12))
				m.xf = Transform3D.IDENTITY
			var k := i0
			while k <= i1:
				var p := _spot(k, side, wall + 2.0)
				var m := _batch(_solid, p)
				m.xf = Transform3D(Basis(Vector3.UP, atan2(_tangent(posmod(k, _n)).x, _tangent(posmod(k, _n)).y)), _v3(p))
				m.box(Vector3(0, 0.6, 0), Vector3(2.0, 4.2, 2.2), Props.BASALT, Vox.ROCK)
				m.box(Vector3(0, 2.9, 0), Vector3(2.4, 0.6, 2.6), Props.STONE, Vox.ROCK, true)
				m.xf = Transform3D.IDENTITY
				if (k - i0) % 12 == 0:
					Props.flame(_fire, _v3(p, 3.2), 0.6, _rng.randf())
				_taken.append(Vector3(p.x, p.y, 2.2))
				k += 6

# ------------------------------------------------------------------ landmarks

func _open(p: Vector2, r: float, clear: float) -> bool:
	if _t.dist_at(p) < wall + clear or not _free(p, r):
		return false
	for o in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var y := _ground(p + o)
		if is_nan(y) or y > 3.5:
			return false
	return true

func _yaw_to_road(p: Vector2) -> float:
	var best := _line[0]
	for q in _line:
		if p.distance_squared_to(q) < p.distance_squared_to(best):
			best = q
	return atan2(best.x - p.x, best.y - p.y)

func _build_landmarks() -> void:
	for q in [Vector2(-128, -58), Vector2(206, 296), Vector2(440, 296), Vector2(556, -170), Vector2(-292, 50), Vector2(176, -238), Vector2(-10, -212)]:
		var best := Vector2.INF
		for k in 160:                                # closest open spot to where it should stand
			var p: Vector2 = q + Vector2(_rng.randf_range(-34, 34), _rng.randf_range(-34, 34))
			if _open(p, 8.0, 10.0) and p.distance_to(q) < best.distance_to(q):
				best = p
		if best != Vector2.INF:
			_place(func(m): Props.ruin(m, _rng), best, _yaw_to_road(best), 9.0, _ground(best))
	var n := 0
	for k in 400:
		var p := _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(8.0, 46.0))
		if n < 26 and _open(p, 3.0, 7.5):
			var hh := _rng.randf_range(7.0, 15.0)
			_place(func(m): Props.columns(m, hh, _rng), p, _rng.randf(), 4.5, _ground(p) - 0.3)
			n += 1

# ------------------------------------------------------------------ trackside

func _build_trackside() -> void:
	# big fire bowls beside the grid, then one now and then round the lap
	var spots := [[-12, 1.15], [20, 1.0], [44, 1.0]]
	var i := 84
	while i < _n - 40:
		spots.append([i, 0.85])
		i += 47
	for s in spots.size():
		for side in [-1.0, 1.0]:
			if s > 2 and (s + int(side > 0.0)) % 2 == 0:
				continue
			var p := _spot(spots[s][0], side, wall + 3.0)
			if _free(p, 1.4) and _t.dist_at(p) > wall + 2.2 and not is_nan(_ground(p)):
				Props.torch(_batch(_solid, p), _fire, _v3(p, -0.05), spots[s][1], _rng.randf())
				_taken.append(Vector3(p.x, p.y, 2.2))
	var flags := [-4, 8, 31, 55, 73]
	i = 130
	while i < _n - 24:
		flags.append(i)
		i += 52
	for b in flags.size():
		for side in [-1.0, 1.0]:
			var p := _spot(flags[b], side, wall + 2.9)
			var f := -_tangent(posmod(flags[b], _n))
			if _free(p, 1.6) and _t.dist_at(p) > wall + 2.2 and not is_nan(_ground(p)):
				Props.banner(_batch(_solid, p), _batch(_flora, p), _v3(p, -0.05), atan2(f.x, f.y), 0 if b < 5 else b % 2, _rng.randf())
				_taken.append(Vector3(p.x, p.y, 2.0))
	# warning boards before the causeways and here and there at the lakes
	var k := 0
	for c in [int(0.069 * _n) - 12, int(0.530 * _n) - 14, int(0.7655 * _n) - 14, int(0.8915 * _n) - 12, 300, 432, 560, 1010, 1180]:
		var side := 1.0 if k % 2 == 0 else -1.0
		var p := _spot(c, side, wall + 2.6)
		k += 1
		if not _free(p, 1.2) or is_nan(_ground(p)) or _t.dist_at(p) < wall + 1.8:
			continue
		var f := -_tangent(c)
		var b := Basis(Vector3.UP, atan2(f.x, f.y))
		_place(Props.warning, p, atan2(f.x, f.y), 1.8, -0.05)
		var o := _v3(p, -0.05) + b * Vector3(0, 3.6, 0.12)
		var u := b * Vector3(1.3, 0, 0)
		var x := 0.5 * float(k % 2)
		_boards.quad([o - u + Vector3.DOWN * 1.3, o + u + Vector3.DOWN * 1.3, o + u + Vector3.UP * 1.3, o - u + Vector3.UP * 1.3], b * Vector3.BACK, [Color.WHITE],
			[Vector2(x + 0.002, 0.998), Vector2(x + 0.498, 0.998), Vector2(x + 0.498, 0.002), Vector2(x + 0.002, 0.002)])
	# boulders
	for q in 620:
		var j := _rng.randi() % _n
		var p := _spot(j, 1.0 if _rng.randf() < 0.5 else -1.0, wall + 3.0 + pow(_rng.randf(), 1.7) * 60.0)
		var y := _ground(p)
		var d: float = _t.dist_at(p)
		if is_nan(y) or y > 4.0 or d < wall + 2.6 or not _free(p, 1.4):
			continue
		var s := _rng.randf_range(0.4, 0.8) if d < wall + 8.0 else _rng.randf_range(0.8, 2.4)
		Props.boulder(_batch(_solid, p), _v3(p, y - 0.1), s, _rng.randf() * TAU, _rng.randi())
		_taken.append(Vector3(p.x, p.y, 1.6 * s))

# ------------------------------------------------------------------ plants

func _build_plants() -> void:
	var palms: Array = []
	palms.append(_save_mesh(Shared.palm(8.2, 1.4, 9, 1.0, 5.0, true, _rng), "ember_palm_0"))
	palms.append(_save_mesh(Shared.palm(6.4, -1.0, 8, 1.1, 4.6, true, _rng), "ember_palm_1"))
	palms.append(_save_mesh(Shared.palm(10.4, 2.4, 9, 0.9, 5.2, true, _rng), "ember_palm_2"))
	var store := {}
	for q in [[-6, -1.0, 7.0], [13, -1.0, 9.0], [17, 1.0, 8.0], [-9, 1.0, 9.0], [38, 1.0, 7.0], [40, -1.0, 8.0], [50, -1.0, 9.0], [60, 1.0, 8.0]]:
		_palm(store, _spot(q[0], q[1], wall + float(q[2])), 7.0)
	for k in 900:
		if k % 3 == 0:
			_palm(store, _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(6.5, 20.0)), 11.0)
		else:
			_palm(store, _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(14.0, 60.0)), 9.0)
	_multi(_group("Palms"), store, palms, _mat["palm"], "Palms", 0.0, 460.0)
	var dead := 0
	for k in 300:
		var p := _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(5.0, 34.0))
		if dead < 40 and _open(p, 2.0, 5.0):
			_place(Props.dead_tree, p, _rng.randf() * TAU, 3.0, _ground(p) - 0.1, _rng.randf_range(0.85, 1.35))
			dead += 1
	# sparse plants and glowing cracks in the ground
	for side in [-1.0, 1.0]:
		var i := 0
		while i < _n:
			var pick: Array = [["dry", "ash", "ember"], ["fern", "yucca", "lily"], ["fire", "coal", "dry"], ["ash", "dry", "fern"]][_rng.randi() % 4]
			for q in _rng.randi_range(2, 5):
				var p := _spot(i + _rng.randi() % 5, side, wall + _rng.randf_range(1.6, 5.0))
				if _t.dist_at(p) > wall + 1.2 and _free(p, -0.8) and not is_nan(_ground(p)) and _ground(p) < 0.5:
					Shared.cutout(_batch(_flora, p), Props.PLANTS[pick[_rng.randi() % 3]], _v3(p, -0.1), _rng.randf_range(0.5, 0.9), _rng.randf() * TAU, _rng.randf())
			i += _rng.randi_range(6, 14)
	for k in 900:
		var p := _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + 6.0 + _rng.randf() * 55.0)
		var y := _ground(p)
		if is_nan(y) or y > 3.4 or _t.dist_at(p) < wall + 5.0 or not _free(p, 0.0):
			continue
		Shared.cutout(_batch(_flora, p), Props.PLANTS[["dry", "ash", "coal", "fern", "yucca", "dry", "ember", "ash"][_rng.randi() % 8]], _v3(p, y - 0.1), _rng.randf_range(0.7, 1.3), _rng.randf() * TAU, _rng.randf())
	var cracks := 0
	for k in 1400:
		var p := _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(6.0, 34.0))
		var c: Vector2 = _t.centre(floori((p.x - _t.grid_x0) / 4.0), floori((p.y - _t.grid_z0) / 4.0))
		var y := _ground(c)
		if cracks >= 120 or is_nan(y) or y > 3.2:
			continue
		var ok := true                                   # a crack needs flat ground all around it
		for o in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4), Vector2(4, 4), Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4)]:
			ok = ok and _ground(c + o) == y and _t.dist_at(c + o) > wall + 1.0
		if not ok or not _free(c, 1.0):
			continue
		var a := PI * 0.5 * (_rng.randi() % 4)
		var u := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(3.6, 5.6)
		var v := Vector3(-u.z, 0, u.x)
		var o3 := _v3(c, y + 0.06)
		var r := Props.CRACK
		_batch(_flora, c).quad([o3 - u - v, o3 + u - v, o3 + u + v, o3 - u + v], Vector3.UP, [Color.WHITE], [Shared._uv(r, 0, 0), Shared._uv(r, 1, 0), Shared._uv(r, 1, 1), Shared._uv(r, 0, 1)])
		cracks += 1

func _palm(store: Dictionary, p: Vector2, gap: float) -> void:
	var y := _ground(p)
	if is_nan(y) or y > 3.4 or _t.dist_at(p) < wall + 6.2 or not _free(p, 2.0):
		return                                           # fronds never hang over the barrier
	for k in store:
		for e in store[k]:
			if Vector2(e[0].origin.x, e[0].origin.z).distance_to(p) < gap:
				return
	var s := _rng.randf_range(0.8, 1.15)
	var tint: Color = [Color(1.05, 0.86, 0.66), Color(0.95, 0.74, 0.55), Color(1.15, 0.80, 0.50)][_rng.randi() % 3]
	_store(store, _rng.randi() % 3, p, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), _v3(p, y - 0.1)), tint)
	_taken.append(Vector3(p.x, p.y, 1.4))

# ------------------------------------------------------------------ the volcano

## Height of a cone with a crater, in blocks. `r` 0 = centre, 1 = foot.
func _cone(r: float, rough: float) -> float:
	if r > 1.0:
		return 0.0
	var v := pow(1.0 - r, 1.45) * 1.18 + (1.0 - r) * 0.06
	v = minf(v, 1.0 + rough * 0.06)
	if r < 0.055:
		v = 0.90
	return v

func _build_volcano() -> void:
	var m := Vox.new()
	var n := int(PEAK_R / STEP) + 1
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.006
	var fine := FastNoiseLite.new()
	fine.seed = 12
	fine.frequency = 0.03
	var hh := {}
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := Vector2(i, j) * STEP
			var a := p.angle()
			var r := p.length() / PEAK_R
			# ridges run down from the summit
			r += (noise.get_noise_2d(cos(a) * 210.0, sin(a) * 210.0) * 0.30 + fine.get_noise_2d(p.x, p.y) * 0.08) * smoothstep(0.08, 0.5, r)
			hh[Vector2i(i, j)] = floorf(_cone(r, fine.get_noise_2d(p.x * 3.0, p.y * 3.0)) * PEAK_H / 8.0) * 8.0
	# lava streams: from the crater straight down the slope with a lazy wobble
	var wet := {}
	for s in [[3.02, 2], [3.82, 2], [2.28, 1], [4.70, 1], [1.30, 1], [5.75, 1], [0.35, 1]]:
		var last := Vector2i.ZERO
		var run := 0.0
		var bed := 1e9                                         # the stream cuts through ridges: its bed only ever drops
		for k in range(2, n * 2):
			var a := float(s[0]) + sin(k * 0.42 + float(s[0]) * 5.0) * 0.10
			var q := Vector2i(roundi(cos(a) * k * 0.5), roundi(sin(a) * k * 0.5))
			if float(hh.get(q, 0.0)) < 8.0:
				break
			run += absf(float(hh.get(last, 0.0)) - float(hh[q])) + STEP * 0.5
			for c in [q, Vector2i(q.x, last.y)] if last != Vector2i.ZERO else [q]:       # no diagonal gaps
				if not wet.has(c):
					wet[c] = run
				bed = minf(bed, float(hh.get(c, 0.0)))
				hh[c] = bed
			if int(s[1]) > 1 and k % 5 < 3:                    # the two big ones are wider in places
				var w: Vector2i = q + Vector2i(0, 1)
				if not wet.has(w):
					wet[w] = run
					hh[w] = minf(bed, float(hh.get(w, 0.0)))
			last = q
	var base := Vector3(PEAK.x, Terrain.LAVA, PEAK.y)
	m.xf = Transform3D(Basis.IDENTITY, base)
	_flows.xf = m.xf
	for key: Vector2i in hh:
		var y: float = hh[key]
		if y < 1.0:
			continue
		var x0 := (key.x - 0.5) * STEP
		var z0 := (key.y - 0.5) * STEP
		var hot := wet.has(key)
		var crater := Vector2(key).length() * STEP / PEAK_R < 0.055
		var k := y / PEAK_H
		var side_hot := false
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			side_hot = side_hot or wet.has(key + o)
		var top := Color(0.50, 0.29, 0.35).lerp(Color(0.40, 0.20, 0.27), k)
		if side_hot or k > 0.86:
			top = top.lerp(Color(0.92, 0.32, 0.12), 0.42)
		top.a = Vox.PLAIN
		if hot or crater:
			var v := float(wet.get(key, 0.0))
			var e := Vector2(1, 0)
			_flows.quad([Vector3(x0, y, z0), Vector3(x0 + STEP, y, z0), Vector3(x0 + STEP, y, z0 + STEP), Vector3(x0, y, z0 + STEP)], Vector3.UP, [Color.WHITE],
				[Vector2(0, v) * 0.35, Vector2(STEP, v) * 0.35, Vector2(STEP, v + STEP) * 0.35, Vector2(0, v + STEP) * 0.35], [e, e, e, e])
		else:
			m.top(x0, z0, x0 + STEP, z0 + STEP, y, top)
		for s in [[Vector2i(1, 0), Vector3(x0 + STEP, 0, z0), Vector3(x0 + STEP, 0, z0 + STEP), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z0 + STEP), Vector3.LEFT],
				[Vector2i(0, 1), Vector3(x0, 0, z0 + STEP), Vector3(x0 + STEP, 0, z0 + STEP), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x0 + STEP, 0, z0), Vector3.FORWARD]]:
			var low := float(hh.get(key + s[0], 0.0))
			if low >= y:
				continue
			if hot and (wet.has(key + s[0]) or low < 1.0 or y - low > 20.0):
				var v := float(wet.get(key, 0.0)) + STEP
				var a3: Vector3 = s[1]
				var b3: Vector3 = s[2]
				var e := Vector2(1, 0)
				_flows.quad([Vector3(a3.x, low, a3.z), Vector3(b3.x, low, b3.z), Vector3(b3.x, y, b3.z), Vector3(a3.x, y, a3.z)], s[3], [Color.WHITE],
					[Vector2(0, v + y - low) * 0.35, Vector2(STEP, v + y - low) * 0.35, Vector2(STEP, v) * 0.35, Vector2(0, v) * 0.35], [e, e, e, e])
				continue
			var t := y
			while t > low + 0.5:
				var bot := maxf(low, floorf((t - 0.5) / 24.0) * 24.0)
				var c: Color = [Color(0.40, 0.23, 0.31), Color(0.50, 0.28, 0.33), Color(0.34, 0.19, 0.28)][int(bot / 24.0) % 3]
				if side_hot:
					c = c.lerp(Color(0.90, 0.30, 0.10), 0.32)
				c.a = Vox.PLAIN
				m.wall(s[1], s[2], bot, t, s[3], c, c.darkened(0.10))
				t = bot
	_flows.xf = Transform3D.IDENTITY
	_add(_root, _save_mesh(m.build(false, true), "volcano"), _mat["voxel"], "Volcano")

# ------------------------------------------------------------------ far away

func _build_distance() -> void:
	# smaller volcanoes and broken ridges on the horizon
	var m := Vox.new()
	const S := 26.0
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.010
	for l in [[-62.0, 1350.0, 230.0, 210.0], [-38.0, 1150.0, 190.0, 130.0], [-20.0, 1650.0, 260.0, 190.0], [38.0, 1500.0, 250.0, 170.0], [62.0, 1150.0, 200.0, 150.0], [88.0, 1400.0, 260.0, 240.0],
			[116.0, 1100.0, 180.0, 120.0], [142.0, 1400.0, 240.0, 200.0], [168.0, 1150.0, 200.0, 140.0], [194.0, 1450.0, 270.0, 250.0], [222.0, 1150.0, 190.0, 130.0], [250.0, 1400.0, 260.0, 220.0], [275.0, 1100.0, 170.0, 120.0]]:
		var a := deg_to_rad(float(l[0]))
		var o := Vector2(130, 30) + Vector2(cos(a), sin(a)) * float(l[1])
		m.xf = Transform3D(Basis(Vector3.UP, -a), _v3(o, Terrain.LAVA))
		var rad := float(l[2])
		var n := int(rad / S) + 1
		var hh := {}
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var p := Vector2(i, j) * S
				var r := p.length() / rad + noise.get_noise_2d(p.x + o.x, p.y + o.y) * 0.35
				hh[Vector2i(i, j)] = floorf(minf(pow(maxf(1.0 - r, 0.0), 1.15) * 1.3, 1.0) * float(l[3]) / 13.0) * 13.0
		for key: Vector2i in hh:
			var y: float = hh[key]
			if y < 1.0:
				continue
			var x0 := (key.x - 0.5) * S
			var z0 := (key.y - 0.5) * S
			m.top(x0, z0, x0 + S, z0 + S, y, Color(0.46, 0.20, 0.25, Vox.PLAIN))
			for s in [[Vector2i(1, 0), Vector3(x0 + S, 0, z0), Vector3(x0 + S, 0, z0 + S), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z0 + S), Vector3.LEFT],
					[Vector2i(0, 1), Vector3(x0, 0, z0 + S), Vector3(x0 + S, 0, z0 + S), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x0 + S, 0, z0), Vector3.FORWARD]]:
				var low := float(hh.get(key + s[0], 0.0))
				if low < y:
					var c := Color(0.34, 0.15, 0.23, Vox.PLAIN)
					m.wall(s[1], s[2], low, y, s[3], c, c.darkened(0.06))
	m.xf = Transform3D.IDENTITY
	_add(_root, _save_mesh(m.build(false, true), "far_ridges"), _mat["voxel"], "FarRidges")
	# floating islands: never over the road
	var g := _group("SkyIslands")
	for q in [[Vector3(170, 64, -92), 13.0], [Vector3(262, 96, -82), 17.0], [Vector3(96, 44, -78), 8.0], [Vector3(400, 78, -30), 14.0], [Vector3(-150, 70, -74), 13.0], [Vector3(60, 84, 150), 15.0], [Vector3(255, 66, 330), 13.0], [Vector3(-190, 92, 170), 16.0], [Vector3(590, 70, -120), 12.0]]:
		var b := Vox.new()
		Props.sky_island(b, q[1], _rng)
		var n := _add(g, _save_mesh(b.build(), "sky_island_%d" % g.get_child_count()), _mat["voxel"], "Island%d" % g.get_child_count())
		n.position = q[0]
	# block clouds, lit from below by the lava
	g = _group("Clouds")
	g.position = Vector3(130, 0, 30)
	for q in [[10, 2200.0, 560.0, 900.0, 50.0], [9, 1650.0, 380.0, 620.0, 34.0]]:
		var b := Vox.new()
		for k in int(q[0]):
			var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / float(q[0])
			b.xf = Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * float(q[1]), _rng.randf_range(q[2], q[3]), sin(a) * float(q[1])))
			var u := float(q[4])
			var n := _rng.randi_range(4, 7)
			for x in n:
				var mid := 1.0 - absf((x + 0.5) / n - 0.5) * 2.0
				var hh := u * (0.6 + mid * _rng.randf_range(0.8, 1.9))
				b.box(Vector3((x - n * 0.5 + 0.5) * u * 1.3, hh * 0.5, _rng.randf_range(-0.2, 0.2) * u), Vector3(u * 1.35, hh, u * _rng.randf_range(1.2, 2.0)), Color(0.98, 0.58, 0.34), Vox.PLAIN, true)
			b.box(Vector3(0, u * 0.1, u * 0.1), Vector3(u * 1.3 * (n + 1), u * 0.45, u * 1.5), Color(1.0, 0.70, 0.36), Vox.PLAIN, true)
		b.xf = Transform3D.IDENTITY
		_add(g, _save_mesh(b.build(), "clouds_%d" % g.get_child_count()), _mat["cloud"], "Ring%d" % g.get_child_count())

# ------------------------------------------------------------------ smoke and embers

func _puffs(smoke: int, embers: int) -> ArrayMesh:
	var m := Vox.new()
	for k in smoke + embers:
		var id := Vector2((k + _rng.randf_range(-0.3, 0.3)) / smoke if k < smoke else _rng.randf(), 0.0 if k < smoke else 1.0)
		var c := Color(_rng.randf(), 0, 0)
		var z := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		for f in [[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP], [Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
			var o: Vector3 = (f[0] as Vector3) * 0.5
			var u: Vector3 = (f[1] as Vector3) * 0.5
			var v: Vector3 = (f[2] as Vector3) * 0.5
			m.quad([o - u - v, o + u - v, o + u + v, o - u + v], f[0], [c], z, [id, id, id, id])
	return m.build(true)

func _build_smoke() -> void:
	var g := _group("Smoke")
	var c := _add(g, _save_mesh(_puffs(44, 60), "crater_smoke"), _mat["plume"], "Crater")
	c.position = Vector3(PEAK.x, PEAK_H * 0.93, PEAK.y)
	c.custom_aabb = AABB(Vector3(-100, -30, -320), Vector3(330, 440, 420))
	c.scale = Vector3.ONE * 1.5
	# vents: small cones beside the track with a thin column each
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _save_mesh(_puffs(9, 0), "vent_smoke")
	mm.custom_aabb = AABB(Vector3(-420, 0, -360), Vector3(1080, 60, 760))
	var at: Array = []
	for k in 500:
		var p := _spot(_rng.randi() % _n, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(12.0, 48.0))
		if at.size() < 16 and _open(p, 3.0, 11.0):
			var far := true
			for q in at:
				far = far and p.distance_to(q) > 70.0
			if far:
				at.append(p)
	mm.instance_count = at.size()
	var cones := Vox.new()
	for k in at.size():
		var y := _ground(at[k])
		cones.xf = Transform3D(Basis(Vector3.UP, _rng.randf()), _v3(at[k], y))
		Props.vent(cones)
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, 0).scaled(Vector3.ONE * 0.085), _v3(at[k], y + 3.4)))
		mm.set_instance_color(k, Color.WHITE)
	_add(_root, _save_mesh(cones.build(), "vents"), _mat["voxel"], "VentCones", 600.0)
	var v := MultiMeshInstance3D.new()
	v.name = "Vents"
	v.multimesh = mm
	v.material_override = _mat["smoke"]
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(v)

func _build_air() -> void:
	var a := _add(_root, _save_mesh(AirBits.build(14, 110, 150, 3), "embers"), _mat["air"], "Embers")
	a.custom_aabb = AABB(Vector3(-2000, -100, -2000), Vector3(4000, 600, 4000))
	a.ignore_occlusion_culling = true
	_root.set("air", _mat["air"])
	_root.set("sway", [_mat["flora"], _mat["palm"]] as Array[ShaderMaterial])
	_root.set("wind_direction", Vector2(0.9, 0.3))
	_root.set("wind_strength", 0.7)
	_root.set("gust_strength", 3.0)
	_root.set("sway_calm", 0.6)
	_root.set("sway_gust", 1.3)

# ------------------------------------------------------------------ gantry

func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "EmberGantry"
	g.set_script(load("res://Game/Scripts/Tropical/StartGantry.gd"))          # same countdown lights
	g.set("idle", Color(1.0, 0.66, 0.16))
	g.set("pulse", 0.35)
	var m := Vox.new()
	var f := Vox.new()
	var c := Vox.new()
	Props.gantry(m, f, c, wall + 1.15)
	_add(g, _save_mesh(m.build(), "gantry"), _mat["voxel"], "Frame", 0.0, true)
	_add(g, _save_mesh(f.build(true), "gantry_fire"), _mat["flame"], "Fire")
	_add(g, _save_mesh(c.build(true), "gantry_flags"), _mat["flora"], "Flags")
	var l := Vox.new()
	load("res://Game/Scripts/Canyon/CanyonProps.gd").lamp(l)                  # same round lamps as the other maps
	var lamp := _save_mesh(l.build(), "gantry_lamp") as Mesh
	for k in 5:
		var mi := _add(g, lamp, null, "Lamp%d" % (k + 1))
		mi.position = Vector3(0, 8.75, -4.4 + k * 2.2)
	_save_scene(g, OUT + "EmberGantry.scn")
