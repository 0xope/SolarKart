extends RefCounted

## Models for Volcano Rush: rocks, torches, ruins, banners, gantry. Build tool only.
## Palms and cut-out plants come from TropicalRingProps.gd.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")

const BASALT := Color(0.50, 0.38, 0.45)
const STONE := Color(0.66, 0.53, 0.54)
const CHAR := Color(0.26, 0.19, 0.24)
const IRON := Color(0.20, 0.16, 0.21)
const RED := Color(0.86, 0.15, 0.10)
const ORANGE := Color(1.0, 0.50, 0.10)
const PALE := Color(0.93, 0.87, 0.85)

# regions of the Ember flora sheet (128 px)
const PLANTS := {"ash": Rect2(0, 0, 32, 24), "fern": Rect2(32, 0, 32, 24), "lily": Rect2(64, 0, 32, 24), "coal": Rect2(96, 0, 32, 24),
	"dry": Rect2(0, 24, 32, 24), "ember": Rect2(32, 24, 32, 24), "yucca": Rect2(64, 24, 32, 24), "fire": Rect2(96, 24, 32, 24)}
const CLOTH := [Rect2(0, 72, 16, 40), Rect2(16, 72, 16, 40)]
const CHECKER := Rect2(32, 72, 24, 16)
const CRACK := Rect2(64, 72, 48, 48)

static func boulder(m: RefCounted, at: Vector3, s: float, yaw: float, k: int) -> void:
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at)
	var c: Color = [BASALT, STONE.darkened(0.1), Color(0.54, 0.35, 0.36)][k % 3]
	match k % 5:
		0:
			m.box(Vector3(0, 0.7, 0), Vector3(3.0, 1.6, 2.2), c, Vox.ROCK)
			m.box(Vector3(-0.3, 1.8, 0.1), Vector3(1.9, 0.8, 1.5), c.lightened(0.10), Vox.ROCK)
			m.box(Vector3(1.6, 0.3, 0.7), Vector3(1.1, 0.9, 1.2), c.darkened(0.14), Vox.ROCK)
		1:
			m.box(Vector3(0, 0.45, 0), Vector3(3.8, 1.0, 2.6), c.darkened(0.1), Vox.ROCK)
			m.box(Vector3(0.2, 1.2, 0), Vector3(2.8, 0.7, 2.0), c, Vox.ROCK)
		2:
			m.box(Vector3(0, 1.4, 0), Vector3(1.6, 3.0, 1.5), c, Vox.ROCK)
			m.box(Vector3(0.1, 3.2, 0), Vector3(1.0, 1.0, 0.9), c.lightened(0.10), Vox.ROCK)
			m.box(Vector3(-1.1, 0.5, 0.3), Vector3(1.1, 1.2, 1.2), c.darkened(0.12), Vox.ROCK)
		3:
			m.box(Vector3(0, 0.35, 0), Vector3(1.5, 0.8, 1.2), c, Vox.ROCK)
			m.box(Vector3(1.3, 0.25, 0.5), Vector3(0.8, 0.6, 0.8), c.lightened(0.08), Vox.ROCK)
		4:                                          # split rock, still hot inside
			m.box(Vector3(-1.0, 0.8, 0), Vector3(1.6, 1.8, 2.4), c, Vox.ROCK)
			m.box(Vector3(1.0, 0.7, 0), Vector3(1.6, 1.5, 2.2), c.lightened(0.06), Vox.ROCK)
			m.box(Vector3(0, 0.5, 0), Vector3(0.5, 1.1, 1.9), ORANGE)
	m.xf = keep

## Tall basalt columns, like organ pipes.
static func columns(m: RefCounted, h: float, rng: RandomNumberGenerator) -> void:
	for k in 9:
		var a := TAU * k / 8.0
		var p := Vector3.ZERO if k == 8 else Vector3(cos(a), 0, sin(a)) * 1.9
		var y := h * (1.0 if k == 8 else rng.randf_range(0.45, 0.92))
		m.box(p + Vector3(0, y * 0.5, 0), Vector3(1.5, y, 1.5), BASALT.lightened(rng.randf_range(-0.04, 0.10)), Vox.ROCK)
		m.box(p + Vector3(0, y + 0.1, 0), Vector3(1.6, 0.25, 1.6), Color(0.56, 0.31, 0.25), Vox.ROCK)

static func dead_tree(m: RefCounted) -> void:
	m.box(Vector3(0, 1.9, 0), Vector3(0.9, 4.0, 0.9), CHAR.lightened(0.05), Vox.WOOD)
	m.box(Vector3(0, 0.3, 0), Vector3(1.5, 0.7, 1.4), CHAR, Vox.WOOD)
	for b in [[Vector3(0, 3.2, 0), Vector3(2.1, 5.2, 0.6), 0.45], [Vector3(2.1, 5.2, 0.6), Vector3(2.5, 6.7, 0.2), 0.3], [Vector3(0, 3.7, 0), Vector3(-1.8, 5.5, -0.5), 0.42], [Vector3(-1.8, 5.5, -0.5), Vector3(-3.2, 6.1, 0.2), 0.28],
			[Vector3(0, 3.8, 0), Vector3(0.3, 6.6, 0.7), 0.4], [Vector3(-1.1, 4.7, -0.3), Vector3(-1.0, 6.3, -1.2), 0.26]]:
		m.beam(b[0], b[1], b[2], CHAR.lightened(0.07))
	for q in [Vector3(0.46, 1.6, 0.1), Vector3(-0.2, 2.6, 0.46), Vector3(0.1, 0.9, -0.46)]:
		m.box(q, Vector3(0.18, 0.5, 0.18), ORANGE)

## Fire bowl on a stone plinth. The flame goes to `fire` (Flame.gdshader).
static func torch(m: RefCounted, fire: RefCounted, at: Vector3, s: float, phase: float) -> void:
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(Basis.from_scale(Vector3.ONE * s), at)
	m.box(Vector3(0, 0.3, 0), Vector3(2.4, 0.8, 2.4), BASALT, Vox.ROCK)
	m.box(Vector3(0, 1.5, 0), Vector3(1.5, 2.0, 1.5), STONE, Vox.ROCK)
	m.box(Vector3(0, 2.75, 0), Vector3(2.7, 0.8, 2.7), BASALT.lightened(0.08), Vox.ROCK, true)
	m.box(Vector3(0, 3.2, 0), Vector3(2.3, 0.2, 2.3), ORANGE)
	m.xf = keep
	flame(fire, at + Vector3(0, 3.2, 0) * s, s, phase)

static func flame(fire: RefCounted, at: Vector3, s: float, phase: float) -> void:
	var blocks := [[Vector3(0, 0.35, 0), 1.7, 0.7, 0.0, 0.2], [Vector3(0.1, 1.0, -0.1), 1.35, 0.8, 0.2, 0.42], [Vector3(-0.1, 1.7, 0.1), 0.95, 0.8, 0.42, 0.7], [Vector3(0.05, 2.35, 0), 0.5, 0.8, 0.7, 1.0],
		[Vector3(0.6, 1.1, 0.45), 0.55, 0.9, 0.3, 0.6], [Vector3(-0.6, 0.95, -0.4), 0.5, 0.8, 0.28, 0.56]]
	for b in blocks:
		var c: Vector3 = at + (b[0] as Vector3) * s
		var w := float(b[1]) * 0.5 * s
		var hh := float(b[2]) * 0.5 * s
		var lo := Vector2(b[3], phase)
		var hi := Vector2(b[4], phase)
		var z := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		for f in [[Vector3.BACK, Vector3.RIGHT], [Vector3.FORWARD, Vector3.RIGHT], [Vector3.RIGHT, Vector3.BACK], [Vector3.LEFT, Vector3.BACK]]:
			var o: Vector3 = c + (f[0] as Vector3) * w
			var u: Vector3 = (f[1] as Vector3) * w
			var v := Vector3.UP * hh
			fire.quad([o - u - v, o + u - v, o + u + v, o - u + v], f[0], [Color.WHITE], z, [lo, lo, hi, hi])
		fire.quad([c + Vector3(-w, hh, -w), c + Vector3(w, hh, -w), c + Vector3(w, hh, w), c + Vector3(-w, hh, w)], Vector3.UP, [Color.WHITE], z, [hi, hi, hi, hi])

## T-pole with a hanging cloth, like the ones beside the grid.
static func banner(m: RefCounted, cloth: RefCounted, at: Vector3, yaw: float, which: int, phase: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(b, at)
	m.box(Vector3(0, 3.9, 0), Vector3(0.5, 7.8, 0.5), IRON, Vox.WOOD)
	m.box(Vector3(0, 0.35, 0), Vector3(1.4, 0.9, 1.4), BASALT, Vox.ROCK)
	m.box(Vector3(0, 7.2, 0), Vector3(3.9, 0.45, 0.5), IRON, Vox.WOOD, true)
	m.box(Vector3(0, 8.0, 0), Vector3(0.8, 0.7, 0.8), CHAR)
	for x in [-1.95, 1.95]:
		m.box(Vector3(x, 7.2, 0), Vector3(0.35, 0.75, 0.75), CHAR, Vox.PLAIN, true)
	m.xf = keep
	hang(cloth, CLOTH[which], at + b * Vector3(0, 6.95, 0.34), b, 2.9, 5.2, phase, 0.5)

## Cloth hanging from its top edge, in three pieces so it can swing.
static func hang(cloth: RefCounted, r: Rect2, top: Vector3, b: Basis, w: float, l: float, phase: float, loose: float) -> void:
	var u := b * Vector3(w * 0.5, 0, 0)
	for s in 3:
		var t0 := float(s) / 3.0
		var t1 := float(s + 1) / 3.0
		var a := top + Vector3.DOWN * l * t0
		var c := top + Vector3.DOWN * l * t1
		cloth.quad([c - u, c + u, a + u, a - u], b * Vector3.BACK, [Color.WHITE],
			[Shared._uv(r, 0, t1), Shared._uv(r, 1, t1), Shared._uv(r, 1, t0), Shared._uv(r, 0, t0)],
			[Vector2(t1 * loose, phase), Vector2(t1 * loose, phase), Vector2(t0 * loose, phase), Vector2(t0 * loose, phase)])

## Flag on a pole: fixed at the pole side, free at the other end.
static func flag(cloth: RefCounted, r: Rect2, at: Vector3, b: Basis, w: float, l: float, phase: float, loose := 0.9) -> void:
	for s in 4:
		var t0 := float(s) / 4.0
		var t1 := float(s + 1) / 4.0
		var a := at + b * Vector3(w * t0, 0, 0)
		var c := at + b * Vector3(w * t1, 0, 0)
		var d := Vector3.DOWN * l
		cloth.quad([a + d, c + d, c, a], b * Vector3.BACK, [Color.WHITE],
			[Shared._uv(r, t0, 1), Shared._uv(r, t1, 1), Shared._uv(r, t1, 0), Shared._uv(r, t0, 0)],
			[Vector2(t0 * loose, phase + t0 * 0.16), Vector2(t1 * loose, phase + t1 * 0.16), Vector2(t1 * loose, phase + t1 * 0.16), Vector2(t0 * loose, phase + t0 * 0.16)])

## Broken temple: a ring of snapped pillars on a cracked platform.
static func ruin(m: RefCounted, rng: RandomNumberGenerator) -> void:
	m.box(Vector3(0, 0.5, 0), Vector3(15, 1.2, 12), STONE.darkened(0.16), Vox.ROCK)
	m.box(Vector3(0, 1.2, 0), Vector3(13, 0.5, 10), STONE, Vox.ROCK)
	for x in [-5.2, -1.7, 1.7, 5.2]:
		for z in [-3.8, 3.8]:
			var y := rng.randf_range(2.0, 8.0)
			m.box(Vector3(x, 1.4 + y * 0.5, z), Vector3(1.5, y, 1.5), STONE.lightened(0.08), Vox.ROCK)
			m.box(Vector3(x, 1.7, z), Vector3(2.0, 0.6, 2.0), BASALT, Vox.ROCK)
			if y > 6.0:
				m.box(Vector3(x, 1.4 + y, z), Vector3(2.1, 0.7, 2.1), STONE.lightened(0.16), Vox.ROCK, true)
	m.box(Vector3(2.6, 2.0, 6.6), Vector3(5.4, 1.4, 1.4), STONE.lightened(0.04), Vox.ROCK)      # fallen pillar
	m.box(Vector3(0, 1.9, 0), Vector3(3.0, 1.0, 3.0), BASALT, Vox.ROCK)
	m.box(Vector3(0, 2.5, 0), Vector3(2.0, 0.3, 2.0), ORANGE)

## Small cone that the smoke comes out of.
static func vent(m: RefCounted) -> void:
	for k in 4:
		var w := 5.2 - k * 1.1
		m.box(Vector3(0, 0.45 + k * 0.85, 0), Vector3(w, 0.9, w * 0.9), BASALT.lightened(0.03 * k), Vox.ROCK)
	m.box(Vector3(0, 3.5, 0), Vector3(1.2, 0.25, 1.1), ORANGE)

## Floating island: upside-down stepped rock with a green top.
static func sky_island(m: RefCounted, r: float, rng: RandomNumberGenerator) -> void:
	m.box(Vector3(0, 0.0, 0), Vector3(r * 2.0, 2.4, r * 1.5), Color(0.56, 0.27, 0.22), Vox.ROCK, true)
	m.box(Vector3(0, 0.1, 0), Vector3(r * 1.5, 2.4, r * 2.0), Color(0.60, 0.30, 0.23), Vox.ROCK, true)
	m.box(Vector3(0, 1.4, 0), Vector3(r * 1.5, 0.7, r * 1.4), Color(0.36, 0.42, 0.16), Vox.GRASS)
	var y := -1.2
	var w := r * 1.7
	var k := 0
	while w > 1.4:
		var t := rng.randf_range(0.30, 0.46) * r
		var o := Vector3(rng.randf_range(-0.1, 0.1) * r, y - t * 0.5, rng.randf_range(-0.1, 0.1) * r)
		m.box(o, Vector3(w, t, w * 0.86), Color(0.42, 0.25, 0.27).darkened(0.07 * (k % 3)), Vox.ROCK, true)
		y -= t
		w *= rng.randf_range(0.60, 0.76)
		k += 1
	for q in 4:
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * r * 0.5
		m.box(p + Vector3(0, 2.6, 0), Vector3(r * 0.28, 2.0, r * 0.28), Color(0.40, 0.50, 0.18), Vox.GRASS)

## Warning board; the picture goes to the signs mesh. Faces +Z.
static func warning(m: RefCounted) -> void:
	for x in [-0.9, 0.9]:
		m.box(Vector3(x, 1.6, -0.1), Vector3(0.28, 3.4, 0.28), CHAR, Vox.WOOD)
	m.box(Vector3(0, 3.6, 0), Vector3(2.9, 2.9, 0.2), CHAR, Vox.PLAIN, true)

# ------------------------------------------------------------------ start gantry

static func gantry(m: RefCounted, fire: RefCounted, cloth: RefCounted, z0: float) -> void:
	for s in [-1.0, 1.0]:
		var z := z0 * float(s)
		m.box(Vector3(0, 0.6, z), Vector3(2.7, 1.3, 2.7), BASALT, Vox.ROCK)
		for k in 6:
			var w := 1.9 if k % 2 else 1.78
			m.box(Vector3(0, 1.8 + k * 1.15, z), Vector3(w, 1.15, w), PALE.darkened(0.06 * float(k % 2)), Vox.WOOD)
		m.box(Vector3(0, 2.0, z), Vector3(1.96, 0.35, 1.96), RED)
		m.box(Vector3(0, 8.05, z), Vector3(2.3, 0.5, 2.3), BASALT, Vox.ROCK)
		m.beam(Vector3(0, 5.6, z - 0.9 * float(s)), Vector3(0, 8.0, z - 3.4 * float(s)), 0.4, IRON)
		m.box(Vector3(0, 11.4, z), Vector3(2.3, 1.3, 2.3), BASALT, Vox.ROCK, true)          # fire bowls on both ends
		m.box(Vector3(0, 12.1, z), Vector3(1.9, 0.2, 1.9), ORANGE)
		flame(fire, Vector3(0, 12.1, z), 0.85, 0.3 + 0.35 * float(s))
		m.box(Vector3(0, 12.4, z - 3.6 * float(s)), Vector3(0.22, 3.6, 0.22), IRON)         # checkered flags
		flag(cloth, CHECKER, Vector3(0, 14.1, z - 3.6 * float(s)), Basis(Vector3.UP, PI * 0.5), 2.7, 1.8, 0.2 + 0.4 * float(s), 0.9)
	var wide := z0 * 2.0 + 1.6
	m.box(Vector3(0, 8.85, 0), Vector3(1.3, 1.9, wide), Color(0.95, 0.91, 0.90), Vox.PLAIN, true)
	var n := 40
	for k in n:
		for row in 2:
			var z := -wide * 0.5 + (k + 0.5) * wide / n
			if (k + row) % 2 == 0 and absf(z) > 5.9:
				for x in [-0.67, 0.67]:
					m.box(Vector3(x, 8.4 + row * 0.8, z), Vector3(0.06, 0.8, wide / n), Color(0.10, 0.08, 0.11))
	m.box(Vector3(0, 10.2, 0), Vector3(2.1, 1.0, wide + 2.4), ORANGE.darkened(0.08), Vox.WOOD, true)
	m.box(Vector3(0, 10.8, 0), Vector3(1.6, 0.22, wide + 2.0), Color(1.0, 0.68, 0.22))
	for k in 7:
		m.box(Vector3(0, 10.2, -13.5 + k * 4.5), Vector3(2.2, 1.04, 0.35), RED.darkened(0.1))
	m.box(Vector3(0, 8.75, 0), Vector3(1.9, 2.1, 11.6), Color(0.16, 0.09, 0.11), Vox.PLAIN, true)
	for y in [7.72, 9.78]:
		m.box(Vector3(0, y, 0), Vector3(2.1, 0.18, 11.9), RED, Vox.PLAIN, true)
	for k in 5:
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 8.75, -4.4 + k * 2.2), Vector3(0.2, 1.65, 1.8), Color(0.07, 0.05, 0.08))
