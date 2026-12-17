extends "res://Game/Scripts/Environment/MapAmbient.gd"

## Ice Peak's weather. Snow, trees, cloth, ice glints and blowing snow run in their
## shaders; wind and quality come from MapAmbient. Only the clouds are moved here.

const CLOUD_TURN := [0.0016, 0.0026, 0.0040]        # radians per second, far to near

@export var drift: ShaderMaterial                    ## blowing snow in the distance
@export var road: ShaderMaterial
@export var flag: ShaderMaterial

var _clouds: Array = []                              # three rings, far to near

func _setup() -> void:
	var g := get_node_or_null("Clouds")
	if g != null:
		for n in g.get_children():
			(n as Node3D).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_clouds.append(n)
	# the flag models beside the start line
	for side in ["CheckeredFlag_Left", "CheckeredFlag_Right"]:
		var f := get_tree().root.find_child(side, true, false)
		var cloth := f.find_child("Flag", true, false) as MeshInstance3D if f != null else null
		if cloth != null and flag != null:
			var old := cloth.get_active_material(0) as BaseMaterial3D
			if old != null and old.albedo_texture != null:
				flag.set_shader_parameter("tex", old.albedo_texture)
				cloth.material_override = flag

func _animate(delta: float) -> void:
	for i in _clouds.size():                                              # full circles: no jump, no reset
		(_clouds[i] as Node3D).rotate_y(float(CLOUD_TURN[i % 3]) * delta)
	if drift != null:
		drift.set_shader_parameter("amount", 0.55 + 0.45 * gust)

func _apply_level() -> void:
	var far := get_node_or_null("Distance") as Node3D
	if far != null:
		far.visible = effects_enabled and level > 0
		var peaks := far.get_node_or_null("Peaks") as Node3D
		if peaks != null:
			peaks.visible = level == 2
	if road != null:
		road.set_shader_parameter("sparkle", [0.0, 0.7, 1.0][level] if effects_enabled else 0.0)
		road.set_shader_parameter("shine", [0.24, 0.36, 0.42][level])
		road.set_shader_parameter("gloss", [0.0, 0.5, 0.6][level])
