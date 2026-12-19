class_name KartStyler
extends RefCounted

## Turns a loadout (kart / skin / trail / glow / horn) into real 3D: swaps the
## kart model, repaints it, builds the trail particles and underglow, and
## synthesizes the horn. Used by the race (PlayerKart), the bots, and the live
## garage preview in the menu.
##
## Every kart is cosmetic only: chassis never changes physics online (see
## PlayerKart._apply_loadout).

const SHADER_PATH := "res://Game/Shaders/KartRecolor.gdshader"

## Every drivable chassis. All are fitted to the same footprint: nose toward -Z,
## wheels on y = 0, about 2.2 m wide.
##   paint "names"  = repaint surfaces named Paint / PaintPlain / Accent (our own models)
##   paint "flat"   = repaint the listed body / trim materials with flat colour
##   paint "shader" = recolour a texture atlas with KartRecolor.gdshader
##   fit            = wrap the model in Body > model with this scale / yaw / offset
##   rear           = z of the back bumper (trail + underglow placement)
const CHASSIS := {
	"red_fury": {"path": "res://Game/Assets/kart/Cars/RedFury/RedFury_godot_-z.glb", "paint": "names", "rear": 2.1},
	"sand_hopper": {"path": "res://Game/Assets/kart/Cars/SandHopper/SandHopper_godot_-z.glb", "paint": "names", "rear": 2.1},
	# kart.glb, rebuilt by tools: low-poly wheels, scale baked in, Red Fury node names.
	"kart_apex": {"path": "res://Game/Assets/kart/Apex/kart_apex.glb", "paint": "shader", "rear": 2.0,
		"surfaces": ["kart_body"], "mode": 1, "body_hue": 0.0, "trim_hue": 0.032, "body_v": 0.95, "trim_v": 0.58},
	"kart_street": {"path": "res://Game/Assets/kart/go_kart.glb", "paint": "flat", "rear": 1.85,
		"fit": true, "scale": 0.0107, "yaw": PI, "offset": Vector3(-0.0574, 0.5858, 0.598),
		"body": ["Material"], "trim": ["Material.003"]},
	"kart_toon": {"path": "res://Game/Assets/kart/cartoonish_go-kart.glb", "paint": "shader", "rear": 1.65,
		"fit": true, "scale": 1.4, "yaw": PI, "offset": Vector3(-0.0191, 0.0451, 0.676),
		"surfaces": ["blinn1SG"], "mode": 0, "body_hue": 0.658, "trim_hue": 0.078, "body_v": 0.81, "trim_v": 0.99},
}

## id -> [paint, accent, accent_glows, metallic, roughness]
const PAINTS := {
	# liveries (were "body kits")
	"kart_racer_pro": [Color(0.86, 0.07, 0.06), Color(0.95, 0.95, 0.97), false, 0.2, 0.45],
	"kart_neon_drift": [Color(0.04, 0.04, 0.07), Color(0.1, 0.9, 1.0), true, 0.3, 0.35],
	"kart_turbo_beast": [Color(1.0, 0.78, 0.08), Color(0.05, 0.05, 0.06), false, 0.15, 0.5],
	"kart_galaxy": [Color(0.38, 0.12, 0.8), Color(1.0, 0.3, 0.85), true, 0.4, 0.3],
	"kart_sunset": [Color(1.0, 0.42, 0.06), Color(1.0, 0.82, 0.2), false, 0.2, 0.45],
	"kart_ocean": [Color(0.04, 0.7, 0.68), Color(0.95, 0.97, 1.0), false, 0.2, 0.4],
	# paints
	"skin_flame": [Color(0.95, 0.2, 0.04), Color(1.0, 0.8, 0.1), true, 0.2, 0.4],
	"skin_chrome": [Color(0.86, 0.89, 0.96), Color(0.5, 0.54, 0.62), false, 0.72, 0.14],
	"skin_jungle": [Color(0.22, 0.45, 0.14), Color(0.62, 0.5, 0.3), false, 0.0, 0.8],
	"skin_gold": [Color(0.84, 0.5, 0.07), Color(1.0, 0.86, 0.5), false, 0.6, 0.26],
	"skin_midnight": [Color(0.05, 0.07, 0.22), Color(0.6, 0.25, 1.0), true, 0.35, 0.3],
	"skin_candy": [Color(1.0, 0.42, 0.75), Color(1.0, 1.0, 1.0), false, 0.1, 0.25],
	"skin_cyber": [Color(0.03, 0.04, 0.07), Color(0.13, 0.9, 1.0), true, 0.45, 0.3],
	"skin_solar": [Color(0.96, 0.96, 0.98), Color(1.0, 0.79, 0.24), true, 0.5, 0.25],
	"skin_magma": [Color(0.16, 0.03, 0.02), Color(1.0, 0.36, 0.05), true, 0.2, 0.55],
	"skin_glacier": [Color(0.62, 0.84, 0.98), Color(1.0, 1.0, 1.0), false, 0.6, 0.18],
}

## Premium finish per skin (KartPaint.gdshader). Better rarity = more finish:
##   rim [colour, amount], pearl, flakes [colour, amount], sweep [colour, amount], pulse (glowing trim breathes)
const FINISH := {
	"kart_racer_pro": {"rim": [Color(1, 1, 1), 0.35], "sweep": [Color(1, 1, 1), 0.5]},
	"kart_neon_drift": {"rim": [Color(0.1, 0.9, 1.0), 0.35], "pulse": 1.0},
	"kart_galaxy": {"rim": [Color(0.6, 0.3, 1.0), 0.6], "pearl": 0.5, "flakes": [Color(1, 0.75, 1), 1.0], "pulse": 1.0},
	"kart_sunset": {"rim": [Color(1, 0.8, 0.3), 0.4]},
	"skin_flame": {"rim": [Color(1, 0.5, 0.1), 0.3], "pulse": 1.0},
	"skin_chrome": {"rim": [Color(1, 1, 1), 0.7], "sweep": [Color(1, 1, 1), 0.6]},
	"skin_gold": {"rim": [Color(1, 0.85, 0.4), 0.5], "flakes": [Color(1, 0.92, 0.6), 0.6], "sweep": [Color(1, 0.97, 0.8), 1.0]},
	"skin_midnight": {"flakes": [Color(0.7, 0.45, 1.0), 0.6], "pulse": 1.0},
	"skin_candy": {"rim": [Color(1, 0.7, 0.9), 0.25]},
	"skin_cyber": {"sweep": [Color(0.13, 0.9, 1.0), 0.7], "pulse": 1.0},
	"skin_solar": {"pearl": 1.0, "flakes": [Color(1, 0.85, 0.4), 0.4], "sweep": [Color(1, 0.85, 0.35), 0.9], "pulse": 1.0},
	"skin_magma": {"flakes": [Color(1, 0.45, 0.1), 0.5], "pulse": 1.0},
	"skin_glacier": {"rim": [Color(0.7, 0.92, 1.0), 0.45], "flakes": [Color(1, 1, 1), 0.4]},
}

## What makes each cosmetic special: shown in the Shop and the Garage (short, one line each).
const FEATURES := {
	"kart_racer_pro": ["GLOSS RACING FINISH", "LIGHT SWEEPS OVER THE BODY"],
	"kart_neon_drift": ["GLOWING CYAN TRIM", "PULSING NEON + EDGE LIGHT"],
	"kart_turbo_beast": ["BOLD HAZARD LIVERY", "GLOSS FINISH"],
	"kart_galaxy": ["TWINKLING STAR FLAKES", "COLOUR-SHIFT PEARL", "PULSING PINK TRIM"],
	"kart_sunset": ["GOLDEN EDGE LIGHT", "GLOSS FINISH"],
	"kart_ocean": ["CLEAN ISLAND LIVERY", "GLOSS FINISH"],
	"skin_flame": ["PULSING HOT TRIM", "WARM EDGE LIGHT"],
	"skin_chrome": ["MIRROR CHROME", "LIGHT SWEEPS OVER THE BODY"],
	"skin_jungle": ["MATTE ARMY FINISH"],
	"skin_gold": ["SOLID GOLD SHEEN", "TWINKLING GOLD FLAKES", "LIGHT SWEEPS OVER THE BODY"],
	"skin_midnight": ["VIOLET STAR FLAKES", "PULSING VIOLET TRIM"],
	"skin_candy": ["CANDY GLOSS", "PINK EDGE LIGHT"],
	"skin_cyber": ["PULSING CYAN TRIM", "CYAN SCAN SWEEP"],
	"skin_solar": ["COLOUR-SHIFT PEARL", "GOLD SWEEP + GOLD FLAKES", "PULSING GOLD TRIM"],
	"skin_magma": ["GLOWING EMBER FLAKES", "PULSING LAVA TRIM"],
	"skin_glacier": ["ICY EDGE LIGHT", "FROST SPARKLE"],
	"trail_rainbow": ["TWIN FLOWING RAINBOWS", "RAINBOW SPARKS", "FOLLOWS EVERY TURN"],
	"trail_gold": ["TWIN SHIMMERING GOLD RIBBONS", "FALLING GOLD DUST", "FOLLOWS EVERY TURN"],
	"trail_fire": ["TWIN FLAME RIBBONS", "RISING EMBERS", "FOLLOWS EVERY TURN"],
	"trail_neon": ["PINK + CYAN NEON WAVES", "NEON SPARKS"],
	"trail_plasma": ["CRACKLING PLASMA RIBBONS", "ENERGY MOTES"],
	"trail_ice": ["TWIN FROST RIBBONS", "ICE CRYSTALS"],
	"trail_solar": ["TWIN SUNLIGHT RIBBONS", "GLOWING FLECKS"],
	"trail_cyber": ["DIGITAL DASH RIBBONS", "PIXEL BITS"],
	"trail_toxic": ["GLOWING GOO STREAK", "TOXIC DRIPS"],
	"glow_rainbow": ["RAINBOW CHASE UNDERGLOW", "NEON TUBES UNDER THE KART"],
	"glow_gold": ["SHIMMERING GOLD UNDERGLOW", "NEON TUBES UNDER THE KART"],
	"glow_cyan": ["SCANNER SWEEP UNDERGLOW", "NEON TUBES UNDER THE KART"],
	"glow_magenta": ["SCANNER SWEEP UNDERGLOW", "NEON TUBES UNDER THE KART"],
	"glow_violet": ["SCANNER SWEEP UNDERGLOW", "NEON TUBES UNDER THE KART"],
	"glow_lime": ["BREATHING NEON UNDERGLOW", "NEON TUBES UNDER THE KART"],
}

## Horn id -> colour of the neon sound rings (garage + races).
const HORN_COLORS := {
	"horn_royal": Color(1.0, 0.82, 0.25), "horn_laser": Color(1.0, 0.3, 0.85), "horn_robot": Color(0.4, 1.0, 0.6),
	"horn_train": Color(1.0, 0.55, 0.15), "horn_trumpet": Color(1.0, 0.9, 0.35), "horn_air": Color(1.0, 0.35, 0.3),
	"horn_duck": Color(1.0, 0.85, 0.2), "horn_clown": Color(1.0, 0.4, 0.7), "horn_bell": Color(0.85, 0.9, 1.0),
}

## Underglow motion per glow (Underglow.gdshader): 0 breathe, 1 rainbow chase, 2 scanner, 3 shimmer
const GLOW_MODE := {"glow_rainbow": 1, "glow_gold": 3, "glow_cyan": 2, "glow_magenta": 2, "glow_violet": 2, "glow_lime": 0}

## Short "what makes it special" lines for an item ([] = nothing to add).
static func features(id: String) -> Array:
	if FEATURES.has(id):
		return FEATURES[id]
	if id.begins_with("horn_"):
		return ["STUDIO-QUALITY HORN SOUND", "NEON SOUND RINGS WHEN YOU HONK"]
	return []

const TRAILS := {
	"trail_rainbow": [Color(1, 0.2, 0.2), Color(1, 0.6, 0.1), Color(1, 0.95, 0.2), Color(0.3, 1, 0.3), Color(0.2, 0.7, 1), Color(0.7, 0.3, 1)],
	"trail_fire": [Color(1, 0.2, 0.05), Color(1, 0.55, 0.05), Color(1, 0.9, 0.2)],
	"trail_ice": [Color(1, 1, 1), Color(0.6, 0.9, 1), Color(0.3, 0.7, 1)],
	"trail_solar": [Color(1, 0.85, 0.2), Color(1, 0.6, 0.1), Color(1, 1, 0.7)],
	"trail_neon": [Color(1, 0.25, 0.85), Color(0.2, 0.9, 1)],
	"trail_toxic": [Color(0.4, 1, 0.2), Color(0.8, 1, 0.3), Color(0.2, 0.7, 0.1)],
	"trail_cyber": [Color(0.13, 0.9, 1.0), Color(0.75, 0.98, 1.0), Color(1, 1, 1)],
	"trail_plasma": [Color(0.61, 0.42, 1.0), Color(1.0, 0.24, 0.8), Color(0.85, 0.6, 1.0)],
	"trail_gold": [Color(1.0, 0.79, 0.24), Color(1.0, 0.93, 0.6), Color(1, 1, 1)],
}

## Underglow colours ("glow_rainbow" cycles through RAINBOW).
const GLOWS := {
	"glow_cyan": Color(0.13, 0.9, 1.0),
	"glow_magenta": Color(1.0, 0.24, 0.8),
	"glow_violet": Color(0.61, 0.42, 1.0),
	"glow_lime": Color(0.49, 1.0, 0.31),
	"glow_gold": Color(1.0, 0.79, 0.24),
	"glow_rainbow": Color(1.0, 0.3, 0.3),
}
const RAINBOW := [Color(1, 0.25, 0.25), Color(1, 0.65, 0.1), Color(1, 0.95, 0.2), Color(0.3, 1, 0.4), Color(0.13, 0.9, 1.0), Color(0.61, 0.42, 1.0)]

## Horn id -> synth recipe (see _synth_horn).
const HORNS := {
	"horn_classic": "classic", "horn_air": "air", "horn_duck": "duck", "horn_trumpet": "fanfare",
	"horn_laser": "laser", "horn_royal": "royal", "horn_bell": "bell", "horn_train": "train",
	"horn_robot": "robot", "horn_clown": "clown",
}

## Karts the AI may drive (any chassis; looks only).
const BOT_CHASSIS := ["sand_hopper", "red_fury", "kart_street", "kart_toon", "kart_apex"]

static var _mat_cache := {}
static var _horn_cache := {}
static var _shader: Shader

# ------------------------------------------------------------------ chassis
static func chassis_for(kart_id: String) -> String:
	return kart_id if CHASSIS.has(kart_id) else "red_fury"

## Where the back of this kart is (trail / effects sit just behind it).
static func rear_z(kart_id: String) -> float:
	return float(CHASSIS[chassis_for(kart_id)].get("rear", 2.1))

## Skin wins over a kart's own factory look. Empty = factory paint.
static func paint_for(loadout: Dictionary) -> String:
	var skin := str(loadout.get("skin", ""))
	return skin if PAINTS.has(skin) else ""

## Which chassis a model node is (meta set by swap_model, else its scene file).
static func chassis_of(model: Node) -> String:
	if model == null:
		return "red_fury"
	if model.has_meta("sk_chassis"):
		return str(model.get_meta("sk_chassis"))
	for k in CHASSIS:
		if CHASSIS[k]["path"] == model.scene_file_path:
			return k
	return "red_fury"

## Replaces the child named "KartModel" with the chosen chassis (no-op if it already matches).
static func swap_model(kart_root: Node3D, kart_id: String) -> Node3D:
	var cid := chassis_for(kart_id)
	var spec: Dictionary = CHASSIS[cid]
	var old := kart_root.get_node_or_null("KartModel") as Node3D
	if old != null and chassis_of(old) == cid:
		return old
	var scene := load(str(spec["path"])) as PackedScene
	if scene == null:
		push_warning("KartStyler: missing kart model %s" % spec["path"])
		return old
	var inst := scene.instantiate() as Node3D
	_strip_extras(inst)
	var m: Node3D = inst
	if bool(spec.get("fit", false)):
		m = Node3D.new()
		var body := Node3D.new()
		body.name = "Body"   # PlayerKart leans / bounces this
		inst.transform = Transform3D(Basis(Vector3.UP, float(spec["yaw"])).scaled(Vector3.ONE * float(spec["scale"])), spec["offset"])
		body.add_child(inst)
		m.add_child(body)
	m.set_meta("sk_chassis", cid)
	if old != null:
		m.transform = old.transform
		kart_root.remove_child(old)
		old.queue_free()
	m.name = "KartModel"
	kart_root.add_child(m)
	return m

## Sketchfab exports can carry cameras and lights: never let them into the game.
static func _strip_extras(n: Node) -> void:
	for c in n.get_children():
		if c is Camera3D or c is Light3D:
			n.remove_child(c)
			c.queue_free()
		else:
			_strip_extras(c)

# ------------------------------------------------------------------ draw-call saver
## Karts are built from ~42 small pieces, and each piece costs a draw call (4 karts on
## screen = ~170 draws, the biggest cost on phones). batch() merges the pieces that move
## together into one mesh with one surface per material: Red Fury 42 -> ~19 draws for the
## player (wheels still spin and steer), ~9 for AI / online karts (rigid = whole kart moves
## as one). The original pieces stay, hidden, so lookups by name keep working, and
## batch() can run again after a repaint (it undoes the last batch first).
const _ANIMATED := ["Body", "Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR",
	"Wheel_FL_Spin", "Wheel_FR_Spin", "Wheel_RL_Spin", "Wheel_RR_Spin"]

static func batch(model: Node3D, rigid := false) -> void:
	if model == null:
		return
	unbatch(model)
	model.set_meta("sk_batched", rigid)
	var groups := {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.has_meta("sk_batch") or mi.material_override != null \
				or mi.skeleton != NodePath("") and mi.get_node_or_null(mi.skeleton) is Skeleton3D \
				or (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0) or not _visible_up_to(mi, model):
			continue
		var anchor := _batch_anchor(mi, model, rigid)
		if not groups.has(anchor):
			groups[anchor] = []
		(groups[anchor] as Array).append(mi)
	for anchor in groups:
		var parts: Array = groups[anchor]
		if parts.size() < 2:
			continue
		var tools := {}           # material -> SurfaceTool
		var order: Array = []
		for p in parts:
			var mi := p as MeshInstance3D
			var xf := _rel(mi, anchor)
			for s in mi.mesh.get_surface_count():
				if (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES):
					continue
				var mat := mi.get_active_material(s)
				if not tools.has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[mat] = st
					order.append(mat)
				(tools[mat] as SurfaceTool).append_from(mi.mesh, s, xf)
		var am := ArrayMesh.new()
		for mat in order:
			(tools[mat] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		var out := MeshInstance3D.new()
		out.name = "SKBatch"
		out.mesh = am
		out.set_meta("sk_batch", true)
		var first := parts[0] as MeshInstance3D
		out.cast_shadow = first.cast_shadow
		out.layers = first.layers
		(anchor as Node).add_child(out)
		for p in parts:
			(p as MeshInstance3D).visible = false
			(p as MeshInstance3D).set_meta("sk_hidden", true)

static func unbatch(model: Node) -> void:
	if model == null:
		return
	if model.has_meta("sk_batched"):
		model.remove_meta("sk_batched")
	for n in model.find_children("SKBatch*", "MeshInstance3D", true, false):
		n.get_parent().remove_child(n)
		n.queue_free()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.has_meta("sk_hidden"):
			(n as MeshInstance3D).visible = true
			n.remove_meta("sk_hidden")

## The nearest parent that the game moves on its own (body lean, wheel spin / steer).
static func _batch_anchor(mi: Node, model: Node3D, rigid: bool) -> Node3D:
	if rigid:
		return model
	var p := mi.get_parent()
	while p != null and p != model:
		if String(p.name) in _ANIMATED:
			return p as Node3D
		p = p.get_parent()
	return model

## Transform of n in the space of anchor (works before the kart is in the tree).
static func _rel(n: Node3D, anchor: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != anchor:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

static func _visible_up_to(n: Node, anchor: Node) -> bool:
	var p := n
	while p != null and p != anchor:
		if p is Node3D and not (p as Node3D).visible:
			return false
		p = p.get_parent()
	return true

# ------------------------------------------------------------------ paint
## Repaints a kart model. Empty id = factory paint.
static func apply_paint(root: Node, paint_id: String) -> void:
	var cid := chassis_of(root)
	_paint(root, PAINTS.get(paint_id, []), paint_id, cid, CHASSIS[cid])
	if root.has_meta("sk_batched") and root is Node3D:     # merged kart: merge again with the new paint
		batch(root as Node3D, bool(root.get_meta("sk_batched")))

static func _norm(s: String) -> String:
	return s.replace(".", "_").to_lower()

static func _has_name(list: Array, nm: String) -> bool:
	var n := _norm(nm)
	for x in list:
		if _norm(str(x)) == n:
			return true
	return false

static func _paint(n: Node, p: Array, paint_id: String, cid: String, spec: Dictionary) -> void:
	if n.has_meta("sk_batch"):
		return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		if not mi.has_meta("sk_names"):
			var found := PackedStringArray()
			var texs: Array = []
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				found.append(m.resource_name if m != null else "")
				texs.append((m as BaseMaterial3D).albedo_texture if m is BaseMaterial3D else null)
			mi.set_meta("sk_names", found)
			mi.set_meta("sk_texs", texs)
		var names: PackedStringArray = mi.get_meta("sk_names")
		var texs: Array = mi.get_meta("sk_texs")
		for i in names.size():
			mi.set_surface_override_material(i, null if p.is_empty() else _surface_mat(names[i], texs[i], p, paint_id, cid, spec))
	for c in n.get_children():
		_paint(c, p, paint_id, cid, spec)

static func _surface_mat(nm: String, tex: Variant, p: Array, paint_id: String, cid: String, spec: Dictionary) -> Material:
	match str(spec.get("paint", "names")):
		"names":
			if nm == "Paint" or nm == "PaintPlain":
				return _mat(paint_id, false, p)
			if nm == "Accent":
				return _mat(paint_id, true, p)
		"flat":
			if _has_name(spec.get("body", []), nm):
				return _mat(paint_id, false, p)
			if _has_name(spec.get("trim", []), nm):
				return _mat(paint_id, true, p)
		"shader":
			if _has_name(spec.get("surfaces", []), nm):
				if tex is Texture2D:
					return _recolor_mat(cid, paint_id, tex as Texture2D, p, spec)
				return _mat(paint_id, false, p)   # no texture found: flat paint
	return null

const PAINT_SHADER := preload("res://Game/Shaders/KartPaint.gdshader")

static func _mat(paint_id: String, accent: bool, p: Array) -> Material:
	var key := paint_id + ("_a" if accent else "_p")
	if _mat_cache.has(key):
		return _mat_cache[key]
	var col: Color = p[1] if accent else p[0]
	var m := ShaderMaterial.new()
	m.shader = PAINT_SHADER
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("metallic", float(p[3]))
	m.set_shader_parameter("roughness", float(p[4]))
	var fx: Dictionary = FINISH.get(paint_id, {})
	if accent:
		# trim: glows if the skin says so, pulses on the better skins
		if bool(p[2]):
			m.set_shader_parameter("glow_color", col)
			m.set_shader_parameter("glow", 1.6)
			m.set_shader_parameter("pulse", float(fx.get("pulse", 0.0)))
	else:
		_set_finish(m, fx)
	_mat_cache[key] = m
	return m

## Puts a FINISH entry on a paint material (KartPaint or KartRecolor shader).
static func _set_finish(m: ShaderMaterial, fx: Dictionary) -> void:
	if fx.has("rim"):
		m.set_shader_parameter("rim_color", fx["rim"][0])
		m.set_shader_parameter("rim", float(fx["rim"][1]))
	m.set_shader_parameter("pearl", float(fx.get("pearl", 0.0)))
	if fx.has("flakes"):
		m.set_shader_parameter("flake_color", fx["flakes"][0])
		m.set_shader_parameter("flakes", float(fx["flakes"][1]))
	if fx.has("sweep"):
		m.set_shader_parameter("sweep_color", fx["sweep"][0])
		m.set_shader_parameter("sweep", float(fx["sweep"][1]))
	m.set_shader_parameter("pulse", float(fx.get("pulse", 0.0)))

static func _recolor_mat(cid: String, paint_id: String, tex: Texture2D, p: Array, spec: Dictionary) -> Material:
	var key := cid + "|" + paint_id
	if _mat_cache.has(key):
		return _mat_cache[key]
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	if _shader == null:
		return _mat(paint_id, false, p)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("mode", int(spec.get("mode", 0)))
	m.set_shader_parameter("body_hue", float(spec.get("body_hue", 0.66)))
	m.set_shader_parameter("trim_hue", float(spec.get("trim_hue", 0.08)))
	m.set_shader_parameter("body_ref_v", float(spec.get("body_v", 0.82)))
	m.set_shader_parameter("trim_ref_v", float(spec.get("trim_v", 0.95)))
	m.set_shader_parameter("paint", p[0])
	m.set_shader_parameter("accent", p[1])
	m.set_shader_parameter("accent_glow", bool(p[2]))
	m.set_shader_parameter("paint_metallic", float(p[3]))
	m.set_shader_parameter("paint_roughness", float(p[4]))
	_set_finish(m, FINISH.get(paint_id, {}))
	_mat_cache[key] = m
	return m

# ------------------------------------------------------------------ trail
const TRAIL_SCRIPT := preload("res://Game/Scripts/Menus/CosmeticTrail.gd")

## Light-ribbon trail for the back of the kart (CosmeticTrail.gd). null = no trail.
## Has an `emitting` property; set_preview(speed) for the standing garage kart.
static func make_trail(trail_id: String) -> Node3D:
	if not TRAIL_SCRIPT.has_recipe(trail_id):
		return null
	var t: Node3D = TRAIL_SCRIPT.new()
	t.setup(trail_id, GameSettings.quality == 0)
	return t

# ------------------------------------------------------------------ underglow
const GLOW_SHADER := preload("res://Game/Shaders/Underglow.gdshader")

## Neon underglow: an animated pool of light on the road, two neon tubes under the
## kart and a coloured light. null = no glow.
static func make_glow(glow_id: String) -> Node3D:
	if not GLOWS.has(glow_id):
		return null
	var col: Color = GLOWS[glow_id]
	var root := Node3D.new()
	root.name = "Underglow"
	var pool := MeshInstance3D.new()
	pool.name = "Pool"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.2, 5.6)
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter("tint", col)
	mat.set_shader_parameter("mode", int(GLOW_MODE.get(glow_id, 0)))
	mat.set_shader_parameter("energy", 1.9)
	plane.material = mat
	pool.mesh = plane
	pool.position.y = 0.05
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool)
	var tube_mat := StandardMaterial3D.new()
	tube_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tube_mat.albedo_color = col.lightened(0.35)
	for x in [-0.72, 0.72]:
		var tube := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.05, 2.9)
		box.material = tube_mat
		tube.mesh = box
		tube.position = Vector3(x, 0.14, 0.0)
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tube)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.8
	light.omni_range = 3.6
	light.position.y = 0.3
	light.shadow_enabled = false
	root.add_child(light)
	if glow_id == "glow_rainbow":
		var cycle := func() -> void:
			var tw := root.create_tween().set_loops()
			for c in RAINBOW:
				tw.tween_property(light, "light_color", c, 0.55)
				tw.parallel().tween_property(tube_mat, "albedo_color", (c as Color).lightened(0.3), 0.55)
		root.tree_entered.connect(cycle, CONNECT_ONE_SHOT)
	return root

## Neon sound rings out of a kart when it honks (garage preview + races).
static func horn_rings(kart: Node3D, horn_id: String) -> void:
	var col: Color = HORN_COLORS.get(horn_id, NeonUI.CYAN)
	for i in 3:
		_horn_ring(kart, col, i * 0.14)

static func _horn_ring(kart: Node3D, col: Color, delay: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col, 0.9)
	torus.material = m
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.7, 0)
	ring.scale = Vector3.ONE * 0.8
	ring.visible = false
	kart.add_child(ring)
	var tw := ring.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(ring.show)
	tw.tween_property(ring, "scale", Vector3.ONE * 3.4, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.75)
	tw.tween_callback(ring.queue_free)

# ------------------------------------------------------------------ horns
## The horn sound for a catalog id (cached; unknown ids get the classic horn).
static func horn_for(horn_id: String) -> AudioStreamWAV:
	var kind: String = HORNS.get(horn_id, "classic")
	if not _horn_cache.has(kind):
		# studio-rendered horn (Game/Assets/audio/horns); the old synth is the fallback
		var path := "res://Game/Assets/audio/horns/horn_%s.wav" % kind
		var w := load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null
		_horn_cache[kind] = w if w != null else _synth_horn(kind)
	return _horn_cache[kind]

## Old API (pitch only). Kept so older callers still work.
static func horn_stream(_pitch: float) -> AudioStreamWAV:
	return horn_for("horn_classic")

const RATE := 22050

static func _synth_horn(kind: String) -> AudioStreamWAV:
	var s: Array = []   # plain Array: passed by reference to the helpers
	match kind:
		"air":
			_tone(s, 0.0, 0.75, [311.1, 392.0, 466.2], "saw", 0.02, 0.12, 4.0)
		"duck":
			for k in 2:
				_sweep(s, k * 0.2, 0.14, 430.0, 290.0, "nasal")
		"fanfare":
			var notes := [523.3, 659.3, 784.0, 1046.5]
			var lens := [0.1, 0.1, 0.1, 0.3]
			var t := 0.0
			for i in notes.size():
				_tone(s, t, lens[i], [notes[i]], "brass", 0.01, 0.05, 0.0)
				t += lens[i] + 0.015
		"laser":
			for k in 2:
				_zap(s, k * 0.2, 0.17)
		"royal":
			_tone(s, 0.0, 0.12, [392.0], "brass", 0.01, 0.03, 0.0)
			_tone(s, 0.14, 0.5, [523.3, 659.3, 784.0], "brass", 0.02, 0.15, 5.0)
		"bell":
			for k in 2:
				_bell(s, k * 0.2, 0.5)
		"train":
			_tone(s, 0.0, 0.95, [185.0, 233.1, 277.2], "saw", 0.06, 0.2, 3.0)
		"robot":
			var steps := [880.0, 1320.0, 660.0, 1560.0, 990.0, 1980.0]
			for i in steps.size():
				_tone(s, i * 0.062, 0.05, [steps[i]], "square", 0.003, 0.008, 0.0)
		"clown":
			for k in 2:
				_sweep(s, k * 0.24, 0.18, 290.0, 250.0, "honk")
		_:
			# classic: two short two-tone beeps
			_tone(s, 0.0, 0.17, [520.0, 655.0], "square", 0.005, 0.02, 0.0)
			_tone(s, 0.22, 0.2, [520.0, 655.0], "square", 0.005, 0.03, 0.0)
	return _to_wav(s)

static func _ensure(s: Array, end_t: float) -> void:
	var n := int(end_t * RATE) + 1
	if s.size() < n:
		var old := s.size()
		s.resize(n)
		for i in range(old, n):
			s[i] = 0.0

static func _env(t: float, length: float, attack: float, release: float) -> float:
	return minf(1.0, t / maxf(attack, 0.0001)) * clampf((length - t) / maxf(release, 0.0001), 0.0, 1.0)

static func _wave(kind: String, ph: float) -> float:
	var x := fmod(ph, 1.0)
	match kind:
		"saw":
			return 2.0 * x - 1.0
		"square":
			return 1.0 if x < 0.5 else -1.0
		"brass":
			var v := 0.0
			for k in range(1, 7):
				v += sin(TAU * ph * k) / pow(float(k), 1.3)
			return v * 0.55
	return sin(TAU * ph)

## Chord of steady tones with optional vibrato (Hz).
static func _tone(s: Array, start: float, length: float, freqs: Array, kind: String, attack: float, release: float, vibrato: float) -> void:
	_ensure(s, start + length)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var amp := 0.6 / float(freqs.size())
	for f in freqs:
		var ph := 0.0
		for i in n:
			var t := float(i) / RATE
			var fv := float(f) * (1.0 + (0.006 * sin(TAU * vibrato * t) if vibrato > 0.0 else 0.0))
			ph += fv / RATE
			s[i0 + i] += _wave(kind, ph) * amp * _env(t, length, attack, release)

## Pitch slide with a nasal (duck) or squeezed (clown) colour.
static func _sweep(s: Array, start: float, length: float, f0: float, f1: float, colour: String) -> void:
	_ensure(s, start + length)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / length)
		ph += f / RATE
		var v := _wave("saw", ph)
		if colour == "nasal":
			v *= 0.55 + 0.45 * sin(TAU * 1150.0 * t)
		else:
			v = (_wave("square", ph) * 0.7 + v * 0.3) * (0.7 + 0.3 * sin(TAU * 18.0 * t))
		s[i0 + i] += v * 0.55 * _env(t, length, 0.008, 0.04)

static func _zap(s: Array, start: float, length: float) -> void:
	_ensure(s, start + length)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 2200.0 * exp(-t * 14.0) + 260.0
		ph += f / RATE
		s[i0 + i] += (sin(TAU * ph) * 0.6 + _wave("square", ph) * 0.2) * _env(t, length, 0.002, 0.05)

static func _bell(s: Array, start: float, length: float) -> void:
	_ensure(s, start + length)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var parts := [[2093.0, 0.5], [2793.0, 0.3], [4186.0, 0.18], [5274.0, 0.1]]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for pr in parts:
			v += sin(TAU * float(pr[0]) * t) * float(pr[1])
		s[i0 + i] += v * exp(-t * 9.0) * minf(1.0, t * 400.0) * 0.7

static func _to_wav(s: Array) -> AudioStreamWAV:
	var peak := 0.001
	for v in s:
		peak = maxf(peak, absf(v))
	var g := 0.8 / peak
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i] * g, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

# ------------------------------------------------------------------ bots
## AI karts get a random chassis + livery so the grid isn't a row of clones.
static func style_bot(bot: Node3D, rng: RandomNumberGenerator) -> void:
	var cid: String = BOT_CHASSIS[rng.randi() % BOT_CHASSIS.size()]
	var model := swap_model(bot, cid)
	if model == null:
		return
	var ids := PAINTS.keys()
	ids.append("")
	apply_paint(model, str(ids[rng.randi() % ids.size()]))
	batch(model, true)          # AI karts move as one piece: whole kart in ~9 draws
