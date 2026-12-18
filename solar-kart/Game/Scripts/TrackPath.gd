class_name TrackPath
extends Path3D

## The race track lives HERE. Move the curve points in the editor and the
## road, curbs, sand, lines and barriers (CSG children that follow this path)
## reshape, and so do lap counting, bots, off-road and respawn.
## Keep the LAST curve point on top of the FIRST one so the loop stays closed;
## curve point 0 is the start/finish line.

@export var road_half_width := 12.0     # asphalt
@export var curb_width := 1.8           # curbs count as road (no slowdown)
@export var sample_spacing := 6.0       # metres between logic sample points
@export var grid_start_back := 24.0     # first grid slot distance behind the line
@export var grid_row_spacing := 11.5

var _pts := PackedVector3Array()
var _grid := SegGrid.new()          # fast closest-segment lookup (road_info runs every frame)

func _ready() -> void:
	rebuild()

func rebuild() -> void:
	_pts = PackedVector3Array()
	if curve == null:
		return
	var length := curve.get_baked_length()
	if length <= 0.0:
		return
	var d := 0.0
	while d < length - sample_spacing * 0.5:
		_pts.append(to_global(curve.sample_baked(d, true)))
		d += sample_spacing
	_grid.build(_pts)

## World-space sample points around the loop, starting at the finish line.
func points() -> PackedVector3Array:
	if _pts.is_empty():
		rebuild()
	return _pts

## Distance from the road centre and whether this spot counts as road.
func road_info(world_pos: Vector3) -> Dictionary:
	var pts := points()
	var n := pts.size()
	var hw := road_half_width + curb_width
	if n < 2:
		return {"on_road": true, "distance": 0.0, "half_width": hw}
	if _grid.size() != n:
		_grid.build(pts)
	var best := _grid.nearest(world_pos).z
	return {"on_road": best <= hw, "distance": best, "half_width": hw}

## A transform on the track `distance` metres from the line (negative = behind),
## shifted sideways by `lateral`, facing the racing direction.
func transform_at(distance: float, lateral: float = 0.0) -> Transform3D:
	var length := curve.get_baked_length()
	var d := fposmod(distance, length)
	var p := to_global(curve.sample_baked(d, true))
	var q := to_global(curve.sample_baked(fposmod(d + 1.0, length), true))
	var t := q - p
	t.y = 0.0
	t = t.normalized() if t.length_squared() > 0.0001 else Vector3(1, 0, 0)
	var pos := p + t.cross(Vector3.UP).normalized() * lateral
	return Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.z)), Vector3(pos.x, 0.0, pos.z))

## Starting grid: staggered two-wide rows behind the line (slot 0 = player).
## Pole position is on the RIGHT-hand side (US style): even slots right, odd slots left.
## (+ lateral = right of the racing direction. The two lanes sit either side of the
## road's middle, which is about 1 m right of this path.)
func grid_transform(slot: int) -> Transform3D:
	var lateral := 6.5 if slot % 2 == 0 else -4.5
	return transform_at(-(grid_start_back + grid_row_spacing * float(slot)), lateral)
