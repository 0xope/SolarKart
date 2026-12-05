extends Control

signal navigate(screen: String)
signal toast(text: String)

var _shown_coins := -1
var _shown_gems := -1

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
	%CoinPlus.pressed.connect(navigate.emit.bind("shop"))
	%GemPlus.pressed.connect(navigate.emit.bind("shop"))
	WebBridge.on("wallet_state", _on_wallet_state)
	on_enter()

func on_enter() -> void:
	%PlayerName.text = PlayerData.player_name
	var rank := PlayerData.rank_for_points(PlayerData.career_points())
	var rank_label := $Profile/Row/Names/Rank as Label
	rank_label.text = "LV %d  •  %s" % [PlayerData.level(), UIKit.RANKS[rank]["text"]]
	rank_label.add_theme_color_override("font_color", UIKit.RANKS[rank]["color"])
	_count($Currencies/Coins/Row/Value as Label, _shown_coins, PlayerData.coins)
	# SGA (wallet) + coins earned by racing (the old "gems" pill)
	($Currencies/Coins/Row/Icon as TextureRect).texture = UIKit.tex("ico_sga")
	($Currencies/Gems/Row/Icon as TextureRect).texture = UIKit.tex("ico_coin")
	$Currencies/Gems.visible = true
	_count($Currencies/Gems/Row/Value as Label, _shown_gems, PlayerData.race_coins)
	_shown_coins = PlayerData.coins
	_shown_gems = PlayerData.race_coins
	# notification badges
	UIKit.set_badge(%WalletButton, PlayerData.sga_pending if PlayerData.wallet_connected else 0,
		"!" if PlayerData.sga_pending > 0 else "")
	UIKit.set_badge(%GarageButton, PlayerData.unseen_items(), "NEW")
	UIKit.set_badge(%ProfileButton, PlayerData.unseen_achievements())

func _count(l: Label, from: int, to: int) -> void:
	if from < 0:
		l.text = UIKit.fmt(to)
	else:
		UIKit.count_to(l, from, to)

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	# Breathing glow on PLAY so the main action always reads first.
	var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
	%PlayButton.self_modulate = Color(1.0 + 0.18 * k, 1.0 + 0.14 * k, 1.0 + 0.05 * k)

func _on_wallet_state(_d: Dictionary) -> void:
	on_enter()
