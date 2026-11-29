class_name StrongholdScreen
extends HBoxContainer
## The stronghold tab: the map of the base on the left, and on the right whatever is selected:
## an overview (stores, workers, builders), an empty plot with what can be built, or a building with
## its upgrade, its workers, and what it does: patients, crafting and salvage, trading, trophies.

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
var _orb := ""
var _last_craft := ""
## The item the last orb went on. It stays on top after the craft, even when the orb no longer fits it.
var _last_item := ""
var _flash_item := ""
var _market_label: Label
var _market_hour := -1
var _raid_label: Label
var _market_lots := 1
var _skill_fighter := ""
## The Build button the guide points at, when the build list is open.
var _guide_button: Button
var _cutting := ""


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


## Where the guide's beacon goes on this screen: the green Build button when the build list is open, else
## the first empty plot on the map.
func guide_rect(step_id: String) -> Rect2:
	if step_id != "build":
		return Rect2()
	if _guide_button != null and is_instance_valid(_guide_button) and _guide_button.is_visible_in_tree():
		return _guide_button.get_global_rect()
	for plot in StrongholdRules.plots(Stronghold.state):
		if not Stronghold.state.buildings.has("p%d" % plot):
			return _map.target_rect("plot:%d" % plot)
	return Rect2()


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
	_guide_button = null
	UiKit.clear(_body)
	_countdowns.clear()
	_market_label = null
	_raid_label = null
	if selected != "" and not Stronghold.state.buildings.get(selected, {}).get("kind", "") == "forge":
		_last_craft = ""
		_last_item = ""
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
	if _raid_label != null and is_instance_valid(_raid_label):
		var incoming: Dictionary = Stronghold.state.raid.incoming
		if incoming.is_empty():
			refresh()
			return
		_raid_label.text = "here in %s" % UiKit.duration(float(incoming.arrive) - Stronghold.state.clock)
	if _market_label != null and is_instance_valid(_market_label):
		if floori(float(Stronghold.state.clock) / 3600.0) != _market_hour:
			refresh()
			return
		_market_label.text = "New prices in %s" % UiKit.duration(StrongholdRules.market_minutes_left(Stronghold.state) * 60.0)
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
			var eaten := String.num(Stronghold.food_per_hour(), 1).trim_suffix(".0")
			rate_text = "+%d, eaten %s per hour" % [roundi(rate), eaten] if rate > 0.0 else "eaten %s per hour" % eaten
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

	_body.add_child(UiKit.tip(UiKit.heading("Defense"), UiKit.TIPS.raid))
	var mood := RaidRules.mood(state)
	var defense := HBoxContainer.new()
	defense.add_theme_constant_override("separation", 8)
	_body.add_child(defense)
	if not state.raid.incoming.is_empty():
		defense.add_child(UiKit.label("%s are on their way." % state.raid.incoming.place.name, UiKit.BODY, Tiles.BAD))
	else:
		defense.add_child(UiKit.label("%s. Rivals: %s." % [RaidRules.walls(state).name, str(mood[0]).to_lower()], UiKit.BODY,
			UiKit.tone_color(mood[1])))
	var walls := UiKit.quiet("Show the walls", func() -> void: select("walls"))
	defense.add_child(walls)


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
	# One green button: the building the guide asks for, or else the first one you can build now.
	var pick := ""
	var guide := GuideRules.current(state)
	if str(guide.id).begins_with("build_") and StrongholdRules.build_problem(state, plot, str(guide.id).trim_prefix("build_")) == "":
		pick = str(guide.id).trim_prefix("build_")
	for kind in StrongholdRules.PLOT_KINDS:
		if pick == "" and StrongholdRules.build_problem(state, plot, kind) == "":
			pick = kind
	# Kinds that need a bigger keep go in one line per stage; a single building you already have is left out.
	var later := {}
	for kind in StrongholdRules.PLOT_KINDS:
		if StrongholdRules.BUILDINGS[kind].get("single", false) and state.buildings.values().any(
				func(b: Dictionary) -> bool: return b.kind == kind):
			continue
		var need := StrongholdRules.keep_needed(kind, 1)
		if StrongholdRules.keep_level(state) < need:
			if not later.has(need):
				later[need] = PackedStringArray()
			later[need].append(StrongholdRules.building_name(kind).to_lower())
			continue
		_body.add_child(_build_card(plot, kind, kind == pick))
	for need in later:
		_body.add_child(_wrapped("Opens with the %s: %s." % [StrongholdRules.STAGES[need - 1], ", ".join(later[need])],
			UiKit.SMALL, Tiles.TEXT_DIM))


func _build_card(plot: int, kind: String, main: bool = false) -> Control:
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
	var on_build := func() -> void:
		if Stronghold.build(plot, kind).get("ok", false):
			select("p%d" % plot)
	var build := UiKit.primary("Build", on_build) if main else UiKit.button("Build", on_build)
	if main:
		_guide_button = build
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
	if b.kind == "barracks" and lvl > 0:
		_drill_master()
	if b.kind == "infirmary" and lvl > 0:
		_patients()
	if lvl > 0:
		match b.kind:
			"forge":
				_forge(building_id)
			"market":
				_market()
			"trophy_hall":
				_trophies()
			"walls":
				_walls()
			"library":
				_library(building_id)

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
		upgrade.custom_minimum_size = Vector2(320, 40)
		upgrade.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(upgrade)
	else:
		_body.add_child(UiKit.label("Fully upgraded.", UiKit.BODY, Tiles.TEXT_DIM))

	if LINKS.has(b.kind):
		var go := UiKit.button(LINKS[b.kind][0], func() -> void: navigate.emit(LINKS[b.kind][1]))
		go.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(go)
	if int(b.plot) >= 0 and b.build.is_empty():
		var name_lower := StrongholdRules.building_name(b.kind).to_lower()
		var back := PackedStringArray()
		var refund: Array = []
		var first_cost := StrongholdRules.cost(b.kind, 1)
		for key in first_cost:
			if int(first_cost[key] / 2) > 0:
				back.append("%d %s" % [int(first_cost[key] / 2), key])
				refund.append([Tiles.RESOURCE_ICONS[key], "+%d" % int(first_cost[key] / 2)])
		if int(b.get("workers", 0)) > 0:
			refund.append([Tiles.WORKER, "+%d" % int(b.workers)])
		var tear := UiKit.danger("Tear down", func() -> void:
			Modal.ask(self, "Tear down the %s?" % name_lower,
				"The plot becomes free and its workers come back. You get back %s (half of what it first cost)." % ", ".join(back),
				"Tear down", func() -> void: Stronghold.demolish(building_id),
				[[StrongholdRules.icon(b.kind, int(b.level)), StrongholdRules.building_name(b.kind)]], refund))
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
	var idle := StrongholdRules.workers_free(state)
	box.add_child(UiKit.label("%s in the stronghold." % ("1 idle worker" if idle == 1 else "%d idle workers" % idle), UiKit.SMALL, Tiles.TEXT_DIM))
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
			UiKit.duration(Stronghold.heal_seconds(f)), where], UiKit.BODY, Tiles.BAD)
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


# --- Barracks: the drill master ---------------------------------------------------

func _drill_master() -> void:
	var state: Dictionary = Stronghold.state
	var d: Dictionary = StrongholdRules.DRILL_MASTER
	_body.add_child(UiKit.heading("Drill master"))
	var left := maxf(float(state.drill_until) - state.clock, 0.0)
	var status := "Fighters at home drill %dx as fast while a drill master is here. More levels, more perks." % roundi(d.speed)
	_body.add_child(_wrapped(status, UiKit.SMALL, Tiles.TEXT_DIM))
	if left > 0.0:
		_body.add_child(UiKit.label("Here for %s more." % UiKit.duration(left), UiKit.BODY, Tiles.GOOD))
	var cost := StrongholdRules.drill_master_cost(state)
	var hire := UiKit.button("Hire one for an hour: %d gold" % cost, func() -> void: Stronghold.hire_drill_master())
	hire.icon = Tiles.texture(Tiles.COIN)
	hire.size_flags_horizontal = SIZE_SHRINK_BEGIN
	hire.tooltip_text = "%d gold per fighter. Up to %d hours can be booked ahead." % [d.per_fighter, d.max_minutes / 60]
	if state.gold < cost:
		hire.disabled = true
		hire.tooltip_text = "Not enough gold."
	elif left + 60.0 * d.minutes > 60.0 * d.max_minutes:
		hire.disabled = true
		hire.tooltip_text = "Booked for the next %s already." % UiKit.duration(left)
	_body.add_child(hire)


# --- Walls and raids ----------------------------------------------------------

func _walls() -> void:
	var state: Dictionary = Stronghold.state
	var raid: Dictionary = state.raid
	if not raid.incoming.is_empty():
		_raid_card()
	else:
		_body.add_child(UiKit.tip(UiKit.heading("Rivals"), UiKit.TIPS.raid))
		var mood := RaidRules.mood(state)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_body.add_child(row)
		row.add_child(UiKit.label("Anger: %s" % mood[0], UiKit.LARGE, UiKit.tone_color(mood[1])))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(160, 10)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.show_percentage = false
		bar.max_value = RaidRules.THREAT_LIMIT
		bar.value = minf(RaidRules.total_threat(state), RaidRules.THREAT_LIMIT)
		bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.tone_color(mood[1]).darkened(0.2), 3))
		row.add_child(bar)
		var source := RaidRules.angriest(state)
		var text := "Nobody is angry with you yet."
		if source != "":
			text = "Angriest: %s." % WorldRules.place(source).get("name", source)
		_body.add_child(_wrapped(text + " Every place you beat gets angry, and anger cools over time. When it boils over, "
			+ "the angriest place sends raiders.", UiKit.SMALL, Tiles.TEXT_DIM))
		var quiet := RaidRules.quiet_reason(state)
		if quiet != "":
			_body.add_child(_wrapped(quiet, UiKit.SMALL, Tiles.TEXT_DIM))
	var past := int(raid.held) + int(raid.lost)
	if past > 0:
		_body.add_child(UiKit.label("Attacks so far: %d defended, %d lost." % [raid.held, raid.lost], UiKit.SMALL, Tiles.TEXT_DIM))


func _raid_card() -> void:
	var state: Dictionary = Stronghold.state
	var incoming: Dictionary = state.raid.incoming
	var place: Dictionary = incoming.place
	# Everything on the card follows the verdict, so a raid the walls hold does not look like danger.
	var verdict := RaidRules.verdict(float(incoming.hold))
	var tone_color := UiKit.tone_color(verdict[1])
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
	style.border_color = tone_color
	style.border_width_left = 3
	card.add_theme_stylebox_override("panel", style)
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	head.add_child(UiKit.shield(float(incoming.hold), 28))
	var title := UiKit.short_label(place.name, UiKit.LARGE, tone_color if verdict[2] != "whole" else Tiles.TEXT)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	_raid_label = UiKit.label("", UiKit.LARGE, tone_color if verdict[2] != "whole" else Tiles.TEXT)
	head.add_child(_raid_label)
	column.add_child(_wrapped(place.text, UiKit.SMALL, Tiles.TEXT_DIM))

	var report := WorldRules.scout_report(place)
	if RaidRules.has_watchtower(state):
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		column.add_child(flow)
		for enemy_name in report.counts:
			flow.add_child(UiKit.label("%dx %s" % [report.counts[enemy_name], enemy_name], UiKit.BODY))
	else:
		var total := 0
		for enemy_name in report.counts:
			total += int(report.counts[enemy_name])
		column.add_child(_wrapped("About %d raiders. Stone walls bring a watchtower that shows who they are." % total,
			UiKit.BODY, Tiles.TEXT))

	var home := Stronghold.defenders()
	var walls_name: String = RaidRules.walls(state).name.to_lower()
	var names := PackedStringArray()
	for f in home:
		names.append(f.name.split(" ")[0])
	var who := "At home to defend: %s, behind the %s." % [", ".join(names), walls_name] if not home.is_empty() \
		else "Nobody is home to defend. Only the %s stands in the way." % walls_name
	column.add_child(_wrapped(who, UiKit.BODY, Tiles.TEXT if not home.is_empty() else Tiles.WARN))
	var chance := float(incoming.hold)
	var odds := "The walls: %s" % str(verdict[0]).to_lower()
	if RaidRules.has_watchtower(state):
		odds = "%s: the walls hold in %d%% of fights" % [verdict[0], roundi(chance * 100.0)]
	column.add_child(UiKit.tip(UiKit.label(odds, UiKit.LARGE, tone_color),
		"With who is home right now. Warbands back before the raiders arrive help defend. Wounded fighters do not."))

	var cost := int(incoming.tribute)
	var pay := UiKit.button("Pay %d gold to turn them back" % cost, func() -> void: Stronghold.pay_tribute())
	pay.icon = Tiles.texture(Tiles.COIN)
	pay.size_flags_horizontal = SIZE_SHRINK_BEGIN
	pay.tooltip_text = "They leave and the anger halves. No fight, no loot, no losses. Losing would cost about %d gold in gold and stores." % roundi(RaidRules.expected_loss(state))
	if chance >= RaidRules.HOLD_ENOUGH:
		pay.tooltip_text += "\nThe walls should hold, so you probably do not need to pay."
	if state.gold < cost:
		pay.disabled = true
		pay.tooltip_text = "Not enough gold: they want %d." % cost
	column.add_child(pay)
	var lose := "If they break in, they take a fifth of your gold and stores. Nobody dies, but defenders can be wounded."
	column.add_child(_wrapped(lose, UiKit.SMALL, Tiles.TEXT_DIM))
	_tick()


# --- Library ------------------------------------------------------------------

func _library(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var room := SkillRules.support_slots(int(state.buildings[building_id].level))
	if not state.fighters.has(_skill_fighter):
		_skill_fighter = ""
		for f in state.fighters.values():
			if _skill_fighter == "" or (f.get("skill", {}).is_empty() and not state.fighters[_skill_fighter].get("skill", {}).is_empty()):
				_skill_fighter = f.id
	if _skill_fighter == "":
		return
	_body.add_child(UiKit.heading("Pick a fighter"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_body.add_child(flow)
	var group := ButtonGroup.new()
	for f in state.fighters.values():
		var skill: Dictionary = f.get("skill", {})
		var text: String = f.name.split(" ")[0] + (" (%s %d)" % [skill.name, skill.level] if not skill.is_empty() else " (no skill)")
		var b := UiKit.toggle(text, group, func() -> void:
			_skill_fighter = f.id
			_cutting = ""
			refresh())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.button_pressed = f.id == _skill_fighter
		flow.add_child(b)

	var f: Dictionary = state.fighters[_skill_fighter]
	var first: String = f.name.split(" ")[0]
	var skill: Dictionary = f.get("skill", {})
	var stats := Stronghold.stats_of(f.id)
	if skill.is_empty():
		_body.add_child(_wrapped("%s has no skill yet. Teach one with a skill gem, or cut an uncut skill gem into one." % first,
			UiKit.BODY, Tiles.TEXT_DIM))
	else:
		var card := UiKit.panel(Tiles.PANEL_LIGHT, 10)
		_body.add_child(card)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		card.add_child(column)
		column.add_child(UiKit.label("%s, level %d" % [skill.name, skill.level], UiKit.LARGE))
		column.add_child(UiKit.label(", ".join(PackedStringArray(skill.tags)), UiKit.SMALL, Tiles.TEXT_DIM))
		if stats.skill_problem != "":
			column.add_child(_wrapped("Not working: %s" % stats.skill_problem.to_lower(), UiKit.BODY, Tiles.WARN))
		else:
			column.add_child(_wrapped(SkillRules.describe(skill), UiKit.BODY, Tiles.GOOD))
		column.add_child(UiKit.tip(UiKit.label("Supports (%d of %d)" % [skill.supports.size(), room], UiKit.SMALL, Tiles.TEXT_DIM),
			UiKit.TIPS.support))
		for i in skill.supports.size():
			var support: Dictionary = skill.supports[i]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			column.add_child(row)
			var words := UiKit.short_label("%s: %s" % [support.name, SkillRules.support_text(support)], UiKit.BODY)
			words.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(words)
			var index: int = i
			var remove := UiKit.quiet("Remove", func() -> void:
				Modal.ask(self, "Remove %s?" % support.name, "The support gem is lost. Its place opens for another one.", "Remove",
					func() -> void: Stronghold.remove_support(f.id, index)))
			row.add_child(remove)
		if skill.supports.is_empty():
			column.add_child(UiKit.label("No supports yet.", UiKit.SMALL, Tiles.TEXT_DIM))

	_body.add_child(UiKit.heading("Gems in the stash"))
	var gems: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return not SkillRules.gem_info(i).is_empty())
	if gems.is_empty():
		_body.add_child(_wrapped("No gems yet. Hover a skill gem, support gem or uncut gem in PoE2 and press %s." % ItemBridge.hotkey,
			UiKit.BODY, Tiles.TEXT_DIM))
		return
	var order := {"skill": 0, "uncut_skill": 1, "uncut_spirit": 2, "support": 3, "uncut_support": 4}
	gems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := SkillRules.gem_info(a)
		var gb := SkillRules.gem_info(b)
		return order[ga.kind] < order[gb.kind] if ga.kind != gb.kind else int(ga.level) > int(gb.level))
	for item in gems.slice(0, 10):
		_body.add_child(_gem_card(item, f, room))
	if gems.size() > 10:
		_body.add_child(UiKit.label("and %d more." % (gems.size() - 10), UiKit.SMALL, Tiles.TEXT_DIM))


func _gem_card(item: Dictionary, f: Dictionary, room: int) -> Control:
	var gem := SkillRules.gem_info(item)
	var skill: Dictionary = f.get("skill", {})
	var first: String = f.name.split(" ")[0]
	var weapon := Stronghold.weapon_of(f.id)
	var card := _item_card(item)
	var line: HBoxContainer = card.get_child(0)
	var info: VBoxContainer = line.get_child(1)
	var sub: Label = info.get_child(1)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 6)
	buttons.add_theme_constant_override("v_separation", 4)
	info.add_child(buttons)
	var reasons := PackedStringArray()
	var count := " (x%d)" % int(item.stack_size) if int(item.get("stack_size", 1)) > 1 else ""
	match gem.kind:
		"skill":
			sub.text = "Skill gem, level %d: %s" % [gem.level, ", ".join(PackedStringArray(gem.tags))]
			var trial := {"name": gem.name, "tags": gem.tags, "level": gem.level, "supports": skill.get("supports", [])}
			if not skill.is_empty() and skill.name == gem.name:
				trial.level = maxi(int(gem.level), int(skill.level))
			var problem := SkillRules.problem(trial, weapon[0], weapon[1])
			var teach := _lib_button("Teach %s" % first, f, trial if problem == "" else {},
				func() -> void: _replace_skill(f, gem.name, func() -> void: Stronghold.learn_skill(f.id, item.id)))
			teach.tooltip_text = SkillRules.describe(trial)
			teach.disabled = problem != ""
			if problem != "":
				reasons.append("%s cannot use it: %s" % [first, problem.to_lower()])
			buttons.add_child(teach)
		"uncut_skill", "uncut_spirit":
			sub.text = "Uncut %sgem, level %d%s" % ["spirit " if gem.kind == "uncut_spirit" else "", gem.level, count]
			if not skill.is_empty():
				var problem := Stronghold.level_problem(f, gem)
				var trial: Dictionary = skill.duplicate(true)
				trial.level = clampi(maxi(int(skill.level) + 1, int(gem.level)), 1, SkillRules.MAX_LEVEL)
				var up := _lib_button("Level %s to %d" % [skill.name, trial.level], f, trial if problem == "" else {},
					func() -> void: Stronghold.level_skill(f.id, item.id))
				up.disabled = problem != ""
				up.tooltip_text = "Uses the gem."
				if problem != "":
					reasons.append(problem)
				buttons.add_child(up)
			var cut := UiKit.quiet("Cut into a new skill" if not skill.is_empty() else "Cut into a skill", func() -> void:
				_cutting = "" if _cutting == item.id else item.id
				refresh())
			buttons.add_child(cut)
			if _cutting == item.id:
				var choices: Array = SkillRules.cuttable(weapon[0], weapon[1], gem.kind).filter(
					func(skill_name: String) -> bool: return skill.is_empty() or skill_name != skill.name)
				if choices.is_empty():
					reasons.append("Nothing new fits %s's weapon." % first)
				for skill_name in choices:
					var trial := {"name": skill_name, "tags": SkillRules.SKILL_BOOK[skill_name], "level": gem.level,
						"supports": skill.get("supports", [])}
					var pick := _lib_button(skill_name, f, trial, func() -> void: _replace_skill(f, skill_name,
						func() -> void: Stronghold.cut_gem(f.id, item.id, skill_name)))
					pick.tooltip_text = "Level %d. %s" % [gem.level, SkillRules.describe(trial)]
					buttons.add_child(pick)
		"support", "uncut_support":
			var full: bool = skill.is_empty() or skill.supports.size() >= room
			if full:
				reasons.append("%s needs a skill first." % first if skill.is_empty() else "No room: the library fits %d per skill." % room)
			if gem.kind == "support":
				var entry := {"name": gem.name, "effect": SkillRules.support_effect(gem), "tier": gem.tier}
				sub.text = "Support gem: %s%s" % [SkillRules.support_text(entry), count]
				var useless: bool = not full and not entry.effect in SkillRules.useful_supports(skill)
				if useless:
					reasons.append("It does nothing for %s." % skill.name)
				var trial: Dictionary = skill.duplicate(true)
				if not full:
					trial.supports.append(entry)
				var add := _lib_button("Add to %s" % skill.get("name", "a skill"), f, trial if not full and not useless else {},
					func() -> void: Stronghold.add_support(f.id, item.id))
				add.disabled = full or useless
				add.tooltip_text = SkillRules.support_text(entry)
				buttons.add_child(add)
			else:
				sub.text = "Uncut support gem%s: engrave it as" % count
				for effect in SkillRules.ENGRAVE:
					if not skill.is_empty() and not effect in SkillRules.useful_supports(skill):
						continue
					var entry := {"name": SkillRules.SUPPORTS[effect].name, "effect": effect, "tier": gem.tier}
					var trial: Dictionary = skill.duplicate(true)
					if not full:
						trial.supports.append(entry)
					var engrave := _lib_button(SkillRules.SUPPORTS[effect].name, f, trial if not full else {},
						func() -> void: Stronghold.add_support(f.id, item.id, effect))
					engrave.disabled = full
					engrave.tooltip_text = SkillRules.support_text(entry)
					buttons.add_child(engrave)
	if not reasons.is_empty():
		info.add_child(_wrapped(reasons[0], UiKit.SMALL, Tiles.WARN))
	return card


## A library button with what it would do to the fighter's power as a chevron and a number, so no button
## makes someone weaker unseen. An empty skill shows no change (the button cannot be used).
func _lib_button(text: String, f: Dictionary, skill: Dictionary, on_press: Callable) -> Button:
	var parts: Array = [text]
	if not skill.is_empty():
		var extra := Stronghold.company_stats()
		var before: int = FighterStats.compute(f, Stronghold.state.armory, extra).power
		var trial: Dictionary = f.duplicate(true)
		trial.skill = skill
		var after: int = FighterStats.compute(trial, Stronghold.state.armory, extra).power
		parts.append(UiKit.delta(before, after))
	return UiKit.rich_button(parts, on_press)


## The library opens on this fighter (from a news line or a chip).
func pick_library_fighter(fighter_id: String) -> void:
	_skill_fighter = fighter_id
	_cutting = ""
	refresh()


## Asks first when a fighter would lose the skill they have.
func _replace_skill(f: Dictionary, new_name: String, then: Callable) -> void:
	var skill: Dictionary = f.get("skill", {})
	if skill.is_empty() or skill.name == new_name:
		then.call()
		return
	Modal.ask(self, "Replace %s?" % skill.name, "%s forgets %s and learns %s. Supports stay." % [f.name.split(" ")[0], skill.name, new_name],
		"Replace", then)


# --- Forge --------------------------------------------------------------------

func _forge(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var forge_level := int(state.buildings[building_id].level)
	_body.add_child(UiKit.tip(UiKit.heading("Craft with orbs"), UiKit.TIPS.orbs))
	var orbs: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return not ItemCraft.orb_of(i).is_empty())
	if orbs.is_empty() and _last_item != "" and state.armory.has(_last_item):
		# The last orb is used up: still show what it did.
		_body.add_child(_wrapped(_last_craft, UiKit.BODY, Tiles.GOOD))
		_body.add_child(_item_card(state.armory[_last_item]))
	elif orbs.is_empty():
		_body.add_child(_wrapped("No orbs in the stash yet. Hover an Orb of Transmutation, Augmentation, Regal or Alchemy in PoE2 and press %s." % ItemBridge.hotkey,
			UiKit.BODY, Tiles.TEXT_DIM))
	else:
		_orb_picker(orbs, forge_level)
	_salvage_section(forge_level)


func _orb_picker(orbs: Array, forge_level: int) -> void:
	var state: Dictionary = Stronghold.state
	orbs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := int(ItemCraft.orb_of(a).forge)
		var fb := int(ItemCraft.orb_of(b).forge)
		return fa < fb if fa != fb else str(a.name) < str(b.name))
	if not state.armory.has(_orb) or ItemCraft.orb_of(state.armory[_orb]).is_empty():
		_orb = orbs[0].id
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_body.add_child(flow)
	var group := ButtonGroup.new()
	for orb_item in orbs:
		var orb := ItemCraft.orb_of(orb_item)
		var text := "%s x%d" % [orb_item.name, int(orb_item.get("stack_size", 1))]
		if int(orb.forge) > forge_level:
			text += " (needs forge level %d)" % orb.forge
		var b := UiKit.toggle(text, group, func() -> void:
			_orb = orb_item.id
			_last_craft = ""
			_last_item = ""
			refresh())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.tooltip_text = orb.text
		b.button_pressed = orb_item.id == _orb
		flow.add_child(b)

	var picked: Dictionary = state.armory[_orb]
	var orb := ItemCraft.orb_of(picked)
	_body.add_child(_wrapped("%s: %s" % [picked.name, orb.text], UiKit.SMALL, Tiles.TEXT_DIM))
	if _last_craft != "":
		_body.add_child(_wrapped(_last_craft, UiKit.BODY, Tiles.GOOD))
	if int(orb.forge) > forge_level:
		_body.add_child(_wrapped("Upgrade the forge to level %d to use this orb." % orb.forge, UiKit.BODY, Tiles.WARN))
		return
	if _last_item != "" and state.armory.has(_last_item):
		# The crafted item stays in view, with Use when the orb still fits it.
		var crafted: Dictionary = state.armory[_last_item]
		if ItemCraft.can_craft(crafted) and ItemCraft.orb_problem(crafted, orb) == "":
			_body.add_child(_craft_row(crafted, picked, orb))
		else:
			var card := _item_card(crafted)
			_body.add_child(card)
			if crafted.id == _flash_item:
				(func() -> void: UiKit.flash(card, 1.6)).call_deferred()

	var fits: Array = []
	var others := {}
	for item in state.armory.values():
		if not ItemCraft.can_craft(item) or item.id == _last_item:
			continue
		var problem := ItemCraft.orb_problem(item, orb)
		var owner := Stronghold.worn_by(item.id)
		if problem == "" and owner != "" and state.fighters[owner].status == "run":
			problem = "Out on a raid."
		if problem == "":
			fits.append(item)
		else:
			others[problem] = others.get(problem, 0) + 1
	if fits.is_empty():
		if _last_item == "":
			_body.add_child(_wrapped("Nothing in the armory fits this orb. %s" % _most_common(others), UiKit.BODY, Tiles.TEXT_DIM))
		return
	fits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa := Stronghold.worn_by(a.id) != ""
		var wb := Stronghold.worn_by(b.id) != ""
		return wa and not wb if wa != wb else int(a.get("item_level", 0)) > int(b.get("item_level", 0)))
	_body.add_child(UiKit.label("Pick the item:", UiKit.SMALL, Tiles.TEXT_DIM))
	for item in fits.slice(0, 8):
		_body.add_child(_craft_row(item, picked, orb))
	if fits.size() > 8:
		_body.add_child(UiKit.label("and %d more." % (fits.size() - 8), UiKit.SMALL, Tiles.TEXT_DIM))


func _craft_row(item: Dictionary, orb_item: Dictionary, orb: Dictionary) -> Control:
	var card := _item_card(item)
	var line: HBoxContainer = card.get_child(0)
	var orb_id: String = orb_item.id
	var owner := Stronghold.worn_by(item.id)
	var use := UiKit.button("Use", func() -> void:
		if orb.id == "vaal":
			Modal.ask(self, "Corrupt %s?" % item.name, "A Vaal orb does something good, nothing, or something bad. The item cannot be crafted after.",
				"Corrupt", func() -> void: _use_orb(item.id, orb_id))
		elif orb.id in ["chaos", "annul"] and owner != "":
			var who: String = Stronghold.state.fighters[owner].name.split(" ")[0]
			Modal.ask(self, "%s on %s's %s?" % [orb_item.name, who, item.name],
				"It takes a random mod off, so %s may get weaker." % who, "Use it", func() -> void: _use_orb(item.id, orb_id))
		else:
			_use_orb(item.id, orb_id))
	use.size_flags_vertical = SIZE_SHRINK_CENTER
	use.tooltip_text = "Uses one %s on it." % orb_item.name
	line.add_child(use)
	if item.id == _flash_item:
		(func() -> void: UiKit.flash(card, 1.6)).call_deferred()
	return card


func _use_orb(item_id: String, orb_id: String) -> void:
	var orb_name: String = Stronghold.state.armory[orb_id].name
	var result := Stronghold.craft(item_id, orb_id)
	if result.get("ok", false):
		var item: Dictionary = Stronghold.state.armory.get(item_id, {})
		_last_craft = "%s on %s: %s." % [orb_name, item.get("name", "the item"), result.result]
		_last_item = item_id
		_flash_item = item_id
		refresh()
		_flash_item = ""


func _salvage_section(forge_level: int) -> void:
	var state: Dictionary = Stronghold.state
	var mult: float = StrongholdRules.info("forge", forge_level).salvage
	_body.add_child(UiKit.tip(UiKit.heading("Salvage into iron"), UiKit.TIPS.salvage))
	if int(state.resources.iron) >= StrongholdRules.storage(state):
		_body.add_child(_wrapped("The iron store is full. Spend or sell iron first, or salvaged items would be lost for nothing.",
			UiKit.BODY, Tiles.WARN))
		return
	var junk := Stronghold.junk()
	var junk_iron := 0
	for item_id in junk:
		junk_iron += ItemCraft.salvage_iron(state.armory[item_id], mult)
	if junk.is_empty():
		_body.add_child(_wrapped("Nothing spare: every normal or magic item still helps someone.", UiKit.SMALL, Tiles.TEXT_DIM))
	else:
		var bulk := UiKit.button("Salvage %s nobody needs (+%d iron)" % [UiKit.plural(junk.size(), "spare item"), junk_iron],
			func() -> void: Stronghold.salvage_junk())
		bulk.tooltip_text = "Normal and magic gear nobody wears and nobody gets stronger from. Rares, uniques and flasks stay."
		bulk.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(bulk)
	var spare: Array = state.armory.values().filter(func(i: Dictionary) -> bool:
		return ItemCraft.can_salvage(i) and not i.id in junk and Stronghold.worn_by(i.id) == "" and not i.get("trophy", false))
	if spare.is_empty():
		return
	spare.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("value", 0)) < int(b.get("value", 0)))
	_body.add_child(UiKit.label("Other spare gear:", UiKit.SMALL, Tiles.TEXT_DIM))
	for item in spare.slice(0, 6):
		var card := _item_card(item)
		var line: HBoxContainer = card.get_child(0)
		var iron := ItemCraft.salvage_iron(item, mult)
		var button := UiKit.quiet("Salvage +%d iron" % iron, func() -> void:
			if item.get("rarity", "") in ["Rare", "Unique"]:
				Modal.ask(self, "Salvage %s?" % item.name, "It breaks down into %d iron. This cannot be undone." % iron, "Salvage",
					func() -> void: Stronghold.salvage(item.id), [[Tiles.item_icon(item), ""]], [[Tiles.IRON, "+%d" % iron]])
			else:
				Stronghold.salvage(item.id))
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(button)
		_body.add_child(card)
	if spare.size() > 6:
		_body.add_child(UiKit.label("and %d more." % (spare.size() - 6), UiKit.SMALL, Tiles.TEXT_DIM))


## An item as a small card: icon, name in its rarity color, and a line about it. The HBox is child 0.
func _item_card(item: Dictionary) -> PanelContainer:
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 6)
	card.tooltip_text = UiKit.item_tooltip(item)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	card.add_child(line)
	line.add_child(UiKit.item_icon(item, 28))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	line.add_child(text)
	var item_name := UiKit.short_label(item.name, UiKit.BODY, Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	item_name.mouse_filter = MOUSE_FILTER_PASS
	text.add_child(item_name)
	var sub := "%s, %s" % [item.rarity, item.item_class]
	if ItemCraft.can_craft(item) and item.rarity in ["Magic", "Rare"]:
		sub = "%s, %d of %d mods" % [item.rarity, ItemCraft.mod_count(item), ItemCraft.MAX_MODS[item.rarity]]
	var owner := Stronghold.worn_by(item.id)
	if owner != "":
		sub += ", worn by %s" % Stronghold.state.fighters[owner].name.split(" ")[0]
	var sub_label := UiKit.short_label(sub, UiKit.SMALL, Tiles.TEXT_DIM)
	sub_label.mouse_filter = MOUSE_FILTER_PASS
	text.add_child(sub_label)
	return card


static func _most_common(counts: Dictionary) -> String:
	var best := ""
	for key in counts:
		if best == "" or counts[key] > counts[best]:
			best = key
	return best


# --- Market -------------------------------------------------------------------

func _market() -> void:
	var state: Dictionary = Stronghold.state
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_body.add_child(head)
	var heading := UiKit.tip(UiKit.heading("Trade"), UiKit.TIPS.swing)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(heading)
	_market_label = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_market_label.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(_market_label)
	_market_hour = floori(float(state.clock) / 3600.0)
	# How much one click moves: one lot of 10, five lots, or ten.
	var sizes := HBoxContainer.new()
	sizes.add_theme_constant_override("separation", 4)
	_body.add_child(sizes)
	sizes.add_child(UiKit.label("Per click:", UiKit.SMALL, Tiles.TEXT_DIM))
	var group := ButtonGroup.new()
	for lots in [1, 5, 10]:
		var b := UiKit.toggle("%d" % (lots * StrongholdRules.MARKET_LOT), group, func() -> void:
			_market_lots = lots
			refresh())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.button_pressed = lots == _market_lots
		sizes.add_child(b)
	var cap := StrongholdRules.storage(state)
	var amount := _market_lots * StrongholdRules.MARKET_LOT
	for key in StrongholdRules.MARKET_BASE:
		var prices := StrongholdRules.market_prices(state, key)
		var have := int(state.resources.get(key, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		row.add_child(Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 24))
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", 0)
		names.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(names)
		names.add_child(UiKit.label(key.capitalize(), UiKit.BODY))
		names.add_child(UiKit.label("%d / %d" % [have, cap], UiKit.SMALL, Tiles.WARN if have >= cap else Tiles.TEXT_DIM))
		var mood_word: Array = StrongholdRules.market_mood(prices.swing)
		var mood := UiKit.label(mood_word[0], UiKit.BODY, UiKit.tone_color(mood_word[1]) if mood_word[1] != "" else Tiles.TEXT_DIM)
		mood.custom_minimum_size = Vector2(56, 0)
		mood.size_flags_vertical = SIZE_SHRINK_CENTER
		UiKit.tip(mood, UiKit.TIPS.swing)
		row.add_child(mood)
		var buy_price: int = prices.buy * _market_lots
		var sell_price: int = prices.sell * _market_lots
		var buy := UiKit.button("Buy for %d" % buy_price, func() -> void: Stronghold.trade(key, _market_lots))
		buy.icon = Tiles.texture(Tiles.COIN)
		buy.custom_minimum_size = Vector2(124, 0)
		buy.tooltip_text = "Buy %d %s for %d gold." % [amount, key, buy_price]
		if state.gold < buy_price:
			buy.disabled = true
			buy.tooltip_text = "Not enough gold: %d %s cost %d." % [amount, key, buy_price]
		elif have + amount > cap:
			buy.disabled = true
			buy.tooltip_text = "No room for %d more. Upgrade the keep for bigger stores." % amount
		row.add_child(buy)
		var sell := UiKit.button("Sell for %d" % sell_price, func() -> void: Stronghold.trade(key, -_market_lots))
		sell.icon = Tiles.texture(Tiles.COIN)
		sell.custom_minimum_size = Vector2(116, 0)
		sell.tooltip_text = "Sell %d %s for %d gold." % [amount, key, sell_price]
		if have < amount:
			sell.disabled = true
			sell.tooltip_text = "You need at least %d %s to sell." % [amount, key]
		row.add_child(sell)
	_needs_button()
	var market := StrongholdRules.single(state, "market")
	_body.add_child(_wrapped("Items you sell from the armory pay %d%% more while the market stands." %
		roundi(StrongholdRules.info("market", market.level).items * 100.0), UiKit.SMALL, Tiles.TEXT_DIM))
	_tick()


## One click to buy what the keep's next upgrade still needs (gold aside).
func _needs_button() -> void:
	var state: Dictionary = Stronghold.state
	var keep_level := StrongholdRules.keep_level(state)
	if keep_level >= StrongholdRules.max_level("keep"):
		return
	var gap := StrongholdRules.missing(state, StrongholdRules.cost("keep", keep_level + 1))
	gap.erase("gold")
	if gap.is_empty():
		return
	var lots := {}
	var price := 0
	var words := PackedStringArray()
	for key in gap:
		if not StrongholdRules.MARKET_BASE.has(key):
			continue
		lots[key] = ceili(float(gap[key]) / StrongholdRules.MARKET_LOT)
		price += int(StrongholdRules.market_prices(state, key).buy) * int(lots[key])
		words.append("%d %s" % [int(lots[key]) * StrongholdRules.MARKET_LOT, key])
	if lots.is_empty():
		return
	var stage: String = StrongholdRules.STAGES[keep_level]
	var b := UiKit.button("Buy what the %s still needs: %s (%d gold)" % [stage, ", ".join(words), price], func() -> void:
		for key in lots:
			Stronghold.trade(key, int(lots[key])))
	b.icon = Tiles.texture(Tiles.COIN)
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	b.disabled = state.gold < price
	b.tooltip_text = "Not enough gold for all of it." if b.disabled else "Buys in lots of %d at today's prices." % StrongholdRules.MARKET_LOT
	_body.add_child(b)


# --- Trophy hall --------------------------------------------------------------

func _trophies() -> void:
	var state: Dictionary = Stronghold.state
	var slots := StrongholdRules.trophy_slots(state)
	var shown: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return i.get("trophy", false))
	var total := StrongholdRules.company_bonus(state)
	if not total.is_empty():
		_body.add_child(_wrapped("Every fighter gets: %s." % StrongholdRules.bonus_text(total), UiKit.BODY, Tiles.GOOD))
	_body.add_child(UiKit.tip(UiKit.heading("On display (%d of %d places)" % [shown.size(), slots]), UiKit.TIPS.trophy))
	for item in shown:
		var card := _item_card(item)
		var line: HBoxContainer = card.get_child(0)
		var bonus := UiKit.label(StrongholdRules.bonus_text(StrongholdRules.trophy_bonus(item)), UiKit.SMALL, Tiles.GOOD)
		bonus.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(bonus)
		var down := UiKit.quiet("Take down", func() -> void: Stronghold.display_trophy(item.id, false))
		down.tooltip_text = "Back to the armory, where it can be worn or sold."
		down.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(down)
		_body.add_child(card)
	for i in slots - shown.size():
		_body.add_child(UiKit.label("An empty place.", UiKit.SMALL, Tiles.TEXT_DIM))

	_body.add_child(UiKit.heading("Uniques in the armory"))
	var uniques: Array = state.armory.values().filter(func(i: Dictionary) -> bool:
		return i.get("rarity", "") == "Unique" and not i.get("trophy", false))
	if uniques.is_empty():
		_body.add_child(_wrapped("No uniques waiting. Any unique you bring over from PoE2 can hang here.", UiKit.SMALL, Tiles.TEXT_DIM))
	for item in uniques:
		var card := _item_card(item)
		var line: HBoxContainer = card.get_child(0)
		var bonus := UiKit.label("would give " + StrongholdRules.bonus_text(StrongholdRules.trophy_bonus(item)), UiKit.SMALL, Tiles.TEXT_DIM)
		bonus.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(bonus)
		var put := UiKit.button("Put up", func() -> void: Stronghold.display_trophy(item.id, true))
		put.size_flags_vertical = SIZE_SHRINK_CENTER
		put.tooltip_text = "Hang it in the hall. It cannot be worn or sold while it hangs here."
		if Stronghold.worn_by(item.id) != "":
			put.disabled = true
			put.tooltip_text = "Someone wears it. Take it off in the Company tab first."
		elif shown.size() >= slots:
			put.disabled = true
			put.tooltip_text = "Every place is taken. Upgrade the hall or take something down."
		line.add_child(put)
		_body.add_child(card)

	_body.add_child(UiKit.tip(UiKit.heading("Banners"), UiKit.TIPS.banner))
	var banners: Array = state.get("banners", [])
	if banners.is_empty():
		var first: String = WorldRules.LOCATIONS[WorldRules.CASTLES[0]].name
		_body.add_child(_wrapped("Take a castle and its banner hangs here. %s in the Borderlands is the first." % first,
			UiKit.SMALL, Tiles.TEXT_DIM))
	for location_id in banners:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		row.add_child(Tiles.icon_rect(WorldRules.KIND_ICONS.castle, 24))
		row.add_child(UiKit.label("Banner of %s" % WorldRules.place(location_id).get("name", location_id), UiKit.BODY))
		row.add_child(UiKit.label(StrongholdRules.bonus_text(StrongholdRules.BANNER_BONUS), UiKit.SMALL, Tiles.GOOD))


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := UiKit.label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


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
