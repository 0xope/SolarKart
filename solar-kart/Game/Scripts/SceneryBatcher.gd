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
	merged += _regroup_multimeshes(scenery, animated)
	merged += _merge_static_meshes(scenery, animated)
	return merged

# ------------------------------------------------------------------ baked maps
## The redesigned maps are baked into a few big scenes, but split into many small
## pieces: Tropical has 81 tree chunks of ~7 trees, Canyon 78 cactus chunks, and
## 20-60 rock / terrain / trackside pieces each. Every piece is a draw call.

const BIG_CELL := 250.0            # metres per merged area: same draw calls as bigger areas, keeps culling

## Pass 2: small MultiMesh chunks of the same mesh -> one MultiMesh per BIG_CELL area.
## Each instance keeps its own transform, colour and custom data, so wind sway and
## per-tree tints look exactly the same.
static func _regroup_multimeshes(scenery: Node3D, animated: Dictionary) -> int:
	var groups := {}
	for n in scenery.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null or mm.instance_count == 0 or mm.visible_instance_count >= 0 \
				or mmi.get_child_count() > 0 or mmi.get_script() != null or not mmi.is_visible_in_tree() \
				or String(mmi.name).begins_with("Batch_") or not _plain_parents(mmi, scenery, animated) \
				or mm.transform_format != MultiMesh.TRANSFORM_3D or mmi.transparency > 0.0:
			continue
		var c := mmi.global_transform * mm.get_aabb().get_center()
		var key := "%d|%d|%d|%d|%d|%d|%d|%.1f|%.1f|%d|%d" % [
			mm.mesh.get_instance_id(),
			mmi.material_override.get_instance_id() if mmi.material_override != null else 0,
			int(mm.use_colors), int(mm.use_custom_data), mmi.cast_shadow, mmi.layers,
			mmi.visibility_range_fade_mode, mmi.visibility_range_begin, mmi.visibility_range_end,
			floori(c.x / BIG_CELL), floori(c.z / BIG_CELL)]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mmi)
	var done := 0
	for key in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var first: MultiMeshInstance3D = list[0]
		var src: MultiMesh = first.multimesh
		var center := Vector3.ZERO
		var total := 0
		for m in list:
			center += (m as MultiMeshInstance3D).global_position
			total += (m as MultiMeshInstance3D).multimesh.instance_count
		center /= float(list.size())
		var out := MultiMesh.new()
		out.transform_format = MultiMesh.TRANSFORM_3D
		out.use_colors = src.use_colors
		out.use_custom_data = src.use_custom_data
		out.mesh = src.mesh
		out.instance_count = total
		var to_local := Transform3D(Basis.IDENTITY, center).affine_inverse()
		var i := 0
		var radius := 0.0
		for m in list:
			var mmi := m as MultiMeshInstance3D
			var mm := mmi.multimesh
			var xf := to_local * mmi.global_transform
			for k in mm.instance_count:
				var t := xf * mm.get_instance_transform(k)
				out.set_instance_transform(i, t)
				if src.use_colors:
					out.set_instance_color(i, mm.get_instance_color(k))
				if src.use_custom_data:
					out.set_instance_custom_data(i, mm.get_instance_custom_data(k))
				radius = maxf(radius, t.origin.length())
				i += 1
		var res := MultiMeshInstance3D.new()
		res.name = "Batch_%s" % first.name
		res.multimesh = out
		res.material_override = first.material_override
		res.cast_shadow = first.cast_shadow
		res.layers = first.layers
		res.gi_mode = first.gi_mode
		_copy_range(first, res, radius)
		scenery.add_child(res)
		res.global_transform = Transform3D(Basis.IDENTITY, center)
		res.reset_physics_interpolation()
		for m in list:
			(m as Node).get_parent().remove_child(m)
			(m as Node).queue_free()
		done += list.size()
	return done

## Pass 3: static meshes that share a material (terrain chunks, rocks, cacti, trackside
## blocks, buildings) -> one mesh per material per BIG_CELL area. Only materials whose
## vertex shader doesn't depend on the object's own position are merged (IslandVoxel,
## Facade, plain materials); swaying plants, water and lava keep their pieces.
const _VERTEX_SENSITIVE := ["VERTEX", "MODEL_MATRIX", "NODE_POSITION", "INSTANCE_", "MODELVIEW"]
const MAX_MERGED_VERTS := 120000

static func _merge_static_meshes(scenery: Node3D, animated: Dictionary) -> int:
	var groups := {}
	for n in scenery.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_child_count() > 0 or mi.get_script() != null or not mi.is_visible_in_tree() \
				or mi.skin != null or mi.transparency > 0.0 or mi.material_overlay != null \
				or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0) or not _plain_parents(mi, scenery, animated):
			continue
		var mats: Array = []
		var ok := true
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES) or not _merge_safe(m):
				ok = false
				break
			mats.append(m)
		if not ok:
			continue
		var c := mi.global_transform * mi.get_aabb().get_center()
		var key := "%d|%d|%d|%.1f|%.1f|%d|%d|%s" % [mi.cast_shadow, mi.layers, mi.visibility_range_fade_mode,
			mi.visibility_range_begin, mi.visibility_range_end, floori(c.x / BIG_CELL), floori(c.z / BIG_CELL),
			",".join(mats.map(func(m): return str(m.get_instance_id() if m != null else 0)))]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mi)
	var done := 0
	for key in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var first: MeshInstance3D = list[0]
		var center := Vector3.ZERO
		for m in list:
			center += (m as MeshInstance3D).global_position
		center /= float(list.size())
		var to_local := Transform3D(Basis.IDENTITY, center).affine_inverse()
		var verts := 0
		var radius := 0.0
		var am := ArrayMesh.new()
		for s in first.mesh.get_surface_count():
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for m in list:
				var mi := m as MeshInstance3D
				var xf := to_local * mi.global_transform
				st.append_from(mi.mesh, s, xf)
				verts += (mi.mesh as ArrayMesh).surface_get_array_len(s) if mi.mesh is ArrayMesh else 100
				radius = maxf(radius, (xf * mi.get_aabb()).get_center().length() + mi.get_aabb().size.length() * 0.5)
			st.commit(am)
			am.surface_set_material(s, first.get_active_material(s))
		if verts > MAX_MERGED_VERTS:
			continue                       # too big to rebuild at load time: leave as it is
		var res := MeshInstance3D.new()
		res.name = "Merged_%s" % first.name
		res.mesh = am
		res.cast_shadow = first.cast_shadow
		res.layers = first.layers
		res.gi_mode = first.gi_mode
		_copy_range(first, res, radius)
		scenery.add_child(res)
		res.global_transform = Transform3D(Basis.IDENTITY, center)
		res.reset_physics_interpolation()
		for m in list:
			(m as Node).get_parent().remove_child(m)
			(m as Node).queue_free()
		done += list.size()
	return done

static func _merge_safe(m: Material) -> bool:
	if m == null:
		return true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		# object-space triplanar mapping would shift once the pieces are merged
		return b.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not (b.uv1_triplanar and not b.uv1_world_triplanar)
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		var at := code.find("void vertex()")
		if at < 0:
			return true
		var body := code.substr(at, _block_end(code, at) - at)
		for k in _VERTEX_SENSITIVE:
			if body.contains(k):
				return false
		return true
	return false

static func _block_end(code: String, from: int) -> int:
	var open := code.find("{", from)
	if open < 0:
		return code.length()
	var depth := 0
	for i in range(open, code.length()):
		var ch := code[i]
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
			if depth == 0:
				return i + 1
	return code.length()

## Each baked map has an "...Ambient.gd" script on its root that animates only these
## groups (clouds turning, boats / trains / birds, floating islands, smoke, far peaks,
## flags). Everything else under it is static and safe to merge.
const _AMBIENT_MOVES := ["Clouds", "Movers", "SkyIslands", "Smoke", "Distance", "Snowfall", "KartSnow", "Embers"]

static func _plain_parents(n: Node, scenery: Node, animated: Dictionary) -> bool:
	if String(n.name).begins_with("Flag"):
		return false
	var p := n.get_parent()
	var below := n
	while p != null and p != scenery:
		if animated.has(p) or not p.get_groups().is_empty() or String(p.name).begins_with("Flag"):
			return false
		if p.get_script() != null:
			var ambient := p.get_parent() == scenery and str((p.get_script() as Script).resource_path).ends_with("Ambient.gd")
			if not ambient or String(below.name) in _AMBIENT_MOVES:
				return false
		below = p
		p = p.get_parent()
	return p == scenery

## View distance measured to the merged piece: widened by its size, so nothing
## vanishes earlier than before (at most a little later).
static func _copy_range(src: GeometryInstance3D, dst: GeometryInstance3D, radius: float) -> void:
	if src.has_meta("q_far") and float(src.get_meta("q_far")) > 0.0:   # quality scaling (GameSettings) keeps working
		dst.set_meta("q_far", float(src.get_meta("q_far")) + radius)
	if src.visibility_range_end > 0.0:
		dst.visibility_range_end = src.visibility_range_end + radius
		dst.visibility_range_end_margin = src.visibility_range_end_margin
	if src.visibility_range_begin > 0.0:
		dst.visibility_range_begin = maxf(0.0, src.visibility_range_begin - radius)
		dst.visibility_range_begin_margin = src.visibility_range_begin_margin
	dst.visibility_range_fade_mode = src.visibility_range_fade_mode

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
	if first.has_meta("q_far") and float(first.get_meta("q_far")) > 0.0:
		mmi.set_meta("q_far", float(first.get_meta("q_far")) + radius + mesh_r)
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
