extends "res://Game/Scripts/Baking/TrackBaker.gd"

## Bakes the Tropical Ring island into ordinary scene files. Run it again after
## moving the track curve (nothing in the game calls this):
##
##   godot --path solar-kart -s res://Game/Scripts/Tropical/TropicalRingBuilder.gd
##
## (A window opens for a moment. Do not add --headless: without a renderer Godot
## cannot read back the tree positions and saves them empty.)
##
## Reads   Game/Scenes/TropicalTrack.tscn  (Track/TrackPath curve only)
## Writes  Game/Scenes/Tropical/TropicalIsland.scn, StartGantry.scn (meshes inside)
##         Game/Assets/enviroment/Tropical/Island/Materials/*.tres, Textures/shore_map.res

const Terrain := preload("res://Game/Scripts/Tropical/TropicalRingTerrain.gd")
const Props := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")

const ISLAND := "res://Game/Assets/enviroment/Tropical/Island/"
const OUT := "res://Game/Scenes/Tropical/"
const WALL := 17.5

func _initialize() -> void:
	track_scene = "res://Game/Scenes/TropicalTrack.tscn"
	assets = ISLAND
	wall = WALL
	_rng.seed = 20261216
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_read_line()
	_make_materials()
	_t = Terrain.new()
	_t.generate(_line)
	_root = Node3D.new()
	_root.name = "TropicalIsland"
	_root.set_script(load("res://Game/Scripts/Tropical/TropicalAmbient.gd"))
	_build_terrain()
	_build_ocean()
	_build_waterfalls()
	_build_signs()
	_build_trackside()
	_build_landmarks()
	_build_trees()
	_flush_batches()
	_build_distance()
	_build_movers()
	_save_scene(_root, OUT + "TropicalIsland.scn")
	_build_gantry()
	print("Tropical Ring baked.")
	quit()

# ------------------------------------------------------------------ helpers

func _make_materials() -> void:
	_mat["voxel"] = _shader_mat("IslandVoxel.gdshader", {"detail": _tex("detail")}, "mat_island_voxel.tres")
	_mat["flora"] = _shader_mat("Flora.gdshader", {"atlas": _tex("flora")}, "mat_island_flora.tres")
	_mat["fall"] = _shader_mat("Waterfall.gdshader", {"flow": _tex("waterfall")}, "mat_island_waterfall.tres")
	_mat["bird"] = _shader_mat("Bird.gdshader", {}, "mat_island_bird.tres")
	for s in [["road", true], ["curb", true], ["verge", true], ["barrier", false], ["dash", true]]:
		_shader_mat("TrackSurface.gdshader", {"tex": _tex(s[0]), "v_fill": s[1]}, "mat_track_%s.tres" % s[0])
	_mat["sign"] = _cutout("chevron", "mat_island_sign.tres", BaseMaterial3D.BILLBOARD_DISABLED)
	_mat["sun"] = _cutout("sun", "mat_island_sun.tres", BaseMaterial3D.BILLBOARD_ENABLED)
	_mat["cloud"] = _cutout("clouds", "mat_island_clouds.tres", BaseMaterial3D.BILLBOARD_DISABLED)

# ------------------------------------------------------------------ land + water

func _build_terrain() -> void:
	var g := _group("Terrain")
	var chunks: Array = _t.build_chunks(34)
	for i in chunks.size():
		_add(g, _save_mesh(chunks[i], "terrain_%02d" % i), _mat["voxel"], "Land%02d" % i)

func _build_ocean() -> void:
	var map := ImageTexture.create_from_image(_t.shore_image())
	ResourceSaver.save(map, ISLAND + "Textures/shore_map.res", ResourceSaver.FLAG_COMPRESS)
	var mat := _shader_mat("Ocean.gdshader", {"waves": _tex("waves"), "shore_map": load(ISLAND + "Textures/shore_map.res"),
		"shore_rect": Vector4(-412, -352, 1024, 1024)}, "mat_island_ocean.tres")
	var plane := PlaneMesh.new()
	plane.size = Vector2(7600, 7600)
	var sea := _add(_root, _save_mesh(plane, "ocean"), mat, "Ocean")
	sea.position = Vector3(100, Terrain.SEA, 160)

func _build_waterfalls() -> void:
	var m := Vox.new()
	for f in Terrain.FALLS:
		var tiers: Array = Terrain.HILLS[f["hill"]]["h"]
		var cuts: Array = f["cuts"]
		var s := float(f["dir"])
		var half := float(f["half"])
		var along_x: bool = f["axis"] == "x"
		var flow := Vector3(s, 0, 0) if along_x else Vector3(0, 0, s)
		var across := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		var mid := across * float(f["at"])
		for t in 3:
			var y_top := float(tiers[t]) - 0.5
			var y_bot := (float(tiers[t + 1]) - 0.6) if t < 2 else Terrain.SEA
			var edge := mid + flow.abs() * float(cuts[t])
			var back := mid + flow.abs() * (float(cuts[t - 1]) if t > 0 else float(cuts[0]) - s * 18.0)
			var w := half
			# stream on top of the step
			var run := edge.distance_to(back)
			m.quad([back - across * w + Vector3.UP * y_top, back + across * w + Vector3.UP * y_top, edge + flow * 0.4 + across * w + Vector3.UP * y_top, edge + flow * 0.4 - across * w + Vector3.UP * y_top],
				Vector3.UP, [Color.WHITE], [Vector2(0, 0), Vector2(w * 2, 0), Vector2(w * 2, run), Vector2(0, run)],
				[Vector2(0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(0.5, 1)])
			# the fall itself: three sheets, stepped out from the rock for a chunky look
			for q in [[-1.0, -0.36, 0.5], [-0.36, 0.4, 1.0], [0.4, 1.0, 0.6]]:
				var a := edge + flow * float(q[2]) + across * w * float(q[0])
				var b := edge + flow * float(q[2]) + across * w * float(q[1])
				var drop := y_top - y_bot
				m.quad([a + Vector3.UP * y_bot, b + Vector3.UP * y_bot, b + Vector3.UP * y_top, a + Vector3.UP * y_top], flow, [Color.WHITE],
					[Vector2(w * (float(q[0]) + 1.0), drop), Vector2(w * (float(q[1]) + 1.0), drop), Vector2(w * (float(q[1]) + 1.0), 0), Vector2(w * (float(q[0]) + 1.0), 0)],
					[Vector2(0, 1), Vector2(0, 1), Vector2(0, 0), Vector2(0, 0)])
			# spray at the foot
			for q in 3:
				var o := edge + flow * (1.6 + 1.3 * q)
				var hh := 4.4 - 1.1 * q
				var ww := w * (1.12 + 0.14 * q)
				m.quad([o - across * ww + Vector3.UP * y_bot, o + across * ww + Vector3.UP * y_bot, o + across * ww + Vector3.UP * (y_bot + hh), o - across * ww + Vector3.UP * (y_bot + hh)],
					flow, [Color.WHITE], [Vector2(0, hh), Vector2(ww * 2, hh), Vector2(ww * 2, 0), Vector2(0, 0)],
					[Vector2(1, 1), Vector2(1, 1), Vector2(1, 0), Vector2(1, 0)])
	_add(_root, _save_mesh(m.build(true), "waterfalls"), _mat["fall"], "Waterfalls")

# ------------------------------------------------------------------ trackside

func _build_trackside() -> void:
	# Flower hedge right behind both barriers, in colour runs rather than confetti.
	var runs := [["pink", "yellow", "bush"], ["yellow", "pink", "fern"], ["red", "yellow", "bush"], ["purple", "daisy", "pink"], ["pink", "red", "banana"]]
	for side in [-1.0, 1.0]:
		var d := 0
		while d < _n:
			var run: Array = runs[(d / 22 + (2 if side > 0.0 else 0)) % runs.size()]
			var u := float(d) / _n
			var gap := fposmod(u * 17.0 + (0.4 if side > 0.0 else 0.0), 1.0) > 0.84      # breathing space
			if not gap:
				var kind: String = run[0] if _rng.randf() < 0.66 else run[1 + _rng.randi() % 2]
				var p := _spot(d, side, WALL + _rng.randf_range(1.3, 2.2))
				if _t.dist_at(p) > WALL + 0.6 and _free(p, -1.5):
					Props.plant(_batch(_flora, p), kind, _v3(p, -0.1), _rng.randf_range(0.85, 1.15) * (0.8 if kind == "banana" else 1.0), _rng.randf() * TAU, _rng.randf())
				if _rng.randf() < 0.5:
					var q := _spot(d + 1, side, WALL + _rng.randf_range(3.4, 5.2))
					var y := _ground(q)
					if not is_nan(y) and _t.dist_at(q) > WALL + 2.5 and _free(q, -1.0):
						var k2: String = ["grass", "fern", "bush", "grass", "daisy"][_rng.randi() % 5]
						Props.plant(_batch(_flora, q), k2, _v3(q, y - 0.1), _rng.randf_range(0.7, 1.05), _rng.randf() * TAU, _rng.randf())
			d += 1 + (_rng.randi() % 2)
	# Wooden coast fence along the sea straights.
	for z in [[0.935, 1.125], [0.53, 0.645], [0.86, 0.915]]:
		var i := int(float(z[0]) * _n)
		while i < int(float(z[1]) * _n):
			var a := _spot(i, -1.0, WALL + 5.6)
			var b := _spot(i + 2, -1.0, WALL + 5.6)
			if not is_nan(_ground(a)) and _free(a, 0.0):
				Props.fence(_batch(_solid, a), _v3(a, -0.1), _v3(b, -0.1))
			i += 2
	# Racing banners: pairs around the start, singles along the straights.
	for b in [[-3, 1.0], [6, 1.0], [24, 1.0], [44, 1.0], [300, 1.0], [430, 1.0], [452, 1.0], [474, 1.0], [676, 1.0]]:
		for side in [-1.0, 1.0]:
			var i := int(b[0])
			var p := _spot(i, side, WALL + 2.4)
			var f := -_tangent(posmod(i, _n))
			# cloth hangs away from the road on both sides
			var yaw := atan2(f.x, f.y)
			if side < 0.0:
				yaw += PI
			if _free(p, 1.0):
				Props.banner(_batch(_solid, p), _batch(_flora, p), _v3(p), yaw, (int(i / 14.0) + (1 if side > 0.0 else 0)) % 2 == 0, _rng.randf())
				_taken.append(Vector3(p.x, p.y, 3.0))
	# Rocks: a few between the plants, more at the waterline.
	for k in 150:
		var i := _rng.randi() % _n
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := _spot(i, side, _rng.randf_range(WALL + 5.0, WALL + 34.0))
		var y := _ground(p)
		if is_nan(y) or y > 3.0 or _t.dist_at(p) < WALL + 4.0 or not _free(p, 2.0):
			continue
		Props.rock(_batch(_solid, p), _v3(p, y - 0.25), _rng.randf_range(0.6, 1.5), _rng.randf() * TAU, _rng.randf() < 0.5)

func _build_landmarks() -> void:
	var bamboo := Color(0.94, 0.74, 0.36)
	var straw := Color(0.86, 0.62, 0.28)
	# watch towers: one by the start (infield side), one at the far hairpin, one on the south coast
	_place(Props.watch_tower, _spot(40, 1.0, WALL + 11.0), 0.3, 6.0)
	_place(Props.watch_tower, _spot(268, 1.0, WALL + 11.0), 0.8, 6.0)
	_place(Props.watch_tower, _spot(505, -1.0, WALL + 13.0), 0.2, 6.0)
	# villa on top of the waterfall mountain, lighthouse on the north islet
	_place(Props.villa, Vector2(156, 80), PI * 0.5 + PI, 14.0)
	_place(Props.lighthouse, Vector2(214, -104), 0.4, 9.0)
	# beach village at the lagoon + huts on the east beach
	_place(func(m): Props.beach_hut(m, bamboo, Props.ROOF), _spot(420, 1.0, WALL + 10.0), 2.4, 6.0)
	_place(func(m): Props.beach_hut(m, Color(0.45, 0.78, 0.86), straw), _spot(440, 1.0, WALL + 10.5), 2.9, 6.0)
	_place(func(m): Props.beach_hut(m, Color(0.95, 0.55, 0.45), straw), _spot(664, 1.0, WALL + 12.0), 1.2, 6.0)
	_place(func(m): Props.beach_hut(m, bamboo, Props.ROOF), _spot(150, -1.0, WALL + 13.0), -1.0, 6.0)
	# piers and the red bridge between the lagoon islets
	_place(func(m): Props.pier(m, 26.0), _spot(22, -1.0, WALL + 4.0), PI, 3.0, -0.1)
	_place(func(m): Props.pier(m, 22.0), _spot(470, -1.0, WALL + 5.0), -0.1, 3.0, -0.1)
	var a := Vector2(82, 315)
	var b := Vector2(109, 326)
	_place(func(m): Props.bridge(m, a.distance_to(b)), a, atan2(b.x - a.x, b.y - a.y), 2.0, 0.0)
	# parasols on the widest beaches
	var cols := [Color(0.95, 0.30, 0.30), Color(0.16, 0.52, 0.90), Color(1.0, 0.72, 0.14)]
	var k := 0
	for i in [498, 516, 522, 690, 697, 128, 134, 168]:
		var p := _spot(i, -1.0, WALL + 9.0)
		if not is_nan(_ground(p)) and _ground(p) < 1.0 and _free(p, 2.0):
			var c: Color = cols[k % 3]
			_place(func(m): Props.parasol(m, c), p, _rng.randf() * TAU, 3.0)
			k += 1

# ------------------------------------------------------------------ trees

func _build_trees() -> void:
	var defs := [[9.4, 1.6, 10, 1.0, 5.0], [12.2, 2.8, 11, 1.1, 5.6], [7.0, -1.0, 9, 0.85, 4.5]]
	var near: Array = []
	var far: Array = []
	for d in defs.size():
		var q: Array = defs[d]
		near.append(_save_mesh(Props.palm(q[0], q[1], q[2], q[3], q[4], true, _rng), "palm_%s" % "abc"[d]))
		far.append(_save_mesh(Props.palm(q[0], q[1], 6, q[3], q[4], false, _rng), "palm_%s_far" % "abc"[d]))
	var palms := {}                   # [variant, area] -> Array of [Transform3D, Color]
	var jungle := {}
	var count := 0
	# the hero palm beside the grid, then a loose avenue on both sides
	_palm(palms, _spot(-6, -1.0, WALL + 5.0), 1, 1.12, 0.0)
	for side in [-1.0, 1.0]:
		var i := 4 if side > 0.0 else 12
		while i < _n - 6:
			var p := _spot(i, side, WALL + _rng.randf_range(4.6, 9.0))
			if _palm(palms, p, _rng.randi() % 3, _rng.randf_range(0.85, 1.12)):
				count += 1
				if _rng.randf() < 0.4:       # small clusters look planted by nature
					_palm(palms, p + Vector2(_rng.randf_range(-5, 5), _rng.randf_range(-5, 5)), 2, _rng.randf_range(0.8, 1.0))
			i += _rng.randi_range(9, 19)
	# beaches, islets, hills
	var tries := 0
	while tries < 5200:
		tries += 1
		var p := Vector2(_rng.randf_range(-240, 470), _rng.randf_range(-200, 520))
		var y := _ground(p)
		if is_nan(y) or y < -0.5 or _t.dist_at(p) < WALL + 9.0:
			continue
		var hill := y > 5.0
		var chance := 0.13 if not hill else 0.5
		if _rng.randf() > chance:
			continue
		if hill and _rng.randf() < 0.62:
			if _free(p, 3.0) and _flat(p):
				_store(jungle, 0, p, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.45)), _v3(p, y - 0.2)), Color.WHITE)
				_taken.append(Vector3(p.x, p.y, 2.2))
		elif _palm(palms, p, _rng.randi() % 3, _rng.randf_range(0.8, 1.1)):
			count += 1
	# undergrowth on the hill terraces and lagoon banks
	for k in 900:
		var p := Vector2(_rng.randf_range(-210, 470), _rng.randf_range(-40, 440))
		var y := _ground(p)
		if is_nan(y) or y < -0.5 or _t.dist_at(p) < WALL + 6.5 or _t.dist_at(p) > 90.0 or not _free(p, 0.0):
			continue
		Props.plant(_batch(_flora, p), ["bush", "fern", "banana", "grass", "pink", "bush"][_rng.randi() % 6], _v3(p, y - 0.15), _rng.randf_range(0.9, 1.5), _rng.randf() * TAU, _rng.randf())
	var g := _group("Trees")
	_multi(g, palms, near, _mat["flora"], "Palm", 0.0, 210.0)
	_multi(g, palms, far, _mat["flora"], "PalmFar", 210.0, 1300.0)
	_multi(g, jungle, [_save_mesh(Props.jungle_tree(_rng), "jungle_tree")], _mat["voxel"], "Jungle", 0.0, 900.0)
	print("palms ", count)

func _palm(store: Dictionary, p: Vector2, kind: int, s: float, yaw := -1.0) -> bool:
	var y := _ground(p)
	if is_nan(y) or y < -1.2 or _t.dist_at(p) < WALL + 3.8 or not _free(p, 2.2):
		return false
	var tint: Color = [Color(1, 1, 1), Color(0.90, 1.0, 0.82), Color(1.06, 1.0, 0.80), Color(0.86, 0.94, 0.92)][_rng.randi() % 4]
	var a := yaw if yaw >= 0.0 else _rng.randf() * TAU
	if _t.dist_at(p) < WALL + 12.0 and yaw < 0.0:         # lean along the road, never over it
		var i := int(_t.prog[_t.cell_at(p)] * _n)
		var t := _tangent(posmod(i, _n))
		a = -atan2(t.y, t.x) + (PI if _rng.randf() < 0.5 else 0.0) + _rng.randf_range(-0.4, 0.4)
	_store(store, kind, p, Transform3D(Basis(Vector3.UP, a).scaled(Vector3(s, s * _rng.randf_range(0.92, 1.12), s)), _v3(p, y - 0.2)), tint)
	_taken.append(Vector3(p.x, p.y, 2.2))
	return true

# ------------------------------------------------------------------ far away

func _build_distance() -> void:
	var m := Vox.new()
	# [angle, distance, radius x, radius z, height]: gaps between them keep the horizon open
	var list := [[-12.0, 980.0, 150.0, 90.0, 62.0], [9.0, 1240.0, 260.0, 120.0, 150.0], [38.0, 900.0, 120.0, 90.0, 80.0], [66.0, 1150.0, 220.0, 130.0, 128.0],
		[104.0, 940.0, 170.0, 100.0, 96.0], [139.0, 1200.0, 250.0, 120.0, 140.0], [172.0, 900.0, 130.0, 100.0, 74.0], [203.0, 1100.0, 220.0, 120.0, 134.0],
		[238.0, 880.0, 110.0, 80.0, 56.0], [266.0, 1200.0, 260.0, 130.0, 152.0], [301.0, 930.0, 150.0, 90.0, 88.0], [328.0, 1180.0, 230.0, 120.0, 120.0]]
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.011
	const S := 15.0
	for l in list:
		var a := deg_to_rad(float(l[0]))
		var o := Vector2(100, 160) + Vector2(cos(a), sin(a)) * float(l[1])
		var rx := float(l[2])
		var rz := float(l[3])
		var basis := Basis(Vector3.UP, -a + PI * 0.5)
		m.xf = Transform3D(basis, _v3(o))
		var ni := int(rx / S)
		var nj := int(rz / S)
		var hh := {}
		for j in range(-nj - 1, nj + 2):
			for i in range(-ni - 1, ni + 2):
				var r := Vector2(i * S / rx, j * S / rz).length() + noise.get_noise_2d(i * S + o.x, j * S + o.y) * 0.45
				var v := -3.0
				if r < 1.0:
					v = 1.5
					if r < 0.86:
						var peak := (1.0 - r / 0.86)
						v = maxf(6.0, floorf(peak * (1.0 + 0.5 * noise.get_noise_2d(i * 40.0, j * 40.0)) * float(l[4]) / 9.0) * 9.0)
				hh[Vector2i(i, j)] = v
		for key: Vector2i in hh:
			var y: float = hh[key]
			if y < 0.0:
				continue
			var x0 := (key.x - 0.5) * S
			var z0 := (key.y - 0.5) * S
			var t := clampf(y / 130.0, 0.0, 1.0)
			var c := Color(0.30, 0.62, 0.22).lerp(Color(0.30, 0.52, 0.42), t)
			if y < 4.0:
				c = Color(0.95, 0.85, 0.6)
			elif (key.x * 7 + key.y * 13) % 5 == 0:
				c = c.darkened(0.12)
			c.a = Vox.PLAIN
			m.top(x0, z0, x0 + S, z0 + S, y, c)
			for s in [[Vector2i(1, 0), Vector3(x0 + S, 0, z0), Vector3(x0 + S, 0, z0 + S), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z0 + S), Vector3.LEFT],
					[Vector2i(0, 1), Vector3(x0, 0, z0 + S), Vector3(x0 + S, 0, z0 + S), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x0 + S, 0, z0), Vector3.FORWARD]]:
				var low := float(hh.get(key + s[0], -3.0))
				if low < y:
					var rock := Color(0.40, 0.47, 0.50, Vox.PLAIN) if y - low > 10.0 else c.darkened(0.18)
					rock.a = Vox.PLAIN
					m.wall(s[1], s[2], low, y, s[3], rock, rock.darkened(0.15))
	m.xf = Transform3D.IDENTITY
	_add(_root, _save_mesh(m.build(), "far_islands"), _mat["voxel"], "FarIslands")
	# clouds: one mesh of upright pixel sprites around the horizon
	var c := Vox.new()
	for k in 30:
		var low := k < 16
		var a := TAU * (k / 16.0 if low else k / 14.0) + _rng.randf_range(-0.12, 0.12)
		var d := 2100.0 if low else 1800.0
		var y := _rng.randf_range(60, 130) if low else _rng.randf_range(330, 640)
		var w := _rng.randf_range(480, 760) if low else _rng.randf_range(260, 460)
		var o := Vector3(cos(a) * d, y, sin(a) * d)
		var u := Vector3(-sin(a), 0, cos(a)) * w * 0.5
		var cell := _rng.randi() % 4
		var uv := Vector2((cell % 2) * 0.5, (cell / 2) * 0.5)
		var up := Vector3.UP * w * 0.5
		c.quad([o - u, o + u, o + u + up, o - u + up], Vector3(-cos(a), 0, -sin(a)), [Color.WHITE],
			[uv + Vector2(0.002, 0.498), uv + Vector2(0.498, 0.498), uv + Vector2(0.498, 0.002), uv + Vector2(0.002, 0.002)])
	var clouds := _add(_root, _save_mesh(c.build(), "clouds"), _mat["cloud"], "Clouds")
	clouds.position = Vector3(100, 0, 160)
	var quad := QuadMesh.new()
	quad.size = Vector2(330, 330)
	var sun := _add(_root, _save_mesh(quad, "sun"), _mat["sun"], "PixelSun")
	sun.position = Vector3(1500, 560, 520)

# ------------------------------------------------------------------ boats, birds, balloon

## Boats sail closed loops: centre, radii, model, size, speed (m/s), direction, start (0-1).
const BOATS := [
	[Vector2(28, -108), Vector2(105, 14), "orange", 1.3, 5.5, 1, 0.80],      # passes the start straight
	[Vector2(60, -228), Vector2(230, 10), "white", 1.5, 6.0, -1, 0.35],
	[Vector2(75, -285), Vector2(330, 25), "orange", 1.8, 7.0, 1, 0.60],
	[Vector2(40, -72), Vector2(110, 8), "speed", 1.15, 17.0, -1, 0.10],      # sports boat along the fence
	[Vector2(-272, 110), Vector2(14, 150), "white", 1.4, 5.5, 1, 0.20],
	[Vector2(20, 478), Vector2(90, 20), "orange", 1.35, 5.5, -1, 0.55],
	[Vector2(388, 345), Vector2(26, 60), "white", 1.2, 5.0, 1, 0.0],
]

func _build_movers() -> void:
	var g := _group("Movers")
	var hulls := {"orange": Props.sailboat(Color(1.0, 0.62, 0.22), Props.WHITE), "white": Props.sailboat(Props.WHITE, Color(0.97, 0.86, 0.66)), "speed": Props.speedboat()}
	var wakes := {"sail": Props.wake(1.5, 4.2, 20.0), "speed": Props.wake(1.1, 5.2, 30.0)}
	var foam := {"sail": _shader_mat("Wake.gdshader", {"speed": 5.0}, "mat_island_wake.tres"),
		"speed": _shader_mat("Wake.gdshader", {"speed": 15.0}, "mat_island_wake_fast.tres")}
	for k in BOATS.size():
		var b: Array = BOATS[k]
		_check_route(k, b[0], b[1])
		var fast: bool = b[2] == "speed"
		var boat := _group("Boat%d" % k, g)
		boat.scale = Vector3.ONE * float(b[3])
		boat.position = Vector3(b[0].x + b[1].x, Terrain.SEA, b[0].y)
		for q in [["centre", b[0]], ["radii", b[1]], ["speed", float(b[4]) * float(b[5])], ["start", b[6]], ["fast", fast]]:
			boat.set_meta(q[0], q[1])
		_add(boat, hulls[b[2]], _mat["voxel"], "Hull", 1100.0)
		var w := _add(boat, wakes["speed" if fast else "sail"], foam["speed" if fast else "sail"], "Wake", 520.0)
		w.position = Vector3(0, 0.16, 1.6 if fast else 2.4)
	# all gulls in one MultiMesh: one draw call, moved by TropicalAmbient.gd
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true             # without it the web renderer draws the birds black
	mm.use_custom_data = true
	mm.mesh = Props.bird()
	mm.instance_count = 22
	mm.custom_aabb = AABB(Vector3(-700, -50, -700), Vector3(1600, 250, 1600))
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))
		mm.set_instance_color(i, Color.WHITE)
	var gulls := MultiMeshInstance3D.new()
	gulls.name = "Gulls"
	gulls.multimesh = mm
	gulls.material_override = _mat["bird"]
	gulls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(gulls)
	# so the flocks can climb over the mountains instead of flying into them
	var hills: Array = []
	for h in Terrain.HILLS:
		hills.append(Vector4(h["c"].x, h["c"].y, maxf(h["r"].x, h["r"].y), float(h["h"][0])))
	g.set_meta("hills", hills)
	var balloon := _add(g, _save_mesh(Props.balloon(), "balloon"), _mat["voxel"], "Balloon")
	balloon.position = Vector3(190, 84, 118)
	balloon.scale = Vector3.ONE * 1.5

## Build-time check: no boat may ever touch land.
func _check_route(k: int, c: Vector2, r: Vector2) -> void:
	for i in 180:
		var a := TAU * i / 180.0
		var p := c + Vector2(cos(a) * r.x, sin(a) * r.y)
		for o in [Vector2.ZERO, Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]:
			if not is_nan(_ground(p + o)):
				push_error("Boat %d runs aground at %s" % [k, p])
				return

# ------------------------------------------------------------------ gantry

func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "StartGantry"
	g.set_script(load("res://Game/Scripts/Tropical/StartGantry.gd"))
	var m := Vox.new()
	Props.gantry(m)
	_add(g, _save_mesh(m.build(), "gantry"), _mat["voxel"], "Frame", 0.0, true)
	var l := Vox.new()
	Props.lamp(l)
	var lamp := _save_mesh(l.build(), "gantry_lamp") as Mesh
	for k in 5:
		var mi := _add(g, lamp, null, "Lamp%d" % (k + 1))
		mi.position = Vector3(0, 8.6, -4.8 + k * 2.4)
	_save_scene(g, OUT + "StartGantry.scn")
