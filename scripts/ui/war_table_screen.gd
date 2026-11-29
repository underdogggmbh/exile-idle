class_name WarTableScreen
extends HBoxContainer
## The war table: pick a place on the map, scout it, put a warband together, send it.
## Reports of finished raids are one click away.

const MAX_WARBAND := 6
const OUTCOME_COLORS := {"victory": Tiles.GOOD, "retreat": Tiles.WARN, "defeat": Tiles.BAD}
const OUTCOME_WORDS := {"victory": "Victory", "retreat": "Pulled back", "defeat": "Defeat"}

var selected := "millbrook"
var _view := "place"
var _chosen := {} ## fighter id -> "front" or "back"
var _open_report := 0

var _map: WorldMap
var _runs_box: VBoxContainer
var _place_tab: Button
var _reports_tab: Button
var _body: VBoxContainer
var _scout_label: Label
var _ticker := Timer.new()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_map = WorldMap.new()
	_map.selected = selected
	_map.location_clicked.connect(func(id: String) -> void:
		selected = id
		_view = "place"
		refresh())
	add_child(_map)

	var panel := UiKit.panel(Tiles.PANEL, 14)
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	_runs_box = VBoxContainer.new()
	_runs_box.add_theme_constant_override("separation", 2)
	column.add_child(_runs_box)

	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	var group := ButtonGroup.new()
	_place_tab = _tab_button("Place", group, "place")
	tabs.add_child(_place_tab)
	_reports_tab = _tab_button("Reports", group, "reports")
	tabs.add_child(_reports_tab)
	_place_tab.button_pressed = true

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_tick)
	add_child(_ticker)

	Stronghold.changed.connect(refresh)
	Stronghold.run_finished.connect(func(_report: Dictionary) -> void:
		_open_report = 0
		refresh())
	refresh()


func show_reports() -> void:
	_view = "reports"
	_open_report = 0
	refresh()


func refresh() -> void:
	_map.selected = selected
	_map.queue_redraw()
	_place_tab.set_pressed_no_signal(_view == "place")
	_reports_tab.set_pressed_no_signal(_view == "reports")
	var unread: int = Stronghold.state.reports.filter(func(r: Dictionary) -> bool: return not r.read).size()
	_reports_tab.text = "Reports (%d new)" % unread if unread > 0 else "Reports"
	_tick()
	UiKit.clear(_body)
	_scout_label = null
	if _view == "reports":
		_build_reports()
	else:
		_build_place()


## Once a second: countdowns only, so the rest of the panel keeps its hover state.
func _tick() -> void:
	UiKit.clear(_runs_box)
	var runs: Array = Stronghold.state.runs.values()
	if runs.is_empty():
		_runs_box.add_child(UiKit.label("No warbands out.", 14, Tiles.TEXT_DIM))
	for run in runs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(Tiles.icon_rect(Tiles.PERSON, 20))
		var name_label := UiKit.label("%d to %s" % [run.members.size(), WorldRules.LOCATIONS[run.location].name], 14)
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(name_label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(120, 10)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.max_value = float(run.end) - float(run.start)
		bar.value = Stronghold.state.clock - float(run.start)
		bar.add_theme_stylebox_override("background", UiKit.box(Tiles.PANEL_LIGHT, 3))
		bar.add_theme_stylebox_override("fill", UiKit.box(Tiles.GOLD.darkened(0.25), 3))
		row.add_child(bar)
		row.add_child(UiKit.label("back in %s" % UiKit.duration(float(run.end) - Stronghold.state.clock), 13, Tiles.TEXT_DIM))
		_runs_box.add_child(row)
	if _scout_label != null and selected != "":
		var until: float = Stronghold.state.world[selected].scouting_until
		if until > 0.0:
			_scout_label.text = "Scouts are out, back in %s." % UiKit.duration(until - Stronghold.state.clock)


# --- Place ----------------------------------------------------------------------

func _build_place() -> void:
	var loc: Dictionary = WorldRules.LOCATIONS[selected]
	var place: Dictionary = Stronghold.state.world[selected]

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_body.add_child(title)
	title.add_child(Tiles.icon_rect(WorldRules.KIND_ICONS[loc.kind], 36))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	title.add_child(titles)
	titles.add_child(UiKit.label(loc.name, 22))
	var sub := "Tier %d %s" % [loc.tier, loc.kind]
	if place.beaten > 0:
		sub += ", taken %d time%s" % [place.beaten, "s" if place.beaten > 1 else ""]
	titles.add_child(UiKit.label(sub, 13, Tiles.TEXT_DIM))
	var text := UiKit.label(loc.text, 14)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD
	_body.add_child(text)

	if not Stronghold.location_open(selected):
		_body.add_child(UiKit.label("Take %s first." % WorldRules.LOCATIONS[loc.requires].name, 15, Tiles.WARN))
		return

	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 6)
	_body.add_child(loot_row)
	loot_row.add_child(UiKit.label("Loot left %d%%:" % roundi(place.plunder * 100.0), 14, Tiles.TEXT_DIM))
	for key in loc.loot:
		loot_row.add_child(Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 18))
		loot_row.add_child(UiKit.label("~%d" % roundi(loc.loot[key] * place.plunder), 14))
	if loc.captive > 0.0:
		loot_row.add_child(Tiles.icon_rect(Tiles.PERSON, 18))
		loot_row.add_child(UiKit.label("captives", 13, Tiles.TEXT_DIM))

	_body.add_child(UiKit.heading("Enemies"))
	if place.scouted:
		_build_enemy_info()
	elif place.scouting_until > 0.0:
		_scout_label = UiKit.label("", 14, Tiles.TEXT_DIM)
		_body.add_child(_scout_label)
		_tick()
	else:
		var scout_row := HBoxContainer.new()
		_body.add_child(scout_row)
		var unknown := UiKit.label("Unknown. Scouts show damage types and defences, and your win chance.", 13, Tiles.TEXT_DIM)
		unknown.autowrap_mode = TextServer.AUTOWRAP_WORD
		unknown.size_flags_horizontal = SIZE_EXPAND_FILL
		scout_row.add_child(unknown)
		scout_row.add_child(UiKit.button("Scout: %d gold, %d min" % [WorldRules.scout_cost(selected), WorldRules.scout_minutes(selected)],
			func() -> void: Stronghold.scout(selected)))

	_build_warband()


func _build_enemy_info() -> void:
	var report := WorldRules.scout_report(selected)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 10)
	_body.add_child(chips)
	for enemy_name in report.counts:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var icon: Vector2i = Tiles.UNKNOWN
		for e in WorldRules.ENEMIES.values():
			if e.name == enemy_name:
				icon = e.icon
		chip.add_child(Tiles.icon_rect(icon, 22))
		chip.add_child(UiKit.label("%dx %s" % [report.counts[enemy_name], enemy_name], 14))
		chips.add_child(chip)

	var damage := HBoxContainer.new()
	damage.add_theme_constant_override("separation", 10)
	_body.add_child(damage)
	damage.add_child(UiKit.label("They deal", 13, Tiles.TEXT_DIM))
	for kind in report.damage_shares:
		damage.add_child(UiKit.label("%s %d%%" % [kind, roundi(report.damage_shares[kind] * 100.0)], 14, Tiles.DAMAGE_COLORS[kind]))
	_body.add_child(UiKit.label("Average armour %d, evasion %d, %d life in total" % [report.armour, report.evasion, report.total_life], 13, Tiles.TEXT_DIM))


func _build_warband() -> void:
	_body.add_child(UiKit.heading("Warband (up to %d)" % MAX_WARBAND))
	for fighter_id in _chosen.keys():
		if not Stronghold.is_available(fighter_id):
			_chosen.erase(fighter_id)
	for f in Stronghold.state.fighters.values():
		_body.add_child(_warband_row(f))

	var members := _members()
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 12)
	_body.add_child(info)
	if members.is_empty():
		info.add_child(UiKit.label("Pick fighters to send.", 14, Tiles.TEXT_DIM))
		return
	var band := Stronghold.warband(members)
	var move := 0.0
	for m in band:
		move += m.stats.move_speed
	var minutes := WorldRules.run_minutes(selected, move / band.size())
	var food := WorldRules.provisions_needed(selected, members.size())
	if Stronghold.state.world[selected].scouted:
		var chance := Combat.win_chance(band, WorldRules.enemy_group(selected))
		var color := Tiles.GOOD if chance >= 0.75 else (Tiles.WARN if chance >= 0.4 else Tiles.BAD)
		info.add_child(UiKit.label("Win chance %d%%" % roundi(chance * 100.0), 18, color))
	else:
		info.add_child(UiKit.label("Win chance unknown", 15, Tiles.TEXT_DIM))
	var food_color := Tiles.TEXT if Stronghold.state.resources.provisions >= food else Tiles.BAD
	info.add_child(UiKit.label("Back in %s, needs %d provisions" % [UiKit.duration(minutes * 60.0), food], 14, food_color))
	var send := UiKit.button("Send warband", func() -> void:
		if Stronghold.send_run(selected, _members()).get("ok", false):
			_chosen.clear()
			refresh())
	send.custom_minimum_size = Vector2(0, 38)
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
	check.toggled.connect(func(on: bool) -> void:
		if on and _chosen.size() < MAX_WARBAND:
			_chosen[f.id] = "back" if stats.role != "melee" else "front"
		else:
			_chosen.erase(f.id)
		refresh())
	row.add_child(check)
	row.add_child(Tiles.icon_rect(Tiles.ROLE_ICONS[stats.role], 22))
	var name_label := UiKit.label(f.name, 14, Tiles.TEXT if available else Tiles.TEXT_DIM)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.clip_text = true
	row.add_child(name_label)
	if not available:
		row.add_child(UiKit.label(CompanyScreen.status_text(f), 13, Tiles.TEXT_DIM))
		return row
	row.add_child(UiKit.label("power %s" % UiKit.short(stats.power), 13, Tiles.GOLD))
	if _chosen.has(f.id):
		var row_button := UiKit.button(_chosen[f.id].capitalize(), func() -> void:
			_chosen[f.id] = "back" if _chosen[f.id] == "front" else "front"
			refresh())
		row_button.tooltip_text = "Front line takes the melee hits. Back line is safer from them."
		row_button.custom_minimum_size = Vector2(64, 0)
		row.add_child(row_button)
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
		_body.add_child(UiKit.label("No raids yet. Pick a place on the map and send a warband.", 14, Tiles.TEXT_DIM))
		return
	for i in reports.size():
		_body.add_child(_report_card(reports[i], i == _open_report, i))
	Stronghold.mark_reports_read.call_deferred()


func _report_card(report: Dictionary, open: bool, index: int) -> Control:
	var card := UiKit.panel(Tiles.PANEL_LIGHT if open else Tiles.PANEL, 10)
	card.mouse_filter = MOUSE_FILTER_STOP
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
	head.add_child(UiKit.label(OUTCOME_WORDS[report.outcome], 16, OUTCOME_COLORS[report.outcome]))
	var where := UiKit.label(report.location_name, 16)
	where.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(where)
	head.add_child(UiKit.label("%s ago" % UiKit.duration(Stronghold.state.clock - float(report.at)), 13, Tiles.TEXT_DIM))

	var loot := HBoxContainer.new()
	loot.add_theme_constant_override("separation", 6)
	column.add_child(loot)
	if report.loot.is_empty():
		loot.add_child(UiKit.label("No loot.", 13, Tiles.TEXT_DIM))
	for key in report.loot:
		loot.add_child(Tiles.icon_rect(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), 18))
		loot.add_child(UiKit.label("+%d" % report.loot[key], 14, Tiles.GOLD if key == "gold" else Tiles.TEXT))
	if not open:
		return card

	for note in report.notes:
		var l := UiKit.label(note, 14)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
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
		column.add_child(UiKit.label("%s: %s" % [line.name.split(" ")[0], ", ".join(parts)], 13, color))

	var again: Array = report.members.filter(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
	if again.size() == report.members.size() and Stronghold.location_open(report.location):
		column.add_child(UiKit.button("Send them again", func() -> void:
			Stronghold.send_run(report.location, report.members)))
	return card


func _tab_button(text: String, group: ButtonGroup, view: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(func() -> void:
		_view = view
		refresh())
	return b
