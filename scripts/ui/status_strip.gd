class_name StatusStrip
extends PanelContainer
## The glance row under the top bar, in icons and numbers, so one look answers "is anything waiting, and
## when do I look again":
## - left, the guide: six pips for the first steps (or a flag for a goal), the target's icon and a few words;
## - middle, what is on its way: warbands, buildings and raiders as pills that fill up as time passes;
## - right, what waits for you: one icon and a count per kind. Empty means nothing needs you.
## Every pill has its sentence as the tooltip. A chip says its word ("reports 2") until the player has
## clicked that kind once (Settings.learned_chips).

signal navigate(link: Dictionary)
## The guide's current target changed: main points the beacon at it while it is a first step.
signal guide_changed(guide: Dictionary)

const MAX_TIMERS := 3
const MAX_CHIPS := 9

var guide := {}
var _guide_box: HBoxContainer
var _runs_box: HBoxContainer
var _chips: HBoxContainer
## Pills on their way: id -> {"pill", "kind", "start", "end"}.
var _timers := {}
## Chips by attention id, so the guide's beacon can point at one.
var chip_buttons := {}
var _last_guide := {}
var _last_chip_ids := {}
var _ticker := Timer.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, 40)
	var style := UiKit.box(Color(Tiles.PANEL, 0.55), 0, 0)
	style.content_margin_left = 14
	style.content_margin_right = 14
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_guide_box = HBoxContainer.new()
	_guide_box.add_theme_constant_override("separation", 8)
	_guide_box.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_guide_box)
	_runs_box = HBoxContainer.new()
	_runs_box.add_theme_constant_override("separation", 6)
	row.add_child(_runs_box)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 5)
	row.add_child(_chips)

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_tick)
	add_child(_ticker)
	Stronghold.changed.connect(refresh)
	ItemBridge.status_changed.connect(refresh)
	refresh()


func refresh() -> void:
	_build_guide()
	_build_runs()
	_build_chips()


## While the first steps run, only what belongs to the current step shows, so the beacon is the one
## "go here" on screen. Raids never come that early.
static func in_first_steps() -> bool:
	return GuideRules.current(Stronghold.state).kind == "step" and not Settings.guide_hidden


# --- Guide --------------------------------------------------------------------

func _build_guide() -> void:
	UiKit.clear(_guide_box)
	guide = GuideRules.current(Stronghold.state, ItemBridge.hotkey, ItemBridge.last_error.is_empty())
	if guide.hash() != _last_guide.hash():
		_last_guide = guide
		guide_changed.emit(guide if not Settings.guide_hidden else {})
	if Settings.guide_hidden:
		var show := UiKit.quiet("Show guide", func() -> void:
			Settings.set_guide_hidden(false)
			_last_guide = {}
			refresh())
		show.size_flags_vertical = SIZE_SHRINK_CENTER
		_guide_box.add_child(show)
		return
	var open := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			navigate.emit(guide.link)
	if guide.kind == "step":
		var pips := UiKit.pips(int(guide.number) - 1, int(guide.count), Tiles.GOLD, int(guide.number) - 1, 9.0)
		pips.size_flags_vertical = SIZE_SHRINK_CENTER
		UiKit.tip(pips, "First steps: %d of %d done." % [int(guide.number) - 1, int(guide.count)])
		_guide_box.add_child(pips)
	else:
		_guide_box.add_child(UiKit.icon(Tiles.WON, 20, "Your next goal."))
	_guide_box.add_child(UiKit.icon(guide.get("cell", Tiles.UNKNOWN), 22))
	var text := UiKit.short_label(guide.get("short", guide.text), UiKit.BODY, Tiles.TEXT)
	text.custom_minimum_size.x = 120
	text.mouse_filter = MOUSE_FILTER_STOP
	text.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	text.tooltip_text = str(guide.text) + "\n\nClick to go there."
	text.gui_input.connect(open)
	_guide_box.add_child(text)
	if guide.has("place"):
		var diff := Stronghold.difficulty(guide.place)
		var skulls := UiKit.danger_skulls(diff.word, 16)
		skulls.size_flags_vertical = SIZE_SHRINK_CENTER
		_guide_box.add_child(skulls)
	if guide.id == "item" and int(Stronghold.state.stats.get("club", 0)) == 0:
		# No PoE2 item at hand yet (PoE2 not started, a fresh character): the wreck's club, so nobody waits.
		var club := UiKit.rich_button([Tiles.CLASS_ICONS["One Hand Maces"], "Or take a club"], func() -> void: Stronghold.take_club(),
			"QuietButton")
		club.tooltip_text = "No PoE2 item at hand yet? Take a plain wooden club from the wreck.\n%s still brings better gear any time." \
			% ItemBridge.hotkey
		club.size_flags_vertical = SIZE_SHRINK_CENTER
		_guide_box.add_child(club)
	var hide := UiKit.quiet("", func() -> void:
		Settings.set_guide_hidden(true)
		_last_guide = {}
		refresh())
	hide.icon = Tiles.texture(Tiles.CLOSE)
	hide.add_theme_constant_override("icon_max_width", 12)
	hide.tooltip_text = "Hide the guide. It comes back with Show guide."
	hide.size_flags_vertical = SIZE_SHRINK_CENTER
	_guide_box.add_child(hide)


# --- On its way: warbands, buildings, raiders ------------------------------------

func _build_runs() -> void:
	UiKit.clear(_runs_box)
	_timers.clear()
	var timers: Array = []
	var incoming: Dictionary = Stronghold.state.raid.incoming
	if not incoming.is_empty():
		timers.append({"id": "raid", "kind": "raid", "start": float(incoming.seen), "end": float(incoming.arrive)})
	for run in Stronghold.state.runs.values():
		timers.append({"id": run.id, "kind": "run", "start": float(run.start), "end": float(run.end)})
	for building_id in Stronghold.state.buildings:
		var b: Dictionary = Stronghold.state.buildings[building_id]
		if not b.build.is_empty():
			timers.append({"id": building_id, "kind": "build", "start": float(b.build.get("start", b.build.end)), "end": float(b.build.end)})
	timers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.end < b.end)
	# The planned build waits at the end: it has no time yet, only how much of its price is there.
	var planned: Dictionary = Stronghold.state.get("plan", {})
	if not planned.is_empty() and Stronghold.state.buildings.has(planned.building):
		timers.append({"id": "plan", "kind": "plan", "start": 0.0, "end": INF})
	for i in mini(timers.size(), MAX_TIMERS):
		var timer: Dictionary = timers[i]
		var pill: Pill
		if timer.kind == "raid":
			var verdict := RaidRules.verdict(float(incoming.get("hold", 0.0)))
			pill = UiKit.pill(Tiles.SHIELD, "", verdict[1], func() -> void: navigate.emit({"tab": "Stronghold", "building": "walls"}),
				0.0, verdict[2] == "split")
			pill.set_shield(verdict[2])
			pill.fill_color = UiKit.tone_color(verdict[1])
			pill.tooltip_text = "Raiders from %s are on their way. %s" % [incoming.place.name,
				"The walls and the fighters at home should hold them." if verdict[2] != "split"
				else "The walls may fall: keep fighters home, or pay them to turn back."]
		elif timer.kind == "run":
			var run: Dictionary = Stronghold.state.runs[timer.id]
			var where: String = WorldRules.run_place(run).get("name", "far lands")
			var link := {"tab": "War Table", "location": run.location}
			if not WorldRules.LOCATIONS.has(run.location):
				link = {"tab": "War Table", "expeditions": true}
			pill = UiKit.pill(Tiles.WARBAND, "", "gold", func() -> void: navigate.emit(link), 0.0, false, Tiles.GOLD)
			pill.tooltip_text = "%d fighters raiding %s." % [run.members.size(), where]
			if run.get("repeat", false):
				pill.tooltip_text += " They keep going after each win (%s so far)." % UiKit.plural(
					int(run.get("streak", {}).get("wins", 0)), "win")
		elif timer.kind == "plan":
			var pb: Dictionary = Stronghold.state.buildings[planned.building]
			var price := StrongholdRules.cost(pb.kind, int(pb.level) + 1)
			var wait := StrongholdRules.minutes_to_afford(Stronghold.state, price)
			pill = UiKit.pill(StrongholdRules.icon(pb.kind, int(pb.level) + 1), "", "gold",
				func() -> void: navigate.emit({"tab": "Stronghold", "building": planned.building}), _have_share(price), true)
			pill.tooltip_text = "Planned: the %s, level %d. It starts by itself when a builder is free and the stores have enough%s." % [
				StrongholdRules.building_name(pb.kind).to_lower(), int(pb.level) + 1,
				" (about %s)" % UiKit.duration(wait * 60.0) if wait > 0.0 and wait < INF else ""]
			_runs_box.add_child(pill)
			continue
		else:
			var b: Dictionary = Stronghold.state.buildings[timer.id]
			var what := StrongholdRules.building_name(b.kind)
			pill = UiKit.pill(Tiles.BUILDER, "", "gold", func() -> void: navigate.emit({"tab": "Stronghold", "building": timer.id}), 0.0)
			pill.tooltip_text = "Building the %s." % what.to_lower() if int(b.level) == 0 \
				else "Upgrading the %s to level %d." % [what.to_lower(), b.build.to]
		_runs_box.add_child(pill)
		_timers[timer.id] = {"pill": pill, "kind": timer.kind, "start": timer.start, "end": timer.end}
	if timers.size() > MAX_TIMERS:
		var rest := PackedStringArray()
		for i in range(MAX_TIMERS, timers.size()):
			rest.append("%s in %s" % [timers[i].kind, UiKit.duration(float(timers[i].end) - Stronghold.state.clock)])
		_runs_box.add_child(UiKit.tip(UiKit.label("+%d" % (timers.size() - MAX_TIMERS), UiKit.SMALL, Tiles.TEXT_DIM), "\n".join(rest)))
	_tick()


## How much of a price the stores hold now, 0 to 1 (the least covered part counts).
static func _have_share(price: Dictionary) -> float:
	var share := 1.0
	for key in price:
		var have: float = float(Stronghold.state.gold) if key == "gold" else float(Stronghold.state.resources.get(key, 0))
		share = minf(share, have / maxf(float(price[key]), 1.0))
	return clampf(share, 0.0, 1.0)


## Once a second: the time on each pill and how far its bar has filled.
func _tick() -> void:
	var now: float = Stronghold.state.clock
	for timer_id in _timers:
		var entry: Dictionary = _timers[timer_id]
		var end := float(entry.end)
		if entry.kind == "run":
			end = float(Stronghold.state.runs.get(timer_id, {}).get("end", end))
		elif entry.kind == "raid":
			end = float(Stronghold.state.raid.incoming.get("arrive", end))
		var span := maxf(end - float(entry.start), 1.0)
		var pill: Pill = entry.pill
		pill.text = UiKit.duration(end - now)
		pill.set_fill(clampf((now - float(entry.start)) / span, 0.0, 1.0))


# --- Waiting for you ----------------------------------------------------------

func _build_chips() -> void:
	UiKit.clear(_chips)
	chip_buttons.clear()
	var items: Array = Stronghold.attention().filter(func(entry: Dictionary) -> bool: return not entry.has("on"))
	if in_first_steps():
		var tab: String = GuideRules.current(Stronghold.state).link.tab
		items = items.filter(func(entry: Dictionary) -> bool: return entry.tab == tab)
	var ids := {}
	for i in items.size():
		var entry: Dictionary = items[i]
		ids[entry.id] = true
		if i >= MAX_CHIPS:
			continue
		var number := int(entry.get("number", entry.count))
		var text := str(number) if number > 0 else ""
		if not Settings.learned_chips.has(entry.id):
			text = (str(entry.word) + " " + text).strip_edges()
		var chip_id: String = entry.id
		var chip := UiKit.pill(Tiles.named(str(entry.get("icon", "unknown"))), text, entry.tone, func() -> void:
			Settings.learn_chip(chip_id)
			navigate.emit(entry.link))
		chip.tooltip_text = "%s\n%s" % [entry.text, entry.tip]
		_chips.add_child(chip)
		chip_buttons[chip_id] = chip
		if not _last_chip_ids.has(entry.id) and entry.tone != "info":
			(func() -> void: UiKit.pop(chip, 1.15)).call_deferred()
	if items.size() > MAX_CHIPS:
		var rest := PackedStringArray()
		for i in range(MAX_CHIPS, items.size()):
			rest.append(items[i].text)
		_chips.add_child(UiKit.tip(UiKit.label("+%d" % (items.size() - MAX_CHIPS), UiKit.SMALL, Tiles.TEXT_DIM), "\n".join(rest)))
	_last_chip_ids = ids


## Where a chip is on screen, for the guide's beacon. Empty when it is not shown.
func chip_rect(chip_id: String) -> Rect2:
	var chip: Control = chip_buttons.get(chip_id)
	if chip == null or not is_instance_valid(chip) or not chip.is_visible_in_tree():
		return Rect2()
	return chip.get_global_rect()


## What waits in each tab, for the badges: {tab: {"count", "bad"}}. bad means something bad waits there,
## which the badge shows as a red "!" so red is never the only sign. During the first steps only the step's
## tab gets a badge.
static func tab_counts() -> Dictionary:
	var counts := {}
	var only := ""
	if in_first_steps():
		only = GuideRules.current(Stronghold.state).link.tab
	for entry in Stronghold.attention():
		if only != "" and entry.tab != only:
			continue
		var slot: Dictionary = counts.get(entry.tab, {"count": 0, "bad": false})
		slot.count = int(slot.count) + int(entry.count)
		if entry.tone == "bad":
			slot.bad = true
		counts[entry.tab] = slot
	return counts
