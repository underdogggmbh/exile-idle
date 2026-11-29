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
var _flash_item := ""
var _market_label: Label
var _market_hour := -1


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
	_market_label = null
	if selected != "" and not Stronghold.state.buildings.get(selected, {}).get("kind", "") == "forge":
		_last_craft = ""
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
	if lvl > 0:
		match b.kind:
			"forge":
				_forge(building_id)
			"market":
				_market()
			"trophy_hall":
				_trophies()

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


# --- Forge --------------------------------------------------------------------

func _forge(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var forge_level := int(state.buildings[building_id].level)
	_body.add_child(UiKit.tip(UiKit.heading("Craft with orbs"), UiKit.TIPS.orbs))
	var orbs: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return not ItemCraft.orb_of(i).is_empty())
	if orbs.is_empty():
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
			text += " (forge %d)" % orb.forge
		var b := UiKit.toggle(text, group, func() -> void:
			_orb = orb_item.id
			_last_craft = ""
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

	var fits: Array = []
	var others := {}
	for item in state.armory.values():
		if not ItemCraft.can_craft(item):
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
	var use := UiKit.button("Use", func() -> void:
		if orb.id == "vaal":
			Modal.ask(self, "Corrupt %s?" % item.name, "A Vaal orb does something good, nothing, or something bad. The item cannot be crafted after.",
				"Corrupt", func() -> void: _use_orb(item.id, orb_id))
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
		_flash_item = item_id
		refresh()
		_flash_item = ""


func _salvage_section(forge_level: int) -> void:
	var state: Dictionary = Stronghold.state
	var mult: float = StrongholdRules.info("forge", forge_level).salvage
	_body.add_child(UiKit.tip(UiKit.heading("Salvage into iron"), UiKit.TIPS.salvage))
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
					func() -> void: Stronghold.salvage(item.id))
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
	line.add_child(Tiles.icon_rect(Tiles.item_icon(item), 28))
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
	_body.add_child(head)
	var heading := UiKit.tip(UiKit.heading("Trade in lots of %d" % StrongholdRules.MARKET_LOT), UiKit.TIPS.swing)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(heading)
	_market_label = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	head.add_child(_market_label)
	_market_hour = floori(float(state.clock) / 3600.0)
	var cap := StrongholdRules.storage(state)
	var lot := StrongholdRules.MARKET_LOT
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
		var swing: float = prices.swing
		var word := "normal"
		var color := Tiles.TEXT_DIM
		if swing <= 0.85:
			word = "cheap"
			color = Tiles.GOOD
		elif swing >= 1.2:
			word = "dear"
			color = Tiles.GOLD
		var mood := UiKit.label(word, UiKit.BODY, color)
		mood.custom_minimum_size = Vector2(56, 0)
		mood.size_flags_vertical = SIZE_SHRINK_CENTER
		UiKit.tip(mood, UiKit.TIPS.swing)
		row.add_child(mood)
		var buy := UiKit.button("Buy for %d" % prices.buy, func() -> void: Stronghold.trade(key, 1))
		buy.icon = Tiles.texture(Tiles.COIN)
		buy.custom_minimum_size = Vector2(124, 0)
		buy.tooltip_text = "Buy %d %s for %d gold." % [lot, key, prices.buy]
		if state.gold < prices.buy:
			buy.disabled = true
			buy.tooltip_text = "Not enough gold: %d %s cost %d." % [lot, key, prices.buy]
		elif have + lot > cap:
			buy.disabled = true
			buy.tooltip_text = "The stores are full. Upgrade the keep for more room."
		row.add_child(buy)
		var sell := UiKit.button("Sell for %d" % prices.sell, func() -> void: Stronghold.trade(key, -1))
		sell.icon = Tiles.texture(Tiles.COIN)
		sell.custom_minimum_size = Vector2(116, 0)
		sell.tooltip_text = "Sell %d %s for %d gold." % [lot, key, prices.sell]
		if have < lot:
			sell.disabled = true
			sell.tooltip_text = "You need at least %d %s to sell." % [lot, key]
		row.add_child(sell)
	var market := StrongholdRules.single(state, "market")
	_body.add_child(_wrapped("Items you sell from the armory pay %d%% more while the market stands." %
		roundi(StrongholdRules.info("market", market.level).items * 100.0), UiKit.SMALL, Tiles.TEXT_DIM))
	_tick()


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
