class_name WarTableScreen
extends HBoxContainer
## The war table: pick a region and a place on the map, see how hard it looks, put a warband together,
## send it. Reports of finished raids are one click away, and so are waystone expeditions.

const MAX_WARBAND := 6
## A warning under an element when they deal at least this share of their damage with it and the warband's
## average resistance to it is under LOW_RESIST.
const LOW_RESIST_SHARE := 0.25
const LOW_RESIST := 30.0
const OUTCOME_COLORS := {"victory": Tiles.GOOD, "retreat": Tiles.WARN, "defeat": Tiles.BAD}
const OUTCOME_WORDS := {"victory": "Victory", "retreat": "Pulled back", "defeat": "Defeat"}
## A waystone's effects as icons (elements use their own icons).
const EFFECT_ICONS := {
	"pack": Vector2i(44, 16), "life": Vector2i(39, 10), "damage": Vector2i(34, 7), "armour": Vector2i(38, 4),
	"evasion": Vector2i(29, 11), "rarity": Vector2i(45, 4), "curse_damage": Vector2i(34, 7),
}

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
var _region_row: HBoxContainer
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
	_region_row = regions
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
		"raid", "shore":
			var target := "millbrook" if step_id == "raid" else "shore"
			if _view == "place" and selected == target and _send_button != null and is_instance_valid(_send_button):
				return _send_button.get_global_rect()
			return _map.place_rect(target)
		"report":
			if not Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
				return Rect2()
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
	# A new game shows what it needs (RevealRules): reports once a warband went out, expeditions and the other
	# regions once they can matter.
	var state: Dictionary = Stronghold.state
	_reports_tab.visible = not state.reports.is_empty() or not state.runs.is_empty() or int(state.stats.get("runs_sent", 0)) > 0
	_expeditions_tab.visible = RevealRules.shown(state, "expeditions")
	_region_row.visible = RevealRules.shown(state, "regions")
	if (_view == "reports" and not _reports_tab.visible) or (_view == "expeditions" and not _expeditions_tab.visible):
		_view = "place"
	for region in _region_buttons:
		var b: Button = _region_buttons[region]
		b.set_pressed_no_signal(region == _map.region)
		var open := Stronghold.region_open(region)
		b.text = WorldRules.REGIONS[region].name
		# A padlock while it is closed, your flag once its castle is taken.
		var castle: String = WorldRules.CASTLES[WorldRules.REGION_ORDER.find(region)]
		var glyph: Vector2i = WorldMap.REGION_LOOK[region].glyph
		b.icon = Tiles.texture(Tiles.LOCKED) if not open else Tiles.texture(Tiles.WON if int(Stronghold.state.world[castle].beaten) > 0 else glyph)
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
	# A one-fight place (the wreck): picked clean once taken, and one warband at a time.
	if loc.get("once", false):
		if Stronghold.cleared(selected):
			_body.add_child(UiKit.icon_text(Tiles.WON, "Picked clean. Nothing is left here to fight for.", Tiles.TEXT_DIM, 20,
				UiKit.BODY))
			return
		if Stronghold.run_to(selected):
			_body.add_child(UiKit.icon_text(Tiles.WARBAND, "Your warband is on its way. The report comes when they are back.",
				Tiles.TEXT_DIM, 20, UiKit.BODY, "", Tiles.GOLD))
			return
		var note := UiKit.label("One fight only. Nobody here strikes back.", UiKit.SMALL, Tiles.TEXT_DIM)
		UiKit.tip(note, "Once the drowned are gone, the wreck is yours to strip. The drowned hold no grudge, so no raiders "
			+ "come from here. %s" % UiKit.TIPS.raid)
		_body.add_child(note)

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

	# Warbands out here now: when they are back, and whether they keep going. Warbands that keep going somewhere
	# else can be sent on here from their next trip, so a better place never waits for them to come home.
	for run in Stronghold.state.runs.values():
		if run.location == selected:
			_body.add_child(_run_row(run))
	if not loc.get("once", false):
		for run in Stronghold.state.runs.values():
			if run.location != selected and run.get("repeat", false) and WorldRules.LOCATIONS.has(run.location):
				_body.add_child(_here_next_row(run))
	_build_warband(selected, place.scouted, "Send %%s to %s" % loc.name, func(members: Array) -> bool:
		return Stronghold.send_run(selected, members, Settings.keep_going and not loc.get("once", false)).get("ok", false),
		not loc.get("once", false))
	if place.scouted:
		_build_enemy_info(selected, false)


## What scouts learned: the enemies (unless the board shows them), what they deal by damage type, and their
## armour, evasion and life.
func _build_enemy_info(location: Variant, with_enemies: bool = true) -> void:
	var report := WorldRules.scout_report(location)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 12)
	_body.add_child(chips)
	for enemy_name in (report.counts if with_enemies else {}):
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
	# Under each element: the picked warband's average resistance to it, a warning sign when it is low
	# against a big share of their damage.
	var resists := _band_resists(location)
	for kind in report.damage_shares:
		var share := float(report.damage_shares[kind])
		var part := VBoxContainer.new()
		part.add_theme_constant_override("separation", 0)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 3)
		part.add_child(top)
		top.add_child(CompanyScreen._element_icon(kind, 16))
		top.add_child(UiKit.label("%d%%" % roundi(share * 100.0), UiKit.BODY, Tiles.DAMAGE_COLORS[kind]))
		var tip := "%s: %d%% of their damage" % [kind.capitalize(), roundi(share * 100.0)]
		if kind != "physical" and resists.has(kind):
			var res := float(resists[kind])
			var low := share >= LOW_RESIST_SHARE and res < LOW_RESIST
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 2)
			if low:
				line.add_child(UiKit.icon(Tiles.WARNING, 12, "", Tiles.WARN))
			line.add_child(UiKit.label("res %d%%" % roundi(res), UiKit.SMALL,
				Tiles.WARN if low else (Tiles.GOOD if res >= 60.0 else Tiles.TEXT_DIM)))
			part.add_child(line)
			tip += "\nYour warband's average %s resistance: %d%% (75%% is the most)." % [kind, roundi(res)]
			if low:
				tip += " Low: gear with %s resistance helps a lot here." % kind
		UiKit.tip(part, tip)
		damage.add_child(part)
	var defence := HBoxContainer.new()
	defence.add_theme_constant_override("separation", 12)
	_body.add_child(defence)
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.armour, UiKit.short(report.armour), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their armour"))
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.evasion, UiKit.short(report.evasion), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their evasion",
		Tiles.STAT_TINTS.evasion))
	defence.add_child(UiKit.icon_text(Tiles.STAT_ICONS.life, UiKit.short(report.total_life), Tiles.TEXT_DIM, 16, UiKit.SMALL, "Their life in total"))


## The picked warband's average resistance per element ({} with nobody picked). Expedition curses count.
func _band_resists(location: Variant) -> Dictionary:
	var members := _members()
	if members.is_empty():
		return {}
	var out := {}
	var band := Stronghold.warband(members, location)
	for m in band:
		var res: Dictionary = m.stats.get("resists", {})
		for kind in res:
			out[kind] = float(out.get(kind, 0.0)) + float(res[kind]) / band.size()
	return out


## The warband picker, the odds, and the send button. send_text has a %s for "3 fighters".
## send_call takes the members and returns true when they left.
## repeatable: a map place a warband can keep going to; the send bar shows the Keep going toggle.
func _build_warband(location: Variant, scouted: bool, send_text: String, send_call: Callable, repeatable: bool = false) -> void:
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
	_body.add_child(_board(location, scouted))

	var members := _members()
	if members.is_empty():
		var hint := "Click a face to send them" if not Stronghold.ready_fighters().is_empty() \
			else "Nobody is ready"
		_footer.add_child(UiKit.tip(UiKit.label(hint, UiKit.BODY, Tiles.TEXT_DIM),
			"Fighters come back from raids and heal over time." if Stronghold.ready_fighters().is_empty() else UiKit.TIPS.front))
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
	if repeatable:
		info.add_child(_keep_going_toggle())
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


## Keep going: on, the warband goes back by itself after each win, until a fight goes wrong, someone is too hurt,
## the food runs out or raiders need them home. The choice is remembered on this PC.
func _keep_going_toggle() -> Button:
	var b := UiKit.rich_button([UiKit.loop(18, Tiles.GOLD if Settings.keep_going else Tiles.TEXT_DIM), "Keep going"],
		func() -> void:
			Settings.set_keep_going(not Settings.keep_going)
			refresh(), "" if Settings.keep_going else "QuietButton")
	if Settings.keep_going:
		UiKit.outline(b)
	b.tooltip_text = ("On: after each win they go back by themselves, so they keep raiding while you play PoE2. They "
		+ "come home when a fight goes wrong, someone is too hurt, the food runs out or raiders need them.\nClick to turn it off.") \
		if Settings.keep_going else "Off: they come home after one trip.\nClick to turn it on."
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	return b


## A warband that is out: who, back in how long, and Keep going or Stop.
func _run_row(run: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.icon(Tiles.WARBAND, 20, "", Tiles.GOLD))
	for m in run.members:
		var f: Dictionary = Stronghold.fighter(m.id)
		if not f.is_empty():
			row.add_child(UiKit.portrait(f, 24))
	row.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(float(run.end) - Stronghold.state.clock), Tiles.TEXT, 16, UiKit.BODY,
		"Back in %s." % UiKit.duration(float(run.end) - Stronghold.state.clock), Tiles.GOLD))
	row.add_child(keep_going_control(run))
	return row


## A warband that keeps going elsewhere: where it is, and Here next (or Stay there when it is already coming).
func _here_next_row(run: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.loop(18, Tiles.TEXT_DIM))
	for m in run.members:
		var f: Dictionary = Stronghold.fighter(m.id)
		if not f.is_empty():
			row.add_child(UiKit.portrait(f, 24))
	var there: String = WorldRules.LOCATIONS[run.location].name
	row.add_child(UiKit.label("at %s" % there, UiKit.SMALL, Tiles.TEXT_DIM))
	var run_id: String = run.id
	var here := selected
	if run.get("next", "") == selected:
		row.add_child(UiKit.icon_text(Tiles.BEACON_ARROW, "Coming here next", Tiles.GOLD, 16, UiKit.SMALL, "", Tiles.GOLD))
		var stay := UiKit.quiet("Stay there", func() -> void: Stronghold.keep_going(run_id, true, run.location))
		stay.tooltip_text = "Keep raiding %s instead." % there
		row.add_child(stay)
	else:
		var diff := Stronghold.difficulty(selected, run.get("roster", run.members))
		var go := UiKit.rich_button([UiKit.danger_skulls(diff.word, 14), "Here next"],
			func() -> void: Stronghold.keep_going(run_id, true, here), "QuietButton")
		go.tooltip_text = "After their trip to %s they come here instead, and keep going here. Looks %s for them." % [
			there, diff.word.to_lower()]
		row.add_child(go)
	return row


## For a warband that is out: the loop and Stop while it keeps going, Keep going while it comes home after this
## trip. Empty for places it cannot go back to.
static func keep_going_control(run: Dictionary) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var location: String = run.get("location", "")
	if not WorldRules.LOCATIONS.has(location) or WorldRules.LOCATIONS[location].get("once", false):
		return box
	var run_id: String = run.id
	if run.get("repeat", false):
		var wins := int(run.get("streak", {}).get("wins", 0))
		box.add_child(UiKit.loop(18))
		if wins > 0:
			box.add_child(UiKit.label("x%d" % wins, UiKit.SMALL, Tiles.GOLD))
		var stop := UiKit.quiet("Stop", func() -> void: UiKit.hold().keep_going(run_id, false))
		stop.tooltip_text = "They keep going after each win. Stop: they come home after this trip."
		box.add_child(stop)
		UiKit.tip(box, "Keeps going: %s so far." % UiKit.plural(wins, "win in a row") if wins > 0 else "Keeps going after each win.")
	else:
		var go := UiKit.quiet("Keep going", func() -> void: UiKit.hold().keep_going(run_id, true))
		go.tooltip_text = "They come home after this trip. Keep going: they go back by themselves after each win."
		box.add_child(go)
	return box


## The formation board: who stays home (greyed with an hourglass or a broken heart when they cannot go), then
## your back and front rows facing the enemy's front and back rows. Click a face to send them or keep them home;
## the small arrow under a face moves them to the other row. Before scouting the enemy side is three "?"
## figures and the Scout button.
func _board(location: Variant, scouted: bool) -> Control:
	var state: Dictionary = Stronghold.state
	var panel := UiKit.panel(Color(Tiles.PANEL_LIGHT, 0.45), 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var home := HFlowContainer.new()
	home.add_theme_constant_override("h_separation", 4)
	home.add_theme_constant_override("v_separation", 4)
	column.add_child(home)
	home.add_child(UiKit.icon(StrongholdRules.icon("keep", StrongholdRules.keep_level(state)), 22,
		"At home. Click a face to send them: up to %d go together." % MAX_WARBAND))
	for f in state.fighters.values():
		if not _chosen.has(f.id):
			home.add_child(_token(f, ""))

	var field := HBoxContainer.new()
	field.add_theme_constant_override("separation", 4)
	column.add_child(field)
	field.add_child(_lane("back", Tiles.GOLD))
	field.add_child(_lane("front", Tiles.GOLD))
	var versus := UiKit.label("vs", UiKit.BODY, Tiles.TEXT_DIM)
	versus.size_flags_vertical = SIZE_SHRINK_CENTER
	field.add_child(versus)
	var enemy_front := _enemy_lane(location, "front", scouted)
	var enemy_back := _enemy_lane(location, "back", scouted)
	field.add_child(enemy_front)
	field.add_child(enemy_back)
	if not scouted and location is String:
		_scout_into(enemy_back.get_child(0).get_child(1) as Container, location)
	return panel


## One of your rows on the board: its name (front or back) and the faces in it, each with the arrow to the other row.
func _lane(line: String, color: Color) -> Control:
	var lane := PanelContainer.new()
	lane.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := UiKit.box(Color(color, 0.06), 6, 4)
	style.border_color = Color(color, 0.25)
	style.border_width_top = 2
	lane.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	lane.add_child(col)
	var title := UiKit.label(line, UiKit.SMALL, Tiles.TEXT_DIM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.tip(title, UiKit.TIPS[line])
	col.add_child(title)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(flow)
	for fighter_id in _chosen:
		if _chosen[fighter_id] == line:
			var f: Dictionary = Stronghold.state.fighters[fighter_id]
			var stack := VBoxContainer.new()
			stack.add_theme_constant_override("separation", 0)
			stack.add_child(_token(f, line))
			var other := "front" if line == "back" else "back"
			var move := UiKit.quiet(">" if line == "back" else "<", func() -> void:
				_manual = true
				_chosen[fighter_id] = other
				refresh())
			move.add_theme_font_size_override("font_size", UiKit.SMALL)
			move.tooltip_text = "Move %s to the %s row." % [f.name.split(" ")[0], other]
			move.size_flags_horizontal = SIZE_SHRINK_CENTER
			stack.add_child(move)
			flow.add_child(stack)
	return lane


## A fighter's face and power. At home: click to send (grey with an hourglass or broken heart when they cannot
## go). On the board: click to keep them home.
func _token(f: Dictionary, line: String) -> Control:
	var stats := Stronghold.stats_of(f.id)
	var available := Stronghold.is_available(f.id)
	var face := VBoxContainer.new()
	face.add_theme_constant_override("separation", 0)
	face.add_child(UiKit.portrait(f, 30))
	var below := HBoxContainer.new()
	below.add_theme_constant_override("separation", 2)
	below.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_child(below)
	if available or line != "":
		var power := UiKit.label(UiKit.short(stats.power), UiKit.SMALL, Tiles.GOLD)
		power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		below.add_child(power)
	else:
		var away: bool = f.status == "run"
		var seconds: float = float(Stronghold.state.runs.get(f.run, {}).get("end", 0.0)) - Stronghold.state.clock if away \
			else Stronghold.heal_seconds(f)
		below.add_child(UiKit.icon(Tiles.TIME if away else Tiles.WOUNDED, 12, "", Tiles.GOLD if away else Tiles.BAD))
		if seconds > 0.0:
			below.add_child(UiKit.label(UiKit.duration(seconds), UiKit.SMALL, Tiles.TEXT_DIM))
	var token := UiKit.rich_button([face], func() -> void:
		_manual = true
		if line != "":
			_chosen.erase(f.id)
		elif _chosen.size() < MAX_WARBAND:
			_chosen[f.id] = "back" if stats.role != "melee" else "front"
		refresh(), "QuietButton")
	var first: String = f.name.split(" ")[0]
	if line != "":
		token.tooltip_text = "%s, power %s, in the %s row. Click to keep them home." % [first, UiKit.short(stats.power), line]
	elif not available:
		token.disabled = true
		token.tooltip_text = CompanyScreen.status_text(f)
	elif _chosen.size() >= MAX_WARBAND:
		token.disabled = true
		token.tooltip_text = "%d is the most per warband." % MAX_WARBAND
	else:
		token.tooltip_text = "%s, power %s. Click to send them." % [first, UiKit.short(stats.power)]
	return token


## The enemy's row on the board: their icons with counts once scouted, three grey "?" figures before.
func _enemy_lane(location: Variant, line: String, scouted: bool) -> Control:
	var lane := PanelContainer.new()
	lane.size_flags_horizontal = SIZE_EXPAND_FILL
	var style := UiKit.box(Color(Tiles.BAD, 0.06), 6, 4)
	style.border_color = Color(Tiles.BAD, 0.3)
	style.border_width_top = 2
	lane.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	lane.add_child(col)
	var title := UiKit.label(line, UiKit.SMALL, Tiles.TEXT_DIM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 2)
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(flow)
	if not scouted:
		if line == "front":
			for i in 3:
				flow.add_child(UiKit.icon(Tiles.PERSON, 26, "", Color(0.6, 0.55, 0.58)))
			flow.add_child(UiKit.icon(Tiles.UNKNOWN, 16, "", Tiles.TEXT_DIM))
			UiKit.tip(lane, "Not scouted. Scouts show the enemies, their damage types and your exact win chance.")
		return lane
	for entry in WorldRules.place(location).get("enemies", []):
		var e: Dictionary = WorldRules.ENEMIES.get(entry[0], {})
		if e.get("row", "front") != line:
			continue
		var chip := VBoxContainer.new()
		chip.add_theme_constant_override("separation", 0)
		var icon := UiKit.icon(e.get("icon", Tiles.UNKNOWN), 26, "", Tiles.BAD.lightened(0.2))
		icon.size_flags_horizontal = SIZE_SHRINK_CENTER
		chip.add_child(icon)
		var count := UiKit.label("x%d" % int(entry[1]), UiKit.SMALL, Tiles.TEXT)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.add_child(count)
		UiKit.tip(chip, "%dx %s" % [int(entry[1]), e.get("name", entry[0])])
		flow.add_child(chip)
	return lane


## Scout, or the scouts' hourglass, in the enemy's back row while the place is not scouted.
func _scout_into(flow: Container, location_id: String) -> void:
	var place: Dictionary = Stronghold.state.world[location_id]
	if float(place.scouting_until) > 0.0:
		flow.add_child(UiKit.icon(Tiles.TIME, 18, "", Tiles.GOLD))
		_scout_label = UiKit.label("", UiKit.BODY, Tiles.GOLD)
		flow.add_child(_scout_label)
		_tick()
		return
	var scout := UiKit.rich_button([Vector2i(37, 11), Tiles.COIN, str(Stronghold.scout_cost(location_id))],
		func() -> void: Stronghold.scout(location_id))
	scout.tooltip_text = "Send scouts: %d gold, back in %d minutes. They show the enemies and your exact win chance." % [
		Stronghold.scout_cost(location_id), WorldRules.scout_minutes(location_id)]
	flow.add_child(scout)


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
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_body.add_child(title)
	title.add_child(UiKit.icon(WorldMap.REGION_LOOK[region].glyph if Stronghold.region_open(region) else Tiles.LOCKED, 32))
	var name_label := UiKit.label(r.name, UiKit.TITLE)
	UiKit.tip(name_label, r.text)
	title.add_child(name_label)
	if not Stronghold.region_open(region):
		# What opens it, as icons: the castle before it, then the war table level.
		var needs := HBoxContainer.new()
		needs.add_theme_constant_override("separation", 16)
		_body.add_child(needs)
		if r.requires != "":
			var taken := int(Stronghold.state.world[r.requires].beaten) > 0
			var castle := HBoxContainer.new()
			castle.add_theme_constant_override("separation", 4)
			castle.add_child(UiKit.icon(WorldRules.KIND_ICONS.castle, 28))
			castle.add_child(UiKit.icon(Tiles.WON if taken else Tiles.LOCKED, 18))
			castle.add_child(UiKit.label(WorldRules.LOCATIONS[r.requires].name, UiKit.BODY, Tiles.TEXT if taken else Tiles.WARN))
			UiKit.tip(castle, "Taken." if taken else "Take %s first." % WorldRules.LOCATIONS[r.requires].name)
			needs.add_child(castle)
		var level := StrongholdRules.level(Stronghold.state, "war_table")
		var table := HBoxContainer.new()
		table.add_theme_constant_override("separation", 4)
		table.add_child(UiKit.icon(Tiles.WAR_TABLE, 28))
		var pips := UiKit.pips(mini(level, int(r.war_table)), int(r.war_table), Tiles.GOLD if level >= int(r.war_table) else Tiles.WARN, -1, 10.0)
		pips.size_flags_vertical = SIZE_SHRINK_CENTER
		table.add_child(pips)
		UiKit.tip(table, "The war table at level %d (now %d)." % [r.war_table, level])
		needs.add_child(table)
		UiKit.tip(needs, Stronghold.region_locked_reason(region))
		return
	_body.add_child(UiKit.icon_text(Tiles.BEACON_ARROW, "Pick a place on the map", Tiles.GOLD, 18, UiKit.BODY, "", Tiles.GOLD))


func _waystones() -> Array:
	return Stronghold.state.armory.values().filter(func(i: Dictionary) -> bool: return WorldRules.is_waystone(i))


## Expeditions: the waystones as cards (tier, rarity frame, up to four mod glyphs), then the picked one: what it
## does to your warband next to what it does to the enemies, the loot, the board and Send.
func _build_expeditions() -> void:
	var stones := _waystones()
	if StrongholdRules.level(Stronghold.state, "war_table") < Stronghold.EXPEDITION_WAR_TABLE:
		var lock := HBoxContainer.new()
		lock.add_theme_constant_override("separation", 6)
		lock.add_child(UiKit.icon(Tiles.LOCKED, 20))
		lock.add_child(UiKit.icon(Tiles.WAR_TABLE, 28))
		lock.add_child(UiKit.pips(StrongholdRules.level(Stronghold.state, "war_table"), Stronghold.EXPEDITION_WAR_TABLE, Tiles.WARN, -1, 10.0))
		UiKit.tip(lock, "Expeditions open with the war table at level %d. %s" % [Stronghold.EXPEDITION_WAR_TABLE, UiKit.TIPS.expedition])
		_body.add_child(lock)
		return
	if stones.is_empty():
		var none := HBoxContainer.new()
		none.add_theme_constant_override("separation", 8)
		none.add_child(UiKit.ghost(Vector2(72, 64), UiKit.icon(Tiles.WAYSTONE, 28, "", Color(1, 1, 1, 0.35)), Tiles.TEXT_DIM))
		var hint := UiKit.label("%s on a waystone in PoE2" % ItemBridge.hotkey, UiKit.SMALL, Tiles.TEXT_DIM)
		hint.size_flags_vertical = SIZE_SHRINK_CENTER
		none.add_child(hint)
		UiKit.tip(none, "No waystones yet. They drop in PoE2 maps: press %s on one to bring it here. %s" % [ItemBridge.hotkey, UiKit.TIPS.expedition])
		_body.add_child(none)
		return
	if _waystone == "" or not Stronghold.state.armory.has(_waystone):
		_waystone = stones[0].id
	var list := HFlowContainer.new()
	list.add_theme_constant_override("h_separation", 6)
	list.add_theme_constant_override("v_separation", 6)
	_body.add_child(list)
	for stone in stones:
		list.add_child(_waystone_card(stone))

	var stone: Dictionary = Stronghold.state.armory[_waystone]
	var trip := WorldRules.expedition(stone)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 8)
	_body.add_child(title)
	var name_label := UiKit.short_label(str(stone.name), UiKit.LARGE, Tiles.RARITY_COLORS.get(stone.get("rarity", ""), Tiles.TEXT))
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.mouse_filter = MOUSE_FILTER_PASS
	name_label.tooltip_text = "Expedition tier %d, from a tier %d waystone. %s" % [trip.tier, int(stone.get("tier", 0)), UiKit.TIPS.expedition]
	title.add_child(name_label)
	var diff := Stronghold.difficulty(trip)
	title.add_child(UiKit.danger_skulls(diff.word, 18))
	title.add_child(UiKit.label(diff.word, UiKit.LARGE, UiKit.tone_color(diff.tone)))

	# Versus: what the waystone does to your warband, next to what it does to the enemies.
	var details := PackedStringArray()
	for line in trip.lines:
		details.append("%s\n  %s" % [line.text, line.effect])
	var versus := HBoxContainer.new()
	versus.add_theme_constant_override("separation", 6)
	_body.add_child(versus)
	var ours := _versus_side(Tiles.WARBAND, Tiles.GOLD)
	var theirs := _versus_side(Vector2i(29, 6), Tiles.BAD.lightened(0.2))
	versus.add_child(ours)
	versus.add_child(theirs)
	var loot_extra := 0.0
	for entry in WorldRules.expedition_effects(trip):
		var key: String = entry.key
		if key == "rarity":
			loot_extra += float(entry.amount)
			continue
		var side: Container = ours.get_child(0) if key.begins_with("curse") else theirs.get_child(0)
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)
		if key == "curse_res":
			for element in ["fire", "cold", "lightning"]:
				chip.add_child(UiKit.element_icon(element, 14))
		elif key.begins_with("extra_"):
			chip.add_child(UiKit.element_icon(key.trim_prefix("extra_"), 16))
		else:
			chip.add_child(UiKit.icon(EFFECT_ICONS.get(key, Tiles.UNKNOWN), 16))
		var bad_for_you := true
		var value := UiKit.label("%s%d%%" % ["-" if float(entry.amount) < 0.0 else "+", roundi(absf(float(entry.amount)) * (1.0 if key == "curse_res" else 100.0))],
			UiKit.BODY, Tiles.WARN if bad_for_you else Tiles.GOOD)
		value.size_flags_vertical = SIZE_SHRINK_CENTER
		chip.add_child(value)
		UiKit.tip(chip, str(entry.text).substr(0, 1).to_upper() + str(entry.text).substr(1) + ".")
		side.add_child(chip)
	for side in [ours, theirs]:
		var flow: Container = side.get_child(0)
		if flow.get_child_count() == 1:
			flow.add_child(UiKit.label("=", UiKit.BODY, Tiles.TEXT_DIM))
	UiKit.tip(versus, "\n".join(details) if not details.is_empty() else "No mods.")

	var loot_row := HFlowContainer.new()
	loot_row.add_theme_constant_override("h_separation", 12)
	_body.add_child(loot_row)
	for key in trip.loot:
		loot_row.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS[key], "~%s" % UiKit.short(trip.loot[key]), Tiles.TEXT, 18, UiKit.BODY,
			key.capitalize()))
	if loot_extra > 0.0:
		loot_row.add_child(UiKit.icon_text(Tiles.LOOT, "+%d%%" % roundi(loot_extra * 100.0), Tiles.GOOD, 18, UiKit.BODY,
			"The waystone brings %d%% more loot." % roundi(loot_extra * 100.0)))
	var stone_id := _waystone
	_build_warband(trip, true, "Send %s through the waystone", func(members: Array) -> bool:
		return Stronghold.send_expedition(stone_id, members).get("ok", false))
	_build_enemy_info(trip, false)


## A waystone as a card: its icon and tier, a frame in its rarity color, up to four glyphs for its mods.
## The picked one is lit.
func _waystone_card(stone: Dictionary) -> Button:
	var trip := WorldRules.expedition(stone)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	col.add_child(top)
	top.add_child(UiKit.icon(Tiles.WAYSTONE, 28))
	top.add_child(UiKit.label(str(int(stone.get("tier", 0))), UiKit.HUGE, Tiles.TEXT))
	var glyphs := HBoxContainer.new()
	glyphs.add_theme_constant_override("separation", 2)
	glyphs.custom_minimum_size = Vector2(0, 16)
	col.add_child(glyphs)
	for entry in WorldRules.expedition_effects(trip).slice(0, 4):
		var key: String = entry.key
		if key.begins_with("extra_"):
			glyphs.add_child(UiKit.element_icon(key.trim_prefix("extra_"), 14))
		elif key == "curse_res":
			glyphs.add_child(UiKit.element_icon("fire", 14))
		else:
			glyphs.add_child(UiKit.icon(EFFECT_ICONS.get(key, Tiles.UNKNOWN), 14))
	var card := UiKit.rich_button([col], func() -> void:
		_waystone = stone.id
		_chosen.clear()
		_manual = false
		refresh())
	var picked: bool = stone.id == _waystone
	var frame: Color = Tiles.RARITY_COLORS.get(stone.get("rarity", ""), Tiles.TEXT_DIM)
	for state_name in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := UiKit.box(Tiles.BUTTON_SELECTED if picked else (Tiles.BUTTON_HOVER if state_name == "hover" else Tiles.BUTTON), 6, 0)
		style.set_content_margin_all(8)
		style.border_color = frame
		style.set_border_width_all(3 if picked else 1)
		card.add_theme_stylebox_override(state_name, style)
	card.tooltip_text = "%s, tier %d\n%s" % [stone.name, int(stone.get("tier", 0)), "\n".join(PackedStringArray(
		WorldRules.expedition_effects(trip).map(func(e: Dictionary) -> String: return str(e.text))))]
	return card


## One side of the versus strip: an icon for whose side it is, then the effects. The HFlow is child 0.
func _versus_side(cell: Vector2i, tint: Color) -> PanelContainer:
	var side := UiKit.panel(Color(Tiles.PANEL_LIGHT, 0.7), 6)
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 4)
	side.add_child(flow)
	flow.add_child(UiKit.icon(cell, 22, "", tint))
	return side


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
	# Somebody new from this fight: the survivor from the wreck.
	var joined: Dictionary = report.get("joined", {})
	if not joined.is_empty():
		var who := HBoxContainer.new()
		who.add_theme_constant_override("separation", 8)
		column.add_child(who)
		who.add_child(UiKit.portrait({"background": joined.background, "name": joined.name, "level": 1}, 32, true))
		var first := str(joined.name).split(" ")[0]
		who.add_child(UiKit.label("%s crawled out of the wreck%s" % [first, ": waits at the tavern" if joined.get("waits", false)
			else " and joins you"], UiKit.BODY, Tiles.GOOD))

	if defense:
		return card
	var again: Array = report.members.filter(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
	if Stronghold.cleared(report.location):
		pass
	elif again.size() == report.members.size() and Stronghold.location_open(report.location):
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

