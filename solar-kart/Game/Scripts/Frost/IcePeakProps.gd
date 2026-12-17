extends RefCounted

## Models for Ice Peak: snowy pines, winter banners, start gantry. Build tool only.

const Vox := preload("res://Game/Scripts/Tropical/VoxelMesh.gd")
const Ember := preload("res://Game/Scripts/Volcano/VolcanoProps.gd")        # hang() and flag()

const ICE := Color(0.80, 0.90, 1.0)
const SNOW := Color(0.96, 0.98, 1.0)
const BLUE := Color(0.14, 0.42, 0.94)
const NAVY := Color(0.10, 0.17, 0.34)
const CLOTH := [Rect2(0, 72, 16, 40), Rect2(16, 72, 16, 40)]
const CHECKER := Rect2(32, 72, 24, 16)
const FLAKE := Rect2(64, 72, 24, 24)

# columns of paint.png
const GREEN := 0
const DARK := 1
const LIGHT := 2
const WHITE := 3
const SHADE := 4
const BARK := 5

## Box that takes its colour from paint.png and carries sway weights.
static func _block(m: RefCounted, c: Vector3, s: Vector3, paint: int, h: float, sway: float, branch: float) -> void:
	var first: int = m._uv.size()
	m.box(c, s, Color.WHITE, Vox.PLAIN, true)
	for k in range(first, m._uv.size()):
		var v: Vector3 = m._v[k]
		var n: Vector3 = m._n[k]
		var a := v.x if absf(n.x) < 0.5 else v.z
		var b := v.z if absf(n.y) > 0.5 else v.y
		m._uv[k] = Vector2((paint * 16 + 1.0 + fposmod(a * 3.0 + 7.0, 14.0)) / 128.0, fposmod(b * 3.0, 62.0) / 64.0)
		m._uv2[k] = Vector2(sway, branch)

## A pine of stacked tiers. Each tier: green boughs, a lighter rim, snow on top.
static func pine(h: float, w: float, tiers: int, seed_value: int) -> ArrayMesh:
	var m := Vox.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_block(m, Vector3(0, h * 0.10, 0), Vector3(w * 0.15, h * 0.22, w * 0.15), BARK, h, 0.0, 0.0)
	var y := h * 0.17
	for t in tiers:
		var k := float(t) / tiers
		var tw := w * (1.0 - k * 0.80)
		var th := h * 0.80 / tiers
		var sway := (y + th * 0.5) / h
		var b := 0.5 + 0.5 * (1.0 - k)
		_block(m, Vector3(0, y + th * 0.30, 0), Vector3(tw, th * 0.46, tw * 0.74), GREEN, h, sway, b)
		_block(m, Vector3(0, y + th * 0.26, 0), Vector3(tw * 0.74, th * 0.46, tw), DARK if t % 2 else GREEN, h, sway, b)
		_block(m, Vector3(0, y + th * 0.74, 0), Vector3(tw * 0.62, th * 0.56, tw * 0.62), DARK, h, sway, b * 0.6)
		_block(m, Vector3(0, y + th * 0.86, 0), Vector3(tw * 0.66, th * 0.20, tw * 0.66), WHITE, h, sway, b * 0.6)
		# snow lies on the boughs in a cross, with a bare corner here and there
		_block(m, Vector3(0, y + th * 0.64, 0), Vector3(tw * 0.96, th * 0.40, tw * 0.64), WHITE, h, sway, b)
		_block(m, Vector3(0, y + th * 0.61, 0), Vector3(tw * 0.64, th * 0.40, tw * 0.96), SHADE if t % 3 == 1 else WHITE, h, sway, b)
		for q in 2:                                  # hanging tips
			var a := rng.randi() % 4
			var d := Vector3([1, -1, 0, 0][a], 0, [0, 0, 1, -1][a])
			_block(m, d * tw * 0.46 + Vector3(d.z, 0, d.x) * tw * rng.randf_range(-0.22, 0.22) + Vector3(0, y + th * 0.02, 0), Vector3(tw * 0.17, th * 0.34, tw * 0.17), LIGHT, h, sway, b)
		y += th
	_block(m, Vector3(0, h * 0.985, 0), Vector3(w * 0.15, h * 0.10, w * 0.15), WHITE, h, 1.0, 0.1)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = m._v
	arr[Mesh.ARRAY_NORMAL] = m._n
	arr[Mesh.ARRAY_TEX_UV] = m._uv
	arr[Mesh.ARRAY_TEX_UV2] = m._uv2
	arr[Mesh.ARRAY_INDEX] = m._i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Blue winter banner between two posts, snow on the bar.
static func banner(m: RefCounted, cloth: RefCounted, at: Vector3, yaw: float, which: int, phase: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	m.xf = Transform3D(b, at)
	for x in [-1.6, 1.6]:
		m.box(Vector3(x, 3.6, 0), Vector3(0.36, 7.2, 0.36), NAVY)
		m.box(Vector3(x, 0.35, 0), Vector3(1.0, 0.8, 1.0), SNOW, Vox.WOOD)
	m.box(Vector3(0, 7.05, 0), Vector3(3.9, 0.36, 0.4), NAVY, Vox.PLAIN, true)
	m.box(Vector3(0, 7.32, 0), Vector3(4.0, 0.22, 0.6), SNOW, Vox.WOOD)
	m.xf = Transform3D.IDENTITY
	Ember.hang(cloth, CLOTH[which], at + b * Vector3(0, 6.85, 0.1), b, 2.5, 5.6, phase, 0.5)

static func gantry(m: RefCounted, cloth: RefCounted, z0: float) -> void:
	for s in [-1.0, 1.0]:
		var z := z0 * float(s)
		m.box(Vector3(0, 0.5, z), Vector3(3.0, 1.1, 3.0), SNOW, Vox.WOOD)
		for k in 6:
			var w := 1.95 if k % 2 else 1.82
			m.box(Vector3(0, 1.6 + k * 1.15, z), Vector3(w, 1.15, w), ICE.lerp(SNOW, 0.35 + 0.35 * float(k % 2)), Vox.WOOD)
		for x in [-0.99, 0.99]:
			m.box(Vector3(x, 4.5, z), Vector3(0.06, 5.0, 0.36), BLUE)
		m.box(Vector3(0, 8.05, z), Vector3(2.3, 0.5, 2.3), BLUE, Vox.WOOD)
		m.beam(Vector3(0, 5.6, z - 0.9 * float(s)), Vector3(0, 8.0, z - 3.4 * float(s)), 0.34, NAVY, Vox.PLAIN)
		# decorations: a hanging snowflake, a swinging banner and a checkered flag on each side
		m.box(Vector3(0, 12.2, z - 3.2 * float(s)), Vector3(0.2, 3.4, 0.2), NAVY)
		Ember.flag(cloth, CHECKER, Vector3(0, 13.8, z - 3.2 * float(s)), Basis(Vector3.UP, PI * 0.5), 2.7, 1.8, 0.2 + 0.4 * float(s), 0.9)
		for x in [-0.8, 0.8]:
			var face := Basis(Vector3.UP, PI * 0.5 * signf(x))
			Ember.hang(cloth, FLAKE, Vector3(x, 7.6, z - 5.6 * float(s)), face, 1.9, 1.9, 0.6 + 0.2 * float(s), 0.28)
			Ember.hang(cloth, CLOTH[0], Vector3(x * 1.4, 7.4, z), face, 1.4, 3.6, 0.3 + 0.2 * float(s), 0.30)
	var wide := z0 * 2.0 + 1.6
	m.box(Vector3(0, 8.85, 0), Vector3(1.3, 1.9, wide), SNOW, Vox.PLAIN, true)
	var n := 42
	for k in n:
		for row in 2:
			var z := -wide * 0.5 + (k + 0.5) * wide / n
			if (k + row) % 2 == 0 and absf(z) > 5.9:
				for x in [-0.67, 0.67]:
					m.box(Vector3(x, 8.4 + row * 0.8, z), Vector3(0.06, 0.8, wide / n), Color(0.07, 0.10, 0.20))
	m.box(Vector3(0, 10.2, 0), Vector3(2.1, 1.0, wide + 2.4), BLUE, Vox.WOOD, true)
	m.box(Vector3(0, 10.85, 0), Vector3(2.3, 0.4, wide + 2.6), SNOW, Vox.WOOD)
	for k in 9:                                      # snow hangs over the edge, icicles below it
		var z := -wide * 0.5 + (k + 0.5) * wide / 9.0
		m.box(Vector3(0, 10.62, z), Vector3(2.36, 0.5, 1.7 + 0.7 * float(k % 3)), SNOW, Vox.WOOD)
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 9.5 - 0.1 * float(k % 2), z + 0.9), Vector3(0.18, 0.7 + 0.3 * float(k % 2), 0.22), Color(0.72, 0.92, 1.0))
	m.box(Vector3(0, 8.75, 0), Vector3(1.9, 2.1, 11.6), NAVY, Vox.PLAIN, true)
	for y in [7.72, 9.78]:
		m.box(Vector3(0, y, 0), Vector3(2.1, 0.18, 11.9), Color(0.36, 0.78, 1.0), Vox.PLAIN, true)
	for k in 5:
		for x in [-1.0, 1.0]:
			m.box(Vector3(x, 8.75, -4.4 + k * 2.2), Vector3(0.2, 1.65, 1.8), Color(0.05, 0.08, 0.18))
