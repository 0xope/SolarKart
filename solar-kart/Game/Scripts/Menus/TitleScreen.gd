extends Control

signal navigate(screen: String)
signal toast(text: String)
signal exit_requested

const BADGE_ART := preload("res://Game/UI/Arcade/badge.png")
## Text sizes, and the space the text has inside the painted panels (pixels).
const NAME_PX := 44
const NAME_PX_MIN := 24
const NAME_WIDTH := 268.0
const COINS_PX := 42
const COINS_PX_MIN := 26
const COINS_WIDTH := 146.0

var _shown_coins := -1

func _ready() -> void:
	PlayerData.ensure_loaded()
	%PlayButton.pressed.connect(navigate.emit.bind("mode"))
	%LeaderboardButton.pressed.connect(navigate.emit.bind("leaderboard"))
	%GarageButton.pressed.connect(navigate.emit.bind("garage"))
	%ShopButton.pressed.connect(navigate.emit.bind("shop"))
	%WalletButton.pressed.connect(navigate.emit.bind("wallet"))
	%HowToPlayButton.pressed.connect(navigate.emit.bind("howto"))
	%SettingsButton.pressed.connect(navigate.emit.bind("settings"))
	%ProfileButton.pressed.connect(navigate.emit.bind("profile"))
	%AddFunds.pressed.connect(navigate.emit.bind("wallet"))
	%ExitButton.pressed.connect(exit_requested.emit)
	WebBridge.on("wallet_state", _on_wallet_state)
	on_enter()
	_intro()

func on_enter() -> void:
	%PlayerName.text = PlayerData.player_name
	_fit(%PlayerName, PlayerData.player_name, NAME_PX, NAME_PX_MIN, NAME_WIDTH)
	var rank := PlayerData.rank_for_points(PlayerData.career_points())
	%Level.text = "LV.%d" % PlayerData.level()
	%Rank.text = UIKit.RANKS[rank]["text"]
	# keep the dot and rank right behind the level, whatever its length
	var w: float = %Level.get_minimum_size().x
	%Dot.position.x = %Level.position.x + w + 4.0
	%Rank.position.x = %Dot.position.x + 28.0
	_fit(%Balance as Label, UIKit.fmt(PlayerData.spendable_sga()), COINS_PX, COINS_PX_MIN, COINS_WIDTH)
	_count(%Balance as Label, _shown_coins, PlayerData.spendable_sga())
	_shown_coins = PlayerData.spendable_sga()
	# notification badges
	UIKit.set_badge(%WalletButton, PlayerData.sga_pending if PlayerData.wallet_connected else 0,
		"!" if PlayerData.sga_pending > 0 else "")
	UIKit.set_badge(%GarageButton, PlayerData.unseen_items(), "NEW")
	UIKit.set_badge(%ProfileButton, PlayerData.unseen_achievements())
	for b in [%WalletButton, %GarageButton, %ProfileButton]:
		_place_badge(b)

## Red painted badge on the top edge, near the right corner (same spot everywhere).
func _place_badge(target: Control) -> void:
	var b := target.get_node_or_null("NotifyBadge") as PanelContainer
	if b == null:
		return
	if not b.has_theme_stylebox_override("panel"):
		var box := StyleBoxTexture.new()
		box.texture = BADGE_ART
		box.set_texture_margin_all(16.0)
		box.set_content_margin_all(4.0)
		box.content_margin_left = 13.0
		box.content_margin_right = 13.0
		b.add_theme_stylebox_override("panel", box)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var l := b.get_child(0) as Label
		l.add_theme_font_override("font", %PlayerName.get_theme_font("font"))
		l.add_theme_font_size_override("font_size", 28)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.offset_right = -14.0
	b.offset_left = b.offset_right - 52.0   # grows to the left for "NEW"
	b.offset_top = -12.0
	b.offset_bottom = 32.0

## Long names and big balances get a smaller size instead of being cut off.
func _fit(l: Label, text: String, px: int, px_min: int, width: float) -> void:
	var font := l.get_theme_font("font")
	while px > px_min and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	l.add_theme_font_size_override("font_size", px)

## Short entrance when the game opens (changing screens has its own slide).
func _intro() -> void:
	var tw := create_tween().set_parallel(true)
	var delay := 0.15
	for part: Control in [$TopBar, $GameLogo, %PlayButton, $NavigationButtons, $BottomSection]:
		part.modulate.a = 0.0
		tw.tween_property(part, "modulate:a", 1.0, 0.3).set_delay(delay)
		delay += 0.08

func _count(l: Label, from: int, to: int) -> void:
	if from < 0:
		l.text = UIKit.fmt(to)
	else:
		UIKit.count_to(l, from, to)

func _on_wallet_state(_d: Dictionary) -> void:
	on_enter()
