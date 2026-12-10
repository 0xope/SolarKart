class_name SceneryBatcher
extends RefCounted

## Draw-call saver for the track scenery. Each track has ~300-450 separate
## props (palms, bushes, rocks, huts, signs, brake markers...), and every one
## was its own draw call. Low-end phones and browsers spend most of a frame
## just submitting those.
##
## At race start this merges identical static props (same mesh + material)
## that sit near each other into one MultiMeshInstance3D per CELL x CELL area.
## The picture is identical (same meshes, same materials, same billboarding),
## but ~10x fewer draw calls. Per-area chunks keep frustum culling and the
## props' view-distance fade working.
##
## Only plain props are touched: a MeshInstance3D under "Scenery" with no
## script, no children, no groups, no per-surface material overrides, and no
## scripted or animated parent. Everything else is left exactly as it was.

const CELL := 250.0                # metres per chunk
const MIN_GROUP := 2               # fewer than this: not worth merging

## Returns how many props were merged (0 if nothing to do).
static func batch(scene_root: Node) -> int:
	if scene_root == null:
		return 0
	var scenery := scene_root.get_node_or_null("Scenery") as Node3D
	if scenery == null:
		return 0
	var animated := {}
	for a in scenery.find_children("*", "AnimationPlayer", true, false):
		animated[a.get_parent()] = true
	for a in scenery.find_children("*", "AnimationTree", true, false):
		animated[a.get_parent()] = true
	var groups := {}                # key -> Array[MeshInstance3D]
	for n in scenery.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not _batchable(mi, scenery, animated):
			continue
		var o := mi.global_position
		var key := "%d|%d|%d|%d|%d|%.1f|%.1f|%d|%d" % [
			mi.mesh.get_instance_id(),
			mi.material_override.get_instance_id() if mi.material_override != null else 0,
			mi.cast_shadow, mi.layers, mi.visibility_range_fade_mode,
			mi.visibility_range_begin, mi.visibility_range_end,
			floori(o.x / CELL), floori(o.z / CELL)]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mi)
	var merged := 0
	for key in groups:
		var list: Array = groups[key]
		if list.size() < MIN_GROUP:
			continue
		_merge(scenery, list)
		merged += list.size()
	return merged

static func _batchable(mi: MeshInstance3D, scenery: Node, animated: Dictionary) -> bool:
	if mi.mesh == null or mi.get_child_count() > 0 or mi.get_script() != null:
		return false
	if not mi.is_visible_in_tree() or mi.skin != null or not mi.get_groups().is_empty():
		return false
	if mi.transparency > 0.0 or mi.material_overlay != null:
		return false
	for i in mi.get_surface_override_material_count():
		if mi.get_surface_override_material(i) != null:
			return false
	var p := mi.get_parent()
	while p != null and p != scenery:
		if p.get_script() != null or animated.has(p) or not p.get_groups().is_empty():
			return false
		p = p.get_parent()
	return p == scenery

static func _merge(scenery: Node3D, list: Array) -> void:
	var first: MeshInstance3D = list[0]
	var center := Vector3.ZERO
	for mi in list:
		center += (mi as MeshInstance3D).global_position
	center /= float(list.size())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = first.mesh
	mm.instance_count = list.size()
	# One upload for the whole batch: 12 floats per prop (3x4 matrix, row by row).
	var buf := PackedFloat32Array()
	buf.resize(list.size() * 12)
	var radius := 0.0
	for i in list.size():
		var xf: Transform3D = (list[i] as MeshInstance3D).global_transform
		var b := xf.basis
		var o := xf.origin - center
		var k := i * 12
		buf[k] = b.x.x; buf[k + 1] = b.y.x; buf[k + 2] = b.z.x; buf[k + 3] = o.x
		buf[k + 4] = b.x.y; buf[k + 5] = b.y.y; buf[k + 6] = b.z.y; buf[k + 7] = o.y
		buf[k + 8] = b.x.z; buf[k + 9] = b.y.z; buf[k + 10] = b.z.z; buf[k + 11] = o.z
		radius = maxf(radius, xf.origin.distance_to(center))
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Batch_%s" % first.name
	mmi.multimesh = mm
	mmi.material_override = first.material_override
	mmi.cast_shadow = first.cast_shadow
	mmi.layers = first.layers
	mmi.gi_mode = first.gi_mode
	# View distance: measured to the chunk now, so widen it by the chunk's size.
	# Props never vanish earlier than before (at most a little later).
	var mesh_r := first.mesh.get_aabb().size.length() * 0.5
	if first.visibility_range_end > 0.0:
		mmi.visibility_range_end = first.visibility_range_end + radius + mesh_r
		mmi.visibility_range_end_margin = first.visibility_range_end_margin
	if first.visibility_range_begin > 0.0:
		mmi.visibility_range_begin = maxf(0.0, first.visibility_range_begin - radius - mesh_r)
		mmi.visibility_range_begin_margin = first.visibility_range_begin_margin
	mmi.visibility_range_fade_mode = first.visibility_range_fade_mode
	scenery.add_child(mmi)
	mmi.global_transform = Transform3D(Basis.IDENTITY, center)
	mmi.reset_physics_interpolation()
	for mi in list:
		(mi as Node).get_parent().remove_child(mi)
		(mi as Node).queue_free()
