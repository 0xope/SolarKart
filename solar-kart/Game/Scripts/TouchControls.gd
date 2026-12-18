extends CanvasLayer

## On-screen controls for phones / Telegram. The buttons are TouchScreenButtons
## mapped straight to the input actions, and only appear on touchscreens.
## On touch devices the bottom HUD widgets are lifted so thumbs don't cover them.

@export var hud_lift := 330.0
@export var place_lift := 450.0       # the big "4TH" goes above the right-hand buttons
@export var button_scale := 1.15      # thumb-sized on phones (corners stay put)

func _ready() -> void:
	GameSettings.ensure_loaded()
	visible = GameSettings.show_touch_controls()
	if visible:
		# The settings already decided (AUTO = touchscreen found, or ON). The buttons'
		# own "touchscreen only" mode would hide them again on some phones' browsers
		# and with ON on a laptop, so they simply show whenever this layer does.
		for b in find_children("*", "TouchScreenButton", true, false):
			(b as TouchScreenButton).visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
		for side in ["Left", "Right"]:
			var c := get_node_or_null(side) as Control
			if c != null:
				# pivot on the screen corner (size from the anchors' offsets: layout hasn't run yet)
				var sz := Vector2(c.offset_right - c.offset_left, c.offset_bottom - c.offset_top)
				c.pivot_offset = Vector2(0.0 if side == "Left" else sz.x, sz.y)
				c.scale = Vector2.ONE * button_scale
		call_deferred("_make_room")

func _make_room() -> void:
	var hud := get_tree().root.find_child("RaceHUDExtras", true, false)
	if hud == null:
		return
	for key in ["_gauge", "_place_box"]:
		var c: Variant = hud.get(key)
		if c is Control:
			var lift := place_lift if key == "_place_box" else hud_lift
			(c as Control).offset_top -= lift
			(c as Control).offset_bottom -= lift
