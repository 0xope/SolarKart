extends PanelContainer

## One kart upgrade card (UpgradeCard.tscn). Looks are nodes in the scene; the garage
## fills them in with show_upgrade(). BUY is the card's button ($Col/BuyButton).

signal buy

func _ready() -> void:
	$Col/BuyButton.pressed.connect(buy.emit)

func show_upgrade(icon: Texture2D, title: String, level: int, max_level: int, effect: String, price_text: String, what := "") -> void:
	$Col/Head/Icon.texture = icon
	$Col/Head/Name.text = title
	$Col/Level.text = "LV. %d / %d" % [level, max_level]
	UIKit.clear($Col/Segments)
	$Col/Segments.add_child(UIKit.segments(level, max_level, Vector2(40, 14)))
	$Col/Effect.text = effect
	$Col/What.text = what.to_upper()
	$Col/What.visible = what != ""
	var b := $Col/BuyButton as Button
	if level >= max_level:
		b.text = "MAXED"
		b.theme_type_variation = &"GreenButton"
		b.icon = UIKit.tex("ico_star")
		b.disabled = true
	else:
		b.text = price_text
		b.theme_type_variation = &"GoldButton"
		b.icon = UIKit.tex("ico_arrow_up")
		b.tooltip_text = "Upgrade to level %d" % (level + 1)
		b.disabled = false
