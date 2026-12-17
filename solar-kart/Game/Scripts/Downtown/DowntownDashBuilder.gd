extends "res://Game/Scripts/Baking/TrackBaker.gd"

## Bakes Solar City (Downtown Dash) into ordinary scene files. Run it again after
## moving the track curve (nothing in the game calls this):
##
##   godot --path solar-kart -s res://Game/Scripts/Downtown/DowntownDashBuilder.gd
##
## (A window opens for a moment. Do not add --headless: tree positions would be lost.)
##
## Reads   Game/Scenes/DowntownTrack.tscn  (Track/TrackPath curve only)
## Writes  Game/Scenes/Downtown/SolarCity.scn, CityGantry.scn (meshes inside)
##         Game/Assets/enviroment/Downtown/City/Materials/*.tres, city_plan.res

const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")
const Props := preload("res://Game/Scripts/Downtown/CityProps.gd")

const CITY := "res://Game/Assets/enviroment/Downtown/City/"
const ISLAND := "res://Game/Assets/enviroment/Tropical/Island/"     # shared pixel textures and materials
const OUT := "res://Game/Scenes/Downtown/"
const FLOOR := -0.06

# the street plan: 1 pixel = 1 metre
const X0 := -470
const Z0 := -230
const W := 1070
const H := 930
const STREETS_X := [-420, -330, -180, -30, 122, 244, 340, 440, 545]
const STREETS_Z := [-200, -92, 72, 235, 420, 550, 660]
const LANE := 7                                                     # half width of a side street
const SHADE := Vector2(0.62, -0.72)                                 # where the sun throws shadows, per metre of height

const PAVING := Color(0.66, 0.67, 0.76, 1.0)                        # alpha = pattern: 1 slabs, .7 asphalt, .4 grass
const WALK := Color(0.71, 0.67, 0.71, 1.0)
const KERB := Color(0.86, 0.87, 0.92, 0.7)
const ASPHALT := Color(0.35, 0.37, 0.49, 0.7)
const LAWN := Color(0.36, 0.72, 0.24, 0.4)
const PATH := Color(0.80, 0.70, 0.60, 1.0)

const BRIDGES := [0.0915, 0.408, 0.664]                             # lap progress of the footbridges

var _facade := {}                      # area key -> VoxelMesh
var _screens := {}
var _signals := Vox.new()
var _water := Vox.new()
var _dist := PackedFloat32Array()      # metres to the centre line, 4 m grid
var _plan: Image
var _dark := PackedByteArray()         # 1 = in shadow
var _used: Array[Rect2] = []           # building plots already taken
var _lawns: Array[Rect2] = []
var _rail := PackedVector3Array()
var _count := 0

func _initialize() -> void:
	track_scene = "res://Game/Scenes/DowntownTrack.tscn"
	assets = CITY
	wall = 15.0
	sign_turn = 0.24
	area = 210.0                                # big batches: draw calls are what web players pay for
	many_area = 300.0
	prop_view = 400.0
	plant_view = 330.0
	_rng.seed = 20261216
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_read_line()
	_measure()
	_make_materials()
	_root = Node3D.new()
	_root.name = "SolarCity"
	_root.set_script(load("res://Game/Scripts/Downtown/CityAmbient.gd"))
	_plan = Image.create(W, H, false, Image.FORMAT_RGBA8)
	_plan.fill(PAVING)
	_dark.resize(W * H)
	_lay_rail()
	_build_signs()
	_build_bridges()
	_build_plaza()
	_build_landmarks()
	_build_blocks()
	_build_streets()
	_build_trackside()
	_build_parks()
	_flush_batches()
	var g := _group("Buildings")
	var k := 0
	for key in _facade:
		_add(g, _save_mesh(_facade[key].build(true), "buildings_%02d" % k), _mat["facade"], "Block%02d" % k)
		k += 1
	g = _group("Screens")
	k = 0
	for key in _screens:
		_add(g, _save_mesh(_screens[key].build(true), "screens_%02d" % k), _mat["screens"], "Screens%02d" % k, 560.0)
		k += 1
	_add(_root, _save_mesh(_signals.build(true), "signals"), _mat["signals"], "TrafficSignals", 420.0)
	_add(_root, _save_mesh(_water.build(true), "fountains"), _mat["water"], "FountainWater", 420.0)
	_finish_ground()
	_build_skyline()
	_build_clouds()
	_build_movers()
	_save_scene(_root, OUT + "SolarCity.scn")
	_build_gantry()
	print("Solar City baked: %d buildings." % _count)
	quit()

func _make_materials() -> void:
	_mat["voxel"] = load(ISLAND + "Materials/mat_island_voxel.tres")          # shared with the other maps
	_mat["sign"] = load(ISLAND + "Materials/mat_island_sign.tres")
	_mat["flora"] = _shader_mat("Flora.gdshader", {"atlas": _tex("flora"), "wind": 0.7}, "mat_city_flora.tres")
	_shader_mat("TrackSurface.gdshader", {"tex": _tex("sidewalk"), "v_fill": true}, "mat_track_sidewalk.tres")
	shaders = "res://Game/Shaders/Downtown/"
	_shader_mat("CityRoad.gdshader", {"tex": _tex("road")}, "mat_track_road.tres")
	_shader_mat("CitySky.gdshader", {}, "mat_city_sky.tres")
	_mat["facade"] = _shader_mat("Facade.gdshader", {}, "mat_city_facade.tres")
	_mat["screens"] = _shader_mat("Screens.gdshader", {"sheet": _tex("screens")}, "mat_city_screens.tres")
	_mat["signals"] = _shader_mat("Signals.gdshader", {}, "mat_city_signals.tres")
	_mat["water"] = _shader_mat("Fountain.gdshader", {}, "mat_city_fountain.tres")
	_mat["tree"] = _shader_mat("CityTree.gdshader", {"detail": load(ISLAND + "Textures/detail.png")}, "mat_city_tree.tres")
	var pad := StandardMaterial3D.new()                              # boost pads: same picture, readable in daylight
	pad.albedo_texture = load("res://Game/Assets/enviroment/Downtown/Textures/hazard.png")
	pad.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	pad.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ResourceSaver.save(pad, CITY + "Materials/mat_boost_pad.tres")
	var c := StandardMaterial3D.new()
	c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c.vertex_color_use_as_albedo = true
	c.vertex_color_is_srgb = true
	c.disable_fog = true
	ResourceSaver.save(c, CITY + "Materials/mat_city_cloud.tres")
	_mat["cloud"] = load(CITY + "Materials/mat_city_cloud.tres")

# ------------------------------------------------------------------ measuring

func _measure() -> void:
	var nx := W / 4 + 2
	var nz := H / 4 + 2
	_dist.resize(nx * nz)
	for j in nz:
		for i in nx:
			var p := Vector2(X0 + i * 4, Z0 + j * 4)
			var best := 1e9
			for k in range(0, _n, 2):
				best = minf(best, p.distance_squared_to(_line[k]))
			_dist[j * nx + i] = sqrt(best)

## Metres from p to the centre line of the track.
func _d(p: Vector2) -> float:
	var nx := W / 4 + 2
	var x := clampf((p.x - X0) / 4.0, 0.0, nx - 1.01)
	var z := clampf((p.y - Z0) / 4.0, 0.0, H / 4 + 0.99)
	var i := int(x)
	var j := int(z)
	var a := lerpf(_dist[j * nx + i], _dist[j * nx + i + 1], x - i)
	var b := lerpf(_dist[(j + 1) * nx + i], _dist[(j + 1) * nx + i + 1], x - i)
	return lerpf(a, b, z - j)

func _rect_dist(r: Rect2) -> float:
	var best := 1e9
	for j in 5:
		for i in 5:
			best = minf(best, _d(r.position + r.size * Vector2(i, j) * 0.25))
	return best

func _ground(_p: Vector2) -> float:
	return FLOOR

func _rail_dist(p: Vector2) -> float:
	var best := 1e9
	for k in range(0, _rail.size(), 2):
		best = minf(best, p.distance_to(Vector2(_rail[k].x, _rail[k].z)))
	return best

func _clear(r: Rect2, gap := 0.0) -> bool:
	for u in _used:
		if u.grow(gap).intersects(r):
			return false
	return true

func _near_road(p: Vector2) -> int:
	var best := 0
	for k in _n:
		if p.distance_squared_to(_line[k]) < p.distance_squared_to(_line[best]):
			best = k
	return best

# ------------------------------------------------------------------ painting the plan

func _paint(r: Rect2, c: Color) -> void:
	_plan.fill_rect(Rect2i(Vector2i(r.position.round()) - Vector2i(X0, Z0), Vector2i(r.size.round())).intersection(Rect2i(0, 0, W, H)), c)

## Marks the ground shadow of a box. Long shadows are cut short so the city stays bright.
func _shadow(r: Rect2, height: float) -> void:
	var reach := minf(height, 20.0)
	var s := 0.0
	while s <= reach:
		var o := r.position + SHADE * s
		var q := Rect2i(Vector2i(o.round()) - Vector2i(X0, Z0), Vector2i(r.size.round())).intersection(Rect2i(0, 0, W, H))
		for z in range(q.position.y, q.end.y):
			for x in range(q.position.x, q.end.x):
				_dark[z * W + x] = 1
		s += 2.0

func _finish_ground() -> void:
	for z in H:
		for x in W:
			var p := Vector2(X0 + x + 0.5, Z0 + z + 0.5)
			var d := _d(p)
			var c := _plan.get_pixel(x, z)
			if d < 22.0:
				c = WALK
			elif d < 23.0:
				c = KERB
			if _dark[z * W + x] == 1 and d > 14.0:
				c = Color(c.r * 0.62, c.g * 0.68, c.b * 0.80, c.a)
			_plan.set_pixel(x, z, c)
	_plan.generate_mipmaps()
	var tex := ImageTexture.create_from_image(_plan)
	ResourceSaver.save(tex, CITY + "Textures/city_plan.res", ResourceSaver.FLAG_COMPRESS)
	_mat["ground"] = _shader_mat("CityGround.gdshader", {"plan": load(CITY + "Textures/city_plan.res"), "detail": _tex("ground"), "area": Vector4(X0, Z0, W, H)}, "mat_city_ground.tres")
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	var f := _add(_root, _save_mesh(plane, "city_floor"), _mat["ground"], "CityFloor")
	f.position = Vector3(65, FLOOR, 235)

# ------------------------------------------------------------------ railway

func _lay_rail() -> void:
	# in from the west beside the start straight, round the north-east corner, out to the south
	var pts := PackedVector2Array()
	var corner := Vector2(410, 14)
	pts.append(Vector2(-900, -46))
	pts.append(Vector2(410, -46))
	for k in range(1, 16):
		var a := -PI * 0.5 + PI * 0.5 * k / 15.0
		pts.append(corner + Vector2(cos(a), sin(a)) * 60.0)
	pts.append(Vector2(470, 1100))
	var carry := 0.0
	for k in pts.size() - 1:
		var l := pts[k].distance_to(pts[k + 1])
		while carry <= l:
			var p := pts[k].lerp(pts[k + 1], carry / l)
			_rail.append(Vector3(p.x, Props.DECK, p.y))
			carry += 4.0
		carry -= l

func _build_movers() -> void:
	var parts := {}
	var k := 0
	while k < _rail.size() - 4:
		var a := _rail[k]
		var bend := absf((_rail[k + 1] - a).signed_angle_to(_rail[mini(k + 5, _rail.size() - 1)] - _rail[k + 4], Vector3.UP)) > 0.02
		var step := 1 if bend else 4
		var b := _rail[k + step]
		var key := floori(a.x / 260.0) * 100 + floori(a.z / 260.0)
		if not parts.has(key):
			parts[key] = Vox.new()
		Props.viaduct(parts[key], a, b, (not bend and (k / 4) % 2 == 0) or (bend and k % 8 == 0))
		k += step
	var g := _group("Railway")
	k = 0
	for key in parts:
		_add(g, _save_mesh(parts[key].build(), "viaduct_%02d" % k), _mat["voxel"], "Viaduct%02d" % k)
		k += 1
	g = _group("Movers")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _save_mesh(Props.carriage(), "carriage")
	mm.instance_count = 10
	mm.custom_aabb = AABB(Vector3(-950, 0, -120), Vector3(1500, 30, 1300))
	for i in 10:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
		mm.set_instance_color(i, Color.WHITE)
	var t := MultiMeshInstance3D.new()
	t.name = "Trains"
	t.multimesh = mm
	t.material_override = _mat["voxel"]
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.set_meta("rail", _rail)
	t.set_meta("start", 850.0)
	g.add_child(t)
	var m := Vox.new()
	var s := Vox.new()
	Props.airship(m, s)
	var ship := _group("Airship", g)
	ship.position = Vector3(200, 62, -4)
	ship.scale = Vector3.ONE * 1.25
	_add(ship, _save_mesh(m.build(), "airship"), _mat["voxel"], "Hull")
	_add(ship, _save_mesh(s.build(true), "airship_name"), _mat["screens"], "Name")

# ------------------------------------------------------------------ buildings

func _tower(r: Rect2, h: float, near: bool) -> void:
	var c := r.get_center()
	var m := _batch(_facade, c)
	m.xf = Transform3D(Basis.IDENTITY, _v3(c, FLOOR))
	Props.building(m, r.size.x, r.size.y, h, float(_count % 97) + 1.0, near, _rng)
	m.xf = Transform3D.IDENTITY
	_shadow(r, h)
	_used.append(r)
	_count += 1

func _landmark(p: Vector2, size: Vector2, h: float, model: Callable) -> void:
	var m := _batch(_facade, p)
	m.xf = Transform3D(Basis.IDENTITY, _v3(p, FLOOR))
	model.call(m)
	m.xf = Transform3D.IDENTITY
	var r := Rect2(p - size * 0.5, size)
	_shadow(r, h)
	_used.append(r)
	_count += 1

func _build_landmarks() -> void:
	_landmark(Vector2(374, 112), Vector2(46, 46), 200.0, func(m): Props.spire(m, 11.0))
	_landmark(Vector2(183, -146), Vector2(54, 24), 112.0, func(m): Props.twins(m, 112.0, 23.0))
	_landmark(Vector2(-96, 112), Vector2(34, 30), 84.0, func(m): Props.sun_tower(m, 31.0))

func _build_blocks() -> void:
	for bz in STREETS_Z.size() - 1:
		for bx in STREETS_X.size() - 1:
			var x0: int = STREETS_X[bx] + LANE + 4
			var x1: int = STREETS_X[bx + 1] - LANE - 4
			var z0: int = STREETS_Z[bz] + LANE + 4
			var z1: int = STREETS_Z[bz + 1] - LANE - 4
			var nx := maxi(1, roundi((x1 - x0) / 27.0))
			var nz := maxi(1, roundi((z1 - z0) / 27.0))
			var lot := Vector2(float(x1 - x0) / nx, float(z1 - z0) / nz)
			for j in nz:
				for i in nx:
					_fill_lot(Rect2(Vector2(x0, z0) + lot * Vector2(i, j), lot))

func _fill_lot(lot: Rect2) -> void:
	var size := Vector2(floorf((lot.size.x - _rng.randf_range(1.5, 4.0)) / 3.0) * 3.0, floorf((lot.size.y - _rng.randf_range(1.5, 4.0)) / 3.0) * 3.0)
	var r := Rect2(lot.get_center() - size * 0.5, size)
	if not _clear(r, 3.0):
		return
	var d := _rect_dist(r)
	if d > 165.0:
		return
	var c := r.get_center()
	if d < 29.0 or _rail_dist(c) < 21.0:
		# too close to the race or under the trains: try half a plot, otherwise it is a park
		for half in [Rect2(r.position, Vector2(r.size.x, 12)), Rect2(r.position + Vector2(0, r.size.y - 12), Vector2(r.size.x, 12)), Rect2(r.position, Vector2(12, r.size.y)), Rect2(r.position + Vector2(r.size.x - 12, 0), Vector2(12, r.size.y))]:
			if _rect_dist(half) > 30.0 and _rail_dist(half.get_center()) > 19.0 and _clear(half, 3.0) and _rng.randf() < 0.45:
				_dress(half, snappedf(_rng.randf_range(10.5, 21.0), 3.5), 31.0)
				return
		_lawns.append(lot.grow(-1.0))
		return
	if d < 62.0 and _rng.randf() < 0.10:                             # a pocket park now and then
		_lawns.append(lot.grow(-1.0))
		return
	var h := 0.0
	if d < 46.0:
		h = _rng.randf_range(14.0, 38.0) if _rng.randf() < 0.8 else _rng.randf_range(42.0, 63.0)
	elif d < 92.0:
		h = _rng.randf_range(28.0, 72.0)
	else:
		h = _rng.randf_range(45.0, 122.0)
	_dress(r, snappedf(h, 3.5), d)

## A building plus, when it is close to the track, its signs and screens.
func _dress(r: Rect2, h: float, d: float) -> void:
	_tower(r, h, d < 80.0)
	if d > 74.0:
		return
	var c := r.get_center()
	var i := _near_road(c)
	var to := _line[i] - c
	var n := Vector2(signf(to.x), 0) if absf(to.x) / r.size.x > absf(to.y) / r.size.y else Vector2(0, signf(to.y))
	var along := Vector2(-n.y, n.x)
	var deep := absf(n.x) * r.size.x * 0.5 + absf(n.y) * r.size.y * 0.5
	var wide := absf(along.x) * r.size.x + absf(along.y) * r.size.y
	var face := Basis(Vector3.UP, atan2(n.x, n.y))
	var s := _batch(_screens, c)
	var m := _batch(_solid, c)
	var roll := _rng.randf()
	if roll < 0.34 and h > 17.0 and wide > 14.0:                     # screen on the wall
		var w := minf(wide - 4.0, 18.0)
		var y := clampf(h * 0.55, 10.0, 24.0)
		var o := _v3(c + n * (deep + 0.75), y)
		m.xf = Transform3D(face, _v3(c + n * (deep + 0.35), y))
		m.box(Vector3.ZERO, Vector3(w + 0.8, w * 0.5 + 0.8, 0.7), Props.STEEL, Vox.PLAIN, true)
		m.xf = Transform3D.IDENTITY
		Props.screen(s, o, face, w, w * 0.5, _rng.randi() % 8, [1, 1, 3, 4][_rng.randi() % 4])
	elif roll < 0.60 and h < 40.0 and wide > 14.0:                   # billboard on the roof
		var t := _tangent(i)
		var f := (n * 0.75 - t * 0.65).normalized()
		Props.board(m, s, _v3(c, h + 0.4), atan2(f.x, f.y), minf(wide - 5.0, 15.0), _rng.randi() % 8, [1, 3, 4][_rng.randi() % 3])
	if _rng.randf() < 0.75 and h > 17.0:                             # neon blades at the corners
		for e in ([-1.0, 1.0] if _rng.randf() < 0.4 else [1.0 if _rng.randf() < 0.5 else -1.0]):
			var o := _v3(c + along * float(e) * (wide * 0.5 - 1.6) + n * (deep + 1.7), clampf(h * 0.5, 9.0, 15.0))
			var b := Basis(Vector3.UP, atan2(along.x, along.y))
			m.xf = Transform3D(b, o)
			m.box(Vector3.ZERO, Vector3(2.9, 8.3, 0.4), Props.STEEL, Vox.PLAIN, true)
			m.xf = Transform3D.IDENTITY
			var kind := _rng.randi() % 8
			for q in [0.0, PI]:
				var bb := b * Basis(Vector3.UP, q)
				Props.plate(s, o + bb * Vector3(0, 0, 0.23), bb, 2.6, 7.8, kind, _rng.randf_range(0.1, 1.0))

# ------------------------------------------------------------------ the start plaza

func _build_plaza() -> void:
	# fountain square beside the grid
	var sq := Rect2(-17, 22, 35, 32)
	_used.append(sq)
	_paint(sq, PATH)
	_paint(sq.grow(-2.0), PAVING)
	_fountain(Vector2(1, 39))
	for q in [Vector2(-12, 28), Vector2(13, 28), Vector2(-12, 50), Vector2(13, 50)]:
		_place(Props.bench, q, _rng.randi() % 2 * PI, 2.5)
	# the billboard house that greets the grid
	var r := Rect2(21, 30, 24, 18)
	var c := r.get_center()
	var m := _batch(_facade, c)
	m.xf = Transform3D(Basis.IDENTITY, _v3(c, FLOOR))
	Props.block(m, Vector3.ZERO, 24, 18, 21, Color(0.94, 0.88, 0.86), Props.TALL, 41.0, true)
	m.xf = Transform3D.IDENTITY
	_shadow(r, 21.0)
	_used.append(r)
	_count += 1
	var f := Basis(Vector3.UP, -PI * 0.5)
	var b := _batch(_solid, c)
	b.xf = Transform3D(f, _v3(Vector2(20.5, c.y), 15.0))
	b.box(Vector3.ZERO, Vector3(18.0, 9.4, 0.9), Props.STEEL, Vox.PLAIN, true)
	b.box(Vector3(0, 4.9, 0.2), Vector3(18.6, 0.5, 1.2), Props.CYAN)
	b.xf = Transform3D.IDENTITY
	Props.screen(_batch(_screens, c), _v3(Vector2(19.98, c.y), 15.0), f, 17.2, 8.6, 0, 1)
	# a small timber shelter and trees across the road
	_place(Props.shelter, Vector2(2, -26.5), 0.0, 4.0)
	_place(Props.bench, Vector2(13, -26.5), 0.0, 2.5)

func _fountain(p: Vector2) -> void:
	_place(func(m): _water.xf = m.xf; Props.fountain(m, _water); _water.xf = Transform3D.IDENTITY, p, 0.0, 10.0)
	_shadow(Rect2(p - Vector2(2, 2), Vector2(4, 4)), 6.0)

func _build_bridges() -> void:
	var m := Vox.new()
	var s := Vox.new()
	for u in BRIDGES:
		var i := int(float(u) * _n)
		var r := _right(i)
		m.xf = Transform3D(Basis(Vector3.UP, atan2(r.x, r.y)), _v3(_line[i], FLOOR))
		Props.footbridge(m, 37.6)
		for side in [-1.0, 1.0]:
			var f := _spot(i, side, 18.8)
			_taken.append(Vector3(f.x, f.y, 4.5))
			# adverts on both faces of the bridge, over the middle of the road
			var dir := _tangent(i) * float(side)
			var b := Basis(Vector3.UP, atan2(dir.x, dir.y))
			m.box(Vector3(0, 13.5, 0), Vector3(5.5, 4.3, 8.3), Props.STEEL, Vox.PLAIN, true)
			Props.screen(s, _v3(_line[i], 13.45) + b * Vector3(0, 0, 2.82), b, 7.8, 3.9, 4 if side < 0.0 else 0, 4 if side < 0.0 else 1)
	_add(_root, _save_mesh(m.build(), "footbridges"), _mat["voxel"], "Footbridges", 0.0, true)
	_add(_root, _save_mesh(s.build(true), "bridge_screens"), _mat["screens"], "BridgeScreens", 600.0)

# ------------------------------------------------------------------ side streets

func _build_streets() -> void:
	for r in _lawns:
		_paint(r, LAWN)
	for x in STREETS_X:
		_paint(Rect2(x - LANE - 1, Z0, LANE * 2 + 2, H), KERB)
	for z in STREETS_Z:
		_paint(Rect2(X0, z - LANE - 1, W, LANE * 2 + 2), KERB)
	for x in STREETS_X:
		_paint(Rect2(x - LANE, Z0, LANE * 2, H), ASPHALT)
	for z in STREETS_Z:
		_paint(Rect2(X0, z - LANE, W, LANE * 2), ASPHALT)
	var line := Color(0.98, 0.86, 0.30, 0.7)
	for x in STREETS_X:
		for z in range(Z0, Z0 + H, 8):
			_paint(Rect2(x, z, 1, 4), line)
	for z in STREETS_Z:
		for x in range(X0, X0 + W, 8):
			_paint(Rect2(x, z, 4, 1), line)
	for r in _used:                                                  # plots that stand on a street win
		if r.size.x < 40.0 or r.size.y < 40.0:
			continue
		_paint(r.grow(4.0), PAVING)
	var cars := {}
	var car_meshes := []
	for k in 3:
		car_meshes.append(_save_mesh(Props.car(k), "car_%d" % k))
	for x in STREETS_X:
		for z in STREETS_Z:
			var c := Vector2(x, z)
			_paint(Rect2(x - LANE, z - LANE, LANE * 2, LANE * 2), ASPHALT)
			for q in range(-LANE + 1, LANE, 2):                      # zebra crossings
				for o in [-LANE - 3, LANE + 1]:
					_paint(Rect2(x + q, z + o, 1, 3), KERB)
					_paint(Rect2(x + o, z + q, 3, 1), KERB)
			if _d(c) > 190.0:
				continue
			var phase := _rng.randf()
			for k in 4:
				var a := PI * 0.5 * k
				var o := Vector2(cos(a), sin(a)) * (LANE + 1.6) + Vector2(-sin(a), cos(a)) * (LANE + 1.6)
				if _d(c + o) > wall + 3.0 and _free(c + o, 1.0):
					var yaw := atan2(cos(a), sin(a))
					Props.traffic_light(_batch(_solid, c + o), _signals, _v3(c + o, FLOOR), yaw, phase + 0.5 * (k % 2))
					_taken.append(Vector3(c.x + o.x, c.y + o.y, 1.5))
	for k in 260:                                                    # parked and waiting cars
		var up := _rng.randf() < 0.5
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := Vector2(float(STREETS_X[_rng.randi() % STREETS_X.size()]) + side * 3.6, _rng.randf_range(Z0, Z0 + H)) if up else Vector2(_rng.randf_range(X0, X0 + W), float(STREETS_Z[_rng.randi() % STREETS_Z.size()]) + side * 3.6)
		if _d(p) < wall + 8.0 or _d(p) > 120.0 or not _free(p, 3.2) or not _clear(Rect2(p - Vector2(3, 3), Vector2(6, 6))):
			continue
		var yaw := (0.0 if side > 0.0 else PI) if up else (-PI * 0.5 if side < 0.0 else PI * 0.5)
		_store(cars, _rng.randi() % 3, p, Transform3D(Basis(Vector3.UP, yaw), _v3(p, FLOOR)), Color.WHITE)
		_shadow(Rect2(p - (Vector2(1, 2) if up else Vector2(2, 1)), Vector2(2, 4) if up else Vector2(4, 2)), 2.0)
		_taken.append(Vector3(p.x, p.y, 3.0))
	_multi(_group("Cars"), cars, car_meshes, _mat["voxel"], "Cars", 0.0, 330.0)

# ------------------------------------------------------------------ trackside

func _build_trackside() -> void:
	var r_post := 1.2
	# flags in pairs: close together by the grid, wider apart round the lap
	var spots := [-16, 8, 21, 36, 53, 72, 91]
	var i := 150
	while i < _n - 30:
		spots.append(i)
		i += 38
	for b in spots.size():
		for side in [-1.0, 1.0]:
			var k: int = spots[b]
			var p := _spot(k, side, wall + 2.4)
			var f := -_tangent(posmod(k, _n))
			if _free(p, 1.6) and _d(p) > wall + 1.6:
				Shared.banner(_batch(_solid, p), _batch(_flora, p), _v3(p, FLOOR), atan2(f.x, f.y) + (PI if side > 0.0 else 0.0) * 0.0, b % 2 == 1, _rng.randf())
				_taken.append(Vector3(p.x, p.y, 2.0))
	for side in [-1.0, 1.0]:                                         # lamps
		i = 2
		while i < _n:
			var p := _spot(i, side, wall + 3.2)
			if _free(p, r_post) and _d(p) > wall + 2.4:
				var t := _tangent(i)
				_place(Props.lamp_post, p, atan2(t.x, t.y), 1.2)
			i += 15
	# road signs, all facing the karts
	for q in [[30, 1.0, 9], [47, -1.0, 8], [84, 1.0, 10], [176, -1.0, 10], [262, 1.0, 8], [330, 1.0, 9], [402, -1.0, 11], [520, 1.0, 10], [590, -1.0, 11], [642, 1.0, 8], [742, 1.0, 10], [838, -1.0, 9], [962, 1.0, 10], [1084, -1.0, 8]]:
		var p := _spot(q[0], q[1], wall + 2.2)
		if not _free(p, 1.0):
			continue
		var f := -_tangent(q[0])
		var b := Basis(Vector3.UP, atan2(f.x, f.y))
		var m := _batch(_solid, p)
		m.xf = Transform3D(b, _v3(p, FLOOR))
		m.box(Vector3(0, 1.9, -0.1), Vector3(0.22, 3.8, 0.22), Props.GREY)
		m.box(Vector3(0, 4.1, 0), Vector3(2.1, 2.1, 0.14), Props.STEEL, Vox.PLAIN, true)
		m.xf = Transform3D.IDENTITY
		Props.plate(_batch(_screens, p), _v3(p, FLOOR) + b * Vector3(0, 4.1, 0.1), b, 1.9, 1.9, q[2])
		_taken.append(Vector3(p.x, p.y, 1.5))
	# planters and hedges between the lamps
	var mixes := [["pink", "bush", "daisy"], ["gold", "bush", "red"], ["violet", "daisy", "bush"], ["hedge", "hedge"], ["red", "bush", "gold"]]
	for side in [-1.0, 1.0]:
		i = 7
		while i < _n:
			var p := _spot(i, side, wall + 3.1)
			var long := _rng.randf_range(4.5, 8.0)
			if _free(p, long * 0.5) and _d(p) > wall + 2.6 and absf(_turn(i)) < 0.1:
				var t := _tangent(i)
				Props.planter(_batch(_solid, p), _batch(_flora, p), _v3(p, FLOOR), atan2(-t.y, t.x), long, mixes[_rng.randi() % mixes.size()], _rng)
				_taken.append(Vector3(p.x, p.y, long * 0.5))
			i += _rng.randi_range(7, 13)

# ------------------------------------------------------------------ parks and trees

func _build_parks() -> void:
	var store := {}
	var kinds: Array = []
	for k in 4:
		kinds.append(_save_mesh(Props.tree(k), "tree_%d" % k))
	_tree(store, Vector2(-7, -27.0), 0, 0.95)
	_tree(store, Vector2(21, -26.5), 3, 1.0)
	_tree(store, Vector2(-11, 23.5), 0, 1.0)
	_tree(store, Vector2(14, 23.5), 0, 1.0)
	for side in [-1.0, 1.0]:                                         # the avenue
		var i := 14
		while i < _n - 24:                                           # the grid keeps an open view of the railway
			_tree(store, _spot(i, side, wall + 6.3 + _rng.randf_range(-0.4, 0.8)), [0, 0, 0, 1, 3][_rng.randi() % 5], _rng.randf_range(0.85, 1.1))
			i += _rng.randi_range(8, 13)
	var parks := 0
	for r in _lawns:
		var c := r.get_center()
		if _d(c) > 95.0 or _d(c) < 24.0:
			continue
		parks += 1
		# a fountain in two of the larger parks, away from the rails
		if parks in [9, 26] and _d(c) > 34.0 and _rail_dist(c) > 30.0 and _free(c, 8.0):
			_paint(Rect2(c - Vector2(11, 11), Vector2(22, 22)), PATH)
			_fountain(c)
		if r.size.x > 14.0 and r.size.y > 14.0 and _rng.randf() < 0.6:          # a path straight through
			if _rng.randf() < 0.5:
				_paint(Rect2(c.x - 1.5, r.position.y, 3, r.size.y), PATH)
			else:
				_paint(Rect2(r.position.x, c.y - 1.5, r.size.x, 3), PATH)
		for q in 7:
			var p := r.position + r.size * Vector2(_rng.randf_range(0.1, 0.9), _rng.randf_range(0.1, 0.9))
			_tree(store, p, [2, 0, 2, 1, 3][_rng.randi() % 5], _rng.randf_range(0.85, 1.2))
		for q in 10:
			var p := r.position + r.size * Vector2(_rng.randf_range(0.04, 0.96), _rng.randf_range(0.04, 0.96))
			if _d(p) > wall + 8.5 and _free(p, 0.4):
				Shared.cutout(_batch(_flora, p), Props.PLANTS[["bush", "pink", "gold", "daisy", "grass", "violet", "grass"][_rng.randi() % 7]], _v3(p, FLOOR - 0.05), _rng.randf_range(0.6, 0.95), _rng.randf() * TAU, _rng.randf())
		if _rng.randf() < 0.7:
			var p := r.position + r.size * Vector2(_rng.randf_range(0.25, 0.75), _rng.randf_range(0.25, 0.75))
			if _d(p) > wall + 9.0 and _free(p, 2.4):
				_place(Props.bench, p, _yaw_to_road(p), 2.4)
	_multi(_group("Trees"), store, kinds, _mat["tree"], "Trees", 0.0, 460.0)

func _yaw_to_road(p: Vector2) -> float:
	var q := _line[_near_road(p)]
	return atan2(q.x - p.x, q.y - p.y)

func _tree(store: Dictionary, p: Vector2, kind: int, s: float) -> void:
	var reach: float = [2.9, 1.8, 4.4, 2.6][kind] * s
	if _d(p) < wall + 2.2 + reach or not _free(p, 1.9) or _rail_dist(p) < 6.0 + reach:
		return                                                       # crowns never hang over the barrier
	if not _clear(Rect2(p - Vector2(1, 1) * reach * 0.8, Vector2(2, 2) * reach * 0.8)) and not Rect2(-17, 22, 35, 32).has_point(p):
		return
	for x in STREETS_X:
		if absf(p.x - x) < LANE + 1.5 and _d(p) > 22.0:
			return
	for z in STREETS_Z:
		if absf(p.y - z) < LANE + 1.5 and _d(p) > 22.0:
			return
	var tint: Color = [Color(1, 1, 1), Color(0.90, 1.0, 0.88), Color(1.12, 1.05, 0.80)][_rng.randi() % 3] if kind != 3 else Color.WHITE
	_store(store, kind, p, Transform3D(Basis(Vector3.UP, PI * 0.5 * (_rng.randi() % 4)).scaled(Vector3(s, s * _rng.randf_range(0.92, 1.12), s)), _v3(p, FLOOR)), tint)
	_shadow(Rect2(p - Vector2(1, 1) * reach * 0.8, Vector2(2, 2) * reach * 0.8), 5.0 * s)
	_taken.append(Vector3(p.x, p.y, 2.0))

# ------------------------------------------------------------------ far away

func _build_skyline() -> void:
	# three rows of simple towers behind the real blocks; haze does the rest
	var quarters := {}
	for row in [[54, 560.0, 70.0, 45.0, 120.0], [46, 720.0, 90.0, 70.0, 190.0], [40, 930.0, 110.0, 110.0, 260.0]]:
		for k in int(row[0]):
			var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / float(row[0])
			var p := Vector2(65, 235) + Vector2(cos(a) * 1.1, sin(a)) * (float(row[1]) + _rng.randf_range(-0.5, 0.5) * float(row[2]))
			if _rail_dist(p) < 45.0:
				continue
			var key := int(a / TAU * 8.0 + 8.0) % 8
			if not quarters.has(key):
				quarters[key] = Vox.new()
			var m: RefCounted = quarters[key]
			m.xf = Transform3D(Basis(Vector3.UP, snappedf(-a, PI * 0.5) + _rng.randf_range(-0.2, 0.2)), _v3(p, FLOOR))
			var w := snappedf(_rng.randf_range(27.0, 54.0), 3.0)
			var d := snappedf(_rng.randf_range(27.0, 48.0), 3.0)
			var h := snappedf(lerpf(row[3], row[4], pow(_rng.randf(), 1.5)), 7.0)
			var paint: Color = [Color(0.42, 0.58, 0.92), Color(0.34, 0.48, 0.86), Color(0.54, 0.52, 0.92), Color(0.62, 0.78, 0.98), Color(0.46, 0.66, 0.94)][_rng.randi() % 5]
			var style: float = [Props.PUNCHED, Props.RIBBON, Props.TALL, Props.FINS][_rng.randi() % 4]
			var num := float(_rng.randi() % 90)
			match _rng.randi() % 4:
				0:
					Props.block(m, Vector3.ZERO, w, d, h, paint, style, num)
				1:
					Props.block(m, Vector3.ZERO, w, d, snappedf(h * 0.6, 7.0), paint, style, num)
					Props.block(m, Vector3(0, snappedf(h * 0.6, 7.0), 0), w - 12.0, d - 12.0, snappedf(h * 0.4, 7.0), paint, style, num)
					Props.slab(m, Vector3(0, h + 12.0, 0), Vector3(2.4, 24.0, 2.4), paint.lightened(0.4))
				2:
					Props.block(m, Vector3(-w * 0.25, 0, 0), snappedf(w * 0.5, 3.0), d, h, paint, style, num)
					Props.block(m, Vector3(w * 0.25, 0, 0), snappedf(w * 0.5, 3.0), d, snappedf(h * 0.7, 7.0), paint.darkened(0.1), style, num)
				3:
					Props.block(m, Vector3.ZERO, w, d, h, paint, style, num)
					Props.slab(m, Vector3(0, h + 5.0, 0), Vector3(w * 0.5, 9.0, d * 0.5), paint.lightened(0.2))
			m.xf = Transform3D.IDENTITY
	var g := _group("Skyline")
	for key in quarters:
		_add(g, _save_mesh(quarters[key].build(true), "skyline_%d" % key), _mat["facade"], "Skyline%d" % key)

func _build_clouds() -> void:
	var g := _group("Clouds")
	g.position = Vector3(65, 0, 235)
	for q in [[11, 2100.0, 520.0, 900.0, 34.0], [9, 1500.0, 330.0, 620.0, 22.0]]:
		var m := Vox.new()
		for k in int(q[0]):
			var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / float(q[0])
			var at := Vector3(cos(a) * float(q[1]), _rng.randf_range(q[2], q[3]), sin(a) * float(q[1]))
			var u := float(q[4])
			m.xf = Transform3D(Basis(Vector3.UP, -a + PI * 0.5), at)
			var n := _rng.randi_range(4, 7)                          # a row of blocks, tallest in the middle
			for x in n:
				var mid := 1.0 - absf((x + 0.5) / n - 0.5) * 2.0
				var hh := u * (0.7 + mid * _rng.randf_range(0.9, 1.9))
				var ox := (x - n * 0.5 + 0.5) * u * 1.25
				m.box(Vector3(ox, hh * 0.5, _rng.randf_range(-0.2, 0.2) * u), Vector3(u * 1.3, hh, u * _rng.randf_range(1.2, 2.0)), Color(0.98, 0.99, 1.0), Vox.PLAIN, true)
			m.box(Vector3(0, u * 0.12, u * 0.1), Vector3(u * 1.25 * (n + 1), u * 0.5, u * 1.5), Color(0.84, 0.91, 1.0), Vox.PLAIN, true)
		m.xf = Transform3D.IDENTITY
		_add(g, _save_mesh(m.build(), "clouds_%d" % g.get_child_count()), _mat["cloud"], "Ring%d" % g.get_child_count())

# ------------------------------------------------------------------ gantry

func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "CityGantry"
	g.set_script(load("res://Game/Scripts/Tropical/StartGantry.gd"))          # same countdown lights
	var m := Vox.new()
	var s := Vox.new()
	Props.gantry(m, s, 16.15)
	_add(g, _save_mesh(m.build(), "gantry"), _mat["voxel"], "Frame", 0.0, true)
	_add(g, _save_mesh(s.build(true), "gantry_name"), _mat["screens"], "Name")
	var l := Vox.new()
	load("res://Game/Scripts/Canyon/CanyonProps.gd").lamp(l)                  # same round lamps as Sunset Canyon
	var lamp := _save_mesh(l.build(), "gantry_lamp") as Mesh
	for k in 5:
		var mi := _add(g, lamp, null, "Lamp%d" % (k + 1))
		mi.position = Vector3(0, 8.7, -4.4 + k * 2.2)
	_save_scene(g, OUT + "CityGantry.scn")
