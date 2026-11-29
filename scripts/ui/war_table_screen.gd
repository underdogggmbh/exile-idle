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
		var why := UiKit.label("Locked. " + Stronghold.locked_reason(selected), UiKit.BODY, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(why)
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
		_build_enemy_info(selected)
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
		var scout := UiKit.button("Scout: %d gold, %d min" % [Stronghold.scout_cost(selected), WorldRules.scout_minutes(selected)],
			func() -> void: Stronghold.scout(selected))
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

	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	_footer.add_child(info)
	var chance := 0.0
	if scouted:
		chance = Combat.win_chance(band, WorldRules.enemy_group(location))
		var color := Tiles.GOOD if chance >= 0.75 else (Tiles.WARN if chance >= 0.4 else Tiles.BAD)
		info.add_child(UiKit.label("Win chance %d%%" % roundi(chance * 100.0), UiKit.LARGE, color))
	else:
		var diff := Stronghold.difficulty(location, members)
		chance = diff.chance
		info.add_child(UiKit.tip(UiKit.label("Looks %s" % diff.word.to_lower(), UiKit.LARGE, UiKit.tone_color(diff.tone)),
			"A guess for this warband. " + UiKit.TIPS.difficulty))
	var trip := UiKit.label("Back in %s, packs %d provisions" % [UiKit.duration(minutes * 60.0), food], UiKit.BODY,
		Tiles.TEXT if enough_food else Tiles.BAD)
	trip.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(trip, UiKit.TIPS.provisions + "\nYou have %d." % Stronghold.state.resources.provisions)
	info.add_child(trip)
	var incoming: Dictionary = Stronghold.state.raid.incoming
	if not incoming.is_empty():
		var left: float = float(incoming.arrive) - Stronghold.state.clock
		if minutes * 60.0 > left:
			# Only worth a warning when the walls would hold with them home, but not without them.
			var ids: Array = members.map(func(m: Dictionary) -> String: return m.id)
			var without := Stronghold.hold_chance(ids)
			if without < RaidRules.HOLD_ENOUGH:
				var late := UiKit.label("Raiders reach the walls in %s and this warband is back later. Without them the walls hold in only %d%% of fights." % [
					UiKit.duration(left), roundi(without * 100.0)], UiKit.SMALL, Tiles.WARN)
				late.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_footer.add_child(late)
	var full: bool = Stronghold.state.runs.size() >= StrongholdRules.warbands(Stronghold.state)
	var send := UiKit.risk_button(send_text % UiKit.plural(members.size(), "fighter"), chance, func() -> void:
		if send_call.call(_members()):
			_chosen.clear()
			_manual = false
			refresh())
	send.custom_minimum_size = Vector2(0, 42)
	_send_button = send
	send.disabled = not enough_food or full
	if not enough_food:
		send.tooltip_text = "Not enough provisions. Buy more at the tavern kitchen."
	if full:
		send.tooltip_text = "The war table runs %d warbands at once. Wait for one to come back, or upgrade it." % StrongholdRules.warbands(Stronghold.state)
		var why := UiKit.label(send.tooltip_text, UiKit.SMALL, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_footer.add_child(why)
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
	var defense: bool = report.get("kind", "") == "defense"
	var outcome_word: String = OUTCOME_WORDS[report.outcome]
	if defense:
		outcome_word = "Defended" if report.outcome == "victory" else "Overrun"
	head.add_child(UiKit.label(outcome_word, UiKit.LARGE, OUTCOME_COLORS[report.outcome]))
	var where := UiKit.short_label(report.location_name, UiKit.LARGE)
	head.add_child(where)
	head.add_child(UiKit.label("%s ago" % UiKit.duration(Stronghold.state.clock - float(report.at)), UiKit.SMALL, Tiles.TEXT_DIM))

	var loot := HBoxContainer.new()
	loot.add_theme_constant_override("separation", 6)
	column.add_child(loot)
	if report.loot.is_empty() and report.get("lost", {}).is_empty():
		loot.add_child(UiKit.label("No loot.", UiKit.SMALL, Tiles.TEXT_DIM))
	for key in report.get("lost", {}):
		loot.add_child(UiKit.tip(Tiles.icon_rect(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), 18), key.capitalize()))
		loot.add_child(UiKit.label("-%d" % report.lost[key], UiKit.BODY, Tiles.BAD))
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

	if defense:
		return card
	var again: Array = report.members.filter(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
	if again.size() == report.members.size() and Stronghold.location_open(report.location):
		# Green only when sending them again looks safe.
		var chance: float = Stronghold.difficulty(report.location, report.members).chance
		if Stronghold.state.world.get(report.location, {}).get("scouted", false):
			chance = Combat.win_chance(Stronghold.warband(report.members, report.location), WorldRules.enemy_group(report.location))
		column.add_child(UiKit.risk_button("Send them again", chance, func() -> void:
			Stronghold.send_run(report.location, report.members)))
	elif not again.is_empty():
		column.add_child(UiKit.label("Some of them are wounded or away. Pick a new warband on the Place tab.", UiKit.SMALL, Tiles.TEXT_DIM))
	return card
