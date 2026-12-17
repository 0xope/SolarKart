extends RefCounted

## Models for the Tropical Ring island: palms, plants, buildings, boats, gantry.
## Every function adds blocks to a VoxelMesh. Build tool only.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")

const WOOD := Color(0.60, 0.38, 0.19)
const WOOD_DARK := Color(0.42, 0.25, 0.13)
const WOOD_LIGHT := Color(0.78, 0.55, 0.29)
const ROOF := Color(0.84, 0.20, 0.15)
const WHITE := Color(0.95, 0.94, 0.97)
const STEEL := Color(0.16, 0.17, 0.24)
const RED := Color(0.88, 0.13, 0.15)

# Regions of flora.png (pixels, 128 x 128)
const FROND := Rect2(0, 0, 64, 24)
const BARK := Rect2(64, 0, 16, 24)
const NUT := Rect2(82, 4, 4, 4)
const PLANTS := {
	"pink": Rect2(0, 24, 32, 24), "yellow": Rect2(32, 24, 32, 24), "red": Rect2(64, 24, 32, 24), "purple": Rect2(96, 24, 32, 24),
	"bush": Rect2(0, 48, 32, 24), "daisy": Rect2(32, 48, 32, 24), "fern": Rect2(64, 48, 32, 24), "grass": Rect2(96, 48, 32, 24),
	"banana": Rect2(64, 72, 32, 32)}
const BANNER_BLUE := Rect2(0, 72, 16, 40)
const BANNER_GOLD := Rect2(16, 72, 16, 40)
const CHECKER := Rect2(32, 72, 24, 16)

static func _uv(r: Rect2, x: float, y: float) -> Vector2:
	return Vector2(r.position.x + 0.02 + x * (r.size.x - 0.04), r.position.y + 0.02 + y * (r.size.y - 0.04)) / 128.0

# ------------------------------------------------------------------ flora

## A palm: bent trunk of stacked blocks + drooping pixel fronds. `detail` false = far version.
static func palm(height: float, lean: float, fronds: int, droop: float, length: float, detail: bool, rng: RandomNumberGenerator) -> ArrayMesh:
	var m := Vox.new()
	var segs := 7 if detail else 2
	var pts: Array = []
	for s in segs + 1:
		var t := float(s) / float(segs)
		pts.append(Vector3(lean * t * t, height * t, 0.0))
	for s in segs:
		var w0 := lerpf(0.46, 0.26, float(s) / segs) * (1.3 if s == 0 else 1.0)
		var w1 := lerpf(0.46, 0.26, float(s + 1) / segs)
		var a: Vector3 = pts[s]
		var b: Vector3 = pts[s + 1]
		var s0 := pow(float(s) / segs, 2.0) * 0.35
		var s1 := pow(float(s + 1) / segs, 2.0) * 0.35
		for side in ([[1, 0, 1.12], [-1, 0, 0.78], [0, 1, 0.95], [0, -1, 0.9]] if detail else [[0, 1, 1.0], [1, 0, 0.95]]):
			var n := Vector3(side[0], 0, side[1])
			var u := Vector3(side[1], 0, side[0])
			var k := float(side[2])
			var off0: Vector3 = n * w0 if detail else Vector3.ZERO
			var off1: Vector3 = n * w1 if detail else Vector3.ZERO
			m.quad([a + off0 - u * w0, a + off0 + u * w0, b + off1 + u * w1, b + off1 - u * w1], n, [Color(k, k, k)],
				[_uv(BARK, 0, 1), _uv(BARK, 1, 1), _uv(BARK, 1, 0), _uv(BARK, 0, 0)],
				[Vector2(s0, 0), Vector2(s0, 0), Vector2(s1, 0), Vector2(s1, 0)])
	var crown: Vector3 = pts[segs]
	if detail:
		for k in 3:
			var ang := TAU * k / 3.0 + 0.4
			var o := crown + Vector3(cos(ang) * 0.42, -0.42, sin(ang) * 0.42)
			for q in [[Vector3.RIGHT, Vector3.BACK], [Vector3.BACK, Vector3.RIGHT]]:
				var v: Vector3 = q[1] * 0.28
				m.quad([o - v + Vector3.DOWN * 0.28, o + v + Vector3.DOWN * 0.28, o + v + Vector3.UP * 0.28, o - v + Vector3.UP * 0.28], q[0], [Color.WHITE],
					[_uv(NUT, 0, 1), _uv(NUT, 1, 1), _uv(NUT, 1, 0), _uv(NUT, 0, 0)], [Vector2(0.35, 0), Vector2(0.35, 0), Vector2(0.35, 0), Vector2(0.35, 0)])
	for f in fronds:
		var ang := TAU * float(f) / float(fronds) + rng.randf_range(-0.16, 0.16)
		var upper := f % 2 == 0
		_frond(m, crown, ang, length * rng.randf_range(0.9, 1.1) * (0.86 if upper else 1.0), 0.75 if upper else 0.28,
			droop * rng.randf_range(0.85, 1.15), 4 if detail else 2, rng.randf(), 1.06 if upper else 0.84)
	return m.build(true)

static func _frond(m: RefCounted, o: Vector3, ang: float, length: float, rise: float, droop: float, segs: int, phase: float, shade: float) -> void:
	var dir := Vector3(cos(ang), 0, sin(ang))
	var side := Vector3(-dir.z, 0, dir.x)
	var half := length * 0.21
	var prev := o
	for s in segs:
		var t0 := float(s) / segs
		var t1 := float(s + 1) / segs
		var p1 := o + dir * length * (t1 - 0.16 * t1 * t1 * droop) + Vector3.UP * length * (rise * t1 - (rise + 0.42 * droop) * t1 * t1)
		for sd in [-1.0, 1.0]:
			var e: Vector3 = side * half * float(sd) + Vector3.DOWN * half * 0.42
			var c := shade * (1.0 if sd > 0.0 else 0.86)
			var c0 := Color(c, c, c) * lerpf(0.82, 1.0, t0)
			var c1 := Color(c, c, c) * lerpf(0.82, 1.0, t1)
			var ev := 1.0 if sd > 0.0 else 0.0
			m.quad([prev, p1, p1 + e, prev + e], Vector3.UP, [c0, c1, c1, c0],
				[_uv(FROND, t0, 0.5), _uv(FROND, t1, 0.5), _uv(FROND, t1, ev), _uv(FROND, t0, ev)],
				[Vector2(0.35 + t0 * 0.65, phase), Vector2(0.35 + t1 * 0.65, phase), Vector2(0.4 + t1 * 0.7, phase), Vector2(0.4 + t0 * 0.7, phase)])
		prev = p1

## Two crossed pixel cut-outs.
static func plant(m: RefCounted, kind: String, at: Vector3, size: float, yaw: float, phase: float, tint := Color.WHITE) -> void:
	cutout(m, PLANTS[kind], at, size, yaw, phase, tint)

## The same for any region of a 128 px flora atlas (10 pixels per metre).
static func cutout(m: RefCounted, r: Rect2, at: Vector3, size: float, yaw: float, phase: float, tint := Color.WHITE) -> void:
	var w := r.size.x / 10.0 * size * 0.5
	var hh := r.size.y / 10.0 * size
	for q in 2:
		var a := yaw + PI * 0.5 * q
		var u := Vector3(cos(a), 0, sin(a)) * w
		var top := Vector3.UP * hh
		var lo := tint * 0.82
		m.quad([at - u, at + u, at + u + top, at - u + top], Vector3(-sin(a), 0, cos(a)), [lo, lo, tint, tint],
			[_uv(r, 0, 1), _uv(r, 1, 1), _uv(r, 1, 0), _uv(r, 0, 0)],
			[Vector2(0, phase), Vector2(0, phase), Vector2(0.28, phase), Vector2(0.28, phase)])

## Blocky jungle tree: trunk and three stacked leaf blocks.
static func jungle_tree(rng: RandomNumberGenerator) -> ArrayMesh:
	var m := Vox.new()
	m.box(Vector3(0, 1.6, 0), Vector3(0.7, 3.2, 0.7), WOOD_DARK, Vox.WOOD)
	var g := Color(0.24, 0.55, 0.14)
	m.box(Vector3(0, 4.0, 0), Vector3(5.4, 2.2, 5.0), g, Vox.GRASS, true)
	m.box(Vector3(0.5, 5.8, -0.4), Vector3(3.8, 1.8, 3.8), g.lightened(0.1), Vox.GRASS)
	m.box(Vector3(-0.2, 7.2, 0.2), Vector3(2.2, 1.2, 2.2), Color(0.42, 0.74, 0.2), Vox.GRASS)
	m.box(Vector3(2.3, 3.4, 1.4), Vector3(2.2, 1.6, 2.4), g.darkened(0.1), Vox.GRASS, true)
	m.box(Vector3(-2.2, 3.5, -1.2), Vector3(2.0, 1.8, 2.6), g.darkened(0.14), Vox.GRASS, true)
	return m.build()

static func rock(m: RefCounted, at: Vector3, s: float, yaw: float, dark: bool) -> void:
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at)
	var c := Color(0.45, 0.45, 0.55) if dark else Color(0.58, 0.57, 0.66)
	m.box(Vector3(0, 0.45, 0), Vector3(2.4, 1.1, 1.8), c, Vox.ROCK)
	m.box(Vector3(-0.25, 1.15, 0.1), Vector3(1.4, 0.6, 1.1), c.lightened(0.12), Vox.ROCK)
	m.box(Vector3(1.2, 0.2, 0.7), Vector3(1.0, 0.7, 1.0), c.darkened(0.12), Vox.ROCK)
	m.xf = keep

# ------------------------------------------------------------------ structures

static func fence(m: RefCounted, a: Vector3, b: Vector3) -> void:
	m.box(a + Vector3(0, 0.85, 0), Vector3(0.5, 1.8, 0.5), WOOD, Vox.WOOD)
	m.box(a + Vector3(0, 1.82, 0), Vector3(0.62, 0.16, 0.62), WOOD_LIGHT, Vox.WOOD)
	m.beam(a + Vector3(0, 1.35, 0), b + Vector3(0, 1.35, 0), 0.24, WOOD_LIGHT)
	m.beam(a + Vector3(0, 0.7, 0), b + Vector3(0, 0.7, 0), 0.24, WOOD)

static func _roof(m: RefCounted, y: float, sx: float, sz: float, steps: int, col: Color) -> void:
	for s in steps:
		var k := 1.0 - float(s) / float(steps)
		m.box(Vector3(0, y + 0.35 + s * 0.62, 0), Vector3(sx * k, 0.7, sz * k), col.darkened(0.12 * float(s % 2)), Vox.WOOD, s == 0)

static func watch_tower(m: RefCounted) -> void:
	for x in [-1.9, 1.9]:
		for z in [-1.9, 1.9]:
			m.box(Vector3(x, 3.3, z), Vector3(0.42, 6.6, 0.42), WOOD_DARK, Vox.WOOD)
	for z in [-1.9, 1.9]:
		m.beam(Vector3(-1.9, 0.6, z), Vector3(1.9, 3.4, z), 0.22, WOOD)
		m.beam(Vector3(1.9, 3.2, z), Vector3(-1.9, 6.0, z), 0.22, WOOD)
	for x in [-1.9, 1.9]:
		m.beam(Vector3(x, 0.6, -1.9), Vector3(x, 3.4, 1.9), 0.22, WOOD)
		m.beam(Vector3(x, 3.2, 1.9), Vector3(x, 6.0, -1.9), 0.22, WOOD)
	m.box(Vector3(0, 6.75, 0), Vector3(6.0, 0.4, 6.0), WOOD_LIGHT, Vox.WOOD, true)
	m.box(Vector3(0, 8.2, 0), Vector3(3.6, 2.5, 3.6), Color(0.93, 0.66, 0.26), Vox.WOOD)
	for s in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		m.box(Vector3(0, 8.4, 0) + s * 1.8, Vector3(1.1 if s.x == 0.0 else 0.16, 1.1, 1.1 if s.z == 0.0 else 0.16), Color(0.22, 0.14, 0.12))
		m.box(Vector3(0, 7.75, 0) + s * 2.9, Vector3(6.0 if s.x == 0.0 else 0.2, 0.2, 6.0 if s.z == 0.0 else 0.2), WOOD, Vox.WOOD)
	for x in [-2.9, 2.9]:
		for z in [-2.9, 2.9]:
			m.box(Vector3(x, 7.4, z), Vector3(0.25, 1.0, 0.25), WOOD, Vox.WOOD)
	_roof(m, 9.4, 5.6, 5.6, 4, ROOF)

static func beach_hut(m: RefCounted, wall: Color, roof: Color) -> void:
	for x in [-2.4, 2.4]:
		for z in [-2.0, 2.0]:
			m.box(Vector3(x, 0.5, z), Vector3(0.4, 1.4, 0.4), WOOD_DARK, Vox.WOOD)
	m.box(Vector3(0, 1.2, 0.5), Vector3(7.0, 0.35, 6.6), WOOD_LIGHT, Vox.WOOD, true)
	m.box(Vector3(0, 2.8, 0), Vector3(5.4, 3.0, 4.6), wall, Vox.WOOD)
	m.box(Vector3(0, 2.4, 2.32), Vector3(1.2, 2.1, 0.14), WOOD_DARK, Vox.WOOD)
	for x in [-1.8, 1.8]:
		m.box(Vector3(x, 3.0, 2.32), Vector3(0.95, 0.95, 0.14), Color(0.45, 0.85, 0.98))
	_roof(m, 4.2, 7.4, 6.8, 4, roof)

static func villa(m: RefCounted) -> void:
	m.box(Vector3(0, 0.8, 0), Vector3(22, 1.6, 15), Color(0.80, 0.78, 0.80), Vox.ROCK)
	m.box(Vector3(-3.5, 4.2, 0), Vector3(12, 5.6, 9), WHITE, Vox.WOOD)
	m.box(Vector3(6.6, 6.4, 1.0), Vector3(6.4, 10.4, 6.4), WHITE, Vox.WOOD)
	for x in [-7.5, -3.5, 0.5]:
		m.box(Vector3(x, 4.4, -4.55), Vector3(1.6, 2.2, 0.2), Color(0.25, 0.45, 0.70))
		m.box(Vector3(x, 4.4, 4.55), Vector3(1.6, 2.2, 0.2), Color(0.25, 0.45, 0.70))
	for s in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		m.box(Vector3(6.6, 9.6, 1.0) + s * 3.22, Vector3(1.6 if s.x == 0.0 else 0.2, 2.2, 1.6 if s.z == 0.0 else 0.2), Color(0.25, 0.45, 0.70))
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(Basis.IDENTITY, Vector3(-3.5, 0, 0))
	_roof(m, 7.0, 14.0, 11.0, 4, ROOF)
	m.xf = keep * Transform3D(Basis.IDENTITY, Vector3(6.6, 0, 1.0))
	_roof(m, 11.6, 8.4, 8.4, 5, ROOF)
	m.xf = keep

static func lighthouse(m: RefCounted) -> void:
	m.box(Vector3(0, 1.2, 0), Vector3(11, 2.4, 11), Color(0.55, 0.54, 0.62), Vox.ROCK)
	for k in 6:
		var w := 6.4 - k * 0.55
		m.box(Vector3(0, 4.4 + k * 4.0, 0), Vector3(w, 4.0, w * 0.72), WHITE if k % 2 == 0 else RED, Vox.WOOD)
		m.box(Vector3(0, 4.4 + k * 4.0, 0), Vector3(w * 0.72, 4.0, w), WHITE if k % 2 == 0 else RED, Vox.WOOD)
	m.box(Vector3(0, 26.8, 0), Vector3(5.6, 0.8, 5.6), STEEL, Vox.PLAIN, true)
	m.box(Vector3(0, 28.6, 0), Vector3(2.8, 2.8, 2.8), Color(1.0, 0.93, 0.55))
	var keep: Transform3D = m.xf
	_roof(m, 30.0, 4.4, 4.4, 3, RED)
	m.xf = keep

static func pier(m: RefCounted, length: float) -> void:
	var n := int(length / 2.0)
	for k in n:
		m.box(Vector3(0, 0.5, 1.0 + k * 2.0), Vector3(4.2, 0.28, 1.8), WOOD_LIGHT if k % 3 else WOOD, Vox.WOOD, true)
		if k % 3 == 0:
			for x in [-2.0, 2.0]:
				m.box(Vector3(x, -0.9, 1.0 + k * 2.0), Vector3(0.45, 4.4, 0.45), WOOD_DARK, Vox.WOOD)

static func bridge(m: RefCounted, length: float) -> void:
	var n := int(length / 1.5)
	var prev := Vector3.ZERO
	for k in n + 1:
		var t := float(k) / n
		var y := 0.6 + 3.4 * sin(PI * t)
		var p := Vector3(0, y, t * length)
		m.box(p, Vector3(4.4, 0.35, 1.45), WOOD_LIGHT if k % 2 else WOOD, Vox.WOOD, true)
		if k % 3 == 0:
			for x in [-2.1, 2.1]:
				m.box(p + Vector3(x, 0.9, 0), Vector3(0.35, 1.9, 0.35), RED, Vox.WOOD)
				if k > 0:
					m.beam(prev + Vector3(x, 1.7, 0), p + Vector3(x, 1.7, 0), 0.26, RED)
			prev = p

static func parasol(m: RefCounted, col: Color) -> void:
	m.box(Vector3(0, 1.4, 0), Vector3(0.18, 2.8, 0.18), WHITE)
	m.box(Vector3(0, 2.7, 0), Vector3(3.4, 0.3, 3.4), col, Vox.PLAIN, true)
	m.box(Vector3(0, 3.0, 0), Vector3(2.3, 0.35, 2.3), WHITE)
	m.box(Vector3(0, 3.3, 0), Vector3(1.1, 0.3, 1.1), col)
	m.box(Vector3(1.9, 0.35, 0.4), Vector3(0.9, 0.2, 2.3), WHITE, Vox.WOOD)
	m.box(Vector3(1.9, 0.7, -0.6), Vector3(0.9, 0.7, 0.2), col, Vox.WOOD)

## Pole with a lamp box; the cloth goes into the flora mesh so it can sway.
static func banner(m: RefCounted, cloth: RefCounted, at: Vector3, yaw: float, blue: bool, phase: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(b, at)
	m.box(Vector3(0, 3.6, 0), Vector3(0.3, 7.2, 0.3), STEEL)
	m.box(Vector3(0, 0.3, 0), Vector3(0.8, 0.7, 0.8), STEEL.lightened(0.08))
	m.box(Vector3(1.2, 6.85, 0), Vector3(2.6, 0.2, 0.2), STEEL)
	m.box(Vector3(0, 7.4, 0), Vector3(0.9, 0.5, 0.6), STEEL.lightened(0.1))
	m.box(Vector3(0, 7.4, 0.32), Vector3(0.6, 0.3, 0.06), Color(0.9, 0.97, 1.0))
	m.xf = keep
	var r := BANNER_BLUE if blue else BANNER_GOLD
	var o := at + b * Vector3(0.25, 0, 0)
	var u := b * Vector3(1.9, 0, 0)
	for s in 3:
		var t0 := float(s) / 3.0
		var t1 := float(s + 1) / 3.0
		var y0 := 6.75 - t0 * 4.6
		var y1 := 6.75 - t1 * 4.6
		cloth.quad([o + Vector3.UP * y1, o + u + Vector3.UP * y1, o + u + Vector3.UP * y0, o + Vector3.UP * y0], b * Vector3.BACK, [Color.WHITE],
			[_uv(r, 0, t1), _uv(r, 1, t1), _uv(r, 1, t0), _uv(r, 0, t0)],
			[Vector2(t1 * 0.22, phase), Vector2(t1 * 0.6, phase), Vector2(t0 * 0.6, phase), Vector2(t0 * 0.22, phase)])

# ------------------------------------------------------------------ start gantry

static func gantry(m: RefCounted) -> void:
	for s in [-1.0, 1.0]:
		var z := 17.15 * float(s)
		m.box(Vector3(0, 0.55, z), Vector3(2.5, 1.1, 2.5), Color(0.70, 0.69, 0.80), Vox.WOOD)
		m.box(Vector3(0, 4.6, z), Vector3(1.7, 7.4, 1.7), Color(0.93, 0.92, 0.98), Vox.WOOD)
		for k in 3:
			m.box(Vector3(0, 2.2 + k * 2.1, z), Vector3(1.84, 0.22, 1.84), Color(0.66, 0.65, 0.78))
		m.box(Vector3(0, 8.0, z), Vector3(2.1, 0.5, 2.1), Color(0.76, 0.75, 0.86))
		# truss braces from the pillars to the beam
		m.beam(Vector3(0, 6.1, z - 0.8 * float(s)), Vector3(0, 8.1, z - 3.2 * float(s)), 0.26, STEEL, Vox.PLAIN)
		m.beam(Vector3(0, 5.2, z - 0.8 * float(s)), Vector3(0, 7.0, z - 0.85 * float(s)), 0.2, STEEL, Vox.PLAIN)
	# checkered band, drawn as blocks so it stays crisp at any distance
	m.box(Vector3(0, 8.75, 0), Vector3(1.3, 2.1, 35.6), Color(0.95, 0.95, 0.98), Vox.PLAIN, true)
	var n := 44
	for k in n:
		for row in 2:
			if (k + row) % 2 == 0:
				var z := -17.6 + (k + 0.5) * 35.2 / n
				if absf(z) < 6.4:
					continue
				for x in [-0.67, 0.67]:
					m.box(Vector3(x, 8.25 + row * 0.8, z), Vector3(0.06, 0.8, 35.2 / n), Color(0.09, 0.09, 0.13))
	# red crown with a lighter top edge and darker joints
	m.box(Vector3(0, 10.15, 0), Vector3(2.0, 0.95, 37.4), RED, Vox.WOOD, true)
	m.box(Vector3(0, 10.72, 0), Vector3(1.6, 0.22, 37.0), Color(1.0, 0.32, 0.28))
	for k in 8:
		m.box(Vector3(0, 10.15, -18.2 + k * 5.2), Vector3(2.08, 0.97, 0.3), Color(0.62, 0.07, 0.10))
	# lamp housing
	m.box(Vector3(0, 8.6, 0), Vector3(1.9, 2.0, 12.6), STEEL, Vox.PLAIN, true)
	for s in [-1.0, 1.0]:
		m.box(Vector3(0.0, 9.62, 0), Vector3(2.1, 0.16, 12.9), Color(0.27, 0.29, 0.40))
		m.box(Vector3(0.0, 7.58, 0), Vector3(2.1, 0.16, 12.9), Color(0.27, 0.29, 0.40))
	for k in 5:
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 8.6, -4.8 + k * 2.4), Vector3(0.22, 1.5, 2.1), Color(0.07, 0.08, 0.13))

## One lamp face (both sides of the gantry), lit by StartGantry.gd.
static func lamp(m: RefCounted) -> void:
	for x in [-1.16, 1.16]:
		m.box(Vector3(x, 0, 0), Vector3(0.14, 0.95, 1.55), Color.WHITE, Vox.PLAIN, true)

# ------------------------------------------------------------------ moving things

static func sailboat(sail_a: Color, sail_b: Color) -> ArrayMesh:
	var m := Vox.new()
	m.box(Vector3(0, 0.5, 0), Vector3(3.2, 1.4, 9.0), WHITE, Vox.PLAIN)
	m.box(Vector3(0, 0.6, -5.2), Vector3(2.0, 1.2, 1.6), WHITE)
	m.box(Vector3(0, 0.7, -6.3), Vector3(0.9, 0.9, 1.0), WHITE)
	m.box(Vector3(0, 0.95, 0), Vector3(3.3, 0.3, 9.1), Color(0.15, 0.42, 0.78))
	m.box(Vector3(0, 1.4, 1.4), Vector3(2.0, 1.0, 3.2), WOOD_LIGHT, Vox.WOOD)
	m.box(Vector3(0, 7.2, -0.8), Vector3(0.3, 13.0, 0.3), WOOD_DARK, Vox.WOOD)
	m.box(Vector3(0, 2.4, 1.8), Vector3(0.22, 0.22, 5.4), WOOD_DARK, Vox.WOOD)
	for k in 10:       # stepped main sail + jib
		var t := float(k) / 10.0
		var w := 5.2 * (1.0 - t)
		m.box(Vector3(0, 3.1 + k * 1.05, -0.5 + w * 0.5), Vector3(0.18, 1.05, w), sail_a if (k / 2) % 2 == 0 else sail_b, Vox.PLAIN, true)
		if k < 8:
			var j := 3.8 * (1.0 - t * 1.2)
			m.box(Vector3(0, 2.6 + k * 1.05, -1.1 - j * 0.5), Vector3(0.18, 1.05, j), sail_b, Vox.PLAIN, true)
	return m.build()

static func balloon() -> ArrayMesh:
	var m := Vox.new()
	var rings := [[-5.4, 1.6], [-4.2, 3.0], [-2.8, 4.4], [-1.2, 5.4], [0.6, 5.9], [2.4, 5.6], [4.0, 4.5], [5.2, 2.8]]
	for r in rings.size():
		var y: float = rings[r][0]
		var rad: float = rings[r][1]
		var y1: float = rings[r + 1][0] if r + 1 < rings.size() else 5.9
		for k in 12:
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			var n := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
			var c := RED if k % 2 == 0 else WHITE
			c = c.darkened(clampf(0.22 - float(r) * 0.04, 0.0, 0.3))
			c.a = Vox.PLAIN
			var p0 := Vector3(cos(a0) * rad, y, sin(a0) * rad)
			var p1 := Vector3(cos(a1) * rad, y, sin(a1) * rad)
			m.quad([p0, p1, p1 + Vector3.UP * (y1 - y), p0 + Vector3.UP * (y1 - y)], n, [c], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
			m.tri(Vector3(0, y1, 0), p1 + Vector3.UP * (y1 - y), p0 + Vector3.UP * (y1 - y), c)
			m.tri(Vector3(0, y, 0), p0, p1, c.darkened(0.15))
	m.box(Vector3(0, -8.6, 0), Vector3(2.2, 1.7, 2.2), WOOD, Vox.WOOD, true)
	m.box(Vector3(0, -7.7, 0), Vector3(2.5, 0.3, 2.5), WOOD_LIGHT, Vox.WOOD, true)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			m.box(Vector3(x, -6.6, z), Vector3(0.12, 2.4, 0.12), WOOD_DARK)
	return m.build()

## Seagull, nose towards -Z. Vertex alpha = distance out along the wing (drives the flap).
static func bird() -> ArrayMesh:
	var m := Vox.new()
	var white := Color(0.98, 0.98, 1.0, 0.0)
	var belly := Color(0.80, 0.86, 0.95, 0.0)
	var beak := Color(1.0, 0.66, 0.10, 0.0)
	_bird_block(m, Vector3(0, 0, 0.1), Vector3(0.46, 0.40, 1.5), white, belly)
	_bird_block(m, Vector3(0, 0.12, -0.85), Vector3(0.36, 0.36, 0.46), white, belly)
	_bird_block(m, Vector3(0, 0.06, -1.2), Vector3(0.14, 0.12, 0.28), beak, beak)
	var z := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	m.quad([Vector3(-0.2, 0.05, 0.8), Vector3(0.2, 0.05, 0.8), Vector3(0.44, 0.05, 1.45), Vector3(-0.44, 0.05, 1.45)], Vector3.UP, [Color(0.88, 0.91, 0.98, 0.0)], z)
	for side in [-1.0, 1.0]:
		var s := float(side)
		# [x, leading z, trailing z, weight, colour]: shoulder, elbow, hand, tip
		var cuts := [[0.2, -0.42, 0.48, 0.0, Color(0.97, 0.97, 1.0)], [1.15, -0.62, 0.36, 0.30, Color(0.80, 0.85, 0.93)],
			[2.1, -0.40, 0.30, 0.66, Color(0.66, 0.72, 0.83)], [3.0, 0.16, 0.42, 1.0, Color(0.16, 0.18, 0.26)]]
		for k in 3:
			var a: Array = cuts[k]
			var b: Array = cuts[k + 1]
			var ca: Color = a[4]
			var cb: Color = b[4]
			ca.a = a[3]
			cb.a = b[3]
			m.quad([Vector3(s * float(a[0]), 0.1, a[1]), Vector3(s * float(b[0]), 0.1, b[1]), Vector3(s * float(b[0]), 0.1, b[2]), Vector3(s * float(a[0]), 0.1, a[2])],
				Vector3.UP, [ca, cb, cb, ca], z)
	return m.build()

static func _bird_block(m: RefCounted, c: Vector3, size: Vector3, top: Color, low: Color) -> void:
	var h := size * 0.5
	var z := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for f in [[Vector3.UP, Vector3.RIGHT * h.x, Vector3.BACK * h.z, h.y], [Vector3.DOWN, Vector3.RIGHT * h.x, Vector3.BACK * h.z, h.y],
			[Vector3.RIGHT, Vector3.BACK * h.z, Vector3.UP * h.y, h.x], [Vector3.LEFT, Vector3.BACK * h.z, Vector3.UP * h.y, h.x],
			[Vector3.BACK, Vector3.RIGHT * h.x, Vector3.UP * h.y, h.z], [Vector3.FORWARD, Vector3.RIGHT * h.x, Vector3.UP * h.y, h.z]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := c + n * float(f[3])
		var t := low if n == Vector3.DOWN else top
		var b := top if n == Vector3.UP else low
		m.quad([o - u - v, o + u - v, o + u + v, o - u + v], n, [b, b, t, t], z)

## Open sports boat, bow towards -Z.
static func speedboat() -> ArrayMesh:
	var m := Vox.new()
	var hull := Color(0.93, 0.18, 0.20)
	m.box(Vector3(0, 0.55, 0.6), Vector3(2.6, 1.1, 5.2), hull)
	m.box(Vector3(0, 0.65, -2.5), Vector3(2.1, 1.0, 1.2), hull)
	m.box(Vector3(0, 0.75, -3.4), Vector3(1.3, 0.85, 0.9), hull)
	m.box(Vector3(0, 0.85, -4.0), Vector3(0.6, 0.6, 0.5), hull)
	m.box(Vector3(0, 1.14, 0.6), Vector3(2.7, 0.14, 5.3), WHITE)
	m.box(Vector3(0, 1.2, -2.5), Vector3(2.0, 0.14, 1.2), WHITE)
	m.box(Vector3(0, 0.62, 0.6), Vector3(2.66, 0.2, 5.26), WHITE)
	m.box(Vector3(0, 1.55, -0.9), Vector3(2.0, 0.75, 0.2), Color(0.35, 0.78, 0.96))
	for x in [-0.6, 0.6]:
		m.box(Vector3(x, 1.45, 0.9), Vector3(0.8, 0.5, 0.8), Color(0.16, 0.18, 0.28))
		m.box(Vector3(x, 1.85, 1.25), Vector3(0.8, 0.7, 0.2), Color(0.16, 0.18, 0.28))
	m.box(Vector3(-0.6, 2.15, 0.8), Vector3(0.6, 0.9, 0.5), Color(1.0, 0.72, 0.14))     # driver
	m.box(Vector3(-0.6, 2.85, 0.75), Vector3(0.5, 0.5, 0.5), Color(0.12, 0.13, 0.2))
	m.box(Vector3(0, 1.1, 3.5), Vector3(0.9, 1.3, 0.7), Color(0.16, 0.18, 0.28))
	return m.build()

## V-shaped foam sheet behind a hull (drawn by Wake.gdshader).
static func wake(width: float, spread: float, length: float) -> ArrayMesh:
	var m := Vox.new()
	var n := 6
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var w0 := lerpf(width, spread, t0)
		var w1 := lerpf(width, spread, t1)
		for s in [-1.0, 1.0]:                       # two halves keep the UVs straight
			var q := float(s)
			m.quad([Vector3(0, 0, t0 * length), Vector3(q * w0, 0, t0 * length), Vector3(q * w1, 0, t1 * length), Vector3(0, 0, t1 * length)], Vector3.UP, [Color.WHITE],
				[Vector2(0, t0), Vector2(q, t0), Vector2(q, t1), Vector2(0, t1)],
				[Vector2(length, 0), Vector2(length, 0), Vector2(length, 0), Vector2(length, 0)])
	return m.build(true)
