extends MenuScreen

## Profile: racer card (level, XP, rank, loadout), career stats from real
## races, and achievements. All local - updated by RaceManager after each race.

func _setup() -> void:
	%GarageButton.pressed.connect(navigate.emit.bind("garage"))
	%RenameButton.pressed.connect(navigate.emit.bind("settings"))

func on_enter() -> void:
	super.on_enter()
	_fill()
	PlayerData.mark_achievements_seen()

func _fill() -> void:
	var pts := PlayerData.career_points()
	var rank := PlayerData.rank_for_points(pts)
	%ProfileName.text = PlayerData.player_name
	%RankIcon.texture = UIKit.tex("rank_" + rank)
	%RankLabel.text = UIKit.RANKS[rank]["text"] + "  •  " + UIKit.fmt(pts) + " PTS"
	%RankLabel.add_theme_color_override("font_color", UIKit.RANKS[rank]["color"])
	var lv := PlayerData.level()
	var prog := PlayerData.level_progress()
	%LevelValue.text = "LV %d" % lv
	UIKit.clear(%XpBar)
	var filled := int(floor(10.0 * prog.x / maxf(1.0, prog.y)))
	%XpBar.add_child(UIKit.segments(filled, 10, Vector2(30, 22), UIKit.CYAN))
	%XpText.text = "%s / %s XP TO LV %d" % [UIKit.fmt(prog.x), UIKit.fmt(prog.y), lv + 1]

	# loadout
	var lo := PlayerData.equipped
	var kart := PlayerData.kart_info(str(lo.get("kart", "red_fury")))
	var skin := PlayerData.item(str(lo.get("skin", "")))
	%LoadoutArt.texture = UIKit.tex(PlayerData.loadout_art(lo))
	UIKit.clear(%List)
	_loadout_line("ico_kart", kart["name"])
	_loadout_line("ico_palette", skin.get("name", "STOCK PAINT"))
	_loadout_line("ico_rainbow", PlayerData.item(str(lo.get("trail", ""))).get("name", "NO TRAIL"))
	_loadout_line("ico_glow", PlayerData.item(str(lo.get("glow", ""))).get("name", "NO GLOW"))
	_loadout_line("ico_horn", PlayerData.item(str(lo.get("horn", "horn_classic"))).get("name", "CLASSIC"))

	# stats
	var s := PlayerData.stats
	var races := int(s["races"])
	var best_map: Dictionary = s["best"]
	var best_t := INF
	for k in best_map:
		best_t = minf(best_t, float(best_map[k]))
	var tiles := [
		["ico_flag", UIKit.fmt(races), "RACES"],
		["ico_trophy", UIKit.fmt(int(s["wins"])), "WINS"],
		["ico_medal", UIKit.fmt(int(s["podiums"])), "PODIUMS"],
		["ico_chart", "%d%%" % (int(round(100.0 * int(s["wins"]) / races)) if races > 0 else 0), "WIN RATE"],
		["ico_crown_gold", str(int(s["best_streak"])), "BEST STREAK"],
		["ico_coin", UIKit.fmt(int(s["coins"])), "PICKUPS GRABBED"],
		["ico_clock", "--:--.--" if best_t == INF else "%d:%05.2f" % [int(best_t / 60.0), fmod(best_t, 60.0)], "BEST RACE"],
		["ico_star", UIKit.fmt(PlayerData.xp()), "TOTAL XP"],
	]
	UIKit.clear(%StatsGrid)
	for i in tiles.size():
		var t := _stat_tile(tiles[i][0], tiles[i][1], tiles[i][2])
		%StatsGrid.add_child(t)
		UIKit.pop_in(t, i * 0.04)

	# achievements
	UIKit.clear(%AchGrid)
	var n := 0
	for a in PlayerData.ACHIEVEMENTS:
		var on := PlayerData.achievement_unlocked(a["id"])
		var fresh := on and not PlayerData.seen_achievements.has(a["id"])
		var tile := _ach_tile(a, on, fresh)
		%AchGrid.add_child(tile)
		UIKit.pop_in(tile, n * 0.04)
		n += 1
	%AchCount.text = "%d / %d" % [PlayerData.achievements_unlocked(), PlayerData.ACHIEVEMENTS.size()]

func _loadout_line(ic: String, text: String) -> void:
	var r := UIKit.hbox(10)
	r.add_child(UIKit.icon(ic, 34))
	var l := UIKit.label(text, 22)
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	%List.add_child(r)

func _stat_tile(ic: String, value: String, title: String) -> PanelContainer:
	var p := UIKit.panel(&"Row")
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	var top := UIKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	top.add_child(UIKit.icon(ic, 40))
	top.add_child(UIKit.label(value, 38))
	col.add_child(top)
	col.add_child(UIKit.label(title, 18, &"CyanLabel", HORIZONTAL_ALIGNMENT_CENTER))
	p.add_child(col)
	return p

func _ach_tile(a: Dictionary, on: bool, fresh: bool) -> PanelContainer:
	var p := UIKit.panel(&"RowGold" if on else &"Row")
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var r := UIKit.hbox(12)
	var ic := UIKit.icon(a["icon"] if on else "ico_lock", 52)
	r.add_child(ic)
	var col := UIKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UIKit.hbox(8)
	head.add_child(UIKit.label(a["name"], 22, &"GoldLabel" if on else &""))
	if fresh:
		head.add_child(UIKit.colored("NEW!", 18, UIKit.GREEN))
	col.add_child(head)
	var d := UIKit.body(a["desc"], 16)
	if not on:
		d.add_theme_color_override("font_color", UIKit.DIM)
	col.add_child(d)
	r.add_child(col)
	p.add_child(r)
	if fresh:
		var tw := p.create_tween().set_loops(3)
		tw.tween_property(p, "modulate", Color(1.4, 1.3, 0.8), 0.25)
		tw.tween_property(p, "modulate", Color.WHITE, 0.25)
	return p
