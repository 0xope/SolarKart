extends "res://Game/Scripts/Tropical/TropicalRingTerrain.gd"

## Sunset Canyon's rock: mesas, canyon walls beside the road, outcrops and low dunes.
## Uses the same block grid as Tropical Ring; only the shape and the paint differ.
## The flat desert floor is not built here (one ground quad covers it).

const FLOOR := -0.15
const BAND := 4.0

## Flat-topped mountains: centre, radii, height.
const MESAS := [
	# north of the start straight
	[Vector2(172, -168), Vector2(76, 54), 56.0], [Vector2(20, -205), Vector2(84, 56), 70.0], [Vector2(-125, -140), Vector2(62, 46), 42.0],
	[Vector2(330, -120), Vector2(62, 56), 62.0], [Vector2(-290, -120), Vector2(66, 54), 58.0],
	# ahead of the straight
	[Vector2(545, -20), Vector2(56, 62), 58.0], [Vector2(565, 190), Vector2(62, 74), 72.0], [Vector2(500, 340), Vector2(48, 50), 44.0],
	# infield
	[Vector2(226, 136), Vector2(80, 50), 40.0], [Vector2(-96, 112), Vector2(74, 44), 38.0], [Vector2(352, 205), Vector2(46, 54), 60.0],
	[Vector2(92, 262), Vector2(74, 42), 44.0], [Vector2(240, 320), Vector2(44, 42), 34.0], [Vector2(-182, 96), Vector2(26, 30), 22.0],
	# south and west
	[Vector2(-150, 330), Vector2(78, 62), 56.0], [Vector2(10, 452), Vector2(62, 54), 48.0], [Vector2(322, 500), Vector2(78, 52), 62.0],
	[Vector2(440, 420), Vector2(54, 46), 38.0], [Vector2(-365, 90), Vector2(50, 78), 66.0], [Vector2(-330, 250), Vector2(56, 48), 46.0],
	[Vector2(150, 590), Vector2(80, 40), 52.0],
]
## Canyon passes: lap progress from/to, side (-1 outside, 1 infield), wall height.
const WALLS := [[0.425, 0.500, -1, 22.0], [0.430, 0.492, 1, 17.0], [0.708, 0.800, -1, 24.0], [0.715, 0.790, 1, 19.0], [0.160, 0.215, -1, 15.0]]
## Small rock stacks: centre, radius, height.
const STACKS := [[Vector2(104, -62), 12.0, 10.0], [Vector2(-78, -46), 11.0, 11.0], [Vector2(262, -50), 12.0, 14.0], [Vector2(28, 62), 11.0, 10.0],
	[Vector2(300, 60), 11.0, 12.0], [Vector2(398, 112), 10.0, 13.0], [Vector2(500, 120), 11.0, 12.0], [Vector2(412, 250), 9.0, 10.0], [Vector2(310, 285), 11.0, 12.0],
	[Vector2(150, 392), 10.0, 9.0], [Vector2(-12, 270), 12.0, 14.0], [Vector2(-205, 45), 10.0, 9.0], [Vector2(-175, 160), 10.0, 12.0], [Vector2(60, 530), 12.0, 15.0], [Vector2(210, 392), 11.0, 13.0]]

const SIDE := [Color(0.82, 0.45, 0.28), Color(0.91, 0.56, 0.33), Color(0.71, 0.36, 0.25), Color(0.97, 0.67, 0.42), Color(0.79, 0.42, 0.27), Color(0.60, 0.29, 0.23)]
const TOP := [Color(0.95, 0.62, 0.36), Color(0.89, 0.54, 0.31), Color(0.98, 0.71, 0.44)]

var _detail := FastNoiseLite.new()

func _init() -> void:
	grid_x0 = -440.0
	grid_z0 = -280.0
	grid_nx = 272
	grid_nz = 236
	floor_y = 0.0
	_detail.seed = 31
	_detail.frequency = 0.02

func _measure_shore() -> void:
	pass                                   # no water on this map

## 0 = deep inside, 1 = foot of the slope. Edges are pushed in and out to get
## buttresses and side canyons instead of neat ovals.
func _rough(p: Vector2, r: float) -> float:
	return r + _noise.get_noise_2d(p.x * 1.1, p.y * 1.1) * 0.26 + _detail.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.12

func _block_height(i: int, j: int) -> float:
	var c := idx(i, j)
	var p := centre(i, j)
	var d := dist[c]
	if d < 25.0:
		return FLOOR                       # the roadside stays open: no rock near the view
	var near := clampf((d - 24.0) / 10.0, 0.0, 1.0)
	var y := FLOOR
	for m in MESAS:
		var r := _ellipse(p, m[0], m[1])
		if r > 1.45:
			continue
		r = _rough(p, r)
		var top := float(m[2])
		var v := FLOOR
		if r < 0.56:
			v = top
		elif r < 0.66:
			v = top * 0.80
		elif r < 0.74:
			v = top * 0.46
		elif r < 1.0:
			v = top * 0.30 * (1.0 - r) / 0.26          # rubble slope at the foot
		if v > 0.0:
			y = maxf(y, floorf(v * near / 2.0) * 2.0 + (2.0 if r < 0.74 and _hash(i, j) > 0.80 else 0.0) - (2.0 if r < 0.74 and _hash(j, i) > 0.86 else 0.0))
	for w in WALLS:
		var u := prog[c]
		if u < float(w[0]) or u > float(w[1]) or (inside[c] == 1) != (int(w[2]) == 1):
			continue
		var ends := minf(u - float(w[0]), float(w[1]) - u) / 0.014            # slopes down at both ends
		var e := d + _noise.get_noise_2d(p.x * 1.6, p.y * 1.6) * 13.0
		if e > 29.0 and e < 62.0:
			var lift := 0.45 if e < 34.0 else (0.8 if e < 39.0 else 1.0)
			var v := float(w[3]) * lift * clampf(ends, 0.0, 1.0) * clampf((62.0 - e) / 9.0, 0.0, 1.0)
			y = maxf(y, floorf(v / 2.0) * 2.0 + (2.0 if _hash(i, j) > 0.78 and v > 4.0 else 0.0))
	for s in STACKS:
		var r := p.distance_to(s[0]) / float(s[1]) + _detail.get_noise_2d(p.x * 4.0, p.y * 4.0) * 0.4
		if r < 1.0 and d > 26.0:
			y = maxf(y, floorf(float(s[2]) * (1.0 if r < 0.55 else (0.55 if r < 0.8 else 0.25)) / 1.5) * 1.5)
	if y <= 0.0 and d > 36.0:                                                  # low dunes
		var n := _detail.get_noise_2d(p.x * 0.9, p.y * 1.7)
		if n > 0.31:
			y = 0.4 + 0.5 * floorf((n - 0.31) * 9.0)
	return y if y > 0.0 else FLOOR

func _paint(i: int, j: int) -> void:
	var c := idx(i, j)
	var y := h[c]
	var p := centre(i, j)
	var k := _blob.get_noise_2d(p.x, p.y)
	var paint: Color
	if y < 3.0:
		paint = Color(0.95, 0.66, 0.39) if k < 0.05 else Color(0.98, 0.73, 0.46)
		paint.a = Vox.WOOD
	else:
		paint = TOP[0] if absf(k) < 0.14 else (TOP[1] if k < 0.0 else TOP[2])
		paint.a = Vox.ROCK
	col[c] = paint

## Strata run level through the whole landscape, as in real sandstone.
func _rock(i: int, j: int, band: int) -> Color:
	var r: Color = SIDE[posmod(band * 7 + (1 if _hash(i + band, j) > 0.88 else 0), SIDE.size())]
	r.a = Vox.ROCK
	return r
