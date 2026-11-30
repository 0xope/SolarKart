class_name NetTrack
extends RefCounted

## Track centre-line the SERVER uses to count laps and check runs.
## On a dev PC it can read the real track scene. The hosted server has no art
## (no meshes or textures), so it reads small JSON files made by:
##   godot --headless --path <project> res://Game/Scenes/Net/OnlineServer.tscn -- --export-tracks
## Data: {scene, name, half_width, points: [[x,y,z], ...]} (world space, ~6 m apart)

var scene := ""
var name := ""
var half_width := 13.8
var pts := PackedVector3Array()
var cum := PackedFloat32Array()
var length := 0.0

static func json_path(scene_path: String) -> String:
	return NetProto.TRACK_DATA_DIR + scene_path.get_file().get_basename() + ".json"

## JSON first (hosted server), else the scene itself (dev PC). null if neither works.
static func load_track(scene_path: String) -> NetTrack:
	var t := from_json(json_path(scene_path))
	if t == null:
		t = from_scene(scene_path)
	return t

static func from_json(path: String) -> NetTrack:
	if not FileAccess.file_exists(path):
		return null
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (v is Dictionary):
		return null
	var t := NetTrack.new()
	t.scene = String(v.get("scene", ""))
	t.name = String(v.get("name", ""))
	t.half_width = float(v.get("half_width", 13.8))
	for p in v.get("points", []):
		if p is Array and (p as Array).size() == 3:
			t.pts.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return t if t._finish() else null

static func from_scene(scene_path: String) -> NetTrack:
	if not ResourceLoader.exists(scene_path):
		return null
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var tp := root.find_child("TrackPath", true, false) as Path3D
	if tp == null or tp.curve == null:
		root.free()
		return null
	var xf := Transform3D.IDENTITY
	var n: Node = tp
	while n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var spacing := 6.0
	if tp.get("sample_spacing") != null:
		spacing = float(tp.get("sample_spacing"))
	var t := NetTrack.new()
	t.scene = scene_path
	t.name = scene_path.get_file().get_basename()
	if tp.get("road_half_width") != null:
		t.half_width = float(tp.get("road_half_width")) + float(tp.get("curb_width") if tp.get("curb_width") != null else 0.0)
	var blen := tp.curve.get_baked_length()
	var d := 0.0
	while d < blen - spacing * 0.5:
		t.pts.append(xf * tp.curve.sample_baked(d, true))
		d += spacing
	root.free()
	return t if t._finish() else null

func _finish() -> bool:
	cum = PackedFloat32Array()
	var total := 0.0
	var n := pts.size()
	for i in n:
		cum.append(total)
		var a := pts[i]
		var b := pts[(i + 1) % n]
		total += Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	length = total
	return n >= 8 and length > 50.0

func save_json() -> Error:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(NetProto.TRACK_DATA_DIR))
	var arr: Array = []
	for p in pts:
		arr.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
	var f := FileAccess.open(json_path(scene), FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"scene": scene, "name": name, "half_width": half_width, "points": arr}))
	return OK

## Like project(), but only looks at the part of the track within `window`
## metres of `s0` (either direction). INF distance if nothing is that close.
func project_near(p3: Vector3, s0: float, window: float) -> Vector2:
	if window >= length * 0.5:
		return project(p3)
	var n := pts.size()
	var p := Vector2(p3.x, p3.z)
	var best_d := INF
	var best_s := 0.0
	for i in n:
		var off := absf(cum[i] - s0)
		if minf(off, length - off) > window:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var a2 := Vector2(a.x, a.z)
		var seg := Vector2(b.x, b.z) - a2
		var l2 := seg.length_squared()
		var t := 0.0 if l2 == 0.0 else clampf((p - a2).dot(seg) / l2, 0.0, 1.0)
		var d := p.distance_to(a2 + seg * t)
		if d < best_d:
			best_d = d
			best_s = cum[i] + t * sqrt(l2)
	return Vector2(best_s, best_d)

## [distance along the track (s), distance from the centre-line] for a world position.
func project(p3: Vector3) -> Vector2:
	var n := pts.size()
	var p := Vector2(p3.x, p3.z)
	var best_d := INF
	var best_s := 0.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var a2 := Vector2(a.x, a.z)
		var seg := Vector2(b.x, b.z) - a2
		var l2 := seg.length_squared()
		var t := 0.0 if l2 == 0.0 else clampf((p - a2).dot(seg) / l2, 0.0, 1.0)
		var d := p.distance_to(a2 + seg * t)
		if d < best_d:
			best_d = d
			best_s = cum[i] + t * sqrt(l2)
	return Vector2(best_s, best_d)
