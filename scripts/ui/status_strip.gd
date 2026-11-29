class_name StatusStrip
extends PanelContainer
## The glance row under the top bar. Left: the next step or goal. Middle: warbands that are out and
## when they come back. Right: everything waiting for you. Empty right side means nothing needs you.

signal navigate(link: Dictionary)
## The guide's current target changed: main points at that tab while it is a first step.
signal guide_changed(guide: Dictionary)

const MAX_CHIPS := 3
const MAX_RUNS := 2

var _guide_box: HBoxContainer
var _runs_box: HBoxContainer
var _chips: HBoxContainer
var _run_labels := {}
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
	_runs_box.add_theme_constant_override("separation", 8)
	row.add_child(_runs_box)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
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


# --- Guide --------------------------------------------------------------------

func _build_guide() -> void:
	UiKit.clear(_guide_box)
	var guide := GuideRules.current(Stronghold.state, ItemBridge.hotkey, ItemBridge.last_error.is_empty())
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
	var prefix := "Goal:"
	if guide.kind == "step":
		prefix = "First steps %d/%d:" % [guide.number, guide.count]
	var head := UiKit.label(prefix, UiKit.SMALL, Tiles.GOLD)
	_guide_box.add_child(head)
	var text := UiKit.short_label(guide.text, UiKit.BODY, Tiles.TEXT)
	text.custom_minimum_size.x = 240
	text.mouse_filter = MOUSE_FILTER_STOP
	text.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	text.tooltip_text = guide.text + "\n\nClick to go there."
	text.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			navigate.emit(guide.link))
	_guide_box.add_child(text)
	var hide := UiKit.quiet("Hide guide", func() -> void:
		Settings.set_guide_hidden(true)
		_last_guide = {}
		refresh())
	hide.tooltip_text = "Hide the guide. It comes back with Show guide."
	hide.size_flags_vertical = SIZE_SHRINK_CENTER
	_guide_box.add_child(hide)


# --- Warbands out and constructions -------------------------------------------

## Everything with a timer, soonest first: warbands coming back and buildings going up.
func _build_runs() -> void:
	UiKit.clear(_runs_box)
	_run_labels.clear()
	var timers: Array = []
	var incoming: Dictionary = Stronghold.state.raid.incoming
	if not incoming.is_empty():
		timers.append({"id": "raid", "end": -1.0, "kind": "raid"})
	for run in Stronghold.state.runs.values():
		timers.append({"id": run.id, "end": float(run.end), "kind": "run"})
	for building_id in Stronghold.state.buildings:
		var b: Dictionary = Stronghold.state.buildings[building_id]
		if not b.build.is_empty():
			timers.append({"id": building_id, "end": float(b.build.end), "kind": "build"})
	timers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.end < b.end)
	if timers.is_empty():
		var none := UiKit.label("No warbands out", UiKit.SMALL, Tiles.TEXT_DIM)
		none.size_flags_vertical = SIZE_SHRINK_CENTER
		_runs_box.add_child(none)
		return
	for i in mini(timers.size(), MAX_RUNS):
		var timer: Dictionary = timers[i]
		var chip: Button
		var what := ""
		if timer.kind == "raid":
			what = "Raiders"
			var holds := float(incoming.get("hold", 0.0)) >= RaidRules.HOLD_ENOUGH
			var verdict := RaidRules.verdict(float(incoming.get("hold", 0.0)))
			chip = UiKit.chip("", verdict[1], func() -> void: navigate.emit({"tab": "Stronghold", "building": "walls"}))
			chip.icon = Tiles.texture(Tiles.SHIELD if verdict[2] == "whole" else StrongholdMap.WARNING)
			chip.tooltip_text = "%s are on their way. %s" % [incoming.place.name,
				"The walls and the fighters at home should hold them." if holds else "The walls may fall: keep fighters home, or pay them to turn back."]
		elif timer.kind == "run":
			var run: Dictionary = Stronghold.state.runs[timer.id]
			what = WorldRules.run_place(run).get("name", "far lands")
			var link := {"tab": "War Table", "location": run.location}
			if not WorldRules.LOCATIONS.has(run.location):
				link = {"tab": "War Table", "expeditions": true}
			chip = UiKit.chip("", "gold", func() -> void: navigate.emit(link))
			chip.icon = Tiles.texture(Tiles.PERSON)
			chip.tooltip_text = "%d fighters raiding %s." % [run.members.size(), what]
		else:
			var b: Dictionary = Stronghold.state.buildings[timer.id]
			what = StrongholdRules.building_name(b.kind)
			chip = UiKit.chip("", "gold", func() -> void: navigate.emit({"tab": "Stronghold", "building": timer.id}))
			chip.icon = Tiles.texture(Vector2i(42, 5))
			chip.tooltip_text = "Building the %s." % what.to_lower() if int(b.level) == 0 \
				else "Upgrading the %s to level %d." % [what.to_lower(), b.build.to]
		chip.add_theme_constant_override("icon_max_width", 16)
		_runs_box.add_child(chip)
		_run_labels[timer.id] = {"button": chip, "place": what, "kind": timer.kind}
	if timers.size() > MAX_RUNS:
		_runs_box.add_child(UiKit.label("+%d more" % (timers.size() - MAX_RUNS), UiKit.SMALL, Tiles.TEXT_DIM))
	_tick()


func _tick() -> void:
	for timer_id in _run_labels:
		var entry: Dictionary = _run_labels[timer_id]
		var end := 0.0
		if entry.kind == "raid":
			var incoming: Dictionary = Stronghold.state.raid.incoming
			if not incoming.is_empty():
				entry.button.text = "Raiders, here in %s" % UiKit.duration(float(incoming.arrive) - Stronghold.state.clock)
		elif entry.kind == "run":
			end = float(Stronghold.state.runs.get(timer_id, {}).get("end", 0.0))
			entry.button.text = "%s, back in %s" % [entry.place, UiKit.duration(end - Stronghold.state.clock)]
		else:
			var b: Dictionary = Stronghold.state.buildings.get(timer_id, {})
			if b.is_empty() or b.build.is_empty():
				continue
			end = float(b.build.end)
			entry.button.text = "%s, done in %s" % [entry.place, UiKit.duration(end - Stronghold.state.clock)]


# --- Waiting for you ----------------------------------------------------------

func _build_chips() -> void:
	UiKit.clear(_chips)
	var items := Stronghold.attention()
	var ids := {}
	for i in items.size():
		ids[items[i].id] = true
		if i >= MAX_CHIPS:
			continue
		var entry: Dictionary = items[i]
		var chip := UiKit.chip(entry.text, entry.tone, func() -> void: navigate.emit(entry.link))
		chip.tooltip_text = entry.tip
		_chips.add_child(chip)
		if not _last_chip_ids.has(entry.id) and entry.tone != "info":
			(func() -> void: UiKit.pop(chip, 1.15)).call_deferred()
	if items.size() > MAX_CHIPS:
		var more := UiKit.label("+%d" % (items.size() - MAX_CHIPS), UiKit.SMALL, Tiles.TEXT_DIM)
		var rest := PackedStringArray()
		for i in range(MAX_CHIPS, items.size()):
			rest.append(items[i].text)
		UiKit.tip(more, "\n".join(rest))
		_chips.add_child(more)
	if items.is_empty():
		_chips.add_child(UiKit.label("Nothing waiting", UiKit.SMALL, Tiles.TEXT_DIM))
	_last_chip_ids = ids


## How many things wait in each tab, for the badges.
static func tab_counts() -> Dictionary:
	var counts := {}
	for entry in Stronghold.attention():
		if int(entry.count) > 0:
			counts[entry.tab] = counts.get(entry.tab, 0) + int(entry.count)
	return counts
