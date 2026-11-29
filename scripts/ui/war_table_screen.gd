class_name WarTableScreen
extends HBoxContainer
## The war table: pick a place on the map, see how hard it looks, put a warband together, send it.
## Reports of finished raids are one click away.

const MAX_WARBAND := 6
const OUTCOME_COLORS := {"victory": Tiles.GOOD, "retreat": Tiles.WARN, "defeat": Tiles.BAD}
const OUTCOME_WORDS := {"victory": "Victory", "retreat": "Pulled back", "defeat": "Defeat"}

var selected := "millbrook"
var _view := "place"
var _chosen := {} ## fighter id -> "front" or "back"
## False until the player changes the pick. Until then the pick follows who is ready and their roles.
var _manual := false
var _open_report := 0

var _map: WorldMap
var _place_tab: Button
var _reports_tab: Button
var _body: VBoxContainer
var _scout_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_map = WorldMap.new()
	_map.selected = selected
	_map.size_flags_horizontal = SIZE_EXPAND_FILL
	_map.size_flags_stretch_ratio = 1.15
	_map.location_clicked.connect(select_location)
	add_child(_map)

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


func show_reports() -> void:
	_view = "reports"
	_open_report = 0
	refresh()


func select_location(location_id: String) -> void:
	if location_id != selected:
		_chosen.clear()
		_manual = false
	selected = location_id
	_view = "place"
	refresh()


func refresh() -> void:
	_map.selected = selected
	_map.queue_redraw()
	_place_tab.set_pressed_no_signal(_view == "place")
	_reports_tab.set_pressed_no_signal(_view == "reports")
	var unread: int = Stronghold.state.reports.filter(func(r: Dictionary) -> bool: return not r.read).size()
	_reports_tab.text = "Reports (%d new)" % unread if unread > 0 else "Reports"
	UiKit.clear(_body)
	_scout_label = null
	if _view == "reports":
		_build_reports()
	else:
		_build_place()


func _tick() -> void:
	if _scout_label != null and selected != "":
		var until: float = Stronghold.state.world[selected].scouting_until
		if until > 0.0:
			_scout_label.text = "Scouts are out, back in %s." % UiKit.duration(until - Stronghold.state.clock)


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
		var word := UiKit.label(diff.word, UiKit.LARGE, UiKit.tone_color(diff.tone))
		UiKit.tip(word, "%s for your strongest warband. %s" % [diff.word, UiKit.TIPS.difficulty])
		title.add_child(word)
	var text := UiKit.label(loc.text, UiKit.BODY)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(text)

	if not open:
		_body.add_child(UiKit.label("Locked. Take %s first." % WorldRules.LOCATIONS[loc.requires].name, UiKit.BODY, Tiles.WARN))
		return

	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 6)
	_body.add_child(loot_row)
	loot_row.add_child(UiKit.tip(UiKit.label("Loot left %d%%:" % roundi(place.plunder * 100.0), UiKit.SMALL, Tiles.TEXT_DIM), UiKit.TIPS.loot_left))
	for key in loc.loot:
		loot_row.add_child(UiKit.tip(Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 18), key.capitalize()))
		loot_row.add_child(UiKit.label("~%d" % roundi(loc.loot[key] * place.plunder), UiKit.BODY))
	if loc.captive > 0.0:
		loot_row.add_child(Tiles.icon_rect(Tiles.PERSON, 18))
		loot_row.add_child(UiKit.label("captives", UiKit.SMALL, Tiles.TEXT_DIM))

	_body.add_child(UiKit.heading("Enemies"))
	if place.scouted:
		_build_enemy_info()
	elif place.scouting_until > 0.0:
		_scout_label = UiKit.label("", UiKit.BODY, Tiles.TEXT_DIM)
		_body.add_child(_scout_label)
		_tick()
	else:
		var scout_row := HBoxContainer.new()
		scout_row.add_theme_constant_override("separation", 8)
		_body.add_child(scout_row)
		var unknown := UiKit.label("Not scouted. Scouts show the enemies, their damage types and your exact win chance.", UiKit.SMALL, Tiles.TEXT_DIM)
		unknown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		unknown.size_flags_horizontal = SIZE_EXPAND_FILL
		scout_row.add_child(unknown)
		var scout := UiKit.button("Scout: %d gold, %d min" % [WorldRules.scout_cost(selected), WorldRules.scout_minutes(selected)],
			func() -> void: Stronghold.scout(selected))
		scout.size_flags_vertical = SIZE_SHRINK_CENTER
		scout_row.add_child(scout)

	_build_warband()


func _build_enemy_info() -> void:
	var report := WorldRules.scout_report(selected)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 12)
	_body.add_child(chips)
	for enemy_name in report.counts:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var icon: Vector2i = Tiles.UNKNOWN
		for e in WorldRules.ENEMIES.values():
			if e.name == enemy_name:
				icon = e.icon
		chip.add_child(Tiles.icon_rect(icon, 24))
		chip.add_child(UiKit.label("%dx %s" % [report.counts[enemy_name], enemy_name], UiKit.BODY))
		chips.add_child(chip)

	var damage := HFlowContainer.new()
	damage.add_theme_constant_override("h_separation", 10)
	_body.add_child(damage)
	damage.add_child(UiKit.label("They deal", UiKit.SMALL, Tiles.TEXT_DIM))
	for kind in report.damage_shares:
		damage.add_child(UiKit.label("%s %d%%" % [kind, roundi(report.damage_shares[kind] * 100.0)], UiKit.BODY, Tiles.DAMAGE_COLORS[kind]))
	var defence := UiKit.label("Armour %d, evasion %d, %d life in total" % [report.armour, report.evasion, report.total_life], UiKit.SMALL, Tiles.TEXT_DIM)
	defence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(defence)


func _build_warband() -> void:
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
	var band := Stronghold.warband(members)
	var move := 0.0
	for m in band:
		move += m.stats.move_speed
	var minutes := WorldRules.run_minutes(selected, move / band.size())
	var food := WorldRules.provisions_needed(selected, members.size())
	var enough_food: bool = int(Stronghold.state.resources.provisions) >= food

	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	_body.add_child(info)
	if Stronghold.state.world[selected].scouted:
		var chance := Combat.win_chance(band, WorldRules.enemy_group(selected))
		var color := Tiles.GOOD if chance >= 0.75 else (Tiles.WARN if chance >= 0.4 else Tiles.BAD)
		info.add_child(UiKit.label("Win chance %d%%" % roundi(chance * 100.0), UiKit.LARGE, color))
	else:
		var diff := Stronghold.difficulty(selected)
		info.add_child(UiKit.tip(UiKit.label("Looks %s" % diff.word.to_lower(), UiKit.LARGE, UiKit.tone_color(diff.tone)), UiKit.TIPS.difficulty))
	var trip := UiKit.label("Back in %s, packs %d provisions" % [UiKit.duration(minutes * 60.0), food], UiKit.BODY,
		Tiles.TEXT if enough_food else Tiles.BAD)
	trip.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(trip, UiKit.TIPS.provisions + "\nYou have %d." % Stronghold.state.resources.provisions)
	info.add_child(trip)
	var send := UiKit.primary("Send %s to %s" % [UiKit.plural(members.size(), "fighter"), WorldRules.LOCATIONS[selected].name], func() -> void:
		if Stronghold.send_run(selected, _members()).get("ok", false):
			_chosen.clear()
			_manual = false
			refresh())
	send.custom_minimum_size = Vector2(0, 42)
	send.disabled = not enough_food
	if not enough_food:
		send.tooltip_text = "Not enough provisions. Buy more at the tavern kitchen."
	_body.add_child(send)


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
	row.add_child(Tiles.icon_rect(Tiles.ROLE_ICONS[stats.role], 24))
	var name_label := UiKit.short_label(f.name, UiKit.BODY, Tiles.TEXT if available else Tiles.TEXT_DIM)
	row.add_child(name_label)
	if not available:
		row.add_child(UiKit.label(CompanyScreen.status_text(f), UiKit.SMALL, Tiles.TEXT_DIM))
		return row
	row.add_child(UiKit.tip(UiKit.label("power %s" % UiKit.short(stats.power), UiKit.SMALL, Tiles.GOLD), UiKit.TIPS.power))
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


# --- Reports ----------------------------------------------------------------------

func _build_reports() -> void:
	var reports: Array = Stronghold.state.reports
	if reports.is_empty():
		_body.add_child(UiKit.label("No raids yet. Pick a place on the map and send a warband.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	for i in reports.size():
		_body.add_child(_report_card(reports[i], i == _open_report, i))
	Stronghold.mark_reports_read.call_deferred()


func _report_card(report: Dictionary, open: bool, index: int) -> Control:
	var card := UiKit.panel(Tiles.PANEL_LIGHT if open else Tiles.PANEL, 10)
	if not report.read:
		var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
		style.border_color = Tiles.GOLD
		style.border_width_left = 3
		card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_open_report = index
			refresh())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	head.add_child(UiKit.label(OUTCOME_WORDS[report.outcome], UiKit.LARGE, OUTCOME_COLORS[report.outcome]))
	var where := UiKit.short_label(report.location_name, UiKit.LARGE)
	head.add_child(where)
	head.add_child(UiKit.label("%s ago" % UiKit.duration(Stronghold.state.clock - float(report.at)), UiKit.SMALL, Tiles.TEXT_DIM))

	var loot := HBoxContainer.new()
	loot.add_theme_constant_override("separation", 6)
	column.add_child(loot)
	if report.loot.is_empty():
		loot.add_child(UiKit.label("No loot.", UiKit.SMALL, Tiles.TEXT_DIM))
	for key in report.loot:
		loot.add_child(UiKit.tip(Tiles.icon_rect(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), 18), key.capitalize()))
		loot.add_child(UiKit.label("+%d" % report.loot[key], UiKit.BODY, Tiles.GOLD if key == "gold" else Tiles.TEXT))
	if not open:
		return card

	for note in report.notes:
		var l := UiKit.label(note, UiKit.BODY)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(l)
	for line in report.fighters:
		var parts := PackedStringArray()
		parts.append("dealt %s" % UiKit.short(line.dealt))
		parts.append("took %s" % UiKit.short(line.taken))
		parts.append("+%d XP" % line.xp)
		if line.levels > 0:
			parts.append("now level %d" % line.level)
		var color := Tiles.TEXT_DIM
		if line.wound != "":
			parts.append(line.wound.to_lower())
			color = Tiles.BAD
		var l := UiKit.label("%s: %s" % [line.name.split(" ")[0], ", ".join(parts)], UiKit.SMALL, color)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(l)

	var again: Array = report.members.filter(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
	if again.size() == report.members.size() and Stronghold.location_open(report.location):
		column.add_child(UiKit.primary("Send them again", func() -> void:
			Stronghold.send_run(report.location, report.members)))
	elif not again.is_empty():
		column.add_child(UiKit.label("Some of them are wounded or away. Pick a new warband on the Place tab.", UiKit.SMALL, Tiles.TEXT_DIM))
	return card
