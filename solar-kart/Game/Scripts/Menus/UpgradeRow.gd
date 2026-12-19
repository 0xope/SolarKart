extends PanelContainer

## One kart upgrade in the garage side panel (UpgradeRow.tscn). Looks are nodes in
## the scene; the garage fills them in with show_upgrade(). BUY is $Row/BuyButton.

signal buy

func _ready() -> void:
	$Row/BuyButton.pressed.connect(buy.emit)

## effect: short "NOW > NEXT" line. price_text: "" when maxed.
func show_upgrade(icon: Texture2D, title: String, level: int, max_level: int, effect: String, price_text: String) -> void:
	$Row/Icon.texture = icon
	$Row/Col/Name.text = title
	$Row/Col/Bars/Level.text = "LV %d" % level
	UIKit.clear($Row/Col/Bars/Segments)
	$Row/Col/Bars/Segments.add_child(UIKit.segments(level, max_level, Vector2(22, 10)))
	$Row/Col/Effect.text = effect
	var b := $Row/BuyButton as Button
	if level >= max_level:
		b.text = "MAXED"
		b.theme_type_variation = &"GreenButton"
		b.icon = UIKit.tex("ico_star")
		b.disabled = true
		b.tooltip_text = ""
	else:
		b.text = price_text
		b.theme_type_variation = &"GoldButton"
		b.icon = UIKit.tex("ico_arrow_up")
		b.disabled = false
		b.tooltip_text = "Upgrade to level %d" % (level + 1)
