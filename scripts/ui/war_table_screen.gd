class_name WarTableScreen
extends HBoxContainer
## The war table: pick a region and a place on the map, see how hard it looks, put a warband together,
## send it. Reports of finished raids are one click away, and so are waystone expeditions.

const MAX_WARBAND := 6
const OUTCOME_COLORS := {"victory": Tiles.GOOD, "retreat": Tiles.WARN, "defeat": Tiles.BAD}
const OUTCOME_WORDS := {"victory": "Victory", "retreat": "Pulled back", "defeat": "Defeat"}

var selected := "millbrook"
var _view := "place"
var _chosen := {} ## fighter id -> "front" or "back"
## False until the player changes the pick. Until then the pick follows who is ready and their roles.
var _manual := false
var _open_report := 0
var _waystone := ""

var _map: WorldMap
var _place_tab: Button
var _reports_tab: Button
var _expeditions_tab: Button
var _region_buttons := {}
var _body: VBoxContainer
## Under the scroll, always visible: the odds, the trip and Send.
var _footer: VBoxContainer
var _scout_label: Label
## The Send button and the report cards, for the guide's beacon.
var _send_button: Button
var _unread_card: Control


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	left.add_theme_constant_override("separation", 6)
	add_child(left)
	var regions := HBoxContainer.new()
	regions.add_theme_constant_override("separation", 4)
	left.add_child(regions)
	var region_group := ButtonGroup.new()
	for region in WorldRules.REGION_ORDER:
		var b := UiKit.toggle(WorldRules.REGIONS[region].name, region_group, func() -> void:
			_map.show_region(region)
			refresh())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		regions.add_child(b)
		_region_buttons[region] = b
	_region_buttons.borderlands.button_pressed = true
	_map = WorldMap.new()
	_map.selected = selected
	_map.size_flags_vertical = SIZE_EXPAND_FILL
	_map.location_clicked.connect(select_location)
	left.add_child(_map)

	var panel := UiKit.panel(Tiles.PANEL, 14)
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(500, 0)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	var group := ButtonGroup.new()
	_place_tab = UiKit.toggle("Place", group, func() -> void:
		_view = "place"
		refresh())
	tabs.add_child(_place_tab)
	_reports_tab = UiKit.toggle("Reports", group, func() -> void:
		_view = "reports"
		_open_report = 0
		refresh())
	tabs.add_child(_reports_tab)
	_expeditions_tab = UiKit.toggle("Expeditions", group, show_expeditions)
	_expeditions_tab.tooltip_text = "Send a warband through a PoE2 waystone from the stash: one trip to far lands."
	tabs.add_child(_expeditions_tab)
	_place_tab.button_pressed = true

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 12)
	scroll.add_child(margin)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	margin.add_child(_body)
	_footer = VBoxContainer.new()
	_footer.add_theme_constant_override("separation", 6)
	column.add_child(_footer)

	var ticker := Timer.new()
	ticker.wait_time = 1.0
	ticker.autostart = true
	ticker.timeout.connect(_tick)
	add_child(ticker)

	Stronghold.changed.connect(refresh)
	Stronghold.run_finished.connect(func(_report: Dictionary) -> void:
		_open_report = 0
		refresh())
	refresh()


## Where the guide's beacon goes here: Send for the first raid (Millbrook on the map until it is picked),
## the first unread report, or the Reports tab.
func guide_rect(step_id: String) -> Rect2:
	match step_id:
		"raid":
			if _view == "place" and selected == "millbrook" and _send_button != null and is_instance_valid(_send_button):
				return _send_button.get_global_rect()
			return _map.place_rect("millbrook")
		"report":
			if _view == "reports" and _unread_card != null and is_instance_valid(_unread_card):
				return _unread_card.get_global_rect()
			if _view != "reports":
				return _reports_tab.get_global_rect()
	return Rect2()


func show_reports() -> void:
	_view = "reports"
	_open_report = 0
	refresh()


func show_expeditions() -> void:
	_view = "expeditions"
	refresh()


func select_location(location_id: String) -> void:
	if location_id != selected:
		_chosen.clear()
		_manual = false
	selected = location_id
	_view = "place"
	_map.show_region(WorldRules.region_of(location_id))
	refresh()


func refresh() -> void:
	_map.selected = selected
	_map.queue_redraw()
	_place_tab.set_pressed_no_signal(_view == "place")
	_reports_tab.set_pressed_no_signal(_view == "reports")
	_expeditions_tab.set_pressed_no_signal(_view == "expeditions")
	var unread: int = Stronghold.state.reports.filter(func(r: Dictionary) -> bool: return not r.read).size()
	_reports_tab.text = "Reports (%d new)" % unread if unread > 0 else "Reports"
	var stones := _waystones().size()
	_expeditions_tab.text = "Expeditions (%d)" % stones if stones > 0 else "Expeditions"
	for region in _region_buttons:
		var b: Button = _region_buttons[region]
		b.set_pressed_no_signal(region == _map.region)
		var open := Stronghold.region_open(region)
		b.text = WorldRules.REGIONS[region].name
		# A padlock while it is closed, your flag once its castle is taken.
		var castle: String = WorldRules.CASTLES[WorldRules.REGION_ORDER.find(region)]
		b.icon = Tiles.texture(Tiles.LOCKED) if not open else (Tiles.texture(Tiles.WON) if int(Stronghold.state.world[castle].beaten) > 0 else null)
		b.add_theme_constant_override("icon_max_width", 16)
		b.tooltip_text = WorldRules.REGIONS[region].text + ("" if open else "\nLocked: " + Stronghold.region_locked_reason(region))
	UiKit.clear(_body)
	UiKit.clear(_footer)
	_scout_label = null
	_send_button = null
	_unread_card = null
	if _view == "reports":
		_build_reports()
	elif _view == "expeditions":
		_build_expeditions()
	elif WorldRules.region_of(selected) != _map.region:
		_build_region()
	else:
		_build_place()


func _tick() -> void:
	if _scout_label != null and is_instance_valid(_scout_label) and selected != "":
		var until: float = Stronghold.state.world[selected].scouting_until
		if until > 0.0:
			_scout_label.text = UiKit.duration(until - Stronghold.state.clock)
			_scout_label.tooltip_text = "Scouts are out, back in %s." % UiKit.duration(until - Stronghold.state.clock)


# --- Place ----------------------------------------------------------------------

func _build_place() -> void:
	var loc: Dictionary = WorldRules.LOCATIONS[selected]
	var place: Dictionary = Stronghold.state.world[selected]
	var open := Stronghold.location_open(selected)

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_body.add_child(title)
	title.add_child(Tiles.icon_rect(WorldRules.KIND_ICONS[loc.kind], 40))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(titles)
	titles.add_child(UiKit.label(loc.name, UiKit.TITLE))
	var sub := "Tier %d %s" % [loc.tier, loc.kind]
	if place.beaten > 0:
		sub += ", taken %s" % UiKit.plural(place.beaten, "time")
	titles.add_child(UiKit.label(sub, UiKit.SMALL, Tiles.TEXT_DIM))
	if open:
		var diff := Stronghold.difficulty(selected)
		var danger := HBoxContainer.new()
		danger.add_theme_constant_override("separation", 6)
		danger.add_child(UiKit.danger_skulls(diff.word, 20))
		danger.add_child(UiKit.label(diff.word, UiKit.LARGE, UiKit.tone_color(diff.tone)))
		UiKit.tip(danger, "%s for your strongest warband. %s" % [diff.word, UiKit.TIPS.difficulty])
		title.add_child(danger)
	var text := UiKit.label(loc.text, UiKit.BODY)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(text)

	if not open:
		var why := UiKit.label("Locked. " + Stronghold.locked_reason(selected), UiKit.BODY, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(why)
		return

	# Loot: the sack with how much is left (a bar that refills), then what a win brings.
	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 10)
	_body.add_child(loot_row)
	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.add_child(UiKit.icon(Tiles.LOOT, 18))
	var fill := UiKit.bar(float(place.plunder), Tiles.GOLD, 36.0, 4.0)
	fill.size_flags_vertical = SIZE_SHRINK_CENTER
	left.add_child(fill)
	UiKit.tip(left, "Loot left: %d%%. %s" % [roundi(place.plunder * 100.0), UiKit.TIPS.loot_left])
	loot_row.add_child(left)
	for key in loc.loot:
		loot_row.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS[key], "~%d" % roundi(loc.loot[key] * place.plunder), Tiles.TEXT, 18,
			UiKit.BODY, key.capitalize()))
	if loc.captive > 0.0:
		loot_row.add_child(UiKit.icon(Tiles.PERSON, 18, "A win can bring back a captive.", Tiles.TEXT_DIM))

	if place.scouted:
		_build_enemy_info(selected)
	else:
		# Not scouted: three grey figures with a "?", and the Scout button with its price and time.
		var scout_row := HBoxContainer.new()
		scout_row.add_theme_constant_override("separation", 4)
		_body.add_child(scout_row)
		for i in 3:
			var who := UiKit.icon(Tiles.PERSON, 30, "", Color(0.6, 0.55, 0.58))
			scout_row.add_child(who)
		scout_row.add_child(UiKit.icon(Tiles.UNKNOWN, 20, "", Tiles.TEXT_DIM))
		UiKit.tip(scout_row, "Not scouted. Scouts show the enemies, their damage types and your exact win chance.")
		var gap := Control.new()
		gap.size_flags_horizontal = SIZE_EXPAND_FILL
		scout_row.add_child(gap)
		if place.scouting_until > 0.0:
			_scout_label = UiKit.label("", UiKit.BODY, Tiles.GOLD)
			scout_row.add_child(UiKit.icon(Tiles.TIME, 18, "", Tiles.GOLD))
			scout_row.add_child(_scout_label)
			_tick()
		else:
			var scout := UiKit.rich_button([Vector2i(37, 11), "Scout", Tiles.COIN, str(Stronghold.scout_cost(selected)), Tiles.TIME,
				"%dm" % WorldRules.scout_minutes(selected)], func() -> void: Stronghold.scout(selected))
			scout.tooltip_text = "Send scouts: %d gold, back in %d minutes. They show the enemies and your exact win chance." % [
				Stronghold.scout_cost(selected), WorldRules.scout_minutes(selected)]
			scout.size_flags_vertical = SIZE_SHRINK_CENTER
			scout_row.add_child(scout)

	_build_warband(selected, place.scouted, "Send %%s to %s" % loc.name, func(members: Array) -> bool:
		return Stronghold.send_run(selected, members).get("ok", false))


func _build_enemy_info(location: Variant) -> void:
	var report := WorldRules.scout_report(location)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 12)
	_body.add_child(chips)
	for enemy_name in report.counts:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)
		var icon: Vector2i = Tiles.UNKNOWN
		for e in WorldRules.ENEMIES.values():
			if e.name == enemy_name:
				icon = e.icon
		chip.add_child(Tiles.icon_rect(icon, 28, Tiles.BAD.lightened(0.2)))
		chip.add_child(UiKit.label("x%d" % report.counts[enemy_name], UiKit.BODY))
		UiKit.tip(chip, "%dx %s" % [report.counts[enemy_name], enemy_name])
		chips.add_child(chip)

	# What they deal: one bar split by damage type, each part with its element and share.
	var damage := HBoxContainer.new()
	damage.add_theme_constant_override("separation", 8)
	_body.add_child(damage)
	damage.add_child(UiKit.icon(Tiles.FIGHT, 16, "What they deal, by damage type. Resistances to these help."))
	for kind in report.damage_shares:
		var part := HBoxContainer.new()
		part.add_theme_constant_override("separation", 3)
		part.add_child(CompanyScreen._element_icon(kind, 16))
		part.add_child(UiKit.label("%d%%" % roundi(report.damage_shares[kind] * 100.0), UiKit.BODY, Tiles.DAMAGE_COLORS[kind]))
		UiKit.tip(part, "%s: %d%% of their damage" % [kind.capitalize(), roundi(report.damage_shares[kind] * 100.0)])
		damage.add_child(part)
	var defence := HBoxContainer.new()
	defence.add_theme_constant_override("separation", 12)
	_body.add_child(defence)
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.armour, UiKit.short(report.armour), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their armour"))
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.evasion, UiKit.short(report.evasion), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their evasion",
		Tiles.STAT_TINTS.evasion))
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.life, UiKit.short(report.total_life), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their life in total"))


## The warband picker, the odds, and the send button. send_text has a %s for "3 fighters".
## send_call takes the members and returns true when they left.
func _build_warband(location: Variant, scouted: bool, send_text: String, send_call: Callable) -> void:
	_body.add_child(UiKit.heading("Warband (up to %d)" % MAX_WARBAND))
	for fighter_id in _chosen.keys():
		if not Stronghold.is_available(fighter_id):
			_chosen.erase(fighter_id)
	# Until the player changes it, the pick is everyone who is ready, strongest first,
	# front or back by their weapon, so sending is one click.
	if not _manual:
		_chosen.clear()
		var ready := Stronghold.ready_fighters()
		ready.sort_custom(func(a: String, b: String) -> bool: return Stronghold.stats_of(a).power > Stronghold.stats_of(b).power)
		for fighter_id in ready.slice(0, MAX_WARBAND):
			_chosen[fighter_id] = "back" if Stronghold.stats_of(fighter_id).role != "melee" else "front"
	for f in Stronghold.state.fighters.values():
		_body.add_child(_warband_row(f))

	var members := _members()
	if members.is_empty():
		var hint := "Tick the fighters to send." if not Stronghold.ready_fighters().is_empty() \
			else "Nobody is ready. Fighters come back from raids and heal over time."
		_body.add_child(UiKit.label(hint, UiKit.BODY, Tiles.TEXT_DIM))
		return
	var band := Stronghold.warband(members, location)
	var move := 0.0
	for m in band:
		move += m.stats.move_speed
	var minutes := WorldRules.run_minutes(location, move / band.size())
	var food := WorldRules.provisions_needed(location, members.size())
	var enough_food: bool = int(Stronghold.state.resources.provisions) >= food

	# The send bar: the odds as ten pips and a number (or skulls and "?" before scouting), the time out, the
	# food it packs, and Send in the color of the risk.
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	_footer.add_child(info)
	var chance := 0.0
	if scouted:
		chance = Combat.win_chance(band, WorldRules.enemy_group(location))
		var color := Tiles.GOOD if chance >= 0.75 else (Tiles.WARN if chance >= 0.4 else Tiles.BAD)
		var odds := HBoxContainer.new()
		odds.add_theme_constant_override("separation", 6)
		odds.add_child(UiKit.icon(Tiles.DICE, 22))
		var pips := UiKit.pips(roundi(chance * 10.0), 10, color, -1, 11.0)
		pips.size_flags_vertical = SIZE_SHRINK_CENTER
		odds.add_child(pips)
		odds.add_child(UiKit.label("%d%%" % roundi(chance * 100.0), UiKit.LARGE, color))
		UiKit.tip(odds, "Win chance for this warband: %d%% (scouted)." % roundi(chance * 100.0))
		info.add_child(odds)
	else:
		var diff := Stronghold.difficulty(location, members)
		chance = diff.chance
		var guess := HBoxContainer.new()
		guess.add_theme_constant_override("separation", 6)
		guess.add_child(UiKit.danger_skulls(diff.word, 20))
		guess.add_child(UiKit.label(diff.word, UiKit.LARGE, UiKit.tone_color(diff.tone)))
		guess.add_child(UiKit.icon(Tiles.UNKNOWN, 18, "", Tiles.TEXT_DIM))
		UiKit.tip(guess, "A guess for this warband: %s. Scout the place for the exact win chance." % diff.word.to_lower())
		info.add_child(guess)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	info.add_child(spacer)
	info.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(minutes * 60.0), Tiles.TEXT, 18, UiKit.BODY,
		"Back in %s." % UiKit.duration(minutes * 60.0), Tiles.GOLD))
	var food_box := UiKit.icon_text(Tiles.PROVISIONS, str(food), Tiles.TEXT if enough_food else Tiles.BAD, 18, UiKit.BODY,
		UiKit.TIPS.provisions + "\nThis trip packs %d. You have %d." % [food, int(Stronghold.state.resources.provisions)])
	info.add_child(food_box)
	if not enough_food:
		var buy := UiKit.quiet("+10", func() -> void: Stronghold.buy_provisions(10))
		buy.tooltip_text = "Buy 10 provisions for %d gold at the tavern kitchen." % (10 * Stronghold.PROVISION_PRICE)
		info.add_child(buy)
	var incoming: Dictionary = Stronghold.state.raid.incoming
	if not incoming.is_empty():
		var left: float = float(incoming.arrive) - Stronghold.state.clock
		if minutes * 60.0 > left:
			# Only worth a warning when the walls would hold with them home, but not without them.
			var ids: Array = members.map(func(m: Dictionary) -> String: return m.id)
			var without := Stronghold.hold_chance(ids)
			if without < RaidRules.HOLD_ENOUGH:
				_footer.add_child(_late_warning(left, minutes * 60.0, without))
	var full: bool = Stronghold.state.runs.size() >= StrongholdRules.warbands(Stronghold.state)
	var where: String = WorldRules.place(location).get("name", "there")
	var send := UiKit.risk_button(send_text % UiKit.plural(members.size(), "fighter"), chance, func() -> void:
		if send_call.call(_members()):
			_chosen.clear()
			_manual = false
			refresh(), [Tiles.WARBAND, "Send %d" % members.size()])
	send.custom_minimum_size = Vector2(0, 42)
	_send_button = send
	var reason := send.tooltip_text
	send.tooltip_text = (send_text % UiKit.plural(members.size(), "fighter")) + ("\n" + reason if reason != "" else "")
	send.disabled = not enough_food or full
	if not enough_food:
		send.tooltip_text = "Not enough provisions. Buy more at the tavern kitchen."
	if full:
		var cap := StrongholdRules.warbands(Stronghold.state)
		send.tooltip_text = "The war table runs %d warbands at once. Wait for one to come back, or upgrade it." % cap
		var first_back := INF
		for run in Stronghold.state.runs.values():
			first_back = minf(first_back, float(run.end) - Stronghold.state.clock)
		var busy := HBoxContainer.new()
		busy.add_theme_constant_override("separation", 6)
		busy.add_child(UiKit.pips(cap, cap, Tiles.GOLD, -1, 10.0))
		busy.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(first_back), Tiles.WARN, 16, UiKit.SMALL, "", Tiles.WARN))
		UiKit.tip(busy, send.tooltip_text)
		_footer.add_child(busy)
	_footer.add_child(send)


func _warband_row(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var available := Stronghold.is_available(f.id)
	var stats := Stronghold.stats_of(f.id)
	var check := CheckBox.new()
	check.focus_mode = FOCUS_NONE
	check.disabled = not available
	check.button_pressed = _chosen.has(f.id)
	check.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	check.toggled.connect(func(on: bool) -> void:
		_manual = true
		if on and _chosen.size() < MAX_WARBAND:
			_chosen[f.id] = "back" if stats.role != "melee" else "front"
		else:
			_chosen.erase(f.id)
		refresh())
	row.add_child(check)
	row.add_child(UiKit.portrait(f, 30, false, CompanyScreen.status_text(f)))
	row.add_child(UiKit.icon(Tiles.ROLE_ICONS[stats.role], 18, "", Color(1, 1, 1, 0.8)))
	var name_label := UiKit.short_label(f.name.split(" ")[0], UiKit.BODY, Tiles.TEXT if available else Tiles.TEXT_DIM)
	row.add_child(name_label)
	if not available:
		var away: bool = f.status == "run"
		var seconds: float = float(Stronghold.state.runs.get(f.run, {}).get("end", 0.0)) - Stronghold.state.clock if away else Stronghold.heal_seconds(f)
		if seconds > 0.0:
			row.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(seconds), Tiles.GOLD if away else Tiles.BAD, 14, UiKit.SMALL,
				CompanyScreen.status_text(f), Tiles.GOLD if away else Tiles.BAD))
		return row
	row.add_child(UiKit.power(stats.power, UiKit.SMALL))
	if _chosen.has(f.id):
		var group := ButtonGroup.new()
		for line in ["front", "back"]:
			var b := UiKit.toggle(line.capitalize(), group, func() -> void:
				_manual = true
				_chosen[f.id] = line
				refresh())
			b.button_pressed = _chosen[f.id] == line
			b.tooltip_text = UiKit.TIPS[line]
			b.add_theme_font_size_override("font_size", UiKit.SMALL)
			b.custom_minimum_size = Vector2(58, 0)
			row.add_child(b)
	return row


func _members() -> Array:
	var out: Array = []
	for fighter_id in _chosen:
		out.append({"id": fighter_id, "row": _chosen[fighter_id]})
	return out


# --- Regions and expeditions -------------------------------------------------------

## Shown when the map shows another region than the selected place: what the region is, open or not.
func _build_region() -> void:
	var region := _map.region
	var r: Dictionary = WorldRules.REGIONS[region]
	_body.add_child(UiKit.label(r.name, UiKit.TITLE))
	var text := UiKit.label(r.text, UiKit.BODY)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(text)
	if not Stronghold.region_open(region):
		var why := UiKit.label(Stronghold.region_locked_reason(region), UiKit.BODY, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(why)
		return
	_body.add_child(UiKit.label("Pick a place on the map.", UiKit.BODY, Tiles.GOLD))


func _waystones() -> Array:
	return Stronghold.state.armory.values().filter(func(i: Dictionary) -> bool: return WorldRules.is_waystone(i))


func _build_expeditions() -> void:
	var stones := _waystones()
	var intro := UiKit.label("One trip through a PoE2 waystone. The waystone is used up.", UiKit.SMALL, Tiles.TEXT_DIM)
	UiKit.tip(intro, UiKit.TIPS.expedition)
	_body.add_child(intro)
	if StrongholdRules.level(Stronghold.state, "war_table") < Stronghold.EXPEDITION_WAR_TABLE:
		_body.add_child(UiKit.label("Expeditions open with the war table at level %d." % Stronghold.EXPEDITION_WAR_TABLE, UiKit.BODY, Tiles.WARN))
		return
	if stones.is_empty():
		var none := UiKit.label("No waystones yet. They drop in PoE2 maps: Ctrl+B one to bring it here.", UiKit.BODY, Tiles.TEXT_DIM)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(none)
		return
	if _waystone == "" or not Stronghold.state.armory.has(_waystone):
		_waystone = stones[0].id
	var list := HFlowContainer.new()
	list.add_theme_constant_override("h_separation", 6)
	list.add_theme_constant_override("v_separation", 6)
	_body.add_child(list)
	var group := ButtonGroup.new()
	for stone in stones:
		var b := UiKit.toggle("%s (tier %d)" % [stone.name, int(stone.get("tier", 0))], group, func() -> void:
			_waystone = stone.id
			_chosen.clear()
			_manual = false
			refresh())
		b.button_pressed = stone.id == _waystone
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		list.add_child(b)

	var stone: Dictionary = Stronghold.state.armory[_waystone]
	var trip := WorldRules.expedition(stone)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_body.add_child(title)
	title.add_child(Tiles.icon_rect(WorldRules.KIND_ICONS.expedition, 40))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(titles)
	titles.add_child(UiKit.short_label(trip.name, UiKit.LARGE))
	titles.add_child(UiKit.label("Expedition tier %d, from a tier %d waystone" % [trip.tier, int(stone.get("tier", 0))], UiKit.SMALL, Tiles.TEXT_DIM))
	var diff := Stronghold.difficulty(trip)
	title.add_child(UiKit.label(diff.word, UiKit.LARGE, UiKit.tone_color(diff.tone)))

	# What the mods do, in one line; the mod texts are in the tooltip. Then the warband and Send, so the
	# main action is visible without scrolling. Enemy details come last.
	var effects := PackedStringArray()
	var details := PackedStringArray()
	for line in trip.lines:
		details.append("%s\n  %s" % [line.text, line.effect])
	for entry in WorldRules.expedition_effects(trip):
		effects.append(entry.text)
	var summary := UiKit.label("The waystone: " + (", ".join(effects) if not effects.is_empty() else "no mods that change the trip") + ".",
		UiKit.BODY, Tiles.TEXT)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiKit.tip(summary, "\n".join(details) if not details.is_empty() else "No mods.")
	_body.add_child(summary)
	var loot_row := HFlowContainer.new()
	loot_row.add_theme_constant_override("h_separation", 6)
	_body.add_child(loot_row)
	loot_row.add_child(UiKit.label("Loot:", UiKit.SMALL, Tiles.TEXT_DIM))
	for key in trip.loot:
		loot_row.add_child(UiKit.tip(Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 18), key.capitalize()))
		loot_row.add_child(UiKit.label("~%d" % trip.loot[key], UiKit.BODY))
	var stone_id := _waystone
	_build_warband(trip, true, "Send %s through the waystone", func(members: Array) -> bool:
		return Stronghold.send_expedition(stone_id, members).get("ok", false))
	_body.add_child(UiKit.heading("Enemies"))
	_build_enemy_info(trip)


# --- Reports ----------------------------------------------------------------------


func _build_reports() -> void:
	var reports: Array = Stronghold.state.reports
	if reports.is_empty():
		_body.add_child(UiKit.label("No raids yet. Pick a place on the map and send a warband.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	for i in reports.size():
		var card := _report_card(reports[i], i == _open_report, i)
		_body.add_child(card)
		if _unread_card == null and not reports[i].read:
			_unread_card = card
	Stronghold.mark_reports_read.call_deferred()


## A report as a picture: the outcome flag (or the walls' shield for a defense) and word, the place, the loot.
## Opened: the enemies (greyed when beaten), your fighters as faces with their badges and two bars (damage dealt
## in gold, taken in red), what hit them by damage type, and at most two advice chips. The sentences are the
## tooltip. Old reports without these numbers keep their sentences.
func _report_card(report: Dictionary, open: bool, index: int) -> Control:
	var card := UiKit.panel(Tiles.PANEL_LIGHT if open else Tiles.PANEL, 10)
	if not report.read:
		var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
		style.border_color = Tiles.GOLD
		style.border_width_left = 3
		card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.tooltip_text = "\n".join(PackedStringArray(report.notes))
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_open_report = index
			refresh())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	var defense: bool = report.get("kind", "") == "defense"
	var outcome_word: String = OUTCOME_WORDS[report.outcome]
	if defense:
		outcome_word = "Defended" if report.outcome == "victory" else "Overrun"
		head.add_child(Glyph.make("shield", Vector2(26, 26), {"state": "whole" if report.outcome == "victory" else "split"}))
	elif report.outcome == "victory":
		head.add_child(UiKit.icon(Tiles.WON, 26))
	elif report.outcome == "retreat":
		var pulled := HBoxContainer.new()
		pulled.add_theme_constant_override("separation", 0)
		pulled.add_child(UiKit.icon(Tiles.WON, 26, "", Color(1, 1, 1, 0.45)))
		pulled.add_child(UiKit.icon(Tiles.WORSE, 14, "", Tiles.WARN))
		head.add_child(pulled)
	else:
		head.add_child(UiKit.icon(Tiles.LOST, 26))
	head.add_child(UiKit.label(outcome_word, UiKit.LARGE, OUTCOME_COLORS[report.outcome]))
	var where := UiKit.short_label(report.location_name, UiKit.LARGE)
	head.add_child(where)
	head.add_child(UiKit.label(UiKit.duration(Stronghold.state.clock - float(report.at)), UiKit.SMALL, Tiles.TEXT_DIM))

	var loot := HBoxContainer.new()
	loot.add_theme_constant_override("separation", 10)
	column.add_child(loot)
	if report.loot.is_empty() and report.get("lost", {}).is_empty():
		loot.add_child(UiKit.icon(Tiles.LOOT, 20, "No loot.", Color(0.5, 0.5, 0.5, 0.7)))
	for key in report.get("lost", {}):
		loot.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), "-%d" % report.lost[key], Tiles.BAD, 18,
			UiKit.BODY, key.capitalize()))
	for key in report.loot:
		loot.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), "+%d" % report.loot[key],
			Tiles.GOLD if key == "gold" else Tiles.TEXT, 18, UiKit.BODY, key.capitalize()))
	if not open:
		return card

	if not report.has("enemies"):
		# A report from before the pictures: its sentences.
		for note in report.notes:
			var l := UiKit.label(note, UiKit.BODY)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(l)
	else:
		_report_picture(report, column)

	if defense:
		return card
	var again: Array = report.members.filter(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
	if again.size() == report.members.size() and Stronghold.location_open(report.location):
		# Green only when sending them again looks safe.
		var chance: float = Stronghold.difficulty(report.location, report.members).chance
		if Stronghold.state.world.get(report.location, {}).get("scouted", false):
			chance = Combat.win_chance(Stronghold.warband(report.members, report.location), WorldRules.enemy_group(report.location))
		var again_button := UiKit.risk_button("Send them again", chance, func() -> void:
			Stronghold.send_run(report.location, report.members))
		again_button.size_flags_horizontal = SIZE_SHRINK_END
		column.add_child(again_button)
	elif not again.is_empty():
		column.add_child(UiKit.label("Some of them are wounded or away. Pick a new warband on the Place tab.", UiKit.SMALL, Tiles.TEXT_DIM))
	return card


func _report_picture(report: Dictionary, column: VBoxContainer) -> void:
	# The enemies, the beaten ones grey with a cross.
	var enemies := HFlowContainer.new()
	enemies.add_theme_constant_override("h_separation", 2)
	column.add_child(enemies)
	var killed := int(report.get("killed", 0))
	for i in report.enemies.size():
		var pair: Array = report.enemies[i]
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(26, 26)
		var face := Tiles.icon_rect(Vector2i(int(pair[0]), int(pair[1])), 26, Color(0.45, 0.45, 0.45, 0.6) if i < killed else Tiles.BAD)
		face.size = Vector2(26, 26)
		holder.add_child(face)
		if i < killed:
			var cross := Tiles.icon_rect(Tiles.CLOSE, 14, Color(Tiles.TEXT, 0.8))
			cross.position = Vector2(14, 14)
			cross.size = Vector2(14, 14)
			holder.add_child(cross)
		enemies.add_child(holder)
	UiKit.tip(enemies, "%d of %d enemies beaten." % [killed, report.enemies.size()])

	# Your fighters: face with badges, first name, dealt (gold) and taken (red) as bars.
	var most := 1.0
	for line in report.fighters:
		most = maxf(most, maxf(float(line.dealt), float(line.taken)))
	var faces := HFlowContainer.new()
	faces.add_theme_constant_override("h_separation", 12)
	faces.add_theme_constant_override("v_separation", 6)
	column.add_child(faces)
	for line in report.fighters:
		var f: Dictionary = Stronghold.state.fighters.get(line.id, {"name": line.name, "background": "captive", "level": line.level})
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 2)
		box.add_child(top)
		var face := UiKit.portrait(f, 36, true)
		face.mouse_filter = MOUSE_FILTER_IGNORE
		top.add_child(face)
		var marks := VBoxContainer.new()
		marks.add_theme_constant_override("separation", 0)
		top.add_child(marks)
		if int(line.levels) > 0:
			marks.add_child(UiKit.icon(Tiles.LEVEL_UP, 16))
		if str(line.wound) != "":
			marks.add_child(UiKit.icon(Tiles.WOUNDED, 16))
		box.add_child(UiKit.label(str(line.name).split(" ")[0], UiKit.SMALL))
		box.add_child(UiKit.bar(float(line.dealt) / most, Tiles.GOLD, 54.0, 3.0))
		box.add_child(UiKit.bar(float(line.taken) / most, Tiles.BAD, 54.0, 3.0))
		var tip := "%s: dealt %s, took %s, +%d XP" % [line.name, UiKit.short(line.dealt), UiKit.short(line.taken), line.xp]
		if int(line.levels) > 0:
			tip += ", now level %d" % line.level
		if str(line.wound) != "":
			tip += ", %s" % str(line.wound).to_lower()
		box.tooltip_text = tip
		box.mouse_filter = MOUSE_FILTER_PASS
		UiKit._ignore_mouse(top)
		faces.add_child(box)

	# What hit them, by damage type, with a "!" on a type their resist is too low for.
	var taken: Dictionary = report.get("taken_by_type", {})
	var total := 0.0
	for kind in taken:
		total += float(taken[kind])
	var weak := ""
	for advice in report.get("advice", []):
		if advice.kind == "resist":
			weak = advice.element
	if total > 0.0:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		column.add_child(row)
		row.add_child(UiKit.icon(Tiles.WOUNDED, 16, "Damage your fighters took, by type."))
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 1)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 8)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(bar)
		for kind in taken:
			var seg := ColorRect.new()
			seg.color = Tiles.DAMAGE_COLORS.get(kind, Tiles.TEXT)
			seg.size_flags_horizontal = SIZE_EXPAND_FILL
			seg.size_flags_stretch_ratio = maxf(float(taken[kind]) / total, 0.02)
			seg.tooltip_text = "%s: %d%%" % [str(kind).capitalize(), roundi(float(taken[kind]) / total * 100.0)]
			bar.add_child(seg)
		if weak != "":
			row.add_child(CompanyScreen._element_icon(weak, 16))
			row.add_child(UiKit.label("!", UiKit.LARGE, Tiles.WARN))

	# At most two advice chips, each an icon and a number.
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	column.add_child(chips)
	for advice in report.get("advice", []).slice(0, 2):
		var chip: Control
		match str(advice.kind):
			"miss":
				chip = UiKit.icon_text(Tiles.CLOSE, "%d%%" % int(advice.value), Tiles.WARN, 16, UiKit.SMALL,
					"Your attacks missed %d%% of the time against their evasion. More accuracy or spells help." % int(advice.value))
			"armour":
				chip = UiKit.icon_text(Tiles.STAT_ICONS.armour, "%d%%" % int(advice.value), Tiles.WARN, 16, UiKit.SMALL,
					"Their armour stopped %d%% of your physical damage. Elemental damage gets through." % int(advice.value))
			_:
				chip = HBoxContainer.new()
				chip.add_child(CompanyScreen._element_icon(str(advice.element), 16))
				chip.add_child(UiKit.label("%d%%" % int(advice.value), UiKit.SMALL, Tiles.WARN))
				UiKit.tip(chip, "Your %s resistance averages %d%%. Gear with %s resistance helps." % [advice.element, int(advice.value), advice.element])
		var pill := UiKit.panel(Color(Tiles.WARN, 0.12), 5)
		pill.add_child(chip)
		pill.tooltip_text = chip.tooltip_text
		chips.add_child(pill)


## Raiders reach the walls before this warband is back: a short track. The raiders' shield (split: the walls
## may fall without them) at the time they arrive, the warband after it. The sentence is the tooltip.
func _late_warning(raid_in: float, back_in: float, hold_without: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Glyph.make("shield", Vector2(18, 18), {"state": RaidRules.verdict(hold_without)[2]}))
	row.add_child(UiKit.label(UiKit.duration(raid_in), UiKit.SMALL, Tiles.WARN))
	var track := UiKit.bar(raid_in / maxf(back_in, 1.0), Tiles.WARN, 120.0, 3.0)
	track.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(track)
	row.add_child(UiKit.icon_text(Tiles.WARBAND, UiKit.duration(back_in), Tiles.GOLD, 16, UiKit.SMALL, "", Tiles.GOLD))
	UiKit.tip(row, "Raiders reach the walls in %s and this warband is back later. Without them the walls hold in only %d%% of fights." % [
		UiKit.duration(raid_in), roundi(hold_without * 100.0)])
	return row

