extends CanvasLayer

## On-screen controls for phones / Telegram. The buttons are TouchScreenButtons
## mapped straight to the input actions, and only appear on touchscreens.
## On touch devices the bottom HUD widgets are lifted so thumbs don't cover them.

@export var hud_lift := 330.0

func _ready() -> void:
	GameSettings.ensure_loaded()
	visible = GameSettings.show_touch_controls()
	if visible:
		call_deferred("_make_room")

func _make_room() -> void:
	var hud := get_tree().root.find_child("RaceHUDExtras", true, false)
	if hud == null:
		return
	for key in ["_gauge", "_place_box"]:
		var c: Variant = hud.get(key)
		if c is Control:
			(c as Control).offset_top -= hud_lift
			(c as Control).offset_bottom -= hud_lift
