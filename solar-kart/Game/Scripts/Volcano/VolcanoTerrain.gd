extends "res://Game/Scripts/Tropical/TropicalRingTerrain.gd"

## Ember Island: black rock, mesas, lava lakes, rivers between the hairpins and
## causeways where the road crosses the lava. Same block grid as the other maps;
## NAN blocks are lava here instead of sea. Build tool only.

const LAVA := -0.6                                    # height of the lava surface

## Lava lakes: centre, radii.
const LAKES := [
	[Vector2(40, -58), Vector2(104, 44)], [Vector2(-176, -70), Vector2(54, 40)], [Vector2(262, -52), Vector2(62, 36)], [Vector2(424, -52), Vector2(58, 38)],      # infield
	[Vector2(24, 58), Vector2(104, 44)], [Vector2(-176, 62), Vector2(70, 44)], [Vector2(92, 176), Vector2(34, 60)],                                                # right of the start
	[Vector2(588, 40), Vector2(40, 74)], [Vector2(590, -96), Vector2(40, 40)], [Vector2(578, 196), Vector2(36, 46)],                                              # foot of the volcano
	[Vector2(140, -238), Vector2(52, 30)], [Vector2(-60, -226), Vector2(50, 30)], [Vector2(310, -222), Vector2(46, 28)], [Vector2(-334, -90), Vector2(42, 60)],  # north and west coast
]
## Rivers: half width, then the points they run through.
const RIVERS := [
	[7.0, Vector2(185, 206), Vector2(184, 120), Vector2(188, 60), Vector2(204, 10), Vector2(232, -30)],
	[7.5, Vector2(255, 84), Vector2(256, 170), Vector2(252, 260), Vector2(240, 340)],
	[7.0, Vector2(325, 206), Vector2(327, 120), Vector2(324, 60), Vector2(330, 10), Vector2(380, -36)],
	[7.5, Vector2(395, 84), Vector2(394, 170), Vector2(398, 260), Vector2(410, 340)],
	[7.0, Vector2(476, 204), Vector2(474, 110), Vector2(470, 40), Vector2(450, -30)],
	[8.0, Vector2(110, 60), Vector2(160, 92), Vector2(184, 108)],                       # under the first hairpin straight
	[10.0, Vector2(450, -20), Vector2(500, -6), Vector2(548, 6), Vector2(590, 20)],     # under the east straight
	[9.0, Vector2(-320, -70), Vector2(-262, -66), Vector2(-200, -78)],                  # under the west side
	[8.0, Vector2(52, -230), Vector2(44, -176), Vector2(40, -110)],                     # under the north side
]
## Where the road runs over the lava: lap progress from, to.
const CAUSEWAYS := [[0.069, 0.089], [0.530, 0.552], [0.7655, 0.7840], [0.8915, 0.9095]]

## Terraced mesas: centre, radii, height.
const MESAS := [
	[Vector2(-78, -92), Vector2(38, 26), 22.0], [Vector2(142, -84), Vector2(34, 30), 30.0], [Vector2(344, -84), Vector2(34, 32), 26.0], [Vector2(96, -112), Vector2(24, 16), 14.0],
	[Vector2(34, 150), Vector2(62, 40), 46.0], [Vector2(-88, 142), Vector2(60, 46), 34.0], [Vector2(-232, 96), Vector2(50, 60), 44.0], [Vector2(-40, 236), Vector2(80, 52), 56.0],
	[Vector2(128, 300), Vector2(66, 42), 40.0], [Vector2(322, 312), Vector2(58, 40), 48.0], [Vector2(486, 312), Vector2(60, 44), 40.0], [Vector2(590, 300), Vector2(56, 48), 52.0],
	[Vector2(-130, -262), Vector2(60, 40), 46.0], [Vector2(40, -290), Vector2(64, 40), 52.0], [Vector2(226, -276), Vector2(58, 42), 60.0], [Vector2(400, -266), Vector2(62, 44), 50.0], [Vector2(510, -216), Vector2(38, 34), 34.0],
	[Vector2(-356, 10), Vector2(44, 46), 40.0], [Vector2(-330, -190), Vector2(50, 46), 52.0], [Vector2(-246, -230), Vector2(44, 36), 34.0],
	[Vector2(604, -190), Vector2(50, 44), 48.0],
	[Vector2(255, 20), Vector2(22, 16), 18.0], [Vector2(395, 18), Vector2(22, 16), 20.0],
]
## Rock gates: both sides of the road rise here. Lap progress from, to, height.
const GATES := [[0.628, 0.664, 20.0], [0.806, 0.842, 24.0]]
## Lava falls: start block, direction, length in blocks, half width in blocks.
const FALLS_DOWN := [[Vector2(34, 152), Vector2i(0, -1), 22, 1], [Vector2(-88, 142), Vector2i(0, -1), 18, 1], [Vector2(-60, 236), Vector2i(1, 0), 22, 1], [Vector2(-232, 96), Vector2i(1, 0), 16, 1],
	[Vector2(142, -84), Vector2i(-1, 0), 14, 1], [Vector2(344, -84), Vector2i(1, 0), 14, 1], [Vector2(-78, -92), Vector2i(1, 0), 14, 1],
	[Vector2(226, -276), Vector2i(-1, 0), 20, 1], [Vector2(40, -290), Vector2i(0, 1), 18, 1], [Vector2(400, -266), Vector2i(-1, 0), 20, 1],
	[Vector2(590, 300), Vector2i(0, -1), 24, 1], [Vector2(322, 312), Vector2i(-1, 0), 20, 1], [Vector2(486, 312), Vector2i(-1, 0), 20, 1], [Vector2(-330, -190), Vector2i(0, 1), 22, 1], [Vector2(604, -190), Vector2i(0, 1), 22, 1]]

const SIDE := [Color(0.61, 0.42, 0.49), Color(0.73, 0.48, 0.51), Color(0.50, 0.36, 0.47), Color(0.83, 0.55, 0.51), Color(0.56, 0.38, 0.51), Color(0.43, 0.30, 0.44)]
const TOP := [Color(0.64, 0.35, 0.31), Color(0.54, 0.31, 0.32), Color(0.77, 0.41, 0.31)]
const ASH := [Color(0.49, 0.37, 0.39), Color(0.42, 0.31, 0.36), Color(0.55, 0.41, 0.41)]

var falls: Array = []                                 # per fall: Array of [i, j, height] centre blocks, top first
var _detail := FastNoiseLite.new()
var _glow := PackedByteArray()

func _init() -> void:
	grid_x0 = -440.0
	grid_z0 = -380.0
	grid_nx = 282
	grid_nz = 196
	_detail.seed = 47
	_detail.frequency = 0.02

func on_causeway(u: float, grow := 0.0) -> bool:
	for c in CAUSEWAYS:
		if u > float(c[0]) - grow and u < float(c[1]) + grow:
			return true
	return false

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

func _lava(p: Vector2, d: float, u: float, wob: float) -> bool:
	var near := 14.0 if on_causeway(u) else 18.0
	if d < near:
		return false
	for l in LAKES:
		if _ellipse(p, l[0], l[1]) + wob * 0.22 < 1.0:
			return true
	for r in RIVERS:
		for k in range(1, r.size() - 1):
			if _seg(p, r[k], r[k + 1]) < float(r[0]) + wob * 3.0:
				return true
	return false

func _block_height(i: int, j: int) -> float:
	var c := idx(i, j)
	var p := centre(i, j)
	var d := dist[c]
	var wob := _noise.get_noise_2d(p.x, p.y)
	if _lava(p, d, prog[c], wob):
		return NAN
	if d < 22.0:
		return GROUND
	var y := GROUND
	var near := clampf((d - 22.0) / 8.0, 0.0, 1.0)
	for m in MESAS:
		var r := _ellipse(p, m[0], m[1])
		if r > 1.5:
			continue
		r += wob * 0.22 + _detail.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.16
		var t := float(m[2])
		var v := 0.0
		if r < 0.46:
			v = t
		elif r < 0.64:
			v = t * 0.70
		elif r < 0.84:
			v = t * 0.38
		elif r < 1.0:
			v = t * 0.14
		if v > 0.0:                                                # jagged: single blocks stick out and drop away
			v += 3.0 if _hash(i, j) > 0.84 else (-2.0 if _hash(j, i) > 0.84 else 0.0)
			y = maxf(y, floorf(v * near / 1.5) * 1.5)
	for g in GATES:
		var u := prog[c]
		if u > float(g[0]) and u < float(g[1]):
			var ends := clampf(minf(u - float(g[0]), float(g[1]) - u) / 0.007, 0.0, 1.0)
			var e := d + wob * 8.0
			if e > 24.0 and e < 56.0:
				var v := float(g[2]) * (0.4 if e < 29.0 else (0.75 if e < 34.0 else 1.0)) * ends * clampf((56.0 - e) / 10.0, 0.0, 1.0)
				y = maxf(y, floorf((v + (2.0 if _hash(i, j) > 0.8 else 0.0)) / 1.5) * 1.5)
	if y > 1.0:
		return y
	# coast: the island breaks up into islets and then into the lava sea
	var shelf := 74.0 + wob * 46.0 + _detail.get_noise_2d(p.x * 1.4, p.y * 1.4) * 30.0
	if d > shelf:
		return (1.5 if _hash(i, j) > 0.7 else GROUND) if d < 175.0 and _detail.get_noise_2d(p.x * 2.2, p.y * 2.2) > 0.30 else NAN
	# low cracked shelves between the lakes
	if d > 34.0 and wob > 0.16:
		return 1.5
	return GROUND

## Runs between shaping and painting: cut the lava falls and find the glowing shores.
func _measure_shore() -> void:
	super._measure_shore()
	for f in FALLS_DOWN:
		var k := cell_at(f[0])
		var i := k % grid_nx
		var j := k / grid_nx
		var dir: Vector2i = f[1]
		var side := Vector2i(-dir.y, dir.x)
		var path: Array = []
		var last := INF
		for s in int(f[2]):
			var lowest := INF
			var wet := 0
			for w in range(-int(f[3]), int(f[3]) + 1):
				var y := h[idx(i + dir.x * s + side.x * w, j + dir.y * s + side.y * w)]
				if is_nan(y):
					wet += 1
				else:
					lowest = minf(lowest, y)
			if wet > 1 or dist[idx(i + dir.x * s, j + dir.y * s)] < 24.0:
				break
			last = minf(last, maxf(lowest - 1.5, GROUND))          # lava never climbs
			path.append([i + dir.x * s, j + dir.y * s, last])
		for q in path:
			for w in range(-int(f[3]), int(f[3]) + 1):
				h[idx(q[0] + side.x * w, q[1] + side.y * w)] = float(q[2]) - 0.5
		falls.append({"dir": dir, "half": int(f[3]), "path": path})
	_glow.resize(h.size())
	for j in grid_nz:
		for i in grid_nx:
			if not is_nan(h[idx(i, j)]) and _near_water(i, j, 1):
				_glow[idx(i, j)] = 1
	for f in falls:
		var side := Vector2i(-f["dir"].y, f["dir"].x)
		for q in f["path"]:
			for w in [-int(f["half"]) - 1, int(f["half"]) + 1]:
				_glow[idx(q[0] + side.x * w, q[1] + side.y * w)] = 2

func _paint(i: int, j: int) -> void:
	var c := idx(i, j)
	var y := h[c]
	if is_nan(y):
		return
	var p := centre(i, j)
	var k := _blob.get_noise_2d(p.x, p.y)
	var set_: Array = ASH if y < 1.0 else TOP
	var paint: Color = set_[0] if absf(k) < 0.16 else (set_[1] if k < 0.0 else set_[2])
	if _glow[c] == 1:
		paint = paint.lerp(Color(0.86, 0.32, 0.14), 0.42 if y < 1.0 else 0.18)
	elif _glow[c] == 2:
		paint = paint.lerp(Color(0.90, 0.34, 0.14), 0.45)
	paint.a = Vox.ROCK
	col[c] = paint

## Level strata, lit from below next to the lava.
func _rock(i: int, j: int, band: int) -> Color:
	var r: Color = SIDE[posmod(band * 7 + (1 if _hash(i + band, j) > 0.86 else 0), SIDE.size())]
	var g := _glow[idx(i, j)]
	if g == 2:
		r = r.lerp(Color(0.96, 0.36, 0.12), 0.45)
	elif g == 1 and band < 2:
		r = r.lerp(Color(1.0, 0.38, 0.10), 0.62 if band < 1 else 0.28)
	r.a = Vox.ROCK
	return r
