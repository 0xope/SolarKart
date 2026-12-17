extends RefCounted

## Models for Sunset Canyon: cacti, windmill, arches, timber banners, boards, gantry.
## Build tool only. Fences, rocks and cut-out plants come from TropicalRingProps.gd.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const Shared := preload("res://Game/Scripts/Tropical/TropicalRingProps.gd")

const WOOD := Color(0.50, 0.27, 0.15)
const WOOD_DARK := Color(0.34, 0.17, 0.11)
const WOOD_LIGHT := Color(0.68, 0.41, 0.21)
const RED := Color(0.86, 0.12, 0.14)
const IRON := Color(0.24, 0.17, 0.20)
const STONE := Color(0.86, 0.53, 0.34)

# regions of the desert flora atlas (128 px)
const PLANTS := {"dry": Rect2(0, 0, 32, 24), "sage": Rect2(32, 0, 32, 24), "bloom": Rect2(64, 0, 32, 24), "marigold": Rect2(96, 0, 32, 24),
	"straw": Rect2(0, 24, 32, 24), "gold": Rect2(32, 24, 32, 24), "yucca": Rect2(64, 24, 32, 24), "agave": Rect2(96, 24, 32, 24)}
const WEED := Rect2(0, 48, 24, 24)
const CLOTH := [Rect2(0, 72, 16, 40), Rect2(16, 72, 16, 40)]

# ------------------------------------------------------------------ cacti

## Ribbed column: two crossed blocks in two greens, with a lighter cap.
static func _rib(m: RefCounted, c: Vector3, h: float, w: float) -> void:
	var g := Color(0.28, 0.70, 0.26)
	m.box(c + Vector3(0, h * 0.5, 0), Vector3(w, h, w * 0.62), g, Vox.GRASS, true)
	m.box(c + Vector3(0, h * 0.5 - 0.06, 0), Vector3(w * 0.62, h, w), Color(0.42, 0.84, 0.32), Vox.GRASS, true)
	m.box(c + Vector3(0, h + 0.08, 0), Vector3(w * 0.56, 0.2, w * 0.56), Color(0.66, 0.96, 0.42), Vox.GRASS)

static func _arm(m: RefCounted, side: float, y: float, reach: float, up: float, w: float) -> void:
	m.box(Vector3(side * reach * 0.5, y, 0), Vector3(reach, w, w * 0.7), Color(0.28, 0.70, 0.26), Vox.GRASS, true)
	m.box(Vector3(side * reach * 0.5, y, 0), Vector3(reach * 0.96, w * 0.62, w), Color(0.42, 0.84, 0.32), Vox.GRASS, true)
	_rib(m, Vector3(side * reach, y - w * 0.5, 0), up, w)

static func cactus(kind: int) -> ArrayMesh:
	var m := Vox.new()
	match kind:
		0:                                          # classic saguaro
			_rib(m, Vector3.ZERO, 7.6, 1.5)
			_arm(m, 1.0, 3.6, 1.9, 2.9, 1.05)
			_arm(m, -1.0, 2.6, 1.9, 3.1, 1.05)
		1:                                          # tall with three arms
			_rib(m, Vector3.ZERO, 9.4, 1.5)
			_arm(m, 1.0, 5.2, 1.7, 2.5, 0.95)
			_arm(m, -1.0, 3.2, 2.1, 3.6, 1.05)
			m.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
			_arm(m, 1.0, 4.2, 1.7, 2.0, 0.9)
			m.xf = Transform3D.IDENTITY
		2:                                          # young column with a bud
			_rib(m, Vector3.ZERO, 4.6, 1.15)
			_arm(m, 1.0, 2.3, 1.2, 1.1, 0.8)
		3:                                          # barrel cactus with flowers
			m.box(Vector3(0, 0.75, 0), Vector3(1.9, 1.5, 1.3), Color(0.28, 0.70, 0.26), Vox.GRASS)
			m.box(Vector3(0, 0.75, 0), Vector3(1.3, 1.5, 1.9), Color(0.42, 0.84, 0.32), Vox.GRASS)
			m.box(Vector3(0, 1.6, 0), Vector3(1.0, 0.25, 1.0), Color(0.66, 0.96, 0.42), Vox.GRASS)
			for o in [Vector3(0.3, 1.8, 0.2), Vector3(-0.3, 1.8, -0.2), Vector3(0.1, 1.85, -0.4)]:
				m.box(o, Vector3(0.36, 0.3, 0.36), Color(1.0, 0.34, 0.56))
		4:                                          # prickly pear pads
			for q in [[Vector3(0, 0.8, 0), 1.7, 0.0], [Vector3(0.9, 2.1, 0.1), 1.35, 0.3], [Vector3(-0.8, 2.0, -0.1), 1.4, -0.4], [Vector3(0.2, 3.1, 0), 1.1, 0.1], [Vector3(-1.4, 3.1, 0.1), 0.9, 0.2]]:
				m.xf = Transform3D(Basis(Vector3.UP, float(q[2])), q[0])
				m.box(Vector3.ZERO, Vector3(float(q[1]), float(q[1]), 0.45), Color(0.36, 0.78, 0.30), Vox.GRASS, true)
				m.box(Vector3(0, float(q[1]) * 0.5 + 0.12, 0), Vector3(0.3, 0.26, 0.3), Color(1.0, 0.30, 0.40))
			m.xf = Transform3D.IDENTITY
	return m.build()

static func dead_tree(m: RefCounted) -> void:
	var c := Color(0.42, 0.27, 0.22)
	m.beam(Vector3(0, -0.2, 0), Vector3(0.2, 2.8, 0.1), 0.7, c)
	m.beam(Vector3(0.2, 2.6, 0.1), Vector3(-0.5, 5.4, 0.2), 0.48, c)
	m.beam(Vector3(0.2, 2.7, 0.1), Vector3(2.1, 4.6, -0.4), 0.4, c)
	m.beam(Vector3(2.0, 4.5, -0.4), Vector3(2.5, 6.1, -0.2), 0.28, c)
	m.beam(Vector3(1.5, 4.0, -0.2), Vector3(3.2, 4.5, 0.5), 0.26, c)
	m.beam(Vector3(-0.4, 5.0, 0.2), Vector3(-1.9, 6.4, 0.1), 0.3, c)
	m.beam(Vector3(-0.5, 5.2, 0.2), Vector3(0.3, 7.0, 0.3), 0.26, c)
	m.beam(Vector3(0.0, 1.8, 0.0), Vector3(-1.6, 3.2, -0.6), 0.32, c)

# ------------------------------------------------------------------ windmill

const MILL_TOP := 15.0

static func windmill_tower(m: RefCounted) -> void:
	var feet := []
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			feet.append(Vector3(x, 0, z))
			m.beam(Vector3(x * 2.6, -0.3, z * 2.6), Vector3(x * 0.55, MILL_TOP - 0.6, z * 0.55), 0.42, WOOD)
	var prev := 2.6
	for k in 5:
		var y := 0.4 + k * 2.9
		var w := lerpf(2.6, 0.55, y / MILL_TOP)
		var y1 := y + 2.9
		var w1 := lerpf(2.6, 0.55, minf(1.0, y1 / MILL_TOP))
		for s in [-1.0, 1.0]:
			m.beam(Vector3(-w, y, s * w), Vector3(w, y, s * w), 0.24, WOOD_LIGHT)
			m.beam(Vector3(s * w, y, -w), Vector3(s * w, y, w), 0.24, WOOD_LIGHT)
			if k < 4:
				m.beam(Vector3(-w, y, s * w), Vector3(w1, y1, s * w1), 0.2, WOOD_DARK)
				m.beam(Vector3(s * w, y, w), Vector3(s * w1, y1, -w1), 0.2, WOOD_DARK)
		prev = w
	m.box(Vector3(0, MILL_TOP - 0.7, 0), Vector3(2.8, 0.35, 2.8), WOOD_LIGHT, Vox.WOOD, true)
	m.box(Vector3(0, MILL_TOP + 0.3, 0.2), Vector3(0.9, 1.0, 2.4), IRON)
	# tail vane
	m.beam(Vector3(0, MILL_TOP + 0.3, -1.0), Vector3(0, MILL_TOP + 0.3, -4.6), 0.2, IRON, Vox.PLAIN)
	m.box(Vector3(0, MILL_TOP + 0.5, -4.6), Vector3(0.16, 1.9, 2.0), RED, Vox.WOOD, true)
	m.box(Vector3(0, MILL_TOP + 0.5, -4.6), Vector3(0.2, 0.4, 2.02), Color(0.96, 0.92, 0.9), Vox.WOOD, true)
	# water trough
	m.box(Vector3(4.4, 0.5, 0), Vector3(2.2, 1.2, 4.0), WOOD, Vox.WOOD)
	m.box(Vector3(4.4, 1.06, 0), Vector3(1.7, 0.14, 3.5), Color(0.26, 0.52, 0.66))

## Blade wheel, facing +Z, turning about Z.
static func windmill_wheel() -> ArrayMesh:
	var m := Vox.new()
	m.box(Vector3.ZERO, Vector3(0.9, 0.9, 0.6), RED, Vox.PLAIN, true)
	for k in 12:
		var a := TAU * k / 12.0
		m.xf = Transform3D(Basis(Vector3.BACK, a), Vector3.ZERO)
		m.beam(Vector3(0, 0.3, 0), Vector3(0, 4.0, 0), 0.14, IRON, Vox.PLAIN)
		var keep: Transform3D = m.xf
		m.xf = keep * Transform3D(Basis(Vector3.UP, 0.45), Vector3(0, 2.75, 0.05))
		m.box(Vector3.ZERO, Vector3(1.05, 2.5, 0.12), WOOD_LIGHT if k % 2 else Color(0.80, 0.52, 0.30), Vox.WOOD, true)
		m.xf = Transform3D.IDENTITY
	for k in 12:
		var a0 := TAU * k / 12.0
		var a1 := TAU * (k + 1) / 12.0
		m.beam(Vector3(cos(a0), sin(a0), 0) * 2.3, Vector3(cos(a1), sin(a1), 0) * 2.3, 0.14, IRON, Vox.PLAIN)
	return m.build()

# ------------------------------------------------------------------ stone

## Natural arch. Runs along X, centred on the origin, `span` between the feet.
## Stepped blocks, level strata, underside included (you drive or look beneath it).
static func arch(m: RefCounted, span: float, clear: float, thick: float, depth: float, rng: RandomNumberGenerator) -> void:
	var half := span * 0.5
	var foot := thick * 1.5
	var step := 2.0
	var x := -half - foot
	while x < half + foot - 0.01:
		var cx := x + step * 0.5
		var t := clampf(absf(cx) / half, 0.0, 1.0)
		var under := 0.0 if absf(cx) > half else clear * pow(1.0 - pow(t, 2.6), 0.5)
		var out := maxf(0.0, absf(cx) - half) / foot
		var top := clear + thick * (1.0 - 0.22 * t) - out * out * (clear * 0.75) + float(rng.randi_range(-1, 1)) * 0.6
		top = maxf(2.0, floorf(top / 1.2) * 1.2)
		under = floorf(under / 1.2) * 1.2
		var dd := depth * (1.0 + 0.5 * t) + float(rng.randi_range(0, 2)) * 0.8
		var y := under
		while y < top - 0.05:
			var y1 := minf(top, (floorf(y / 2.4 + 0.001) + 1.0) * 2.4)
			var band := int(floorf(y / 2.4 + 0.001))
			var c: Color = [STONE, STONE.darkened(0.14), STONE.lightened(0.10), STONE.darkened(0.06), STONE.darkened(0.22)][band % 5]
			m.box(Vector3(cx, (y + y1) * 0.5 - 0.2, 0), Vector3(step, y1 - y, dd - (band % 2) * 0.7), c, Vox.ROCK, y <= under + 0.01)
			y = y1
		x += step

## Balanced rock: a landmark that reads from far away.
static func hoodoo(m: RefCounted, h: float, rng: RandomNumberGenerator) -> void:
	var y := -0.3
	var k := 0
	while y < h:
		var t := y / h
		var w := lerpf(4.2, 1.9, t) + rng.randf_range(-0.4, 0.4)
		var c: Color = [STONE.darkened(0.12), STONE, STONE.darkened(0.24), STONE.lightened(0.08)][k % 4]
		m.box(Vector3(rng.randf_range(-0.2, 0.2), y + 0.9, rng.randf_range(-0.2, 0.2)), Vector3(w, 1.8, w * 0.9), c, Vox.ROCK)
		y += 1.8
		k += 1
	m.box(Vector3(0.2, y + 0.9, 0), Vector3(5.2, 2.0, 4.6), STONE.darkened(0.3), Vox.ROCK, true)
	m.box(Vector3(0.1, y + 2.2, 0.1), Vector3(3.6, 1.0, 3.2), STONE, Vox.ROCK)

static func boulder(m: RefCounted, at: Vector3, s: float, yaw: float, k: int) -> void:
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at)
	var c: Color = [Color(0.82, 0.47, 0.30), Color(0.72, 0.38, 0.27), Color(0.90, 0.57, 0.36)][k % 3]
	match k % 4:
		0:
			m.box(Vector3(0, 0.7, 0), Vector3(3.0, 1.6, 2.2), c, Vox.ROCK)
			m.box(Vector3(-0.3, 1.8, 0.1), Vector3(1.9, 0.8, 1.5), c.lightened(0.12), Vox.ROCK)
			m.box(Vector3(1.6, 0.3, 0.7), Vector3(1.1, 0.9, 1.2), c.darkened(0.14), Vox.ROCK)
		1:
			m.box(Vector3(0, 0.45, 0), Vector3(3.8, 1.0, 2.6), c.darkened(0.1), Vox.ROCK)
			m.box(Vector3(0.2, 1.2, 0), Vector3(3.0, 0.7, 2.1), c, Vox.ROCK)
			m.box(Vector3(0.1, 1.8, 0), Vector3(2.2, 0.6, 1.5), c.lightened(0.12), Vox.ROCK)
		2:
			m.box(Vector3(0, 1.2, 0), Vector3(1.6, 2.6, 1.5), c, Vox.ROCK)
			m.box(Vector3(0.1, 2.8, 0), Vector3(1.1, 0.8, 1.0), c.lightened(0.12), Vox.ROCK)
			m.box(Vector3(-1.1, 0.5, 0.3), Vector3(1.1, 1.2, 1.2), c.darkened(0.12), Vox.ROCK)
		3:
			m.box(Vector3(0, 0.35, 0), Vector3(1.5, 0.8, 1.2), c, Vox.ROCK)
			m.box(Vector3(1.3, 0.25, 0.5), Vector3(0.8, 0.6, 0.8), c.lightened(0.1), Vox.ROCK)
			m.box(Vector3(-0.9, 0.2, -0.6), Vector3(0.7, 0.5, 0.6), c.darkened(0.12), Vox.ROCK)
	m.xf = keep

# ------------------------------------------------------------------ trackside

## Timber frame with a hanging cloth (the cloth sways in the Flora shader). Faces +Z.
static func banner(m: RefCounted, cloth: RefCounted, at: Vector3, yaw: float, which: int, phase: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var keep: Transform3D = m.xf
	m.xf = keep * Transform3D(b, at)
	for x in [-1.9, 1.9]:
		m.box(Vector3(x, 3.5, 0), Vector3(0.5, 7.2, 0.5), WOOD, Vox.WOOD)
		m.box(Vector3(x, 0.3, 0), Vector3(0.9, 0.8, 0.9), WOOD_DARK, Vox.WOOD)
	m.box(Vector3(0, 7.0, 0), Vector3(5.4, 0.5, 0.6), WOOD_LIGHT, Vox.WOOD, true)
	m.box(Vector3(0, 7.4, 0), Vector3(4.6, 0.25, 0.4), WOOD_DARK, Vox.WOOD)
	m.box(Vector3(-2.5, 6.4, 0.2), Vector3(0.45, 0.6, 0.45), Color(1.0, 0.86, 0.45), Vox.PLAIN, true)
	m.xf = keep
	var r: Rect2 = CLOTH[which]
	var u := b * Vector3(1.15, 0, 0)
	for s in 3:
		var t0 := float(s) / 3.0
		var t1 := float(s + 1) / 3.0
		var o := at + b * Vector3(0, 0, 0.12)
		var y0 := 6.75 - t0 * 4.9
		var y1 := 6.75 - t1 * 4.9
		cloth.quad([o - u + Vector3.UP * y1, o + u + Vector3.UP * y1, o + u + Vector3.UP * y0, o - u + Vector3.UP * y0], b * Vector3.BACK, [Color.WHITE],
			[Shared._uv(r, 0, t1), Shared._uv(r, 1, t1), Shared._uv(r, 1, t0), Shared._uv(r, 0, t0)],
			[Vector2(t1 * 0.5, phase), Vector2(t1 * 0.5, phase), Vector2(t0 * 0.5, phase), Vector2(t0 * 0.5, phase)])

## Frame for an advert board; the picture quad is added by the builder. Faces +Z.
static func board_frame(m: RefCounted) -> void:
	for x in [-3.4, 3.4]:
		m.box(Vector3(x, 2.4, -0.35), Vector3(0.45, 5.0, 0.45), WOOD, Vox.WOOD)
		m.beam(Vector3(x, 3.4, -0.4), Vector3(x, 0.0, -2.2), 0.3, WOOD_DARK)
	m.box(Vector3(0, 3.6, -0.12), Vector3(9.4, 3.4, 0.22), WOOD_DARK, Vox.WOOD, true)

static func adobe(m: RefCounted) -> void:
	var wall := Color(0.93, 0.70, 0.50)
	m.box(Vector3(0, 2.2, 0), Vector3(8.0, 4.6, 6.4), wall, Vox.WOOD)
	m.box(Vector3(0, 4.7, 0), Vector3(8.5, 0.6, 6.9), wall.lightened(0.14), Vox.WOOD)
	m.box(Vector3(2.2, 5.8, -1.0), Vector3(3.6, 2.2, 3.6), wall.darkened(0.06), Vox.WOOD)
	m.box(Vector3(2.2, 7.0, -1.0), Vector3(4.0, 0.4, 4.0), wall.lightened(0.14), Vox.WOOD)
	m.box(Vector3(-1.6, 1.5, 3.22), Vector3(1.5, 3.0, 0.16), Color(0.20, 0.46, 0.50), Vox.WOOD)
	for x in [1.2, 3.0]:
		m.box(Vector3(x, 2.5, 3.22), Vector3(1.0, 1.1, 0.16), Color(1.0, 0.82, 0.38))
	for x in [-3.2, -1.6, 0.0, 1.6, 3.2]:
		m.box(Vector3(x, 4.1, 3.5), Vector3(0.3, 0.3, 0.9), WOOD_DARK, Vox.WOOD, true)
	for x in [-3.4, -0.2]:                           # porch
		m.box(Vector3(x, 1.5, 5.2), Vector3(0.3, 3.0, 0.3), WOOD, Vox.WOOD)
	m.box(Vector3(-1.8, 3.15, 4.4), Vector3(4.2, 0.25, 2.4), WOOD_LIGHT, Vox.WOOD, true)

static func water_tower(m: RefCounted) -> void:
	for x in [-1.8, 1.8]:
		for z in [-1.8, 1.8]:
			m.beam(Vector3(x * 1.3, -0.2, z * 1.3), Vector3(x, 7.0, z), 0.4, WOOD)
	for y in [2.4, 4.8]:
		for s in [-2.1, 2.1]:
			m.beam(Vector3(-2.1, y, s), Vector3(2.1, y, s), 0.22, WOOD_DARK)
			m.beam(Vector3(s, y, -2.1), Vector3(s, y, 2.1), 0.22, WOOD_DARK)
	m.box(Vector3(0, 7.1, 0), Vector3(5.4, 0.4, 5.4), WOOD_LIGHT, Vox.WOOD, true)
	for q in [Vector3(5.0, 4.4, 3.4), Vector3(3.4, 4.4, 5.0)]:
		m.box(Vector3(0, 9.5, 0), q, Color(0.66, 0.38, 0.22), Vox.WOOD)
		m.box(Vector3(0, 8.4, 0), Vector3(q.x + 0.14, 0.3, q.z + 0.14), IRON)
		m.box(Vector3(0, 10.6, 0), Vector3(q.x + 0.14, 0.3, q.z + 0.14), IRON)
	for k in 4:
		m.box(Vector3(0, 11.9 + k * 0.6, 0), Vector3(5.6 - k * 1.4, 0.6, 5.6 - k * 1.4), RED.darkened(0.1 * (k % 2)), Vox.WOOD)

static func wagon_wheel_pile(m: RefCounted) -> void:
	for k in 3:                                      # crates and barrels
		m.box(Vector3(k * 1.7 - 1.7, 0.65, (k % 2) * 0.5), Vector3(1.4, 1.4, 1.4), WOOD_LIGHT if k % 2 else WOOD, Vox.WOOD)
		m.box(Vector3(k * 1.7 - 1.7, 0.65, (k % 2) * 0.5), Vector3(1.46, 0.2, 1.46), WOOD_DARK, Vox.WOOD)
	m.box(Vector3(-0.8, 1.95, 0.3), Vector3(1.3, 1.3, 1.3), WOOD_LIGHT, Vox.WOOD)

# ------------------------------------------------------------------ start gantry

## White-washed stone pillars, timber caps and braces, a red beam: `z` = pillar centre.
static func gantry(m: RefCounted, z0: float) -> void:
	var lime := Color(0.94, 0.86, 0.82)
	for s in [-1.0, 1.0]:
		var z := z0 * float(s)
		m.box(Vector3(0, 0.6, z), Vector3(2.7, 1.3, 2.7), STONE.darkened(0.12), Vox.ROCK)
		for k in 6:                                   # coursed blocks, slightly uneven
			var w := 1.9 if k % 2 else 1.78
			m.box(Vector3(0, 1.8 + k * 1.15, z), Vector3(w, 1.15, w), lime.darkened(0.05 * float(k % 2)), Vox.WOOD)
		m.box(Vector3(0, 8.05, z), Vector3(2.3, 0.5, 2.3), WOOD, Vox.WOOD)
		m.box(Vector3(0, 11.25, z), Vector3(1.5, 1.1, 1.5), WOOD, Vox.WOOD)
		m.box(Vector3(0, 11.95, z), Vector3(1.9, 0.3, 1.9), WOOD_LIGHT, Vox.WOOD)
		m.beam(Vector3(0, 5.4, z - 0.9 * float(s)), Vector3(0, 8.0, z - 3.6 * float(s)), 0.42, WOOD)
		m.beam(Vector3(0, 6.6, z - 0.9 * float(s)), Vector3(0, 8.0, z - 2.1 * float(s)), 0.3, WOOD_DARK)
	var wide := z0 * 2.0 + 1.6
	m.box(Vector3(0, 8.85, 0), Vector3(1.3, 1.9, wide), Color(0.95, 0.93, 0.94), Vox.PLAIN, true)
	var n := 42
	for k in n:
		for row in 2:
			var z := -wide * 0.5 + (k + 0.5) * wide / n
			if (k + row) % 2 == 0 and absf(z) > 5.9:
				for x in [-0.67, 0.67]:
					m.box(Vector3(x, 8.4 + row * 0.8, z), Vector3(0.06, 0.8, wide / n), Color(0.10, 0.08, 0.12))
	m.box(Vector3(0, 10.2, 0), Vector3(2.1, 1.0, wide + 2.4), RED, Vox.WOOD, true)
	m.box(Vector3(0, 10.8, 0), Vector3(1.6, 0.22, wide + 2.0), Color(1.0, 0.34, 0.26))
	for k in 7:
		m.box(Vector3(0, 10.2, -15.6 + k * 5.2), Vector3(2.2, 1.04, 0.35), IRON)
	m.box(Vector3(0, 8.75, 0), Vector3(1.9, 2.1, 11.6), Color(0.17, 0.10, 0.12), Vox.PLAIN, true)
	for y in [7.72, 9.78]:
		m.box(Vector3(0, y, 0), Vector3(2.1, 0.18, 11.9), WOOD, Vox.WOOD, true)
	for k in 5:
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 8.75, -4.4 + k * 2.2), Vector3(0.2, 1.65, 1.8), Color(0.07, 0.05, 0.08))

## Round-ish lamp (an octagon of blocks) on both faces; lit by StartGantry.gd.
static func lamp(m: RefCounted) -> void:
	for x in [-1.15, 1.15]:
		m.box(Vector3(x, 0, 0), Vector3(0.14, 1.25, 0.7), Color.WHITE, Vox.PLAIN, true)
		m.box(Vector3(x, 0, 0), Vector3(0.12, 0.7, 1.25), Color.WHITE, Vox.PLAIN, true)
