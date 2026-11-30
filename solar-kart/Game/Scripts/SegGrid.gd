class_name SegGrid
extends RefCounted

## Fast "closest point on the track" for a closed loop of points.
## The old way checked every segment of the track (~400) for every kart, every
## physics frame. This puts each segment into 40 m grid cells once, then only
## looks at the few segments in the cells around the kart. Same answer, ~50x less work.

const CELL := 40.0

var _a := PackedVector2Array()     # segment start points (XZ)
var _n := 0
var _cells := {}                   # Vector2i -> PackedInt32Array of segment indices

## points: closed loop (last connects back to first), Vector3 (uses X/Z) or Vector2.
func build(points) -> void:
	_a = PackedVector2Array()
	for p in points:
		_a.append(Vector2(p.x, p.z) if p is Vector3 else (p as Vector2))
	_n = _a.size()
	_cells = {}
	for i in _n:
		var a := _a[i]
		var b := _a[(i + 1) % _n]
		var lo := Vector2i(floori(minf(a.x, b.x) / CELL), floori(minf(a.y, b.y) / CELL))
		var hi := Vector2i(floori(maxf(a.x, b.x) / CELL), floori(maxf(a.y, b.y) / CELL))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var k := Vector2i(cx, cy)
				if not _cells.has(k):
					_cells[k] = PackedInt32Array()
				var arr: PackedInt32Array = _cells[k]
				arr.append(i)
				_cells[k] = arr

func size() -> int:
	return _n

## Closest point: Vector3(segment index, t along the segment 0..1, distance).
func nearest(world_pos: Vector3) -> Vector3:
	var p := Vector2(world_pos.x, world_pos.z)
	if _n < 2:
		return Vector3(0, 0, INF)
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best := Vector3(0, 0, INF)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var arr: Variant = _cells.get(Vector2i(c.x + dx, c.y + dy))
			if arr == null:
				continue
			for i in (arr as PackedInt32Array):
				best = _check(i, p, best)
	# Anything closer than one cell is guaranteed to be in the 3x3 block.
	# Further away (far off the track): fall back to checking everything.
	if best.z > CELL:
		for i in _n:
			best = _check(i, p, best)
	return best

func _check(i: int, p: Vector2, best: Vector3) -> Vector3:
	var a := _a[i]
	var seg := _a[(i + 1) % _n] - a
	var l2 := seg.length_squared()
	var t := 0.0 if l2 == 0.0 else clampf((p - a).dot(seg) / l2, 0.0, 1.0)
	var d := p.distance_to(a + seg * t)
	return Vector3(i, t, d) if d < best.z else best
