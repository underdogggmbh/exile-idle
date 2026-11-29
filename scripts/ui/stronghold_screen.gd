class_name StrongholdScreen
extends HBoxContainer
## The stronghold tab: the map of the base on the left, and on the right whatever is selected:
## an overview (stores, workers, builders), an empty plot with what can be built, or a building with
## its upgrade, its workers and, for the infirmary, its patients.

signal navigate(link: Dictionary)

const LINKS := {
	"tavern": ["Open the tavern", {"tab": "Tavern"}],
	"war_table": ["Open the war table", {"tab": "War Table"}],
	"barracks": ["Open the company", {"tab": "Company"}],
	"armory": ["Open the company", {"tab": "Company"}],
}

var selected := ""
var _map: StrongholdMap
var _body: VBoxContainer
var _countdowns: Array = []


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_map = StrongholdMap.new()
	_map.size_flags_horizontal = SIZE_EXPAND_FILL
	_map.size_flags_stretch_ratio = 1.15
	_map.selection_changed.connect(select)
	add_child(_map)

	var panel := UiKit.panel(Tiles.PANEL, 14)
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(500, 0)
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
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
	refresh()


## target: "" for the overview, a building id, "armory" or "plot:N".
func select(target: String) -> void:
	if target.begins_with("p") and not target.begins_with("plot:") and not Stronghold.state.buildings.has(target):
		target = "plot:" + target.trim_prefix("p")
	selected = target
	refresh()


## For the guide: opens the first empty plot, so the build list is right there.
func select_empty_plot() -> void:
	for plot in StrongholdRules.plots(Stronghold.state):
		if not Stronghold.state.buildings.has("p%d" % plot):
			select("plot:%d" % plot)
			return
	select("")


func refresh() -> void:
	if selected != "" and not selected.begins_with("plot:") and selected != "armory" and not Stronghold.state.buildings.has(selected):
		selected = ""
	_map.selected = selected
	_map.queue_redraw()
	UiKit.clear(_body)
	_countdowns.clear()
	if selected == "":
		_overview()
	else:
		var back := UiKit.quiet("Back to the overview", func() -> void: select(""))
		back.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(back)
		if selected == "armory":
			_armory()
		elif selected.begins_with("plot:"):
			_plot(int(selected.trim_prefix("plot:")))
		else:
			_building(selected)


func _tick() -> void:
	for entry in _countdowns:
		var b: Dictionary = Stronghold.state.buildings.get(entry.building, {})
		if b.is_empty() or b.build.is_empty():
			continue
		var span: float = maxf(float(b.build.end) - float(b.build.start), 1.0)
		entry.bar.value = clampf((Stronghold.state.clock - float(b.build.start)) / span, 0.0, 1.0)
		entry.label.text = "Done in %s" % UiKit.duration(float(b.build.end) - Stronghold.state.clock)


# --- Overview -----------------------------------------------------------------

func _overview() -> void:
	var state: Dictionary = Stronghold.state
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)
	head.add_child(Tiles.icon_rect(StrongholdRules.icon("keep", StrongholdRules.keep_level(state)), 40))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	titles.add_child(UiKit.label("Your %s" % StrongholdRules.stage(state).to_lower(), UiKit.TITLE))
	titles.add_child(UiKit.label("Keep level %d of %d" % [StrongholdRules.keep_level(state), StrongholdRules.max_level("keep")],
		UiKit.SMALL, Tiles.TEXT_DIM))
	var hint := UiKit.label("Click an empty plot (+) to build. Click a building to upgrade it.", UiKit.BODY, Tiles.GOLD)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(hint)

	_body.add_child(UiKit.tip(UiKit.heading("Stores (the keep holds %d of each)" % StrongholdRules.storage(state)), UiKit.TIPS.storage))
	var made := StrongholdRules.production_per_hour(state)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	_body.add_child(grid)
	for key in StrongholdRules.RESOURCES:
		grid.add_child(Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 22))
		var name_label := UiKit.label(key.capitalize(), UiKit.BODY)
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(name_label)
		var have := int(state.resources.get(key, 0))
		var full := have >= StrongholdRules.storage(state)
		grid.add_child(UiKit.label("%d / %d" % [have, StrongholdRules.storage(state)], UiKit.BODY, Tiles.WARN if full else Tiles.TEXT))
		var rate: float = made.get(key, 0.0)
		var rate_text := "+%d per hour" % roundi(rate) if rate > 0.0 else "from raids"
		if key == "provisions":
			rate_text = "+%d, eaten %s per hour" % [roundi(rate), str(Stronghold.food_per_hour())]
		grid.add_child(UiKit.label(rate_text, UiKit.SMALL, Tiles.TEXT_DIM))

	_body.add_child(UiKit.tip(UiKit.heading("Workers"), UiKit.TIPS.workers))
	var free := StrongholdRules.workers_free(state)
	var workers := UiKit.label("%d working, %d idle." % [StrongholdRules.workers_assigned(state), free], UiKit.BODY,
		Tiles.WARN if free > 0 and StrongholdRules.open_slots(state) > 0 else Tiles.TEXT)
	_body.add_child(workers)
	var more := UiKit.label("More workers: put captives to work at the tavern. Every keep upgrade brings settlers.", UiKit.SMALL, Tiles.TEXT_DIM)
	more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(more)

	_body.add_child(UiKit.tip(UiKit.heading("Builders"), UiKit.TIPS.builders))
	_body.add_child(UiKit.label("%d of %d busy." % [StrongholdRules.builders_busy(state), StrongholdRules.builders(state)], UiKit.BODY))
	for building_id in state.buildings:
		var b: Dictionary = state.buildings[building_id]
		if not b.build.is_empty():
			_body.add_child(_construction(building_id))
	var gold := UiKit.label("The keep brings %d gold per hour." % roundi(StrongholdRules.gold_per_hour(state)), UiKit.SMALL, Tiles.TEXT_DIM)
	_body.add_child(gold)


# --- Plots --------------------------------------------------------------------

func _plot(plot: int) -> void:
	var state: Dictionary = Stronghold.state
	if plot >= StrongholdRules.plots(state):
		_body.add_child(UiKit.label("Locked plot", UiKit.TITLE))
		var need := 2
		while need <= StrongholdRules.max_level("keep") and StrongholdRules.info("keep", need).plots <= plot:
			need += 1
		var text := UiKit.label("Opens when the keep reaches %s." % StrongholdRules.STAGES[mini(need, 4) - 1], UiKit.BODY, Tiles.TEXT_DIM)
		_body.add_child(text)
		var keep := UiKit.button("Show the keep", func() -> void: select("keep"))
		keep.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(keep)
		return
	_body.add_child(UiKit.label("Empty plot", UiKit.TITLE))
	_body.add_child(UiKit.label("What should go here?", UiKit.BODY, Tiles.TEXT_DIM))
	for kind in StrongholdRules.PLOT_KINDS:
		_body.add_child(_build_card(plot, kind))


func _build_card(plot: int, kind: String) -> Control:
	var state: Dictionary = Stronghold.state
	var problem := StrongholdRules.build_problem(state, plot, kind)
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	row.add_child(Tiles.icon_rect(StrongholdRules.icon(kind), 36))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(UiKit.label(StrongholdRules.building_name(kind), UiKit.LARGE))
	var text := UiKit.label("%s %s" % [StrongholdRules.BUILDINGS[kind].text, StrongholdRules.effect_text(kind, 1)], UiKit.SMALL, Tiles.TEXT_DIM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	column.add_child(_cost_row(StrongholdRules.cost(kind, 1), StrongholdRules.build_minutes(kind, 1)))
	if problem != "":
		var why := UiKit.label(problem, UiKit.SMALL, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(why)
	var build := UiKit.primary("Build", func() -> void:
		if Stronghold.build(plot, kind).get("ok", false):
			select("p%d" % plot))
	build.disabled = problem != ""
	build.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(build)
	return card


# --- Buildings ----------------------------------------------------------------

func _building(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var b: Dictionary = state.buildings[building_id]
	var lvl := int(b.level)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)
	head.add_child(Tiles.icon_rect(StrongholdRules.icon(b.kind, maxi(lvl, 1)), 40))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	titles.add_child(UiKit.label(StrongholdRules.building_name(b.kind), UiKit.TITLE))
	var sub := "Level %d of %d" % [lvl, StrongholdRules.max_level(b.kind)] if lvl > 0 else "Being built"
	if b.kind == "keep":
		sub += ", %s" % StrongholdRules.stage(state)
	titles.add_child(UiKit.label(sub, UiKit.SMALL, Tiles.TEXT_DIM))
	var about := UiKit.label(StrongholdRules.BUILDINGS[b.kind].text, UiKit.BODY)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(about)
	if lvl > 0:
		var now := UiKit.label("Now: " + StrongholdRules.effect_text(b.kind, lvl), UiKit.BODY, Tiles.GOOD)
		now.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(now)

	if StrongholdRules.BUILDINGS[b.kind].has("makes") and lvl > 0:
		_body.add_child(_workers_row(building_id))
	if b.kind == "infirmary" and lvl > 0:
		_patients()

	if not b.build.is_empty():
		_body.add_child(_construction(building_id))
	elif lvl < StrongholdRules.max_level(b.kind):
		_body.add_child(UiKit.heading("Next: level %d" % (lvl + 1)))
		var next := UiKit.label(StrongholdRules.effect_text(b.kind, lvl + 1), UiKit.BODY)
		next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(next)
		_body.add_child(_cost_row(StrongholdRules.cost(b.kind, lvl + 1), StrongholdRules.build_minutes(b.kind, lvl + 1)))
		var problem := StrongholdRules.upgrade_problem(state, building_id)
		if problem != "":
			var why := UiKit.label(problem, UiKit.SMALL, Tiles.WARN)
			why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_body.add_child(why)
		var upgrade := UiKit.primary("Upgrade to level %d" % (lvl + 1), func() -> void: Stronghold.upgrade_building(building_id))
		upgrade.disabled = problem != ""
		upgrade.custom_minimum_size = Vector2(0, 40)
		_body.add_child(upgrade)
	else:
		_body.add_child(UiKit.label("Fully upgraded.", UiKit.BODY, Tiles.TEXT_DIM))

	if LINKS.has(b.kind):
		var go := UiKit.button(LINKS[b.kind][0], func() -> void: navigate.emit(LINKS[b.kind][1]))
		go.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(go)
	if int(b.plot) >= 0 and b.build.is_empty():
		var name_lower := StrongholdRules.building_name(b.kind).to_lower()
		var tear := UiKit.danger("Tear down", func() -> void:
			Modal.ask(self, "Tear down the %s?" % name_lower,
				"The plot becomes free, its workers come back, and you get half of what it cost to build.",
				"Tear down", func() -> void: Stronghold.demolish(building_id)))
		tear.size_flags_horizontal = SIZE_SHRINK_END
		_body.add_child(tear)


func _armory() -> void:
	_body.add_child(UiKit.label("Armory", UiKit.TITLE))
	var text := UiKit.label(StrongholdRules.ARMORY.text, UiKit.BODY)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(text)
	var go := UiKit.button(LINKS.armory[0], func() -> void: navigate.emit(LINKS.armory[1]))
	go.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_body.add_child(go)


func _workers_row(building_id: String) -> Control:
	var state: Dictionary = Stronghold.state
	var b: Dictionary = state.buildings[building_id]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(UiKit.tip(UiKit.heading("Workers"), UiKit.TIPS.workers))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var minus := UiKit.button("-", func() -> void: Stronghold.assign_workers(building_id, -1))
	minus.custom_minimum_size = Vector2(36, 0)
	minus.disabled = int(b.workers) <= 0
	minus.tooltip_text = "Take a worker out."
	row.add_child(minus)
	row.add_child(UiKit.label("%d of %d" % [b.workers, StrongholdRules.slots(state, building_id)], UiKit.LARGE))
	var plus := UiKit.button("+", func() -> void: Stronghold.assign_workers(building_id, 1))
	plus.custom_minimum_size = Vector2(36, 0)
	plus.disabled = int(b.workers) >= StrongholdRules.slots(state, building_id) or StrongholdRules.workers_free(state) <= 0
	plus.tooltip_text = "Put an idle worker here." if StrongholdRules.workers_free(state) > 0 else "No idle workers."
	row.add_child(plus)
	var makes: String = StrongholdRules.BUILDINGS[b.kind].makes
	var output := UiKit.label("makes %d %s per hour" % [roundi(StrongholdRules.output_per_hour(state, building_id)), makes],
		UiKit.BODY, Tiles.GOLD)
	output.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(output)
	box.add_child(UiKit.label("%d idle workers in the stronghold." % StrongholdRules.workers_free(state), UiKit.SMALL, Tiles.TEXT_DIM))
	return box


func _patients() -> void:
	var state: Dictionary = Stronghold.state
	_body.add_child(UiKit.heading("Patients"))
	var wounded: Array = state.fighters.values().filter(func(f: Dictionary) -> bool: return Progression.is_wounded(f))
	if wounded.is_empty():
		_body.add_child(UiKit.label("Nobody is wounded.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	var in_bed: Array = Stronghold.patients().map(func(f: Dictionary) -> String: return f.id)
	var medicine := Stronghold.best_medicine()
	for f in wounded:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		var where := "in a bed" if f.id in in_bed else "waiting for a bed"
		var text := UiKit.short_label("%s: %s, heals in %s, %s" % [f.name.split(" ")[0], f.wound.name.to_lower(),
			UiKit.duration(float(f.wound.until) - state.clock), where], UiKit.BODY, Tiles.BAD)
		row.add_child(text)
		if not medicine.is_empty():
			var treat := UiKit.button("Treat", func() -> void: Stronghold.treat(f.id, medicine.item))
			treat.tooltip_text = "Uses the %s from the armory: the wound heals %d%% sooner." % [
				state.armory[medicine.item].name, roundi(medicine.cut * 100.0)]
			row.add_child(treat)
	if medicine.is_empty():
		var hint := UiKit.label("Spare flasks in the armory can be used as medicine.", UiKit.SMALL, Tiles.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(hint)


func _construction(building_id: String) -> Control:
	var b: Dictionary = Stronghold.state.buildings[building_id]
	var box := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	box.add_child(column)
	var what := "Building the %s" % StrongholdRules.building_name(b.kind).to_lower() if int(b.level) == 0 \
		else "Upgrading the %s to level %d" % [StrongholdRules.building_name(b.kind).to_lower(), b.build.to]
	column.add_child(UiKit.label(what, UiKit.BODY, Tiles.GOLD))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("fill", UiKit.box(Tiles.GOLD.darkened(0.25), 3))
	column.add_child(bar)
	var row := HBoxContainer.new()
	column.add_child(row)
	var left := UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(left)
	var cancel := UiKit.quiet("Cancel", func() -> void: Stronghold.cancel_build(building_id))
	cancel.tooltip_text = "Stop and get back everything it cost."
	row.add_child(cancel)
	_countdowns.append({"building": building_id, "bar": bar, "label": left})
	_tick()
	return box


## Icons and amounts, red where you do not have enough, then how long it takes.
func _cost_row(price: Dictionary, minutes: float) -> Control:
	var state: Dictionary = Stronghold.state
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	var gap := StrongholdRules.missing(state, price)
	for key in price:
		var cell: Vector2i = Tiles.COIN if key == "gold" else Tiles.RESOURCE_ICONS[key]
		row.add_child(UiKit.tip(Tiles.icon_rect(cell, 20), key.capitalize()))
		row.add_child(UiKit.label(str(price[key]), UiKit.BODY, Tiles.BAD if gap.has(key) else Tiles.TEXT))
	row.add_child(UiKit.label("  takes %s" % UiKit.duration(minutes * 60.0), UiKit.SMALL, Tiles.TEXT_DIM))
	return row
