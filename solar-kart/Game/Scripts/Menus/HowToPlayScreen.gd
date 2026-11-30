extends MenuScreen

## How to Play: driving basics, controls for every platform (the player's
## current platform is highlighted) and pro tips.

## [icon name or key text, caption]. Bindings match project.godot + PlayerKart.
const KEYS := {
	"mobile": [["ico_leftright", "STEER"], ["ico_arrow_up", "GAS"], ["ico_arrow_down", "BRAKE"], ["ico_drift", "DRIFT"], ["ico_bolt", "NITRO"]],
	"desktop": [["A / D", "STEER"], ["W", "GAS"], ["S", "BRAKE"], ["SHIFT", "DRIFT"], ["SPACE", "NITRO"], ["R", "RESET"], ["H", "HORN"]],
	"pad": [["L-STICK", "STEER"], ["RT", "GAS"], ["LT", "BRAKE"], ["RB", "DRIFT"], ["A", "NITRO"], ["Y", "HORN"], ["START", "PAUSE"]],
}

const TIPS := [
	["ico_bolt", "USE NITRO WISELY", "Save it for straights or to blast past on a corner exit."],
	["ico_drift", "MASTER DRIFTING", "Blue, orange, purple sparks - each tier gives a longer mini-turbo."],
	["ico_coin", "COLLECT SOLAR COINS", "Grab coins and nitro cells along the racing line."],
	["ico_flag", "STAY ON TRACK", "Checkpoints make sure every lap counts. No shortcuts!"],
	["ico_cone", "AVOID OBSTACLES", "Cones, crates and barriers kill your speed."],
	["ico_sga", "ENTER TO WIN", "Online matches have a fixed entry fee. Finish top 3 to win a fixed SGA prize from the treasury."],
]

var _platform := "desktop"

func _setup() -> void:
	%MobileTab.pressed.connect(_select.bind("mobile"))
	%DesktopTab.pressed.connect(_select.bind("desktop"))
	%PadTab.pressed.connect(_select.bind("pad"))
	_fill_keys(%MobileSection, KEYS["mobile"])
	_fill_keys(%DesktopSection, KEYS["desktop"])
	_fill_keys(%PadSection, KEYS["pad"])
	for t in TIPS:
		%TipList.add_child(_tip(t[0], t[1], t[2]))
	_select(_detect_platform())

func on_enter() -> void:
	super.on_enter()
	_select(_detect_platform())
	var i := 0
	for c in %TipList.get_children():
		UIKit.pop_in(c, i * 0.06)
		i += 1

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		# little engine wobble on the kart in the driving preview
		var t := Time.get_ticks_msec() * 0.001
		%Kart.position.y = %Kart.get_parent().size.y - 186.0 + absf(sin(t * 9.0)) * -3.0

func _detect_platform() -> String:
	if Input.get_connected_joypads().size() > 0:
		return "pad"
	if DisplayServer.is_touchscreen_available():
		return "mobile"
	return "desktop"

func _select(p: String) -> void:
	_platform = p
	var map := {"mobile": [%MobileTab, %MobileSection], "desktop": [%DesktopTab, %DesktopSection], "pad": [%PadTab, %PadSection]}
	for key in map:
		var on: bool = key == p
		var tab := map[key][0] as Button
		tab.theme_type_variation = &"GoldButton" if on else &"TabButton"
		tab.add_theme_font_size_override("font_size", 24)
		(map[key][1] as PanelContainer).theme_type_variation = &"RowGold" if on else &"Row"
	UIKit.punch(map[p][1], 1.03)

func _fill_keys(section: Control, keys: Array) -> void:
	var row := section.get_node("Col/Keys")
	for k in keys:
		var cell := UIKit.vbox(4, BoxContainer.ALIGNMENT_CENTER)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap := UIKit.panel(&"KeyCap")
		cap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cap.custom_minimum_size = Vector2(64, 58)
		var key_text: String = k[0]
		if key_text.begins_with("ico_"):
			cap.add_child(UIKit.icon(key_text, 36))
		else:
			cap.add_child(UIKit.label(key_text, 24 if key_text.length() <= 3 else 18, &"", HORIZONTAL_ALIGNMENT_CENTER))
		cell.add_child(cap)
		cell.add_child(UIKit.label(k[1], 16, &"BodyLabel", HORIZONTAL_ALIGNMENT_CENTER))
		row.add_child(cell)

func _tip(ic: String, title: String, text: String) -> Control:
	var r := UIKit.hbox(14)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var badge := UIKit.panel(&"Pill")
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(UIKit.icon(ic, 44))
	r.add_child(badge)
	var col := UIKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UIKit.label(title, 22, &"GoldLabel"))
	col.add_child(UIKit.body(text, 17))
	r.add_child(col)
	return r
