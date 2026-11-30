class_name KartStyler
extends RefCounted

## Turns a loadout (kart / skin / trail / horn) into real 3D: swaps the kart
## model, repaints the "Paint" + "Accent" materials, builds the trail particles
## and synthesizes the horn. Used by the race (PlayerKart), the bots, and the
## live garage preview in the menu.

const MODELS := {
	"red_fury": "res://Game/Assets/kart/Cars/RedFury/RedFury_godot_-z.glb",
	"sand_hopper": "res://Game/Assets/kart/Cars/SandHopper/SandHopper_godot_-z.glb",
}

## id -> [paint, accent, accent_glows, metallic, roughness]
const PAINTS := {
	"kart_racer_pro": [Color(0.86, 0.07, 0.06), Color(0.95, 0.95, 0.97), false, 0.2, 0.45],
	"kart_neon_drift": [Color(0.04, 0.04, 0.07), Color(0.1, 0.9, 1.0), true, 0.3, 0.35],
	"kart_turbo_beast": [Color(1.0, 0.78, 0.08), Color(0.05, 0.05, 0.06), false, 0.15, 0.5],
	"kart_galaxy": [Color(0.38, 0.12, 0.8), Color(1.0, 0.3, 0.85), true, 0.4, 0.3],
	"kart_sunset": [Color(1.0, 0.42, 0.06), Color(1.0, 0.82, 0.2), false, 0.2, 0.45],
	"kart_ocean": [Color(0.04, 0.7, 0.68), Color(0.95, 0.97, 1.0), false, 0.2, 0.4],
	"skin_flame": [Color(0.95, 0.2, 0.04), Color(1.0, 0.8, 0.1), true, 0.2, 0.4],
	"skin_chrome": [Color(0.82, 0.85, 0.9), Color(0.55, 0.58, 0.65), false, 0.95, 0.12],
	"skin_jungle": [Color(0.22, 0.45, 0.14), Color(0.62, 0.5, 0.3), false, 0.0, 0.8],
	"skin_gold": [Color(1.0, 0.74, 0.16), Color(1.0, 0.95, 0.8), false, 0.85, 0.2],
	"skin_midnight": [Color(0.05, 0.07, 0.22), Color(0.6, 0.25, 1.0), true, 0.35, 0.3],
	"skin_candy": [Color(1.0, 0.42, 0.75), Color(1.0, 1.0, 1.0), false, 0.1, 0.25],
}

const TRAILS := {
	"trail_rainbow": [Color(1, 0.2, 0.2), Color(1, 0.6, 0.1), Color(1, 0.95, 0.2), Color(0.3, 1, 0.3), Color(0.2, 0.7, 1), Color(0.7, 0.3, 1)],
	"trail_fire": [Color(1, 0.2, 0.05), Color(1, 0.55, 0.05), Color(1, 0.9, 0.2)],
	"trail_ice": [Color(1, 1, 1), Color(0.6, 0.9, 1), Color(0.3, 0.7, 1)],
	"trail_solar": [Color(1, 0.85, 0.2), Color(1, 0.6, 0.1), Color(1, 1, 0.7)],
	"trail_neon": [Color(1, 0.25, 0.85), Color(0.2, 0.9, 1)],
	"trail_toxic": [Color(0.4, 1, 0.2), Color(0.8, 1, 0.3), Color(0.2, 0.7, 0.1)],
}

static var _mat_cache := {}

static func chassis_for(kart_id: String) -> String:
	return kart_id if MODELS.has(kart_id) else "red_fury"

## Skin wins over a body kit's own livery; stock karts keep their factory paint.
static func paint_for(loadout: Dictionary) -> String:
	var skin := str(loadout.get("skin", ""))
	if skin != "":
		return skin
	var kart := str(loadout.get("kart", ""))
	return kart if PAINTS.has(kart) else ""

## Replaces the child named "KartModel" with the chosen chassis (no-op if it already matches).
static func swap_model(kart_root: Node3D, kart_id: String) -> Node3D:
	var old := kart_root.get_node_or_null("KartModel") as Node3D
	var path: String = MODELS[chassis_for(kart_id)]
	if old != null and old.scene_file_path == path:
		return old
	var scene := load(path) as PackedScene
	if scene == null:
		return old
	var m := scene.instantiate() as Node3D
	if old != null:
		m.transform = old.transform
		kart_root.remove_child(old)
		old.queue_free()
	m.name = "KartModel"
	kart_root.add_child(m)
	return m

## Repaints every Paint / PaintPlain / Accent surface. Empty id = factory paint.
static func apply_paint(root: Node, paint_id: String) -> void:
	_paint(root, PAINTS.get(paint_id, []), paint_id)

static func _paint(n: Node, p: Array, paint_id: String) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		if not mi.has_meta("sk_names"):
			var found := PackedStringArray()
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				found.append(m.resource_name if m != null else "")
			mi.set_meta("sk_names", found)
		var names: PackedStringArray = mi.get_meta("sk_names")
		for i in names.size():
			var nm := names[i]
			if p.is_empty():
				mi.set_surface_override_material(i, null)
			elif nm == "Paint" or nm == "PaintPlain":
				mi.set_surface_override_material(i, _mat(paint_id, false, p))
			elif nm == "Accent":
				mi.set_surface_override_material(i, _mat(paint_id, true, p))
			else:
				mi.set_surface_override_material(i, null)
	for c in n.get_children():
		_paint(c, p, paint_id)

static func _mat(paint_id: String, accent: bool, p: Array) -> StandardMaterial3D:
	var key := paint_id + ("_a" if accent else "_p")
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	var col: Color = p[1] if accent else p[0]
	m.albedo_color = col
	m.metallic = float(p[3])
	m.roughness = float(p[4])
	if accent and bool(p[2]):
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 1.6
	_mat_cache[key] = m
	return m

## Particle trail for the back of the kart. Returns null for "no trail".
static func make_trail(trail_id: String) -> CPUParticles3D:
	var cols: Array = TRAILS.get(trail_id, [])
	if cols.is_empty():
		return null
	var p := CPUParticles3D.new()
	p.name = "CosmeticTrail"
	p.amount = 90
	p.lifetime = 0.75
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.65, 0.05, 0.1)
	p.direction = Vector3(0, 0.35, 1)
	p.spread = 14.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.1))
	p.scale_amount_curve = shrink
	var pick := Gradient.new()
	pick.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offs := PackedFloat32Array()
	var pcols := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / cols.size())
		pcols.append(cols[i])
	pick.offsets = offs
	pick.colors = pcols
	p.color_initial_ramp = pick
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.32, 0.32)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	p.mesh = quad
	return p

## Two short square-wave blasts at the horn's pitch.
static func horn_stream(pitch: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var length := int(rate * 0.42)
	data.resize(length * 2)
	for i in length:
		var t := float(i) / rate
		var gap := t > 0.17 and t < 0.22
		var env := 0.0 if gap else minf(1.0, (0.42 - t) * 12.0) * minf(1.0, t * 80.0)
		var f := pitch * (1.0 if t < 0.2 else 1.26)
		var v := (1.0 if fmod(t * f, 1.0) < 0.5 else -1.0) * 0.32 * env
		v += sin(TAU * f * 0.5 * t) * 0.18 * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

## Random livery for AI karts so the grid isn't a row of clones.
static func style_bot(bot: Node3D, rng: RandomNumberGenerator) -> void:
	var model := bot.get_node_or_null("KartModel")
	if model == null:
		return
	var ids := PAINTS.keys()
	ids.append("")
	apply_paint(model, str(ids[rng.randi() % ids.size()]))
