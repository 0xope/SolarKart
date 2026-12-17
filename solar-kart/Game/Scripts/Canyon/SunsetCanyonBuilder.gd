extends "res://Game/Scripts/Baking/TrackBaker.gd"

## Bakes the Sunset Canyon scenery into ordinary scene files. Run it again after
## moving the track curve (nothing in the game calls this):
##
##   godot --path solar-kart -s res://Game/Scripts/Canyon/SunsetCanyonBuilder.gd
##
## (A window opens for a moment. Do not add --headless: tree positions would be lost.)
##
## Reads   Game/Scenes/CanyonTrack.tscn  (Track/TrackPath curve only)
## Writes  Game/Scenes/Canyon/SunsetCanyon.scn, CanyonGantry.scn (meshes inside)
##         Game/Assets/enviroment/Canyon/Mesa/Materials/*.tres

const Terrain := preload("res://Game/Scripts/Canyon/CanyonTerrain.gd")
const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")
const Props := preload("res://Game/Scripts/Canyon/CanyonProps.gd")

const CANYON := "res://Game/Assets/enviroment/Canyon/Mesa/"
const ISLAND := "res://Game/Assets/enviroment/Tropical/Island/"     # shared pixel textures and materials
const OUT := "res://Game/Scenes/Canyon/"
const CANYON_SHADERS := "res://Game/Shaders/Canyon/"

const ARCHES := [0.458, 0.752]                                        # lap progress of the arches over the road
const MILLS := [[Vector2(25, -38), 1.2, 0.9], [Vector2(-205, 62), 1.0, 0.7], [Vector2(425, -6), 1.1, 1.1], [Vector2(-42, 392), 1.1, 0.8], [Vector2(166, 446), 0.95, 1.2]]

var _boards := Vox.new()

func _initialize() -> void:
	track_scene = "res://Game/Scenes/CanyonTrack.tscn"
	assets = CANYON
	wall = 16.5
	sign_turn = 0.24
	_rng.seed = 20261217
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_read_line()
	_make_materials()
	_t = Terrain.new()
	_t.generate(_line)
	_root = Node3D.new()
	_root.name = "SunsetCanyon"
	_root.set_script(load("res://Game/Scripts/Canyon/CanyonAmbient.gd"))
	_build_ground()
	_build_signs()
	_build_landmarks()
	_build_trackside()
	_build_plants()
	_flush_batches()
	_add(_root, _save_mesh(_boards.build(), "boards"), _mat["boards"], "Boards", 420.0)
	_build_distance()
	_build_movers()
	_save_scene(_root, OUT + "SunsetCanyon.scn")
	_build_gantry()
	print("Sunset Canyon baked.")
	quit()

func _make_materials() -> void:
	_mat["voxel"] = load(ISLAND + "Materials/mat_island_voxel.tres")          # shared with Tropical Ring
	_mat["bird"] = load(ISLAND + "Materials/mat_island_bird.tres")
	_mat["sign"] = load(ISLAND + "Materials/mat_island_sign.tres")
	_mat["flora"] = _shader_mat("Flora.gdshader", {"atlas": _tex("flora"), "wind": 0.55}, "mat_canyon_flora.tres")
	_mat["boards"] = _cutout("boards", "mat_canyon_boards.tres", BaseMaterial3D.BILLBOARD_DISABLED)
	_mat["cloud"] = _cutout("clouds", "mat_canyon_clouds.tres", BaseMaterial3D.BILLBOARD_DISABLED)
	for s in ["road", "verge"]:
		_shader_mat("TrackSurface.gdshader", {"tex": _tex(s), "v_fill": true}, "mat_track_%s.tres" % s)
	shaders = CANYON_SHADERS
	_mat["ground"] = _shader_mat("DesertGround.gdshader", {"detail": _tex("ground"), "patches": _tex("patches")}, "mat_canyon_ground.tres")
	_mat["dust"] = _shader_mat("Dust.gdshader", {}, "mat_canyon_dust.tres")
	_shader_mat("SunsetSky.gdshader", {}, "mat_canyon_sky.tres")

# ------------------------------------------------------------------ land

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(7000, 7000)
	var floor_mesh := _add(_root, _save_mesh(plane, "desert"), _mat["ground"], "DesertFloor")
	floor_mesh.position = Vector3(100, Terrain.FLOOR, 255)
	var g := _group("Rock")
	var chunks: Array = _t.build_chunks(40, true)
	for i in chunks.size():
		_add(g, _save_mesh(chunks[i], "rock_%02d" % i), _mat["voxel"], "Rock%02d" % i)

# ------------------------------------------------------------------ landmarks

func _yaw_to_road(p: Vector2) -> float:
	var best := _line[0]
	for q in _line:
		if p.distance_squared_to(q) < p.distance_squared_to(best):
			best = q
	return atan2(best.x - p.x, best.y - p.y)

func _build_landmarks() -> void:
	# natural arches over both canyon passes: feet stand well outside the barriers
	var over := Vox.new()
	for u in ARCHES:
		var i := int(float(u) * _n)
		var r := _right(i)
		over.xf = Transform3D(Basis(Vector3.UP, atan2(-r.y, r.x)), _v3(_line[i], Terrain.FLOOR))
		Props.arch(over, 42.0, 15.6, 6.0, 10.0, _rng)
		for side in [-1.0, 1.0]:
			var f := _spot(i, side, 27.0)
			_taken.append(Vector3(f.x, f.y, 10.0))
	_add(_root, _save_mesh(over.build(), "road_arches"), _mat["voxel"], "RoadArches", 0.0, true)
	# the big free-standing arch right of the start straight, and a smaller one by the far bend
	var lone := Vox.new()
	for a in [[Vector2(134, 64), 0.0, 32.0, 15.0, 6.5, 8.0], [Vector2(404, 168), 0.5, 22.0, 10.0, 5.0, 6.0]]:
		var p: Vector2 = a[0]
		lone.xf = Transform3D(Basis(Vector3.UP, PI * 0.5 + float(a[1])), _v3(p, Terrain.FLOOR))
		Props.arch(lone, a[2], a[3], a[4], a[5], _rng)
		_taken.append(Vector3(p.x, p.y, float(a[2]) * 0.8))
	_add(_root, _save_mesh(lone.build(), "lone_arches"), _mat["voxel"], "LoneArches")
	# windmill towers (the wheels are separate so they can turn)
	for w in MILLS:
		_place(Props.windmill_tower, w[0], _yaw_to_road(w[0]), 8.0, _ground(w[0]), w[1])
	# ranch beside the last bend, trading post on the east side
	var town := [[Props.adobe, Vector2(-196, 92), 7.0], [Props.adobe, Vector2(-168, 50), 7.0], [Props.water_tower, Vector2(-150, 64), 6.0], [Props.wagon_wheel_pile, Vector2(-178, 68), 4.0],
		[Props.adobe, Vector2(424, 208), 7.0], [Props.water_tower, Vector2(414, 226), 6.0], [Props.adobe, Vector2(74, -46), 7.0], [Props.wagon_wheel_pile, Vector2(60, -40), 4.0], [Props.water_tower, Vector2(318, 388), 6.0]]
	for q in town:
		if _free(q[1], 3.0):
			_place(q[0], q[1], _yaw_to_road(q[1]), q[2])
	for q in [[Vector2(-58, 44), 12.0], [Vector2(250, 52), 15.0], [Vector2(384, -30), 13.0], [Vector2(505, 80), 16.0], [Vector2(352, 320), 11.0], [Vector2(160, 548), 14.0], [Vector2(62, 420), 12.0], [Vector2(-110, 292), 14.0], [Vector2(-296, 160), 13.0], [Vector2(-250, -36), 15.0]]:
		var p: Vector2 = q[0]
		var h := float(q[1])
		if _t.dist_at(p) > 27.0 and _ground(p) < 2.0 and _free(p, 3.0):
			_place(func(m): Props.hoodoo(m, h, _rng), p, _rng.randf() * TAU, 5.0)

# ------------------------------------------------------------------ trackside

func _build_trackside() -> void:
	# timber fences on the open stretches (never inside the canyon passes)
	for z in [[0.895, 1.135, -1.0], [0.935, 1.075, 1.0], [0.225, 0.300, -1.0], [0.505, 0.560, -1.0], [0.590, 0.655, -1.0], [0.825, 0.880, -1.0], [0.330, 0.385, 1.0]]:
		var i := int(float(z[0]) * _n)
		while i < int(float(z[1]) * _n):
			var a := _spot(i, z[2], wall + 4.6)
			var b := _spot(i + 2, z[2], wall + 4.6)
			if _t.dist_at(a) > wall + 3.4 and _free(a, 0.0):
				Shared.fence(_batch(_solid, a), _v3(a, -0.15), _v3(b, -0.15))
			i += 2
	# red cloth on timber frames: pairs at the start, then a few along the lap
	for b in [[6, 0], [22, 0], [42, 1], [66, 0], [215, 0], [330, 1], [505, 0], [600, 0], [655, 1], [835, 0], [925, 1], [960, 0], [-4, 0]]:
		for side in [-1.0, 1.0]:
			var i := int(b[0])
			var p := _spot(i, side, wall + 3.0)
			var f := -_tangent(posmod(i, _n))
			if _free(p, 2.0) and _t.dist_at(p) > wall + 0.4:
				Props.banner(_batch(_solid, p), _batch(_flora, p), _v3(p, -0.15), atan2(f.x, f.y), b[1], _rng.randf())
				_taken.append(Vector3(p.x, p.y, 3.2))
	# advert boards, facing the karts
	var k := 0
	for q in [[33, 1.0], [56, -1.0], [95, 1.0], [160, 1.0], [292, 1.0], [372, -1.0], [535, 1.0], [640, 1.0], [880, 1.0], [945, -1.0], [985, 1.0]]:
		var i := int(q[0])
		var side := float(q[1])
		var p := _spot(i, side, wall + 8.0)
		if not _free(p, 4.0) or _t.dist_at(p) < wall + 5.5 or _ground(p) > 0.0:
			continue
		var f := (-_tangent(i) * 0.9 - _right(i) * side * 0.42).normalized()
		_place(Props.board_frame, p, atan2(f.x, f.y), 5.0)
		var basis := Basis(Vector3.UP, atan2(f.x, f.y))
		var o := _v3(p, Terrain.FLOOR) + basis * Vector3(0, 3.6, 0.02)
		var u := basis * Vector3(4.5, 0, 0)
		var up := Vector3.UP * 1.5
		var v0 := float(k % 4) * 0.25
		_boards.quad([o - u - up, o + u - up, o + u + up, o - u + up], basis * Vector3.BACK, [Color.WHITE], [Vector2(0, v0 + 0.25), Vector2(1, v0 + 0.25), Vector2(1, v0), Vector2(0, v0)])
		k += 1
	# boulders: along the fences, at the foot of the walls, and out in the open
	for q in 330:
		var i := _rng.randi() % _n
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := _spot(i, side, wall + 3.4 + pow(_rng.randf(), 2.0) * 60.0)
		var y := _ground(p)
		var d: float = _t.dist_at(p)
		if d < wall + 3.2 or y > 3.0 or not _free(p, 1.6):
			continue
		var s := _rng.randf_range(0.45, 0.85) if d < wall + 8.0 else _rng.randf_range(0.8, 2.2)
		Props.boulder(_batch(_solid, p), _v3(p, y - 0.1), s, _rng.randf() * TAU, _rng.randi())
		_taken.append(Vector3(p.x, p.y, 1.6 * s))

# ------------------------------------------------------------------ plants

func _build_plants() -> void:
	var cacti: Array = []
	for k in 5:
		cacti.append(_save_mesh(Props.cactus(k), "cactus_%d" % k))
	var store := {}
	# two heroes beside the grid, like the postcard
	_cactus(store, _spot(-4, -1.0, wall + 7.4), 0, 1.05, 0.0)
	_cactus(store, _spot(2, 1.0, wall + 7.8), 1, 1.0, 0.2)
	# a loose avenue: big ones keep their distance, small ones come closer
	for side in [-1.0, 1.0]:
		var i := 9
		while i < _n - 8:
			var big := _rng.randf() < 0.55
			var p := _spot(i, side, wall + (_rng.randf_range(6.5, 13.0) if big else _rng.randf_range(2.6, 6.0)))
			_cactus(store, p, _rng.randi() % 2 if big else 2 + _rng.randi() % 3, _rng.randf_range(0.8, 1.15))
			i += _rng.randi_range(7, 17)
	# groups in the open desert
	for k in 62:
		var c := Vector2(_rng.randf_range(-380, 560), _rng.randf_range(-170, 580))
		if _t.dist_at(c) < wall + 12.0 or _t.dist_at(c) > 190.0:
			continue
		for q in _rng.randi_range(2, 5):
			_cactus(store, c + Vector2(_rng.randf_range(-11, 11), _rng.randf_range(-11, 11)), _rng.randi() % 5, _rng.randf_range(0.75, 1.3))
	var g := _group("Cacti")
	_multi(g, store, cacti, _mat["voxel"], "Cactus", 0.0, 520.0)
	# dead trees: rare, so they stay special
	var dead := 0
	for q in 60:
		var i := _rng.randi() % _n
		var p := _spot(i, 1.0 if _rng.randf() < 0.5 else -1.0, wall + _rng.randf_range(8.0, 30.0))
		if dead < 16 and _t.dist_at(p) > wall + 7.0 and _ground(p) < 2.5 and _free(p, 3.0):
			_place(Props.dead_tree, p, _rng.randf() * TAU, 3.0, NAN, _rng.randf_range(0.9, 1.35))
			dead += 1
	# low plants: clumps along the road edge with bare sand between them
	for side in [-1.0, 1.0]:
		var i := 0
		while i < _n:
			var clump := _rng.randi_range(2, 6)
			var pick: Array = [["gold", "yucca", "bloom"], ["straw", "dry", "marigold"], ["sage", "agave", "gold"], ["yucca", "gold", "dry"]][_rng.randi() % 4]
			for q in clump:
				var p := _spot(i + _rng.randi() % 5, side, wall + _rng.randf_range(1.3, 4.0))
				if _t.dist_at(p) > wall + 0.8 and _free(p, -1.2):
					Shared.cutout(_batch(_flora, p), Props.PLANTS[pick[_rng.randi() % 3]], _v3(p, -0.2), _rng.randf_range(0.5, 0.95), _rng.randf() * TAU, _rng.randf())
			i += _rng.randi_range(5, 13)
	for k in 1000:
		var i := _rng.randi() % _n
		var p := _spot(i, 1.0 if _rng.randf() < 0.5 else -1.0, wall + 6.0 + _rng.randf() * 55.0)
		var y := _ground(p)
		if _t.dist_at(p) < wall + 5.6 or y > 2.6 or not _free(p, 0.0):
			continue
		Shared.cutout(_batch(_flora, p), Props.PLANTS[["dry", "sage", "straw", "gold", "yucca", "agave", "dry", "sage"][_rng.randi() % 8]], _v3(p, y - 0.1), _rng.randf_range(0.7, 1.35), _rng.randf() * TAU, _rng.randf())

func _cactus(store: Dictionary, p: Vector2, kind: int, s: float, yaw := -1.0) -> void:
	var y := _ground(p)
	var clear := 5.4 if kind < 2 else 2.0               # arms must never reach over the barrier
	if is_nan(y) or y > 3.0 or _t.dist_at(p) < wall + clear or not _free(p, 1.8):
		return
	var a := yaw if yaw >= 0.0 else _rng.randf() * TAU
	var tint: Color = [Color(1, 1, 1), Color(0.88, 0.98, 0.90), Color(1.08, 1.02, 0.80), Color(0.92, 0.90, 0.78)][_rng.randi() % 4]
	_store(store, kind, p, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.15), s)), _v3(p, y - 0.2)), tint)
	_taken.append(Vector3(p.x, p.y, 2.0))

# ------------------------------------------------------------------ far away

func _build_distance() -> void:
	var m := Vox.new()
	const S := 20.0
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.012
	# [angle, distance, radius along the horizon, depth, height]; a gap is left round the sun
	for l in [[-14.0, 1050.0, 150.0, 90.0, 150.0], [2.0, 1500.0, 210.0, 100.0, 120.0], [39.0, 1080.0, 190.0, 100.0, 190.0], [58.0, 1500.0, 260.0, 110.0, 230.0], [82.0, 1050.0, 130.0, 90.0, 130.0],
			[108.0, 1350.0, 240.0, 110.0, 210.0], [136.0, 1060.0, 170.0, 90.0, 150.0], [163.0, 1400.0, 270.0, 110.0, 230.0], [192.0, 1050.0, 150.0, 90.0, 170.0], [219.0, 1350.0, 230.0, 110.0, 200.0],
			[246.0, 1060.0, 160.0, 90.0, 140.0], [272.0, 1400.0, 260.0, 110.0, 240.0], [300.0, 1060.0, 170.0, 90.0, 180.0], [326.0, 1400.0, 220.0, 100.0, 200.0]]:
		var a := deg_to_rad(float(l[0]))
		var o := Vector2(100, 255) + Vector2(cos(a), sin(a)) * float(l[1])
		m.xf = Transform3D(Basis(Vector3.UP, -a + PI * 0.5), _v3(o))
		var rx := float(l[2])
		var rz := float(l[3])
		var hh := {}
		for j in range(-int(rz / S) - 1, int(rz / S) + 2):
			for i in range(-int(rx / S) - 1, int(rx / S) + 2):
				var r := Vector2(i * S / rx, j * S / rz).length() + noise.get_noise_2d(i * S + o.x, j * S + o.y) * 0.55
				var v := 0.0
				if r < 0.62:
					v = float(l[4]) * (1.0 if noise.get_noise_2d(i * 9.0 + o.x, 0.0) > -0.15 else 0.78)
				elif r < 0.80:
					v = float(l[4]) * 0.62
				elif r < 1.0:
					v = float(l[4]) * 0.22
				hh[Vector2i(i, j)] = floorf(v / 10.0) * 10.0
		for key: Vector2i in hh:
			var y: float = hh[key]
			if y < 1.0:
				continue
			var x0 := (key.x - 0.5) * S
			var z0 := (key.y - 0.5) * S
			m.top(x0, z0, x0 + S, z0 + S, y, Color(0.94, 0.52, 0.30, Vox.PLAIN))
			for s in [[Vector2i(1, 0), Vector3(x0 + S, 0, z0), Vector3(x0 + S, 0, z0 + S), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z0 + S), Vector3.LEFT],
					[Vector2i(0, 1), Vector3(x0, 0, z0 + S), Vector3(x0 + S, 0, z0 + S), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x0 + S, 0, z0), Vector3.FORWARD]]:
				var low := float(hh.get(key + s[0], 0.0))
				var t := y
				while t > low + 0.5:                               # thick strata that still read at a kilometre
					var bot := maxf(low, floorf((t - 0.5) / 30.0) * 30.0)
					var c: Color = [Color(0.72, 0.30, 0.24), Color(0.84, 0.40, 0.27), Color(0.62, 0.24, 0.24)][int(bot / 30.0) % 3]
					c.a = Vox.PLAIN
					m.wall(s[1], s[2], bot, t, s[3], c, c.darkened(0.08))
					t = bot
	m.xf = Transform3D.IDENTITY
	_add(_root, _save_mesh(m.build(), "far_mesas"), _mat["voxel"], "FarMesas")
	# three cloud rings at different heights; CanyonAmbient turns each at its own speed
	var rings := [[13, 2300.0, 150.0, 300.0, 560.0, 900.0], [9, 2100.0, 420.0, 640.0, 420.0, 700.0], [12, 1900.0, 700.0, 1000.0, 190.0, 330.0]]
	var g := _group("Clouds")
	g.position = Vector3(100, 0, 255)
	for q in rings.size():
		var l: Array = rings[q]
		var c := Vox.new()
		for k in int(l[0]):
			var a := TAU * k / float(l[0]) + _rng.randf_range(-0.16, 0.16)
			var w := _rng.randf_range(l[4], l[5])
			var o := Vector3(cos(a) * float(l[1]), _rng.randf_range(l[2], l[3]), sin(a) * float(l[1]))
			var u := Vector3(-sin(a), 0, cos(a)) * w * 0.5
			var up := Vector3.UP * w * (0.34 if q == 0 else 0.42)
			var cell := _rng.randi() % 4
			var uv := Vector2((cell % 2) * 0.5, (cell / 2) * 0.5)
			c.quad([o - u, o + u, o + u + up, o - u + up], Vector3(-cos(a), 0, -sin(a)), [Color.WHITE],
				[uv + Vector2(0.002, 0.498), uv + Vector2(0.498, 0.498), uv + Vector2(0.498, 0.002), uv + Vector2(0.002, 0.002)])
		_add(g, _save_mesh(c.build(), "clouds_%d" % q), _mat["cloud"], "Ring%d" % q)

# ------------------------------------------------------------------ things that move

func _build_movers() -> void:
	var g := _group("Movers")
	var wheel := _save_mesh(Props.windmill_wheel(), "wheel") as Mesh
	for k in MILLS.size():
		var q: Array = MILLS[k]
		var p: Vector2 = q[0]
		var basis := Basis(Vector3.UP, _yaw_to_road(p))
		var w := _add(g, wheel, _mat["voxel"], "Wheel%d" % k, 700.0)
		w.position = _v3(p, _ground(p)) + basis * Vector3(0, Props.MILL_TOP + 0.3, 1.75) * float(q[1])
		w.basis = basis.scaled(Vector3.ONE * float(q[1]))
		w.set_meta("spin", float(q[2]))
	# tumbleweeds roll along the verge, always outside the barriers
	var lanes: Array = []
	for i in range(0, _n, 24):
		for side in [-1.0, 1.0]:
			var off := wall + _rng.randf_range(6.5, 10.0)
			var ok := true
			var lane := PackedVector3Array()
			for s in 12:
				var p := _spot(i + s * 5, side, off)
				ok = ok and _t.dist_at(p) > wall + 4.5 and _ground(p) < 0.0 and _free(p, -1.0)
				lane.append(_v3(p, Terrain.FLOOR))
			if ok:
				lanes.append(lane)
	g.set_meta("lanes", lanes)
	print("tumbleweed lanes ", lanes.size())
	var ball := Vox.new()
	for q in 3:
		var b := Basis(Vector3.UP, PI * q / 3.0) if q < 2 else Basis(Vector3.RIGHT, PI * 0.5)
		var u := b * Vector3(0.95, 0, 0)
		var v := b * Vector3(0, 0.95, 0)
		ball.quad([-u - v, u - v, u + v, -u + v], b * Vector3.BACK, [Color.WHITE],
			[Shared._uv(Props.WEED, 0, 1), Shared._uv(Props.WEED, 1, 1), Shared._uv(Props.WEED, 1, 0), Shared._uv(Props.WEED, 0, 0)])
	_instances(g, _save_mesh(ball.build(true), "tumbleweed") as Mesh, _mat["flora"], "Tumbleweeds", 8, false)
	_instances(g, _save_mesh(Shared.bird(), "hawk") as Mesh, _mat["bird"], "Hawks", 7, true)
	# dust: a few low sheets far out on the plain (shader only) and two dust devils
	var dust := Vox.new()
	for q in [[Vector2(92, -96), 120.0], [Vector2(440, -70), 110.0], [Vector2(60, 180), 130.0], [Vector2(290, 250), 90.0], [Vector2(-210, 400), 130.0], [Vector2(-260, 20), 80.0], [Vector2(230, 560), 120.0]]:
		for s in 2:
			var c: Vector2 = q[0] + Vector2(_rng.randf_range(-14, 14), 9.0 * s)
			var w := float(q[1]) * (0.5 - 0.1 * s)
			var hh := 4.5 + 1.5 * s
			var a := _yaw_to_road(c)
			var u := Vector3(cos(a), 0, -sin(a)) * w
			var o := _v3(c, Terrain.FLOOR)
			dust.quad([o - u, o + u, o + u + Vector3.UP * hh, o - u + Vector3.UP * hh], Vector3(sin(a), 0, cos(a)), [Color.WHITE],
				[Vector2(0, hh), Vector2(w * 2.0, hh), Vector2(w * 2.0, 0), Vector2(0, 0)], [Vector2(0.62, 5.0 + 2.0 * s), Vector2(0.62, 5.0 + 2.0 * s), Vector2(0.0, 5.0 + 2.0 * s), Vector2(0.0, 5.0 + 2.0 * s)])
	_add(_root, _save_mesh(dust.build(true), "dust_sheets"), _mat["dust"], "DustSheets")
	var devil := Vox.new()
	for k in 9:                                          # a stack of widening rings
		var y0 := k * 2.2
		var r0 := 0.8 + pow(k / 9.0, 1.6) * 4.6
		var r1 := 0.8 + pow((k + 1) / 9.0, 1.6) * 4.6
		for s in 8:
			var a0 := TAU * s / 8.0
			var a1 := TAU * (s + 1) / 8.0
			var d0 := 1.0 - k / 11.0
			var d1 := 1.0 - (k + 1) / 11.0
			devil.quad([Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a1) * r0, y0, sin(a1) * r0), Vector3(cos(a1) * r1, y0 + 2.2, sin(a1) * r1), Vector3(cos(a0) * r1, y0 + 2.2, sin(a0) * r1)],
				Vector3(cos(a0), 0, sin(a0)), [Color.WHITE], [Vector2(s * 2.4, -y0), Vector2(s * 2.4 + 2.4, -y0), Vector2(s * 2.4 + 2.4, -y0 - 2.2), Vector2(s * 2.4, -y0 - 2.2)],
				[Vector2(d0, 9.0), Vector2(d0, 9.0), Vector2(d1, 9.0), Vector2(d1, 9.0)])
	var devil_mesh := _save_mesh(devil.build(true), "dust_devil") as Mesh
	for q in [Vector2(96, 178), Vector2(-60, 200), Vector2(400, -86)]:
		var n := _add(g, devil_mesh, _mat["dust"], "Devil%d" % g.get_child_count(), 520.0)
		n.position = _v3(q, Terrain.FLOOR)
		n.set_meta("home", n.position)
		n.visible = false

func _instances(parent: Node, mesh: Mesh, mat: Material, name: String, count: int, custom: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-500, -10, -350), Vector3(1200, 300, 1050))
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))
		mm.set_instance_color(i, Color(0.36, 0.22, 0.18) if custom else Color.WHITE)
	var n := MultiMeshInstance3D.new()
	n.name = name
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)

# ------------------------------------------------------------------ gantry

func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "CanyonGantry"
	g.set_script(load("res://Game/Scripts/Tropical/StartGantry.gd"))          # same countdown lights
	g.set("idle", Color(1.0, 0.62, 0.16))
	var m := Vox.new()
	Props.gantry(m, 16.15 + 0.5)
	_add(g, _save_mesh(m.build(), "gantry"), _mat["voxel"], "Frame", 0.0, true)
	var l := Vox.new()
	Props.lamp(l)
	var lamp := _save_mesh(l.build(), "gantry_lamp") as Mesh
	for k in 5:
		var mi := _add(g, lamp, null, "Lamp%d" % (k + 1))
		mi.position = Vector3(0, 8.75, -4.4 + k * 2.2)
	_save_scene(g, OUT + "CanyonGantry.scn")
