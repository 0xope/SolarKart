extends RefCounted

## Models for Downtown Dash: buildings, street furniture, railway, airship, gantry.
## Build tool only. Banners and cut-out plants come from TropicalRingProps.gd.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")

const WHITE := Color(0.95, 0.95, 0.99)
const STEEL := Color(0.16, 0.18, 0.27)
const GREY := Color(0.62, 0.64, 0.74)
const CONCRETE := Color(0.76, 0.75, 0.82)
const RED := Color(0.88, 0.13, 0.15)
const CYAN := Color(0.16, 0.84, 1.0)
const WOOD := Color(0.74, 0.45, 0.20)

# regions of the flora sheet (128 px)
const PLANTS := {"bush": Rect2(0, 0, 32, 24), "pink": Rect2(32, 0, 32, 24), "gold": Rect2(64, 0, 32, 24), "violet": Rect2(96, 0, 32, 24),
	"hedge": Rect2(0, 24, 32, 24), "daisy": Rect2(32, 24, 32, 24), "red": Rect2(64, 24, 32, 24), "grass": Rect2(96, 24, 32, 24)}

# window styles (vertex alpha, see Facade.gdshader)
const PUNCHED := 0.0
const TALL := 0.2
const RIBBON := 0.4
const GLASS := 0.6
const FINS := 0.8

# ------------------------------------------------------------------ buildings

## Four walls with windows and a roof. Everything snaps to 3 m bays and 3.5 m floors.
static func block(m: RefCounted, c: Vector3, w: float, d: float, h: float, paint: Color, style: float, num: float, shops := false) -> void:
	var x := w * 0.5
	var z := d * 0.5
	var col := Color(paint.r, paint.g, paint.b, style)
	var low := Color(paint.r * 0.80, paint.g * 0.82, paint.b * 0.90, style)
	var y0 := c.y
	var y1 := c.y + h
	var id := Vector2(num, 1.0 if shops else 0.0)
	for f in [[Vector3(-x, 0, z), Vector3(x, 0, z), Vector3.BACK, w], [Vector3(x, 0, -z), Vector3(-x, 0, -z), Vector3.FORWARD, w],
			[Vector3(x, 0, z), Vector3(x, 0, -z), Vector3.RIGHT, d], [Vector3(-x, 0, -z), Vector3(-x, 0, z), Vector3.LEFT, d]]:
		var a := Vector3(c.x, 0, c.z) + (f[0] as Vector3)
		var b := Vector3(c.x, 0, c.z) + (f[1] as Vector3)
		m.quad([Vector3(a.x, y0, a.z), Vector3(b.x, y0, b.z), Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z)], f[2], [low, low, col, col],
			[Vector2(0, y0), Vector2(f[3], y0), Vector2(f[3], y1), Vector2(0, y1)], [id, id, id, id])
	slab(m, Vector3(c.x, y1 + 0.35, c.z), Vector3(w + 0.5, 0.9, d + 0.5), paint.lightened(0.22))

## A plain box inside a building mesh.
static func slab(m: RefCounted, c: Vector3, s: Vector3, paint: Color, under := false) -> void:
	m.box(c, s, paint, Vox.PLAIN, under)

static func _roof_kit(m: RefCounted, y: float, w: float, d: float, accent: Color, rng: RandomNumberGenerator) -> void:
	match rng.randi() % 6:
		0:                                          # water tank on legs
			var p := Vector3(w * 0.2, y, -d * 0.18)
			for x in [-1.2, 1.2]:
				slab(m, p + Vector3(x, 1.2, 0), Vector3(0.3, 2.4, 2.4), STEEL)
			slab(m, p + Vector3(0, 3.8, 0), Vector3(3.6, 3.0, 3.0), Color(0.55, 0.34, 0.26))
			slab(m, p + Vector3(0, 5.6, 0), Vector3(2.6, 0.8, 2.2), Color(0.40, 0.24, 0.20))
		1:                                          # air conditioning
			for k in 3:
				slab(m, Vector3((k - 1) * w * 0.26, y + 0.9, d * 0.12), Vector3(2.6, 1.8, 2.6), WHITE.darkened(0.1 * (k % 2)))
		2:                                          # mast with a light
			slab(m, Vector3(0, y + 1.2, 0), Vector3(w * 0.4, 2.4, d * 0.4), GREY)
			slab(m, Vector3(0, y + 8.0, 0), Vector3(0.5, 12.0, 0.5), WHITE)
			slab(m, Vector3(0, y + 14.3, 0), Vector3(1.0, 1.0, 1.0), RED)
		3:                                          # solar panels: it is Solar City
			for k in int(w / 5.0):
				var x := -w * 0.5 + 3.4 + k * 4.8
				if x < w * 0.5 - 2.0:
					m.quad([Vector3(x - 1.9, y + 0.4, d * 0.34), Vector3(x + 1.9, y + 0.4, d * 0.34), Vector3(x + 1.9, y + 3.2, -d * 0.1), Vector3(x - 1.9, y + 3.2, -d * 0.1)],
						Vector3(0, 0.85, 0.5), [Color(0.10, 0.30, 0.80, 1), Color(0.10, 0.30, 0.80, 1), Color(0.24, 0.56, 1.0, 1), Color(0.24, 0.56, 1.0, 1)],
						[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		4:                                          # lift house with an accent stripe
			slab(m, Vector3(-w * 0.16, y + 2.0, 0), Vector3(w * 0.36, 4.0, d * 0.4), GREY.lightened(0.1))
			slab(m, Vector3(-w * 0.16, y + 3.2, 0), Vector3(w * 0.36 + 0.2, 0.7, d * 0.4 + 0.2), accent)
		5:                                          # roof garden
			slab(m, Vector3(0, y + 0.5, 0), Vector3(w * 0.7, 0.8, d * 0.7), Color(0.34, 0.66, 0.24))
			for q in [Vector3(-w * 0.2, y + 2.0, 0), Vector3(w * 0.18, y + 1.8, d * 0.15)]:
				slab(m, q, Vector3(3.0, 2.6, 3.0), Color(0.22, 0.52, 0.18))

## One ordinary building, about `w` x `d` metres and `h` high.
static func building(m: RefCounted, w: float, d: float, h: float, num: float, near: bool, rng: RandomNumberGenerator) -> void:
	var paints := [Color(0.86, 0.90, 1.0), Color(0.42, 0.56, 0.86), Color(0.24, 0.36, 0.72), Color(0.62, 0.52, 0.90), Color(0.72, 0.84, 0.98),
		Color(0.36, 0.70, 0.88), Color(0.94, 0.86, 0.80), Color(0.48, 0.42, 0.78), Color(0.95, 0.95, 1.0), Color(0.30, 0.46, 0.80)]
	var accents := [CYAN, Color(0.62, 0.36, 1.0), Color(1.0, 0.82, 0.24), Color(0.20, 0.50, 1.0), Color(1.0, 0.36, 0.66)]
	var paint: Color = paints[rng.randi() % paints.size()]
	paint = Color(paint.r * 0.90, paint.g * 0.91, paint.b * 0.93)
	var accent: Color = accents[rng.randi() % accents.size()]
	var styles := [PUNCHED, TALL, RIBBON, GLASS, FINS]
	var style: float = styles[rng.randi() % 5]
	var kind := rng.randi() % 6
	if h < 24.0:
		kind = [0, 0, 1, 5][rng.randi() % 4]
	elif h > 62.0:
		kind = [1, 2, 2, 3, 4, 5][rng.randi() % 6]
	match kind:
		0:                                          # straight block with a cornice
			block(m, Vector3.ZERO, w, d, h, paint, style, num, near)
			slab(m, Vector3(0, h - 1.2, 0), Vector3(w + 0.7, 0.8, d + 0.7), accent)
			_roof_kit(m, h + 0.8, w, d, accent, rng)
		1:                                          # wide base, slim tower
			var b := 14.0 if h > 30.0 else 7.0
			block(m, Vector3.ZERO, w, d, b, paint.lightened(0.12), RIBBON, num, near)
			block(m, Vector3(0, b, 0), w - 6.0, d - 6.0, h - b, paint, style, num + 3.0)
			slab(m, Vector3(0, b + 1.0, 0), Vector3(w - 5.4, 0.6, d - 5.4), accent)
			_roof_kit(m, h + 0.8, w - 6.0, d - 6.0, accent, rng)
		2:                                          # three setbacks and a spire
			var s1 := floorf(h * 0.52 / 3.5) * 3.5
			var s2 := floorf(h * 0.28 / 3.5) * 3.5
			var s3 := floorf(h * 0.20 / 3.5) * 3.5
			block(m, Vector3.ZERO, w, d, s1, paint, style, num, near)
			block(m, Vector3(0, s1, 0), w - 6.0, d - 6.0, s2, paint, style, num + 1.0)
			block(m, Vector3(0, s1 + s2, 0), w - 12.0, d - 12.0, s3, paint.lightened(0.15), style, num + 2.0)
			var t := s1 + s2 + s3
			slab(m, Vector3(0, t + 2.0, 0), Vector3(w * 0.28, 3.0, d * 0.28), accent)
			slab(m, Vector3(0, t + 8.0, 0), Vector3(0.9, 11.0, 0.9), WHITE)
		3:                                          # glass tower between two solid fins
			block(m, Vector3.ZERO, w, d - 3.0, h, paint, GLASS, num, near)
			for x in [-w * 0.5, w * 0.5]:
				slab(m, Vector3(x, h * 0.5 + 2.5, 0), Vector3(1.6, h + 5.0, d), paint.lightened(0.3))
			for k in int(h / 28.0):
				slab(m, Vector3(0, 21.0 + k * 28.0, 0), Vector3(w + 0.6, 1.1, d - 2.2), accent)
			_roof_kit(m, h + 0.8, w - 4.0, d - 4.0, accent, rng)
		4:                                          # two slabs of different height
			block(m, Vector3(-w * 0.25, 0, 0), w * 0.5, d, h, paint, style, num, near)
			block(m, Vector3(w * 0.25, 0, 0), w * 0.5, d - 6.0, floorf(h * 0.74 / 3.5) * 3.5, paint.darkened(0.12), FINS, num + 5.0, near)
			slab(m, Vector3(-w * 0.25, h + 2.0, 0), Vector3(w * 0.3, 2.6, d * 0.5), accent)
			slab(m, Vector3(-w * 0.25, h + 8.0, d * 0.1), Vector3(0.5, 10.0, 0.5), WHITE)
		5:                                          # corner notch
			block(m, Vector3.ZERO, w, d, floorf(h * 0.6 / 3.5) * 3.5, paint, style, num, near)
			block(m, Vector3(-3.0, floorf(h * 0.6 / 3.5) * 3.5, -3.0), w - 6.0, d - 6.0, h - floorf(h * 0.6 / 3.5) * 3.5, paint.lightened(0.1), style, num + 1.0)
			slab(m, Vector3(w * 0.5 - 2.6, floorf(h * 0.6 / 3.5) * 3.5 + 1.8, d * 0.5 - 2.6), Vector3(3.4, 2.4, 3.4), Color(0.30, 0.62, 0.24))
			_roof_kit(m, h + 0.8, w - 6.0, d - 6.0, accent, rng)

## The tall landmark at the end of the boulevard: many setbacks, golden crown, needle.
static func spire(m: RefCounted, num: float) -> void:
	var y := 0.0
	var paint := Color(0.74, 0.84, 1.0)
	for s in [[42.0, 21.0], [36.0, 49.0], [30.0, 35.0], [24.0, 28.0], [18.0, 17.5], [12.0, 10.5]]:
		block(m, Vector3(0, y, 0), s[0], s[0], s[1], paint, FINS, num, y < 1.0)
		for k in 4:
			var a := PI * 0.5 * k
			slab(m, Vector3(cos(a), 0, sin(a)) * (float(s[0]) * 0.5) + Vector3(0, y + float(s[1]) * 0.5 + 1.5, 0), Vector3(4.5, float(s[1]) + 3.0, 4.5), paint.lightened(0.35))
		y += float(s[1])
	for k in 4:
		slab(m, Vector3(0, y + 1.6 + k * 3.0, 0), Vector3(9.0 - k * 2.2, 3.0, 9.0 - k * 2.2), Color(0.28, 0.72, 1.0) if k % 2 else WHITE)
	slab(m, Vector3(0, y + 24.0, 0), Vector3(1.3, 24.0, 1.3), WHITE)
	slab(m, Vector3(0, y + 36.5, 0), Vector3(0.6, 8.0, 0.6), CYAN)

## Twin towers joined by two sky bridges.
static func twins(m: RefCounted, h: float, num: float) -> void:
	for x in [-16.5, 16.5]:
		block(m, Vector3(x, 0, 0), 18.0, 21.0, h, Color(0.30, 0.44, 0.86), GLASS, num + float(x), true)
		slab(m, Vector3(x, h + 3.0, 0), Vector3(12.0, 4.5, 14.0), Color(0.62, 0.40, 1.0))
		slab(m, Vector3(x, h + 11.0, 0), Vector3(0.8, 13.0, 0.8), WHITE)
	for y in [0.45, 0.75]:
		var b := floorf(h * float(y) / 3.5) * 3.5
		block(m, Vector3(0, b, 0), 15.0, 9.0, 7.0, WHITE, RIBBON, num + 9.0)
		slab(m, Vector3(0, b - 0.3, 0), Vector3(15.0, 0.6, 9.4), CYAN, true)

## Solar City headquarters: a tower under a giant tilted solar wing.
static func sun_tower(m: RefCounted, num: float) -> void:
	block(m, Vector3.ZERO, 30.0, 24.0, 10.5, WHITE, RIBBON, num, true)
	block(m, Vector3(0, 10.5, 0), 21.0, 18.0, 73.5, Color(0.90, 0.94, 1.0), GLASS, num)
	for k in 5:
		slab(m, Vector3(0, 17.5 + k * 14.0, 0), Vector3(22.0, 1.0, 19.0), Color(1.0, 0.80, 0.22))
	for j in 5:
		for i in 7:
			var a := Vector3(-15.0 + i * 4.3, 86.0 + j * 4.0, 11.0 - j * 4.6)
			m.quad([a, a + Vector3(4.0, 0, 0), a + Vector3(4.0, 3.7, -4.3), a + Vector3(0, 3.7, -4.3)], Vector3(0, 0.78, 0.62), [Color(0.12, 0.34, 0.90, 1) if (i + j) % 2 else Color(0.22, 0.52, 1.0, 1)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	m.quad([Vector3(-16, 85, 12), Vector3(16, 85, 12), Vector3(16, 105.5, -12), Vector3(-16, 105.5, -12)], Vector3(0, -0.78, -0.62), [Color(0.80, 0.84, 0.94, 1)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for x in [-8.0, 8.0]:
		slab(m, Vector3(x, 92.0, -5.0), Vector3(1.2, 16.0, 1.2), GREY)

# ------------------------------------------------------------------ pictures

## Picture quad on the screens sheet. `first` and `frames`: see Screens.gdshader. Faces +Z of `b`.
static func screen(s: RefCounted, o: Vector3, b: Basis, w: float, h: float, first: int, frames: int) -> void:
	var u := b * Vector3(w * 0.5, 0, 0)
	var v := b * Vector3(0, h * 0.5, 0)
	var k := Vector2(first, frames)
	s.quad([o - u - v, o + u - v, o + u + v, o - u + v], b * Vector3.BACK, [Color.WHITE], [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], [k, k, k, k])

## Neon sign (kind 0-7) or road sign (kind 8-11), both cut straight from the sheet.
static func plate(s: RefCounted, o: Vector3, b: Basis, w: float, h: float, kind: int, phase := 0.0) -> void:
	var r := Rect2(kind * 32, 256, 32, 96) if kind < 8 else Rect2((kind - 8) * 32, 352, 32, 32)
	var u := b * Vector3(w * 0.5, 0, 0)
	var v := b * Vector3(0, h * 0.5, 0)
	var p0 := (r.position + Vector2(0.1, 0.1)) / Vector2(256, 384)
	var p1 := (r.end - Vector2(0.1, 0.1)) / Vector2(256, 384)
	var k := Vector2(phase, 0)
	s.quad([o - u - v, o + u - v, o + u + v, o - u + v], b * Vector3.BACK, [Color.WHITE], [Vector2(p0.x, p1.y), p1, Vector2(p1.x, p0.y), p0], [k, k, k, k])

## SOLAR KART in one line, four times as wide as it is high. Faces +Z of `b`.
static func name_plate(s: RefCounted, o: Vector3, b: Basis, w: float) -> void:
	var p0 := Vector2(128.3, 352.3) / Vector2(256, 384)
	var p1 := Vector2(255.7, 383.7) / Vector2(256, 384)
	var u := b * Vector3(w * 0.5, 0, 0)
	var v := b * Vector3(0, w * 0.125, 0)
	s.quad([o - u - v, o + u - v, o + u + v, o - u + v], b * Vector3.BACK, [Color.WHITE], [Vector2(p0.x, p1.y), p1, Vector2(p1.x, p0.y), p0])

# ------------------------------------------------------------------ street furniture

static func tree(kind: int) -> ArrayMesh:
	var m := Vox.new()
	var sway := func(amount: float) -> void:            # marks the blocks added since the last call
		for k in range(m._uv2.size()):
			if m._uv2[k] == Vector2.ZERO:
				m._uv2[k] = Vector2(amount + 0.0001, 0)
	var bark := Color(0.50, 0.30, 0.17)
	var g := [Color(0.22, 0.56, 0.13), Color(0.32, 0.70, 0.16), Color(0.47, 0.83, 0.22)]
	match kind:
		0:                                          # round street tree
			m.box(Vector3(0, 1.6, 0), Vector3(0.8, 3.4, 0.8), bark, Vox.WOOD)
			m.beam(Vector3(0, 2.6, 0), Vector3(1.4, 3.9, 0.3), 0.45, bark)
			sway.call(0.0)
			for q in [[Vector3(0, 4.7, 0), Vector3(5.4, 2.2, 4.4), 0], [Vector3(0, 4.8, 0), Vector3(4.2, 2.0, 5.6), 0], [Vector3(0.3, 6.4, 0.2), Vector3(4.4, 1.8, 4.2), 1], [Vector3(-0.3, 7.7, -0.2), Vector3(2.9, 1.2, 2.8), 2],
					[Vector3(2.0, 5.9, 1.4), Vector3(1.8, 1.6, 1.8), 2], [Vector3(-2.1, 5.7, 1.2), Vector3(1.6, 1.5, 1.9), 1], [Vector3(-1.4, 6.1, -2.0), Vector3(2.0, 1.4, 1.4), 2], [Vector3(1.6, 3.6, -1.6), Vector3(1.8, 1.2, 1.8), 0]]:
				m.box(q[0], q[1], g[q[2]], Vox.GRASS, true)
			sway.call(1.0)
		1:                                          # tall, narrow
			m.box(Vector3(0, 1.4, 0), Vector3(0.7, 3.0, 0.7), bark, Vox.WOOD)
			sway.call(0.0)
			for q in [[Vector3(0, 4.1, 0), Vector3(3.4, 2.6, 3.0), 0], [Vector3(0.2, 6.3, 0), Vector3(3.0, 2.2, 3.4), 1], [Vector3(0, 8.2, 0.1), Vector3(2.4, 1.8, 2.2), 1], [Vector3(0, 9.6, 0), Vector3(1.4, 1.2, 1.4), 2], [Vector3(1.4, 5.2, 1.0), Vector3(1.2, 1.2, 1.2), 2]]:
				m.box(q[0], q[1], g[q[2]], Vox.GRASS, true)
			sway.call(1.0)
		2:                                          # big old park tree
			m.box(Vector3(0, 2.2, 0), Vector3(1.4, 4.8, 1.3), bark, Vox.WOOD)
			m.beam(Vector3(0, 3.2, 0), Vector3(-2.6, 5.4, 0.5), 0.7, bark)
			m.beam(Vector3(0, 3.6, 0), Vector3(2.5, 5.6, -0.6), 0.7, bark)
			m.box(Vector3(0.7, 0.3, 0.5), Vector3(0.9, 0.7, 0.9), bark.darkened(0.1), Vox.WOOD)
			sway.call(0.0)
			for q in [[Vector3(0, 6.6, 0), Vector3(8.0, 2.8, 6.6), 0], [Vector3(0, 6.8, 0), Vector3(6.2, 2.4, 8.4), 0], [Vector3(0.6, 8.8, 0.2), Vector3(6.2, 2.2, 5.8), 1], [Vector3(-0.4, 10.6, -0.3), Vector3(4.0, 1.6, 4.2), 2],
					[Vector3(3.4, 8.0, 2.2), Vector3(2.4, 2.0, 2.4), 2], [Vector3(-3.6, 8.0, 1.8), Vector3(2.4, 2.2, 2.6), 1], [Vector3(-2.4, 8.6, -3.0), Vector3(2.8, 1.8, 2.0), 2], [Vector3(2.8, 5.1, -2.6), Vector3(2.6, 1.6, 2.4), 0], [Vector3(-2.8, 5.0, 2.8), Vector3(2.4, 1.5, 2.2), 0]]:
				m.box(q[0], q[1], g[q[2]], Vox.GRASS, true)
			sway.call(1.0)
		3:                                          # cherry blossom, for a little pink
			m.box(Vector3(0, 1.5, 0), Vector3(0.7, 3.2, 0.7), bark.darkened(0.2), Vox.WOOD)
			m.beam(Vector3(0, 2.4, 0), Vector3(-1.5, 4.0, 0.2), 0.4, bark.darkened(0.2))
			sway.call(0.0)
			var p := [Color(0.90, 0.42, 0.66), Color(0.98, 0.58, 0.78), Color(1.0, 0.76, 0.88)]
			for q in [[Vector3(0, 4.5, 0), Vector3(5.0, 1.8, 4.2), 0], [Vector3(0.2, 5.9, 0), Vector3(4.2, 1.6, 4.4), 1], [Vector3(-0.2, 7.0, 0), Vector3(2.6, 1.1, 2.8), 2], [Vector3(1.9, 5.3, 1.5), Vector3(1.6, 1.4, 1.6), 2], [Vector3(-1.9, 5.2, -1.4), Vector3(1.7, 1.4, 1.7), 1]]:
				m.box(q[0], q[1], p[q[2]], Vox.GRASS, true)
			sway.call(1.0)
	return m.build(true)

## Two-arm street lamp.
static func lamp_post(m: RefCounted) -> void:
	m.box(Vector3(0, 0.4, 0), Vector3(0.9, 0.9, 0.9), STEEL.lightened(0.08))
	m.box(Vector3(0, 4.2, 0), Vector3(0.28, 7.6, 0.28), STEEL)
	m.box(Vector3(0, 7.9, 0), Vector3(3.6, 0.22, 0.26), STEEL)
	for x in [-1.6, 1.6]:
		m.box(Vector3(x, 7.45, 0), Vector3(0.8, 0.6, 0.8), Color(1.0, 0.92, 0.62), Vox.PLAIN, true)
		m.box(Vector3(x, 7.85, 0), Vector3(1.0, 0.24, 1.0), STEEL)

## Traffic light; the three lamps go to the signals mesh. Faces +Z.
static func traffic_light(m: RefCounted, lamps: RefCounted, at: Vector3, yaw: float, phase: float) -> void:
	var keep: Transform3D = m.xf
	m.xf = Transform3D(Basis(Vector3.UP, yaw), at)
	m.box(Vector3(0, 2.8, 0), Vector3(0.28, 5.6, 0.28), STEEL)
	m.box(Vector3(0, 0.3, 0), Vector3(0.7, 0.6, 0.7), STEEL.lightened(0.1))
	m.box(Vector3(0, 5.9, 0.1), Vector3(1.1, 3.0, 0.8), Color(0.13, 0.14, 0.20))
	m.box(Vector3(0, 5.9, -0.36), Vector3(1.6, 3.5, 0.1), Color(0.96, 0.80, 0.20))
	for k in 3:
		m.box(Vector3(0, 5.42 + k * 0.92, 0.62), Vector3(0.8, 0.12, 0.36), Color(0.13, 0.14, 0.20))
		for side in [[0.52, Vector3.BACK]]:
			var y := 5.0 + k * 0.92
			var o := Vector3(0, y, float(side[0]))
			var id := Vector2(k, phase)
			lamps.xf = m.xf
			lamps.quad([o + Vector3(-0.34, -0.34, 0), o + Vector3(0.34, -0.34, 0), o + Vector3(0.34, 0.34, 0), o + Vector3(-0.34, 0.34, 0)], side[1], [Color.WHITE],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [id, id, id, id])
	m.xf = keep

static func bench(m: RefCounted) -> void:
	for x in [-1.5, 1.5]:
		m.box(Vector3(x, 0.45, 0), Vector3(0.3, 0.9, 1.1), STEEL)
		m.box(Vector3(x, 1.4, -0.5), Vector3(0.3, 1.2, 0.2), STEEL)
	for k in 3:
		m.box(Vector3(0, 0.95, -0.35 + k * 0.38), Vector3(3.8, 0.16, 0.3), WOOD, Vox.WOOD, true)
	for k in 2:
		m.box(Vector3(0, 1.4 + k * 0.45, -0.42), Vector3(3.8, 0.34, 0.16), WOOD.lightened(0.1), Vox.WOOD)

## Bench under a small timber roof, like the one beside the grid on the postcard.
static func shelter(m: RefCounted) -> void:
	for x in [-2.4, 2.4]:
		m.box(Vector3(x, 1.8, -0.9), Vector3(0.3, 3.6, 0.3), WOOD.darkened(0.2), Vox.WOOD)
	for k in 3:
		m.box(Vector3(0, 3.5 + k * 0.4, -0.5), Vector3(6.2 - k * 1.1, 0.4, 3.8 - k * 1.0), Color(0.95, 0.66, 0.22).darkened(0.07 * (k % 2)), Vox.WOOD, true)
	bench(m)

static func planter(m: RefCounted, flora: RefCounted, at: Vector3, yaw: float, length: float, plants: Array, rng: RandomNumberGenerator) -> void:
	var keep: Transform3D = m.xf
	var b := Basis(Vector3.UP, yaw)
	m.xf = Transform3D(b, at)
	m.box(Vector3(0, 0.45, 0), Vector3(length, 1.0, 1.9), CONCRETE, Vox.WOOD)
	m.box(Vector3(0, 0.9, 0), Vector3(length + 0.3, 0.25, 2.2), CONCRETE.lightened(0.25), Vox.WOOD)
	m.box(Vector3(0, 1.04, 0), Vector3(length - 0.5, 0.1, 1.5), Color(0.30, 0.20, 0.15), Vox.WOOD)
	m.xf = keep
	var n := maxi(2, int(length / 1.5))
	for k in n:
		var x := -length * 0.5 + (k + 0.5) * length / n
		Shared.cutout(flora, PLANTS[plants[k % plants.size()]], at + b * Vector3(x, 0.95, rng.randf_range(-0.2, 0.2)), rng.randf_range(0.65, 0.85), yaw + rng.randf_range(0.3, 1.2), rng.randf())

static func car(kind: int) -> ArrayMesh:
	var m := Vox.new()
	var paint: Color = [Color(1.0, 0.80, 0.12), Color(0.20, 0.50, 0.95), Color(0.95, 0.95, 1.0)][kind]
	if kind == 2:                                   # delivery van
		m.box(Vector3(0, 1.5, 0.5), Vector3(2.3, 2.3, 4.4), paint)
		m.box(Vector3(0, 1.1, -2.2), Vector3(2.2, 1.4, 1.2), paint)
		m.box(Vector3(0, 1.9, -1.9), Vector3(2.1, 0.8, 0.8), Color(0.18, 0.36, 0.60))
		m.box(Vector3(0, 1.5, 0.5), Vector3(2.36, 0.5, 4.2), Color(0.95, 0.30, 0.50))
	else:
		m.box(Vector3(0, 0.85, 0), Vector3(2.1, 0.9, 4.6), paint)
		m.box(Vector3(0, 1.55, 0.2), Vector3(1.8, 0.8, 2.4), Color(0.18, 0.36, 0.60))
		m.box(Vector3(0, 2.0, 0.2), Vector3(1.8, 0.16, 2.2), paint)
		if kind == 0:
			m.box(Vector3(0, 2.25, 0.2), Vector3(0.9, 0.35, 0.4), Color(0.12, 0.13, 0.2))
			m.box(Vector3(0, 0.95, 0), Vector3(2.16, 0.24, 2.6), Color(0.12, 0.13, 0.2))
	for x in [-1.0, 1.0]:
		for z in [-1.5, 1.5]:
			m.box(Vector3(x, 0.4, z), Vector3(0.4, 0.8, 0.9), Color(0.10, 0.10, 0.15))
	m.box(Vector3(0, 0.95, 2.32 if kind < 2 else 2.72), Vector3(1.8, 0.24, 0.06), Color(0.95, 0.12, 0.14))
	return m.build()

## Three-tier fountain: stone goes to `m`, water to `w`.
static func fountain(m: RefCounted, w: RefCounted) -> void:
	var water := func(c: Vector3, s: Vector3, kind: float) -> void:
		var h := s * 0.5
		var id := Vector2(kind, 0)
		for f in [[Vector3.BACK, Vector3.RIGHT * h.x, h.z], [Vector3.FORWARD, Vector3.RIGHT * h.x, h.z], [Vector3.RIGHT, Vector3.BACK * h.z, h.x], [Vector3.LEFT, Vector3.BACK * h.z, h.x]]:
			var u: Vector3 = f[1]
			var o: Vector3 = c + (f[0] as Vector3) * float(f[2])
			var v := Vector3.UP * h.y
			if kind > 0.5:
				w.quad([o - u - v, o + u - v, o + u + v, o - u + v], f[0], [Color.WHITE], [Vector2(-u.length(), -h.y), Vector2(u.length(), -h.y), Vector2(u.length(), h.y), Vector2(-u.length(), h.y)], [id, id, id, id])
		w.quad([c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)], Vector3.UP, [Color.WHITE],
			[Vector2(-h.x, -h.z), Vector2(h.x, -h.z), Vector2(h.x, h.z), Vector2(-h.x, h.z)], [id, id, id, id])
	var stone := Color(0.80, 0.82, 0.92)
	for q in [Vector3(17.0, 1.1, 11.0), Vector3(14.0, 1.1, 14.0), Vector3(11.0, 1.1, 17.0)]:      # stepped round basin
		m.box(Vector3(0, 0.5, 0), q, stone, Vox.WOOD)
		m.box(Vector3(0, 1.1, 0), Vector3(q.x + 0.5, 0.25, q.z + 0.5), stone.lightened(0.3), Vox.WOOD)
	for q in [Vector3(15.2, 0.1, 9.2), Vector3(12.2, 0.1, 12.2), Vector3(9.2, 0.1, 15.2)]:
		water.call(Vector3(0, 1.27, 0), q, 0.0)
	m.box(Vector3(0, 2.2, 0), Vector3(2.4, 2.4, 2.4), stone, Vox.WOOD)
	m.box(Vector3(0, 3.5, 0), Vector3(7.0, 0.5, 5.0), stone.lightened(0.25), Vox.WOOD, true)
	m.box(Vector3(0, 3.5, 0), Vector3(5.0, 0.52, 7.0), stone.lightened(0.25), Vox.WOOD, true)
	water.call(Vector3(0, 3.82, 0), Vector3(5.6, 0.1, 5.6), 0.0)
	m.box(Vector3(0, 4.9, 0), Vector3(1.2, 2.4, 1.2), stone, Vox.WOOD)
	m.box(Vector3(0, 6.1, 0), Vector3(3.2, 0.4, 3.2), stone.lightened(0.25), Vox.WOOD, true)
	water.call(Vector3(0, 7.5, 0), Vector3(0.8, 2.6, 0.8), 1.0)                                     # top jet
	water.call(Vector3(0, 6.7, 0), Vector3(1.6, 0.9, 1.6), 1.0)
	for s in [Vector3(1.7, 0, 0), Vector3(-1.7, 0, 0), Vector3(0, 0, 1.7), Vector3(0, 0, -1.7)]:
		water.call(s + Vector3(0, 5.0, 0), Vector3(0.7, 2.3, 0.7), 1.0)                             # overflow, tier 1
		water.call(s * 2.15 + Vector3(0, 2.5, 0), Vector3(1.0, 2.3, 1.0), 1.0)                      # overflow, tier 2
	for k in 8:                                                                                     # ring of small jets
		var a := TAU * (k + 0.5) / 8.0
		water.call(Vector3(cos(a) * 5.6, 2.2, sin(a) * 5.6), Vector3(0.5, 1.9 + 0.6 * (k % 2), 0.5), 1.0)
		water.call(Vector3(cos(a) * 4.8, 3.2, sin(a) * 4.8), Vector3(0.5, 0.7, 0.5), 1.0)

## Big street billboard on two legs; the picture goes to the screens mesh. Faces +Z.
static func board(m: RefCounted, s: RefCounted, at: Vector3, yaw: float, w: float, first: int, frames: int) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := w * 0.5
	var keep: Transform3D = m.xf
	m.xf = Transform3D(b, at)
	var y := 3.4 + h * 0.5
	for x in [-w * 0.32, w * 0.32]:
		m.box(Vector3(x, (3.4 + h) * 0.5, -0.6), Vector3(0.6, 3.4 + h, 0.6), STEEL)
		m.box(Vector3(x, 0.4, -0.6), Vector3(1.4, 0.9, 1.4), GREY)
	m.box(Vector3(0, y, -0.2), Vector3(w + 0.9, h + 0.9, 0.5), STEEL, Vox.PLAIN, true)
	m.box(Vector3(0, y + h * 0.5 + 0.6, -0.1), Vector3(w + 1.2, 0.3, 0.8), CYAN)
	m.xf = keep
	screen(s, at + b * Vector3(0, y, 0.08), b, w, h, first, frames)

# ------------------------------------------------------------------ railway

const DECK := 13.0                                  # height of the rails

## One span of the viaduct between two points of the line.
static func viaduct(m: RefCounted, a: Vector3, b: Vector3, pillar: bool) -> void:
	var d := b - a
	m.xf = Transform3D(Basis.looking_at(d, Vector3.UP), (a + b) * 0.5)
	var l := d.length() + 0.3
	m.box(Vector3(0, -1.0, 0), Vector3(10.6, 1.1, l), CONCRETE, Vox.WOOD, true)
	m.box(Vector3(0, -1.9, 0), Vector3(6.4, 0.8, l), CONCRETE.darkened(0.2), Vox.WOOD, true)
	for x in [-5.1, 5.1]:
		m.box(Vector3(x, 0.1, 0), Vector3(0.5, 1.3, l), CONCRETE.lightened(0.2), Vox.WOOD, true)
		m.box(Vector3(x * 1.06, -0.95, 0), Vector3(0.1, 0.35, l), Color(0.24, 0.54, 0.95))
	for x in [-3.1, -1.5, 1.5, 3.1]:
		m.box(Vector3(x, -0.35, 0), Vector3(0.22, 0.25, l), STEEL)
	if pillar:
		m.box(Vector3(0, -3.0, 0), Vector3(8.4, 1.6, 2.6), CONCRETE, Vox.WOOD, true)
		m.box(Vector3(0, -DECK * 0.5 - 1.6, 0), Vector3(2.8, DECK - 3.0, 2.2), CONCRETE.darkened(0.06), Vox.WOOD)
		m.box(Vector3(0, -DECK + 0.5, 0), Vector3(3.8, 1.4, 3.2), CONCRETE.darkened(0.14), Vox.WOOD)
	m.xf = Transform3D.IDENTITY

## One carriage, 17 m long, nose towards -Z, wheels at y = 0. Symmetrical front and back.
static func carriage() -> ArrayMesh:
	var m := Vox.new()
	var glass := Color(0.12, 0.34, 0.62)
	m.box(Vector3(0, 0.5, 0), Vector3(3.0, 0.8, 16.2), STEEL, Vox.PLAIN, true)
	m.box(Vector3(0, 2.5, 0), Vector3(3.6, 3.4, 16.8), WHITE)
	m.box(Vector3(0, 4.35, 0), Vector3(2.9, 0.4, 16.2), GREY.lightened(0.2))
	m.box(Vector3(0, 1.25, 0), Vector3(3.68, 0.55, 16.86), RED)
	m.box(Vector3(0, 3.95, 0), Vector3(3.68, 0.34, 16.86), RED)
	for k in 6:
		for x in [-1.82, 1.82]:
			m.box(Vector3(x, 2.85, -6.6 + k * 2.64), Vector3(0.1, 1.3, 1.9), glass)
	for z in [-8.42, 8.42]:
		m.box(Vector3(0, 2.8, z), Vector3(2.8, 1.5, 0.1), glass)
		for x in [-1.2, 1.2]:
			m.box(Vector3(x, 1.75, z), Vector3(0.5, 0.35, 0.14), Color(1.0, 0.95, 0.7))
	return m.build()

# ------------------------------------------------------------------ airship

## Nose towards +X, so the writing faces the boulevard. Text quads go to `s`.
static func airship(m: RefCounted, s: RefCounted) -> void:
	var rings := [[-19.0, 1.4], [-16.5, 3.4], [-12.5, 5.2], [-7.0, 6.4], [0.0, 6.9], [7.0, 6.5], [12.0, 5.4], [15.5, 3.9], [18.0, 2.0], [19.2, 0.6]]
	for r in rings.size() - 1:
		var x0: float = rings[r][0]
		var x1: float = rings[r + 1][0]
		var rad := (float(rings[r][1]) + float(rings[r + 1][1])) * 0.5
		for k in 12:                                 # stepped rings keep it blocky
			var a0 := TAU * (k - 0.5) / 12.0
			var a1 := TAU * (k + 0.5) / 12.0
			var mid := TAU * k / 12.0
			var n := Vector3(0, sin(mid), cos(mid))
			var c := Color(0.12, 0.30, 0.86)
			if sin(mid) > 0.72:
				c = WHITE
			elif sin(mid) < -0.72:
				c = Color(0.78, 0.82, 0.94)
			c = c.darkened(clampf(0.16 - sin(mid) * 0.16, 0.0, 0.3))
			c.a = Vox.PLAIN
			var p := func(x: float, a: float, q: float) -> Vector3: return Vector3(x, sin(a) * q, cos(a) * q)
			var z := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
			m.quad([p.call(x0, a0, rad), p.call(x1, a0, rad), p.call(x1, a1, rad), p.call(x0, a1, rad)], n, [c], z)
			m.quad([Vector3(x0, 0, 0), p.call(x0, a0, rad), p.call(x0, a1, rad), Vector3(x0, 0, 0)], Vector3.LEFT, [c.darkened(0.1)], z)
			m.quad([Vector3(x1, 0, 0), p.call(x1, a0, rad), p.call(x1, a1, rad), Vector3(x1, 0, 0)], Vector3.RIGHT, [c.lightened(0.08)], z)
	for q in [[Vector3(-16.5, 5.0, 0), Vector3(6.0, 5.5, 0.5)], [Vector3(-16.5, -5.0, 0), Vector3(6.0, 5.5, 0.5)], [Vector3(-16.5, 0, 5.0), Vector3(6.0, 0.5, 5.5)], [Vector3(-16.5, 0, -5.0), Vector3(6.0, 0.5, 5.5)]]:
		m.box(q[0], q[1], Color(0.20, 0.44, 0.96), Vox.PLAIN, true)
	for side in [0.0, PI]:
		var b := Basis(Vector3.UP, side) * Basis(Vector3.RIGHT, PI / 6.0)     # tilted down, towards the street
		name_plate(s, b * Vector3(0, 0, 6.7), b, 17.0)
	m.box(Vector3(1.0, -8.0, 0), Vector3(9.0, 1.8, 2.6), WHITE.darkened(0.05), Vox.PLAIN, true)
	m.box(Vector3(1.4, -7.7, 0), Vector3(8.4, 0.7, 2.7), Color(0.12, 0.34, 0.62))
	m.box(Vector3(1.0, -9.0, 0), Vector3(7.0, 0.3, 2.0), CYAN, Vox.PLAIN, true)

# ------------------------------------------------------------------ over the road

## Glass footbridge across the track. Runs along Z; feet stand outside the barriers.
static func footbridge(m: RefCounted, span: float) -> void:
	for s in [-1.0, 1.0]:
		var z := span * 0.5 * float(s)
		m.box(Vector3(0, 5.6, z), Vector3(4.6, 11.2, 4.0), CONCRETE, Vox.WOOD)
		m.box(Vector3(0, 0.6, z), Vector3(5.4, 1.4, 4.8), CONCRETE.darkened(0.15), Vox.WOOD)
		m.box(Vector3(0, 8.0, z), Vector3(4.8, 0.6, 4.2), Color(0.24, 0.54, 0.95))
		m.box(Vector3(0, 16.2, z), Vector3(5.6, 1.0, 5.0), RED)
		m.box(Vector3(0, 13.4, z), Vector3(4.6, 4.8, 4.0), WHITE)
	m.box(Vector3(0, 11.5, 0), Vector3(5.2, 1.2, span), WHITE, Vox.PLAIN, true)
	m.box(Vector3(0, 15.4, 0), Vector3(5.2, 0.5, span), WHITE, Vox.PLAIN, true)
	m.box(Vector3(0, 13.6, 0), Vector3(4.2, 3.2, span), Color(0.30, 0.66, 0.96), Vox.PLAIN, true)
	var n := int(span / 4.0)
	for k in n:
		m.box(Vector3(0, 13.6, -span * 0.5 + (k + 0.5) * span / n), Vector3(4.5, 3.2, 0.35), WHITE)

# ------------------------------------------------------------------ start gantry

static func gantry(m: RefCounted, s: RefCounted, z0: float) -> void:
	for side in [-1.0, 1.0]:
		var z := z0 * float(side)
		m.box(Vector3(0, 0.6, z), Vector3(2.5, 1.3, 2.3), GREY, Vox.WOOD)
		m.box(Vector3(0, 5.4, z), Vector3(1.7, 8.6, 1.7), WHITE, Vox.WOOD)
		m.box(Vector3(0, 1.5, z), Vector3(1.86, 0.5, 1.86), RED)
		for k in 3:
			m.box(Vector3(0, 3.0 + k * 2.2, z), Vector3(1.84, 0.2, 1.84), Color(0.70, 0.72, 0.84))
		for x in [-0.88, 0.88]:                      # cyan light strips on both faces
			m.box(Vector3(x, 5.0, z), Vector3(0.08, 6.6, 0.4), CYAN)
		m.beam(Vector3(0, 6.2, z - 0.8 * float(side)), Vector3(0, 8.0, z - 2.8 * float(side)), 0.3, STEEL, Vox.PLAIN)
	var wide := z0 * 2.0 + 1.7
	m.box(Vector3(0, 8.75, 0), Vector3(1.3, 1.9, wide), WHITE, Vox.PLAIN, true)
	var n := 42
	for k in n:
		for row in 2:
			var z := -wide * 0.5 + (k + 0.5) * wide / n
			if (k + row) % 2 == 0 and absf(z) > 6.0:
				for x in [-0.67, 0.67]:
					m.box(Vector3(x, 8.35 + row * 0.8, z), Vector3(0.06, 0.8, wide / n), Color(0.08, 0.08, 0.13))
	m.box(Vector3(0, 7.72, 0), Vector3(1.5, 0.16, wide), CYAN, Vox.PLAIN, true)
	m.box(Vector3(0, 10.2, 0), Vector3(2.0, 1.0, wide + 2.2), RED, Vox.WOOD, true)
	m.box(Vector3(0, 10.8, 0), Vector3(1.6, 0.22, wide + 1.8), Color(1.0, 0.34, 0.30))
	for k in 7:
		m.box(Vector3(0, 10.2, -15.0 + k * 5.0), Vector3(2.1, 1.04, 0.3), Color(0.62, 0.07, 0.10))
	m.box(Vector3(0, 8.7, 0), Vector3(1.9, 2.1, 11.8), STEEL, Vox.PLAIN, true)               # lamp housing
	for y in [7.66, 9.74]:
		m.box(Vector3(0, y, 0), Vector3(2.1, 0.18, 12.1), Color(0.28, 0.30, 0.42), Vox.PLAIN, true)
	for k in 5:
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 8.7, -4.4 + k * 2.2), Vector3(0.2, 1.65, 1.8), Color(0.06, 0.07, 0.12))
	# name plates in the checkered band, on both faces
	for side in [-1.0, 1.0]:
		for x in [-1.0, 1.0]:
			m.box(Vector3(0.72 * float(x), 8.75, 10.6 * float(side)), Vector3(0.12, 1.9, 6.6), STEEL)
			name_plate(s, Vector3(0.8 * float(x), 8.75, 10.6 * float(side)), Basis(Vector3.UP, PI * 0.5 * float(x)), 6.4)
