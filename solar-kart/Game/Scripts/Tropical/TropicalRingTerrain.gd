extends RefCounted

## Shape of the Tropical Ring island, worked out from the race line (TrackPath).
## A grid of CELL-sized blocks: each block has a height, a paint colour and a
## pattern. Water blocks are NAN. Build tool only (see TropicalRingBuilder.gd).

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const CELL := 4.0
const GROUND := -0.05
const SEA := -2.2
const BED := -3.6

## Outer coast: how far the land reaches from the centre line, by lap progress.
const COAST := [[0.0, 25.0], [0.11, 25.0], [0.16, 40.0], [0.22, 48.0], [0.27, 40.0], [0.33, 46.0], [0.40, 46.0], [0.45, 36.0],
	[0.52, 31.0], [0.60, 27.0], [0.66, 44.0], [0.72, 46.0], [0.78, 42.0], [0.83, 36.0], [0.88, 31.0], [0.94, 27.0], [1.0, 25.0]]

## Terraced mountains: centre, radii, tier heights (inside -> out).
const HILLS := [
	{"c": Vector2(150, 76), "r": Vector2(82, 46), "h": [46.0, 28.0, 12.0]},
	{"c": Vector2(394, 92), "r": Vector2(74, 64), "h": [44.0, 26.0, 11.0]},
	{"c": Vector2(-130, 345), "r": Vector2(68, 70), "h": [42.0, 25.0, 11.0]},
]
const TIERS := [0.36, 0.62, 0.95]

## Stepped streams cut into a hill. axis "x": runs along x at z = at. `cuts` are the
## cliff edges from the top down, `dir` is the way the water flows.
const FALLS := [
	{"hill": 0, "axis": "x", "dir": -1, "at": 64.0, "half": 8.0, "cuts": [132.0, 104.0, 76.0], "pool": 0.0},
	{"hill": 0, "axis": "z", "dir": -1, "at": 172.0, "half": 6.0, "cuts": [68.0, 52.0, 36.0], "pool": 8.0},
	{"hill": 1, "axis": "x", "dir": -1, "at": 92.0, "half": 8.0, "cuts": [368.0, 348.0, 324.0], "pool": 8.0},
	{"hill": 2, "axis": "x", "dir": 1, "at": 344.0, "half": 8.0, "cuts": [-108.0, -88.0, -68.0], "pool": 8.0},
]
const LAGOONS := [[Vector2(32, 61), Vector2(43, 25)], [Vector2(100, 325), Vector2(62, 43)]]
const ISLETS := [[Vector2(122, 330), 15.0], [Vector2(74, 312), 9.0], [Vector2(-36, -150), 17.0], [Vector2(96, -176), 22.0],
	[Vector2(214, -104), 19.0], [Vector2(-226, 40), 18.0], [Vector2(-214, 176), 13.0], [Vector2(150, 500), 20.0], [Vector2(330, 300), 18.0]]

const GRASS := [Color(0.33, 0.66, 0.16), Color(0.27, 0.58, 0.14), Color(0.42, 0.74, 0.20)]
const SAND := [Color(0.95, 0.83, 0.56), Color(0.91, 0.77, 0.48)]
const WET := Color(0.80, 0.66, 0.42)
const ROCKS := [Color(0.62, 0.61, 0.70), Color(0.52, 0.52, 0.63), Color(0.57, 0.55, 0.64), Color(0.46, 0.46, 0.58)]

# grid: first corner (metres) and size (blocks). Other maps set their own.
var grid_x0 := -300.0
var grid_z0 := -240.0
var grid_nx := 206
var grid_nz := 200

var floor_y := -99.0                 # blocks lower than this are not drawn (a ground plane covers them)
var line := PackedVector2Array()      # centre line, 2 m steps
var h := PackedFloat32Array()         # block height, NAN = water
var col := PackedColorArray()
var dist := PackedFloat32Array()      # metres to the centre line
var inside := PackedByteArray()       # 1 = infield
var prog := PackedFloat32Array()
var shore := PackedFloat32Array()     # metres from a water block to land
var _noise := FastNoiseLite.new()
var _blob := FastNoiseLite.new()

func idx(i: int, j: int) -> int:
	return j * grid_nx + i

func centre(i: int, j: int) -> Vector2:
	return Vector2(grid_x0 + (i + 0.5) * CELL, grid_z0 + (j + 0.5) * CELL)

func cell_at(p: Vector2) -> int:
	var i := floori((p.x - grid_x0) / CELL)
	var j := floori((p.y - grid_z0) / CELL)
	return -1 if i < 0 or j < 0 or i >= grid_nx or j >= grid_nz else idx(i, j)

func height_at(p: Vector2) -> float:
	var k := cell_at(p)
	return NAN if k < 0 else h[k]

func dist_at(p: Vector2) -> float:
	var k := cell_at(p)
	return 999.0 if k < 0 else dist[k]

static func _hash(i: int, j: int) -> float:
	return fposmod(sin(float(i) * 127.1 + float(j) * 311.7) * 43758.5453, 1.0)

func generate(track: PackedVector2Array) -> void:
	line = track
	_noise.seed = 11
	_noise.frequency = 0.03
	_blob.seed = 5
	_blob.frequency = 0.055
	var n := grid_nx * grid_nz
	h.resize(n)
	dist.resize(n)
	prog.resize(n)
	shore.resize(n)
	col.resize(n)
	inside.resize(n)
	for j in grid_nz:
		for i in grid_nx:
			_measure(i, j)
	for j in grid_nz:
		for i in grid_nx:
			h[idx(i, j)] = _block_height(i, j)
	_measure_shore()
	for j in grid_nz:
		for i in grid_nx:
			_paint(i, j)

func _measure(i: int, j: int) -> void:
	var p := centre(i, j)
	var best := INF
	var bk := 0
	for k in range(0, line.size(), 3):
		var d := p.distance_squared_to(line[k])
		if d < best:
			best = d
			bk = k
	for k in range(bk - 3, bk + 4):
		var m := posmod(k, line.size())
		var d := p.distance_squared_to(line[m])
		if d < best:
			best = d
			bk = m
	var t := (line[(bk + 1) % line.size()] - line[posmod(bk - 1, line.size())]).normalized()
	var c := idx(i, j)
	dist[c] = sqrt(best)
	prog[c] = float(bk) / float(line.size())
	inside[c] = 1 if (p - line[bk]).dot(Vector2(-t.y, t.x)) > 0.0 else 0

func _coast(u: float) -> float:
	for k in range(1, COAST.size()):
		if u <= float(COAST[k][0]):
			return lerpf(COAST[k - 1][1], COAST[k][1], inverse_lerp(COAST[k - 1][0], COAST[k][0], u))
	return 25.0

func _ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	return ((p - c) / r).length()

func _block_height(i: int, j: int) -> float:
	var c := idx(i, j)
	var p := centre(i, j)
	var d := dist[c]
	if d < 22.0:
		return GROUND                              # roadside strip: always flat
	var wob := _noise.get_noise_2d(p.x, p.y)
	# streams and their pools
	for f in FALLS:
		var along := p.x if f["axis"] == "x" else p.y
		var across := (p.y if f["axis"] == "x" else p.x) - float(f["at"])
		var cuts: Array = f["cuts"]
		var s := float(f["dir"])
		if absf(across) < float(f["half"]) + 6.0:
			var tiers: Array = HILLS[f["hill"]]["h"]
			var edge := absf(across) > float(f["half"])
			for t in 3:
				if (along - float(cuts[t])) * s < 0.0:
					if (along - float(cuts[0])) * s < -30.0:
						break
					return float(tiers[t]) + ((2.0 if _hash(i, j) > 0.5 else 0.0) if edge else -1.4)
			var past := (along - float(cuts[2])) * s
			if past > 0.0 and past < float(f["pool"]) and d > 25.0:
				return NAN if not edge else GROUND
	# mountains
	for q in HILLS.size():
		var r := _ellipse(p, HILLS[q]["c"], HILLS[q]["r"]) + wob * 0.20
		if d < 28.0:
			r = maxf(r, 1.0)
		for t in 3:
			if r < float(TIERS[t]):
				var v := float(HILLS[q]["h"][t])
				var rim := (float(TIERS[t]) - r)
				if rim < 0.09:
					v -= float(int(_hash(i, j) * 3.0)) * 1.5   # ragged cliff edge
				elif _hash(j, i) > 0.82:
					v += 1.5
				return v
		if q > 0 and r < 1.2:
			return GROUND if r < 1.1 else -0.8
	for l in ISLETS:
		var r := p.distance_to(l[0]) / float(l[1]) + wob * 0.25
		if r < 1.0:
			return -1.1 if r > 0.8 else (GROUND if r > 0.45 else 1.6)
	if inside[c] == 1:
		for l in LAGOONS:
			var r := _ellipse(p, l[0], l[1]) + wob * 0.16
			if r < 1.0 and d > 27.0:
				return NAN
			if r < 1.12 and d > 25.0:
				return -0.9
		if d > 38.0:
			return GROUND + maxf(0.0, floorf((wob + 0.15) * 5.0)) * 1.5
		return GROUND
	var w := _coast(prog[c])
	w += wob * 14.0 * clampf((w - 25.0) / 12.0, 0.0, 1.0)
	if d > w:
		return NAN
	if d > w - 3.5 and d > 24.0:
		return -1.1
	if d > w - 8.0:
		return GROUND
	return GROUND + (1.5 if d > 34.0 and wob > 0.12 else 0.0)

## Two-pass distance from every water block to the nearest land block.
func _measure_shore() -> void:
	for c in h.size():
		shore[c] = 999.0 if is_nan(h[c]) else 0.0
	for pass_i in 2:
		var fwd := pass_i == 0
		for jj in grid_nz:
			for ii in grid_nx:
				var i := ii if fwd else grid_nx - 1 - ii
				var j := jj if fwd else grid_nz - 1 - jj
				var s := -1 if fwd else 1
				var best := shore[idx(i, j)]
				for o in [[s, 0, 4.0], [0, s, 4.0], [s, s, 5.657], [-s, s, 5.657]]:
					var a := i + int(o[0])
					var b := j + int(o[1])
					if a >= 0 and b >= 0 and a < grid_nx and b < grid_nz:
						best = minf(best, shore[idx(a, b)] + float(o[2]))
				shore[idx(i, j)] = best

func _near_water(i: int, j: int, r: int) -> bool:
	for b in range(-r, r + 1):
		for a in range(-r, r + 1):
			if i + a >= 0 and j + b >= 0 and i + a < grid_nx and j + b < grid_nz and is_nan(h[idx(i + a, j + b)]):
				return true
	return false

func _paint(i: int, j: int) -> void:
	var c := idx(i, j)
	var y := h[c]
	if is_nan(y):
		return
	var p := centre(i, j)
	var k := _blob.get_noise_2d(p.x, p.y)
	var paint: Color = GRASS[0] if absf(k) < 0.16 else (GRASS[1] if k < 0.0 else GRASS[2])
	paint.a = Vox.GRASS
	if y < -0.6 and y > -1.3:
		paint = WET
		paint.a = Vox.WOOD
	elif y < 1.0 and _near_water(i, j, 2):
		paint = SAND[0] if k > -0.1 else SAND[1]
		paint.a = Vox.WOOD
	col[c] = paint

func _rock(i: int, j: int, band: int) -> Color:
	var r: Color = ROCKS[(band * 5 + int(_hash(i * 3 + band, j) * 3.0)) % 4]
	r.a = Vox.ROCK
	return r

## Block meshes, split into square chunks so off-screen parts are culled.
func build_chunks(chunk_cells: int, packed := false) -> Array:
	var out: Array = []
	for cj in range(0, grid_nz, chunk_cells):
		for ci in range(0, grid_nx, chunk_cells):
			var m := Vox.new()
			for j in range(cj, mini(cj + chunk_cells, grid_nz)):
				_row(m, j, ci, mini(ci + chunk_cells, grid_nx))
			if not m.is_empty():
				out.append(m.build(false, packed))
	return out

func _row(m: RefCounted, j: int, i0: int, i1: int) -> void:
	var z := grid_z0 + j * CELL
	var i := i0
	while i < i1:
		var c := idx(i, j)
		if is_nan(h[c]) or dist[c] < 14.0 or h[c] < floor_y:
			i += 1
			continue
		# one long quad for neighbours with the same height and colour
		var e := i + 1
		while e < i1 and h[idx(e, j)] == h[c] and col[idx(e, j)] == col[c] and dist[idx(e, j)] >= 14.0:
			e += 1
		m.top(grid_x0 + i * CELL, z, grid_x0 + e * CELL, z + CELL, h[c], col[c])
		for k in range(i, e):
			_sides(m, k, j)
		i = e

func _sides(m: RefCounted, i: int, j: int) -> void:
	var c := idx(i, j)
	var y := h[c]
	var x := grid_x0 + i * CELL
	var z := grid_z0 + j * CELL
	for s in [[1, 0, Vector3(x + CELL, 0, z), Vector3(x + CELL, 0, z + CELL), Vector3.RIGHT],
			[-1, 0, Vector3(x, 0, z), Vector3(x, 0, z + CELL), Vector3.LEFT],
			[0, 1, Vector3(x, 0, z + CELL), Vector3(x + CELL, 0, z + CELL), Vector3.BACK],
			[0, -1, Vector3(x, 0, z), Vector3(x + CELL, 0, z), Vector3.FORWARD]]:
		var a := i + int(s[0])
		var b := j + int(s[1])
		var low := BED
		if a >= 0 and b >= 0 and a < grid_nx and b < grid_nz and not is_nan(h[idx(a, b)]):
			low = h[idx(a, b)]
		if low >= y - 0.01:
			continue
		var paint := col[c]
		var t := y
		# painted lip (grass hanging over the cliff, or the sand bank itself)
		var lip := maxf(low, y - (0.9 + 0.7 * float(int(_hash(i + a, j * 2 + b) * 3.0)) if y - low > 3.0 else 9.0))
		var edge := Color(paint.r * 0.86, paint.g * 0.86, paint.b * 0.82, paint.a)
		m.wall(s[2], s[3], lip, t, s[4], edge, Color(edge.r * 0.85, edge.g * 0.85, edge.b * 0.85, paint.a))
		t = lip
		while t > low + 0.01:
			var band := int(floorf((t - 0.01) / 4.0))
			var bot := maxf(low, float(band) * 4.0)
			var r := _rock(i, j, band)
			m.wall(s[2], s[3], bot, t, s[4], Color(r.r * 1.08, r.g * 1.08, r.b * 1.08, r.a), Color(r.r * 0.80, r.g * 0.80, r.b * 0.82, r.a))
			t = bot

func shore_image() -> Image:
	var img := Image.create_empty(256, 256, false, Image.FORMAT_R8)
	for y in 256:
		for x in 256:
			var k := cell_at(Vector2(-412.0 + (x + 0.5) * 4.0, -352.0 + (y + 0.5) * 4.0))
			var v := 64.0 if k < 0 else shore[k]
			img.set_pixel(x, y, Color(clampf(v / 64.0, 0.0, 1.0), 0, 0))
	return img
