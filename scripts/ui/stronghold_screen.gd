class_name StrongholdScreen
extends HBoxContainer
## The stronghold tab: the map of the base on the left, and on the right whatever is selected:
## an overview (stores, workers, builders), an empty plot with what can be built, or a building with
## its upgrade, its workers, and what it does: patients, crafting and salvage, trading, trophies.

signal navigate(link: Dictionary)

## What each orb does, as glyphs under the shelf: ["rarity", to], ["plus", n], ["minus", n], ["dice"], ["skull"].
const ORB_VERBS := {
	"transmute": [["rarity", "Magic"], ["plus", 1]], "augment": [["plus", 1]], "regal": [["rarity", "Rare"], ["plus", 1]],
	"alchemy": [["rarity", "Rare"], ["plus", 4]], "exalt": [["plus", 1]], "chaos": [["minus", 1], ["plus", 1]],
	"annul": [["minus", 1]], "essence": [["rarity", "Rare"], ["plus", 1]], "divine": [["dice"]], "vaal": [["skull"]],
}
## Trophy and banner bonuses as icons.
const BONUS_ICONS := {
	"inc_damage": Vector2i(34, 7), "life_inc": Vector2i(39, 10), "rarity": Vector2i(41, 4), "all_res": Vector2i(15, 10),
	"wound_recovery": Vector2i(43, 11),
}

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
## What the last orb did, for the result card: its words, the orb's icon, and [owner, power before, after].
var _last_said := ""
var _last_orb_cell := Vector2i.ZERO
var _last_power: Array = []
## The item the last orb went on. It stays on top after the craft, even when the orb no longer fits it.
var _last_item := ""
var _flash_item := ""
var _market_label: Label
var _market_hour := -1
var _raid_label: Label
var _market_lots := 1
var _skill_fighter := ""
## "support" while an open socket was clicked: the stash shows only support gems.
var _gem_filter := ""
## The Build button the guide points at, when the build list is open.
var _guide_button: Button
## The Rebuild button of a ruin, for the guide's "Rebuild the tavern" step.
var _rebuild_button: Button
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
	if step_id == "tavern":
		if selected == "tavern" and _rebuild_button != null and is_instance_valid(_rebuild_button) and _rebuild_button.is_visible_in_tree():
			return _rebuild_button.get_global_rect()
		return _map.target_rect("tavern")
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
	if selected.begins_with("plot:") and Stronghold.state.buildings.has("p" + selected.trim_prefix("plot:")):
		# Built on meanwhile (here, or by a friend in co-op): show what stands there now.
		selected = "p" + selected.trim_prefix("plot:")
	if selected != "" and not selected.begins_with("plot:") and selected != "armory" and not Stronghold.state.buildings.has(selected):
		selected = ""
	_map.selected = selected
	_map.queue_redraw()
	_guide_button = null
	_rebuild_button = null
	UiKit.clear(_body)
	_countdowns.clear()
	_market_label = null
	_raid_label = null
	if selected != "" and not Stronghold.state.buildings.get(selected, {}).get("kind", "") == "forge":
		_last_said = ""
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
		_raid_label.text = UiKit.duration(float(incoming.arrive) - Stronghold.state.clock)
	if _market_label != null and is_instance_valid(_market_label):
		if floori(float(Stronghold.state.clock) / 3600.0) != _market_hour:
			refresh()
			return
		_market_label.text = UiKit.duration(StrongholdRules.market_minutes_left(Stronghold.state) * 60.0)
	for entry in _countdowns:
		var b: Dictionary = Stronghold.state.buildings.get(entry.building, {})
		if b.is_empty() or b.build.is_empty():
			continue
		var span: float = maxf(float(b.build.end) - float(b.build.start), 1.0)
		entry.bar.set_param("fill", clampf((Stronghold.state.clock - float(b.build.start)) / span, 0.0, 1.0))
		entry.label.text = UiKit.duration(float(b.build.end) - Stronghold.state.clock)


# --- Overview -----------------------------------------------------------------

func _overview() -> void:
	var state: Dictionary = Stronghold.state
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)
	head.add_child(UiKit.icon(StrongholdRules.icon("keep", StrongholdRules.keep_level(state)), 40))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	head.add_child(titles)
	titles.add_child(UiKit.label("Your %s" % StrongholdRules.stage(state).to_lower(), UiKit.TITLE))
	var pips := UiKit.pips(StrongholdRules.keep_level(state), StrongholdRules.max_level("keep"), Tiles.GOLD, -1, 10.0)
	UiKit.tip(pips, "Keep level %d of %d" % [StrongholdRules.keep_level(state), StrongholdRules.max_level("keep")])
	titles.add_child(pips)

	# Gold with what it does per hour (income minus wages), then each store with its fill bar and rate.
	var ledger := GridContainer.new()
	ledger.columns = 3
	ledger.add_theme_constant_override("h_separation", 10)
	ledger.add_theme_constant_override("v_separation", 6)
	_body.add_child(ledger)
	var net := StrongholdRules.gold_per_hour(state) - Stronghold.wages_per_hour()
	ledger.add_child(UiKit.icon(Tiles.COIN, 22))
	ledger.add_child(UiKit.label(UiKit.short(state.gold), UiKit.LARGE, Tiles.GOLD))
	ledger.add_child(_rate(net, "Gold per hour: the keep brings %d, wages take %d." % [
		roundi(StrongholdRules.gold_per_hour(state)), roundi(Stronghold.wages_per_hour())]))
	var made := StrongholdRules.production_per_hour(state)
	var cap := StrongholdRules.storage(state)
	for key in StrongholdRules.RESOURCES:
		if not RevealRules.shown(state, key):
			continue
		var have := int(state.resources.get(key, 0))
		ledger.add_child(UiKit.icon(Tiles.RESOURCE_ICONS[key], 22, key.capitalize()))
		var fill := HBoxContainer.new()
		fill.add_theme_constant_override("separation", 6)
		fill.size_flags_horizontal = SIZE_EXPAND_FILL
		var bar := UiKit.bar(float(have) / maxf(cap, 1.0), Tiles.WARN if have >= cap else Tiles.GOLD.darkened(0.25), 150.0, 10.0,
			have >= cap)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		fill.add_child(bar)
		fill.add_child(UiKit.label("%d/%d" % [have, cap], UiKit.SMALL, Tiles.WARN if have >= cap else Tiles.TEXT))
		UiKit.tip(fill, "%s: %d of %d. %s" % [key.capitalize(), have, cap, UiKit.TIPS.storage])
		ledger.add_child(fill)
		var rate: float = made.get(key, 0.0)
		if key == "provisions":
			rate -= Stronghold.food_per_hour()
		ledger.add_child(_rate(rate, "%s per hour from the stronghold%s." % [key.capitalize(),
			", minus what fighters at home eat" if key == "provisions" else ""]))

	# People: working figures, idle ones, builders and their shovels.
	var people := HBoxContainer.new()
	people.add_theme_constant_override("separation", 3)
	_body.add_child(people)
	var working := StrongholdRules.workers_assigned(state)
	var idle := StrongholdRules.workers_free(state)
	UiKit.tip(people, UiKit.TIPS.builders)
	# Workers show once something they can work in stands (RevealRules "workers").
	if RevealRules.shown(state, "workers"):
		for i in mini(working, 12):
			people.add_child(UiKit.icon(Tiles.WORKER, 18, "", Tiles.GOLD))
		for i in mini(idle, 8):
			people.add_child(UiKit.icon(Tiles.WORKER, 18, "", Color(Tiles.TEXT_DIM, 0.6)))
		if working + idle > 20:
			people.add_child(UiKit.label("+%d" % (working + idle - 20), UiKit.SMALL, Tiles.TEXT_DIM))
		UiKit.tip(people, "%d working, %d idle. %s\n%s" % [working, idle, UiKit.TIPS.workers, UiKit.TIPS.builders])
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(12, 0)
		people.add_child(gap)
	var busy := StrongholdRules.builders_busy(state)
	for i in StrongholdRules.builders(state):
		people.add_child(UiKit.icon(Tiles.BUILDER, 18, "", Tiles.GOLD if i < busy else Color(Tiles.TEXT_DIM, 0.6)))
	for building_id in state.buildings:
		var b: Dictionary = state.buildings[building_id]
		if not b.build.is_empty():
			_body.add_child(_construction(building_id))

	# Defense: the walls' level, the rivals' mood, and the raid if one is coming. Click to open the walls.
	# Out of sight while raids cannot happen yet (a camp is left alone).
	if not RevealRules.shown(state, "raids"):
		return
	var defense := HBoxContainer.new()
	defense.add_theme_constant_override("separation", 8)
	_body.add_child(defense)
	defense.add_child(UiKit.icon(StrongholdRules.icon("walls", maxi(1, StrongholdRules.level(state, "walls"))), 22))
	var wall_pips := UiKit.pips(StrongholdRules.level(state, "walls"), StrongholdRules.max_level("walls"), Tiles.GOLD, -1, 9.0)
	wall_pips.size_flags_vertical = SIZE_SHRINK_CENTER
	defense.add_child(wall_pips)
	if not state.raid.incoming.is_empty():
		defense.add_child(UiKit.shield(float(state.raid.incoming.hold), 22))
		defense.add_child(UiKit.label(state.raid.incoming.place.name, UiKit.BODY,
			UiKit.tone_color(RaidRules.verdict(float(state.raid.incoming.hold))[1])))
	else:
		var mood := RaidRules.mood(state)
		defense.add_child(UiKit.icon(Tiles.MOODS[mood[1]], 22, "", UiKit.tone_color(mood[1])))
		defense.add_child(UiKit.label(mood[0], UiKit.BODY, UiKit.tone_color(mood[1])))
	UiKit._ignore_mouse(defense)
	defense.tooltip_text = "%s. %s\nClick to open the walls." % [RaidRules.walls(state).name, UiKit.TIPS.raid]
	defense.mouse_filter = MOUSE_FILTER_STOP
	defense.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	defense.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			select("walls"))


## A rate per hour: a green chevron and "+45/h", a warning chevron for a loss, "=" for nothing.
func _rate(per_hour: float, tip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	if absf(per_hour) < 0.5:
		row.add_child(UiKit.label("=", UiKit.SMALL, Tiles.TEXT_DIM))
	else:
		var up := per_hour > 0.0
		row.add_child(UiKit.icon(Tiles.BETTER if up else Tiles.WORSE, 14, "", Tiles.GOOD if up else Tiles.WARN))
		var amount := String.num(absf(per_hour), 1 if absf(per_hour) < 10.0 else 0).trim_suffix(".0")
		row.add_child(UiKit.label("%s%s/h" % ["+" if up else "-", amount], UiKit.SMALL, Tiles.GOOD if up else Tiles.WARN))
	UiKit.tip(row, tip)
	return row


# --- Plots --------------------------------------------------------------------

func _plot(plot: int) -> void:
	var state: Dictionary = Stronghold.state
	if plot >= StrongholdRules.plots(state):
		var need := 2
		while need <= StrongholdRules.max_level("keep") and StrongholdRules.info("keep", need).plots <= plot:
			need += 1
		need = mini(need, StrongholdRules.STAGES.size())
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		_body.add_child(head)
		head.add_child(UiKit.icon(Tiles.LOCKED, 28))
		head.add_child(UiKit.label("Locked plot", UiKit.TITLE))
		# The keep stage it waits for, as a button to the keep.
		var keep := UiKit.rich_button([StrongholdRules.icon("keep", need), StrongholdRules.STAGES[need - 1]],
			func() -> void: select("keep"))
		keep.tooltip_text = "Opens when the keep reaches %s. Click to see the keep." % StrongholdRules.STAGES[need - 1]
		keep.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(keep)
		return
	_body.add_child(UiKit.label("Empty plot", UiKit.TITLE))
	# One green tile: the building the guide asks for, or else the first one you can build now.
	var pick := ""
	var guide := GuideRules.current(state)
	if str(guide.id).begins_with("build_") and StrongholdRules.build_problem(state, plot, str(guide.id).trim_prefix("build_")) == "":
		pick = str(guide.id).trim_prefix("build_")
	for kind in StrongholdRules.PLOT_KINDS:
		if pick == "" and StrongholdRules.build_problem(state, plot, kind) == "":
			pick = kind
	# A palette: what you can build, then what a bigger keep opens (padlock and stage). A single building you
	# already have is left out.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	var later: Array = []
	for kind in StrongholdRules.PLOT_KINDS:
		if StrongholdRules.BUILDINGS[kind].get("single", false) and state.buildings.values().any(
				func(b: Dictionary) -> bool: return b.kind == kind):
			continue
		if not RevealRules.kind_seen(state, kind):
			# Further off than the keep's next stage: it shows up as the stronghold grows.
			continue
		if StrongholdRules.keep_level(state) < StrongholdRules.keep_needed(kind, 1):
			later.append(kind)
			continue
		grid.add_child(_build_tile(plot, kind, kind == pick))
	for kind in later:
		grid.add_child(_locked_tile(kind))


## A tile of the build palette: icon and name, what it does, the price and the time. Click it to build.
func _build_tile(plot: int, kind: String, main: bool = false) -> Button:
	var state: Dictionary = Stronghold.state
	var problem := StrongholdRules.build_problem(state, plot, kind)
	var column := _tile_column(kind, Color.WHITE if main else Tiles.TEXT)
	column.add_child(_effects(kind, 1, 0, true))
	var price := HBoxContainer.new()
	price.add_theme_constant_override("separation", 10)
	column.add_child(price)
	price.add_child(UiKit.cost_row(StrongholdRules.cost(kind, 1)))
	price.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(StrongholdRules.build_minutes(kind, 1) * 60.0),
		Tiles.TEXT_DIM, 14, UiKit.SMALL, "", Tiles.GOLD))
	var blocks := _blocks(kind, 1, StrongholdRules.cost(kind, 1))
	if blocks != null:
		column.add_child(blocks)
	var on_build := func() -> void:
		Stronghold.when_done(Stronghold.build(plot, kind), func(result: Dictionary) -> void:
			if result.get("ok", false):
				select("p%d" % plot))
	var tile := _tile(column, on_build, "PrimaryButton" if main else "")
	tile.disabled = problem != ""
	tile.tooltip_text = "%s\n%s\n%s" % [StrongholdRules.BUILDINGS[kind].text, StrongholdRules.effect_text(kind, 1),
		problem if problem != "" else "Click to build it here."]
	if main:
		_guide_button = tile
	return tile


## A palette tile for a building a bigger keep opens: dim, with the padlock and the keep stage it needs.
func _locked_tile(kind: String) -> Button:
	var need := StrongholdRules.keep_needed(kind, 1)
	var column := _tile_column(kind, Tiles.TEXT_DIM)
	var lock := HBoxContainer.new()
	lock.add_theme_constant_override("separation", 4)
	lock.add_child(UiKit.icon(Tiles.LOCKED, 16))
	lock.add_child(UiKit.icon(StrongholdRules.icon("keep", need), 18))
	lock.add_child(UiKit.label(StrongholdRules.STAGES[need - 1], UiKit.SMALL, Tiles.WARN))
	column.add_child(lock)
	var tile := _tile(column, func() -> void: pass)
	tile.disabled = true
	tile.tooltip_text = "%s\n%s\nOpens when the keep reaches %s." % [StrongholdRules.BUILDINGS[kind].text,
		StrongholdRules.effect_text(kind, 1), StrongholdRules.STAGES[need - 1]]
	return tile


func _tile_column(kind: String, name_color: Color) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	top.add_child(UiKit.icon(StrongholdRules.icon(kind), 30))
	top.add_child(UiKit.short_label(StrongholdRules.building_name(kind), UiKit.BODY, name_color))
	return column


## A whole card as one button, its content left aligned with some room around it.
func _tile(content: Control, on_press: Callable, variation: String = "") -> Button:
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_child(content)
	var tile := UiKit.rich_button([margin], on_press, variation)
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	return tile


# --- Buildings ----------------------------------------------------------------

func _building(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var b: Dictionary = state.buildings[building_id]
	var lvl := int(b.level)
	# A burned tavern or fallen barracks from a new game: rebuilt like an upgrade to level 1.
	var ruin := StrongholdRules.is_ruin(state, building_id)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)
	head.add_child(Tiles.icon_rect(StrongholdRules.icon(b.kind, maxi(lvl, 1)), 40,
		StrongholdMap.RUIN_TINT if ruin and b.build.is_empty() else Color.WHITE))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	head.add_child(titles)
	var title := UiKit.label(StrongholdMap.RUIN_NAMES.get(b.kind, "Ruin") if ruin and b.build.is_empty()
		else StrongholdRules.building_name(b.kind), UiKit.TITLE)
	# The building's story is the title's tooltip; the panel shows what it does as icons.
	UiKit.tip(title, StrongholdRules.BUILDINGS[b.kind].text)
	titles.add_child(title)
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 8)
	titles.add_child(level_row)
	var level_pips := UiKit.pips(lvl, StrongholdRules.max_level(b.kind), Tiles.GOLD, lvl if not b.build.is_empty() else -1, 10.0)
	level_pips.size_flags_vertical = SIZE_SHRINK_CENTER
	level_row.add_child(level_pips)
	if b.kind == "keep":
		level_row.add_child(UiKit.label(StrongholdRules.stage(state), UiKit.SMALL, Tiles.GOLD))
	UiKit.tip(level_row, "Level %d of %d" % [lvl, StrongholdRules.max_level(b.kind)] if lvl > 0
		else ("A ruin" if ruin else "Being built"))
	if lvl > 0:
		_body.add_child(_effects(b.kind, lvl, 0))
	elif ruin:
		_body.add_child(_wrapped(StrongholdRules.effect_text(b.kind, 0), UiKit.BODY, Tiles.TEXT_DIM))
		_body.add_child(_effects(b.kind, 0, 0))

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
		# The next level: what changes (the old value, a chevron, the new one in gold), its price, what stands in the way.
		var next_box := UiKit.panel(Color(Tiles.PANEL_LIGHT, 0.6), 8)
		_body.add_child(next_box)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		next_box.add_child(column)
		column.add_child(_effects(b.kind, lvl + 1, lvl, false, ruin))
		var price_row := HBoxContainer.new()
		price_row.add_theme_constant_override("separation", 12)
		column.add_child(price_row)
		price_row.add_child(_cost_row(StrongholdRules.cost(b.kind, lvl + 1), StrongholdRules.build_minutes(b.kind, lvl + 1)))
		var problem := StrongholdRules.upgrade_problem(state, building_id)
		var blocks := _blocks(b.kind, lvl + 1, StrongholdRules.cost(b.kind, lvl + 1))
		if blocks != null:
			price_row.add_child(blocks)
		# While the walls may fall, Pay is the one green button: Upgrade stays plain.
		var raid_first: bool = not state.raid.incoming.is_empty() and float(state.raid.incoming.hold) < RaidRules.HOLD_ENOUGH
		var upgrade := UiKit.rich_button([Tiles.BUILDER if ruin else Tiles.UPGRADE, "Rebuild" if ruin else "Upgrade"],
			func() -> void: Stronghold.upgrade_building(building_id), "" if raid_first else "PrimaryButton")
		upgrade.disabled = problem != ""
		upgrade.tooltip_text = problem if problem != "" else ("Rebuild the %s." % StrongholdRules.building_name(b.kind).to_lower()
			if ruin else "Upgrade to level %d." % (lvl + 1))
		if ruin:
			_rebuild_button = upgrade
		upgrade.custom_minimum_size = Vector2(200, 40)
		upgrade.size_flags_horizontal = SIZE_SHRINK_BEGIN
		var go_row := HBoxContainer.new()
		go_row.add_theme_constant_override("separation", 10)
		column.add_child(go_row)
		go_row.add_child(upgrade)
		# Short of stores or builders: plan it, and it starts by itself while you play PoE2.
		if problem != "" and StrongholdRules.plan_problem(state, building_id) == "":
			go_row.add_child(_plan_control(building_id))
	else:
		_body.add_child(UiKit.tip(UiKit.pips(lvl, lvl, Tiles.GOLD, -1, 12.0), "Fully upgraded."))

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


## The building's worker places as figures: gold ones work (click to take one out), dim ones are open
## (click to put an idle worker there). Then what they make, and the idle workers left.
func _workers_row(building_id: String) -> Control:
	var state: Dictionary = Stronghold.state
	var b: Dictionary = state.buildings[building_id]
	var idle := StrongholdRules.workers_free(state)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(UiKit.tip(UiKit.heading("Workers"), UiKit.TIPS.workers))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	box.add_child(row)
	for i in StrongholdRules.slots(state, building_id):
		var working := i < int(b.workers)
		var place := Button.new()
		place.flat = true
		place.focus_mode = FOCUS_NONE
		place.custom_minimum_size = Vector2(28, 32)
		place.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		var tint := Tiles.GOLD if working else Color(Tiles.TEXT_DIM, 0.5)
		var figure := UiKit.icon(Tiles.WORKER, 24, "", tint)
		figure.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		place.add_child(figure)
		# Hover shows what a click does: an open place lights up, a working one dims toward leaving.
		var hover_tint := Tiles.WARN if working else Tiles.GOLD.lightened(0.2)
		place.mouse_entered.connect(func() -> void: figure.modulate = hover_tint if not place.disabled else tint)
		place.mouse_exited.connect(func() -> void: figure.modulate = tint)
		if working:
			place.tooltip_text = "Working. Click to take this worker out."
			place.pressed.connect(func() -> void: Stronghold.assign_workers(building_id, -1))
		else:
			place.disabled = idle <= 0
			place.tooltip_text = "An open place. Click to put an idle worker here." if idle > 0 \
				else "An open place. No idle workers: a bigger keep brings more."
			place.pressed.connect(func() -> void: Stronghold.assign_workers(building_id, 1))
		row.add_child(place)
	var makes: String = StrongholdRules.BUILDINGS[b.kind].makes
	var equals := UiKit.label("=", UiKit.BODY, Tiles.TEXT_DIM)
	equals.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(equals)
	row.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS[makes], "+%d/h" % roundi(StrongholdRules.output_per_hour(state, building_id)),
		Tiles.GOLD, 20, UiKit.BODY, "%s per hour from this %s." % [makes.capitalize(), StrongholdRules.building_name(b.kind).to_lower()]))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	row.add_child(gap)
	row.add_child(UiKit.icon_text(Tiles.WORKER, str(idle), Tiles.TEXT_DIM, 16, UiKit.SMALL,
		"%s in the stronghold." % ("1 idle worker" if idle == 1 else "%d idle workers" % idle), Color(Tiles.TEXT_DIM, 0.6)))
	return box


## Wounded fighters: face, the wound, a bed or the wait for one, a ring for how far the healing is, and Treat.
func _patients() -> void:
	var state: Dictionary = Stronghold.state
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_body.add_child(head)
	head.add_child(UiKit.tip(UiKit.heading("Patients"), "Wounded fighters. In a bed they heal %sx as fast." %
		String.num(float(StrongholdRules.infirmary(state).get("speed", 1.0)), 1).trim_suffix(".0")))
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(spacer)
	var flasks: int = state.armory.values().filter(func(i: Dictionary) -> bool:
		return ItemStats.category(i) == "flask" and Stronghold.worn_by(i.id) == "").size()
	head.add_child(UiKit.icon_text(Tiles.FLASK, str(flasks), Tiles.TEXT if flasks > 0 else Tiles.TEXT_DIM, 18, UiKit.SMALL,
		"Spare flasks in the armory: each one used as medicine makes a wound heal sooner.",
		Color.WHITE if flasks > 0 else Color(Tiles.TEXT_DIM, 0.6)))
	var wounded: Array = state.fighters.values().filter(func(f: Dictionary) -> bool: return Progression.is_wounded(f))
	if wounded.is_empty():
		_body.add_child(UiKit.icon_text(Tiles.HEALING, "All healthy", Tiles.TEXT_DIM, 18, UiKit.SMALL, "Nobody is wounded."))
		return
	var medicine := Stronghold.best_medicine()
	var ward: Dictionary = StrongholdRules.infirmary(state)
	for f in wounded:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		var bed := Stronghold.in_bed(f)
		row.add_child(UiKit.portrait(f, 32, false, f.name))
		var first := UiKit.short_label(f.name.split(" ")[0], UiKit.BODY)
		first.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(first)
		row.add_child(UiKit.icon(Tiles.WOUNDED, 18, f.wound.name, Tiles.BAD))
		row.add_child(UiKit.icon(Tiles.BED if bed else Tiles.TIME, 18,
			"In a bed: heals %sx as fast." % String.num(float(ward.get("speed", 1.0)), 1).trim_suffix(".0") if bed
			else "Waiting for a bed.", Color.WHITE if bed else Tiles.WARN))
		var left := Stronghold.heal_seconds(f)
		var start := float(f.wound.get("start", -1.0))
		if start >= 0.0:
			var total := maxf(float(f.wound.until) - start, 1.0)
			row.add_child(UiKit.ring(1.0 - (float(f.wound.until) - state.clock) / total, 22, Tiles.GOOD))
		var time := UiKit.label(UiKit.duration(left), UiKit.SMALL, Tiles.TEXT_DIM)
		time.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(time)
		UiKit.tip(row, "%s: %s, heals in %s, %s." % [f.name.split(" ")[0], str(f.wound.name).to_lower(), UiKit.duration(left),
			"in a bed" if bed else "waiting for a bed"])
		if not medicine.is_empty():
			var gap := Control.new()
			gap.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(gap)
			var cut := UiKit.label("-%d%%" % roundi(medicine.cut * 100.0), UiKit.BODY, Tiles.GOOD)
			var treat := UiKit.rich_button(["Treat", Tiles.FLASK, cut], func() -> void: Stronghold.treat(f.id, medicine.item))
			treat.tooltip_text = "Uses the %s from the armory: the wound heals %d%% sooner." % [
				state.armory[medicine.item].name, roundi(medicine.cut * 100.0)]
			row.add_child(treat)


# --- Barracks: the drill master ---------------------------------------------------

## The drill master: crossed swords and "x3" (how much faster fighters at home drill), a ring for the time booked,
## and Hire with its price.
func _drill_master() -> void:
	var state: Dictionary = Stronghold.state
	var d: Dictionary = StrongholdRules.DRILL_MASTER
	var left := maxf(float(state.drill_until) - state.clock, 0.0)
	_body.add_child(UiKit.tip(UiKit.heading("Drill master"),
		"Fighters at home drill %dx as fast while a drill master is here. More levels, more perks." % roundi(d.speed)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	var speed := HBoxContainer.new()
	speed.add_theme_constant_override("separation", 2)
	speed.add_child(UiKit.icon(Tiles.FIGHT, 24, "", Tiles.GOLD if left > 0.0 else Color(Tiles.TEXT_DIM, 0.6)))
	speed.add_child(UiKit.label("x%d" % roundi(d.speed), UiKit.LARGE, Tiles.GOLD if left > 0.0 else Tiles.TEXT_DIM))
	UiKit.tip(speed, "Here for %s more: fighters at home drill %dx as fast." % [UiKit.duration(left), roundi(d.speed)] if left > 0.0
		else "Not here. Hire one and fighters at home drill %dx as fast for an hour." % roundi(d.speed))
	row.add_child(speed)
	if left > 0.0:
		row.add_child(UiKit.ring(left / (60.0 * float(d.max_minutes)), 22, Tiles.GOLD))
		var time := UiKit.label(UiKit.duration(left), UiKit.SMALL, Tiles.TEXT_DIM)
		time.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(time)
	var cost := StrongholdRules.drill_master_cost(state)
	var hire := UiKit.rich_button(["Hire", Tiles.COIN, str(cost)], func() -> void: Stronghold.hire_drill_master())
	hire.tooltip_text = "An hour of drill: %d gold per fighter. Up to %d hours can be booked ahead." % [d.per_fighter, d.max_minutes / 60]
	if state.gold < cost:
		hire.disabled = true
		hire.tooltip_text = "Not enough gold: %d needed." % cost
	elif left + 60.0 * d.minutes > 60.0 * d.max_minutes:
		hire.disabled = true
		hire.tooltip_text = "Booked for the next %s already." % UiKit.duration(left)
	row.add_child(hire)


# --- Walls and raids ----------------------------------------------------------

func _walls() -> void:
	var state: Dictionary = Stronghold.state
	var raid: Dictionary = state.raid
	if not raid.incoming.is_empty():
		_raid_card()
	else:
		var mood := RaidRules.mood(state)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		_body.add_child(head)
		head.add_child(UiKit.tip(UiKit.heading("Rivals"), UiKit.TIPS.raid))
		head.add_child(UiKit.icon(Tiles.MOODS[mood[1]], 22, "", UiKit.tone_color(mood[1])))
		var word := UiKit.label(mood[0], UiKit.BODY, UiKit.tone_color(mood[1]))
		word.size_flags_vertical = SIZE_SHRINK_CENTER
		head.add_child(word)
		_body.add_child(_fuse(state))
	_last_attack()
	var past := int(raid.held) + int(raid.lost)
	if past > 0:
		var record := HBoxContainer.new()
		record.add_theme_constant_override("separation", 6)
		record.add_child(Glyph.make("shield", Vector2(18, 18), {"state": "whole"}))
		record.add_child(UiKit.label(str(raid.held), UiKit.SMALL, Tiles.TEXT))
		record.add_child(Glyph.make("shield", Vector2(18, 18), {"state": "split"}))
		record.add_child(UiKit.label(str(raid.lost), UiKit.SMALL, Tiles.TEXT))
		UiKit.tip(record, "Attacks so far: %d defended, %d lost." % [raid.held, raid.lost])
		_body.add_child(record)


## The last attack where it happened: the shield (whole or split), where they came from and when, the gate's
## life falling round by round with a broken heart where a defender went down, the faces, and what was won or
## lost. Click it for the full report.
func _last_attack() -> void:
	var report := Stronghold.last_defense()
	if report.is_empty():
		return
	var held: bool = report.outcome == "victory"
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 8)
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			navigate.emit({"tab": "War Table", "reports": true}))
	card.tooltip_text = "\n".join(PackedStringArray(report.get("notes", []))) + "\n\nClick for the full report."
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	head.add_child(Glyph.make("shield", Vector2(24, 24), {"state": "whole" if held else "split"}))
	var where := UiKit.short_label(str(report.get("location_name", "Raiders")), UiKit.BODY)
	where.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(where)
	head.add_child(UiKit.label("held" if held else "broke in", UiKit.BODY, Tiles.GOOD if held else Tiles.BAD))
	head.add_child(UiKit.label("%s ago" % UiKit.duration(Stronghold.state.clock - float(report.at)), UiKit.SMALL, Tiles.TEXT_DIM))
	var track: Array = report.get("wall_track", [])
	var downs := {}
	for line in report.get("fighters", []):
		if line.get("down", false) and int(line.get("down_round", 0)) > 0:
			downs[int(line.down_round)] = true
	if not track.is_empty():
		var strip := Control.new()
		var step := clampf(300.0 / track.size(), 4.0, 14.0)
		strip.custom_minimum_size = Vector2(step * track.size(), 40)
		strip.mouse_filter = MOUSE_FILTER_IGNORE
		strip.draw.connect(func() -> void:
			var h := 26.0
			for i in track.size():
				var life := float(track[i])
				var color := Tiles.GOOD if life > 0.5 else (Tiles.WARN if life > 0.2 else Tiles.BAD)
				var bar_h := maxf(h * life, 1.0)
				strip.draw_rect(Rect2(i * step, 40.0 - bar_h, step - 1.0, bar_h), Color(color, 0.85))
				if downs.has(i + 1):
					Glyph.draw_tile(strip, Tiles.WOUNDED, Rect2(i * step + step / 2.0 - 6.0, 0.0, 12.0, 12.0)))
		column.add_child(UiKit.tip(strip, "The gate's life, round by round. A broken heart marks a defender going down."))
	var below := HBoxContainer.new()
	below.add_theme_constant_override("separation", 6)
	column.add_child(below)
	for line in report.get("fighters", []):
		var f: Dictionary = Stronghold.state.fighters.get(line.id, {})
		if not f.is_empty():
			below.add_child(UiKit.portrait(f, 24))
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	below.add_child(gap)
	var amounts: Dictionary = report.get("loot", {}) if held else report.get("lost", {})
	for key in amounts:
		below.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), ("+%s" if held else "-%s") % UiKit.short(amounts[key]),
			Tiles.GOOD if held else Tiles.WARN, 16, UiKit.SMALL))
	UiKit._ignore_mouse(column)


## The rivals' anger as a fuse burning toward a bomb: one stretch per angry place (its kind on top), the rest
## unlit. Dim, with an hourglass, while no raid can start; the reason is in the tooltip.
func _fuse(state: Dictionary) -> Control:
	const WIDTH := 300.0
	var threat: Dictionary = state.raid.threat
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	var ids: Array = threat.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return float(threat[a]) > float(threat[b]))
	var used := 0.0
	var tone := UiKit.tone_color(RaidRules.mood(state)[1])
	var n := 0
	for location_id in ids:
		var share := minf(float(threat[location_id]) / RaidRules.THREAT_LIMIT, 1.0 - used)
		if share * WIDTH < 3.0:
			continue
		used += share
		var place: Dictionary = WorldRules.place(location_id)
		var stretch := VBoxContainer.new()
		stretch.add_theme_constant_override("separation", 1)
		stretch.size_flags_vertical = SIZE_SHRINK_END
		if share * WIDTH >= 18.0 and WorldRules.KIND_ICONS.has(place.get("kind", "")):
			var kind_icon := UiKit.icon(WorldRules.KIND_ICONS[place.kind], 14)
			kind_icon.size_flags_horizontal = SIZE_SHRINK_CENTER
			stretch.add_child(kind_icon)
		stretch.add_child(UiKit.bar(1.0, tone.darkened(0.15 * (n % 2)), share * WIDTH, 8.0))
		UiKit.tip(stretch, "%s: anger %d" % [place.get("name", location_id), roundi(float(threat[location_id]))])
		row.add_child(stretch)
		n += 1
	if used < 1.0:
		var unlit := UiKit.bar(0.0, tone, (1.0 - used) * WIDTH, 8.0)
		unlit.size_flags_vertical = SIZE_SHRINK_END
		row.add_child(unlit)
	var bomb := UiKit.icon(Tiles.BOMB, 22, "", Tiles.TEXT if used < 0.75 else Tiles.BAD)
	bomb.size_flags_vertical = SIZE_SHRINK_END
	row.add_child(bomb)
	var tip := "Every place you beat gets angry, and anger cools over time. When the fuse reaches the bomb, the angriest place sends raiders."
	var quiet := RaidRules.quiet_reason(state)
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 8)
	holder.add_child(row)
	if quiet != "":
		row.modulate.a = 0.45
		var wait := UiKit.icon(Tiles.TIME, 20, "", Tiles.GOLD)
		wait.size_flags_vertical = SIZE_SHRINK_END
		holder.add_child(wait)
		tip += "\n" + quiet
	UiKit.tip(holder, tip)
	return holder


static func _enemy_icon(enemy_name: String) -> Vector2i:
	for e in WorldRules.ENEMIES.values():
		if e.name == enemy_name:
			return e.icon
	return Tiles.UNKNOWN


## A raid on its way as a face-off: the shield, where they come from and when; the raiders "vs" the walls and who
## is home; the chance in pips; Pay (green only when the walls would fall) beside what a break-in would cost.
func _raid_card() -> void:
	var state: Dictionary = Stronghold.state
	var incoming: Dictionary = state.raid.incoming
	var place: Dictionary = incoming.place
	# Everything on the card follows the verdict, so a raid the walls hold does not look like danger.
	var chance := float(incoming.hold)
	var verdict := RaidRules.verdict(chance)
	var tone_color := UiKit.tone_color(verdict[1])
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
	style.border_color = tone_color
	style.border_width_left = 3
	card.add_theme_stylebox_override("panel", style)
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	head.add_child(UiKit.shield(chance, 28))
	var title := UiKit.short_label(place.name, UiKit.LARGE, tone_color if verdict[2] != "whole" else Tiles.TEXT)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.mouse_filter = MOUSE_FILTER_PASS
	title.tooltip_text = str(place.text)
	head.add_child(title)
	head.add_child(UiKit.icon(Tiles.TIME, 20, "When the raiders arrive", Tiles.GOLD))
	_raid_label = UiKit.label("", UiKit.LARGE, tone_color if verdict[2] != "whole" else Tiles.TEXT)
	head.add_child(_raid_label)

	# The face-off: the raiders, "vs", the walls and the fighters at home.
	var face := HFlowContainer.new()
	face.add_theme_constant_override("h_separation", 8)
	face.add_theme_constant_override("v_separation", 4)
	column.add_child(face)
	var report := WorldRules.scout_report(place)
	if RaidRules.has_watchtower(state):
		for enemy_name in report.counts:
			var chip := HBoxContainer.new()
			chip.add_theme_constant_override("separation", 2)
			chip.add_child(UiKit.icon(_enemy_icon(enemy_name), 26, "", Tiles.BAD.lightened(0.2)))
			var count := UiKit.label("x%d" % report.counts[enemy_name], UiKit.BODY)
			count.size_flags_vertical = SIZE_SHRINK_CENTER
			chip.add_child(count)
			UiKit.tip(chip, "%dx %s" % [report.counts[enemy_name], enemy_name])
			face.add_child(chip)
	else:
		var total := 0
		for enemy_name in report.counts:
			total += int(report.counts[enemy_name])
		face.add_child(UiKit.icon_text(Tiles.UNKNOWN, "~%d" % total, Tiles.TEXT, 26, UiKit.BODY,
			"About %d raiders. Stone walls bring a watchtower that shows who they are." % total, Tiles.TEXT_DIM))
	var versus := UiKit.label("vs", UiKit.BODY, Tiles.TEXT_DIM)
	versus.size_flags_vertical = SIZE_SHRINK_CENTER
	face.add_child(versus)
	var home := Stronghold.defenders()
	var walls: Dictionary = RaidRules.walls(state)
	face.add_child(UiKit.icon(StrongholdRules.icon("walls", maxi(1, StrongholdRules.level(state, "walls"))), 26, walls.name))
	for f in home:
		face.add_child(UiKit.portrait(f, 28, false, "%s defends." % f.name.split(" ")[0]))
	if home.is_empty():
		face.add_child(UiKit.icon(Tiles.WARNING, 20, "Nobody is home to defend. Only the %s stands in the way." % walls.name.to_lower(), Tiles.WARN))

	# The odds: 10 pips, "7 of 10" and the word (the pips need the watchtower's count of the raiders).
	var odds := HBoxContainer.new()
	odds.add_theme_constant_override("separation", 8)
	column.add_child(odds)
	if RaidRules.has_watchtower(state):
		var of_ten := roundi(chance * 10.0)
		var pips := UiKit.pips(of_ten, 10, tone_color, -1, 12.0)
		pips.size_flags_vertical = SIZE_SHRINK_CENTER
		odds.add_child(pips)
		odds.add_child(UiKit.label("%d of 10" % of_ten, UiKit.BODY, tone_color))
	odds.add_child(UiKit.label(verdict[0], UiKit.LARGE, tone_color))
	UiKit.tip(odds, ("The walls hold in about %d of 10 fights" % roundi(chance * 10.0) if RaidRules.has_watchtower(state)
		else "The walls: %s" % str(verdict[0]).to_lower())
		+ ", with who is home right now. Warbands back before the raiders arrive help defend. Wounded fighters do not.")

	# Pay, green only when the walls would fall, beside what a break-in costs.
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 12)
	column.add_child(act)
	var cost := int(incoming.tribute)
	var falls := chance < RaidRules.HOLD_ENOUGH
	var pay := UiKit.rich_button(["Pay", Tiles.COIN, str(cost)], func() -> void: Stronghold.pay_tribute(),
		"PrimaryButton" if falls and state.gold >= cost else "")
	pay.tooltip_text = "They turn back and the anger halves. No fight, no loot, no losses."
	if not falls:
		pay.tooltip_text += "\nThe walls should hold, so you probably do not need to pay."
	if state.gold < cost:
		pay.disabled = true
		pay.tooltip_text = "Not enough gold: they want %d." % cost
	act.add_child(pay)
	var risk := HBoxContainer.new()
	risk.add_theme_constant_override("separation", 4)
	risk.add_child(Glyph.make("shield", Vector2(20, 20), {"state": "split"}))
	risk.add_child(UiKit.icon(Tiles.COIN, 18))
	var loss := UiKit.label("-%s" % UiKit.short(RaidRules.expected_loss(state)), UiKit.BODY, Tiles.WARN)
	loss.size_flags_vertical = SIZE_SHRINK_CENTER
	risk.add_child(loss)
	risk.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(risk, "If they break in, they take a fifth of your gold and stores (about %d gold worth). Nobody dies, but defenders can be wounded." %
		roundi(RaidRules.expected_loss(state)))
	act.add_child(risk)
	_tick()


# --- Library ------------------------------------------------------------------

## The library: pick a fighter (face, name, their skill as a small gem, a green dot when a stash gem would help),
## their skill as a PoE2 gem with linked sockets, then the gems in the stash.
func _library(building_id: String) -> void:
	var state: Dictionary = Stronghold.state
	var library_level := int(state.buildings[building_id].level)
	var room := SkillRules.support_slots(library_level)
	if not state.fighters.has(_skill_fighter):
		_skill_fighter = ""
		for f in state.fighters.values():
			if _skill_fighter == "" or (f.get("skill", {}).is_empty() and not state.fighters[_skill_fighter].get("skill", {}).is_empty()):
				_skill_fighter = f.id
	if _skill_fighter == "":
		return
	var helps := {}
	for entry in Stronghold.library_suggestions():
		helps[entry.fighter] = true
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_body.add_child(flow)
	var group := ButtonGroup.new()
	for f in state.fighters.values():
		var skill: Dictionary = f.get("skill", {})
		var parts: Array = [UiKit.portrait(f, 22), f.name.split(" ")[0]]
		if skill.is_empty():
			parts.append(UiKit.socket(18, Color(Tiles.TEXT_DIM, 0.8)))
		else:
			parts.append(UiKit.gem(skill, 22, Stronghold.stats_of(f.id).skill_problem != ""))
		if helps.has(f.id):
			parts.append(UiKit.dot(Tiles.GOOD, 8))
		var b := UiKit.rich_button(parts, func() -> void:
			_skill_fighter = f.id
			_cutting = ""
			_gem_filter = ""
			refresh())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = f.id == _skill_fighter
		b.tooltip_text = "%s: %s%s" % [f.name, "%s, level %d" % [skill.name, skill.level] if not skill.is_empty() else "no skill yet",
			"\nA gem in the stash would make them stronger." if helps.has(f.id) else ""]
		flow.add_child(b)

	var f: Dictionary = state.fighters[_skill_fighter]
	_body.add_child(_skill_card(f, room, library_level))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_body.add_child(head)
	head.add_child(UiKit.heading("Gems in the stash"))
	if _gem_filter == "support":
		var clear := UiKit.rich_button([UiKit.gem({"kind": "support"}, 16), "supports", Tiles.CLOSE], func() -> void:
			_gem_filter = ""
			refresh(), "QuietButton")
		clear.tooltip_text = "Showing support gems only. Click to show every gem."
		head.add_child(clear)
	var gems: Array = state.armory.values().filter(func(i: Dictionary) -> bool:
		var kind := str(SkillRules.gem_info(i).get("kind", ""))
		return kind != "" and (_gem_filter != "support" or kind in ["support", "uncut_support"]))
	if gems.is_empty():
		_body.add_child(UiKit.tip(UiKit.label("%s on a gem in PoE2" % ItemBridge.hotkey, UiKit.SMALL, Tiles.TEXT_DIM),
			"No gems yet. Hover a skill gem, support gem or uncut gem in PoE2 and press %s." % ItemBridge.hotkey))
		return
	var order := {"skill": 0, "uncut_skill": 1, "uncut_spirit": 2, "support": 3, "uncut_support": 4}
	gems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := SkillRules.gem_info(a)
		var gb := SkillRules.gem_info(b)
		return order[ga.kind] < order[gb.kind] if ga.kind != gb.kind else int(ga.level) > int(gb.level))
	for item in gems.slice(0, 10):
		_body.add_child(_gem_card(item, f, room))
	if gems.size() > 10:
		_body.add_child(UiKit.tip(UiKit.label("+%d" % (gems.size() - 10), UiKit.SMALL, Tiles.TEXT_DIM),
			"%d more gems in the stash." % (gems.size() - 10)))


## A fighter's skill as a PoE2 gem: the gem in its attribute color with its level (dark with the no-entry sign
## when it does not work), linked to its support sockets: filled (click to remove), open (a gold ring: click to
## see the support gems) or locked (padlock and the library level). Then the name and the tags as icons.
func _skill_card(f: Dictionary, room: int, library_level: int) -> Control:
	var skill: Dictionary = f.get("skill", {})
	var first: String = f.name.split(" ")[0]
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	card.add_child(row)
	if skill.is_empty():
		var empty := UiKit.ghost(Vector2(52, 52), null, Tiles.TEXT_DIM)
		row.add_child(empty)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(12, 0)
		row.add_child(gap)
		var none := UiKit.label("No skill yet", UiKit.BODY, Tiles.TEXT_DIM)
		none.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(none)
		UiKit.tip(card, "%s has no skill yet. Teach one with a skill gem, or cut an uncut skill gem into one." % first)
		return card
	var problem: String = Stronghold.stats_of(f.id).skill_problem
	var gem := UiKit.gem(skill, 48, problem != "")
	gem.mouse_filter = MOUSE_FILTER_PASS
	gem.tooltip_text = "%s, level %d\n%s" % [skill.name, skill.level, SkillRules.describe(skill) if problem == "" else "Not working: %s" % problem.to_lower()]
	row.add_child(gem)
	var color := SkillRules.gem_color(skill)
	for i in SkillRules.support_slots(StrongholdRules.max_level("library")):
		var link := UiKit.bar(1.0, Color(Tiles.TEXT_DIM, 0.6) if i < room else Color(Tiles.TEXT_DIM, 0.25), 12.0, 3.0)
		link.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(link)
		var socket := Button.new()
		socket.flat = true
		socket.focus_mode = FOCUS_NONE
		socket.custom_minimum_size = Vector2(32, 32)
		socket.size_flags_vertical = SIZE_SHRINK_CENTER
		var face: Control
		if i < skill.supports.size():
			var support: Dictionary = skill.supports[i]
			face = Glyph.make("gem", Vector2(32, 32), {"color": color, "small": true})
			socket.mouse_default_cursor_shape = CURSOR_POINTING_HAND
			socket.tooltip_text = "%s: %s\nClick to remove it." % [support.name, SkillRules.support_text(support)]
			var index: int = i
			socket.pressed.connect(func() -> void:
				Modal.ask(self, "Remove %s?" % support.name, "The support gem is lost. Its socket opens for another one.", "Remove",
					func() -> void: Stronghold.remove_support(f.id, index)))
		elif i < room:
			face = UiKit.socket(32)
			socket.mouse_default_cursor_shape = CURSOR_POINTING_HAND
			socket.tooltip_text = "An open socket: a support gem from the stash goes here. Click to see them."
			socket.pressed.connect(func() -> void:
				_gem_filter = "support"
				refresh())
		else:
			var need := library_level + 1
			while SkillRules.support_slots(need) <= i:
				need += 1
			face = _locked_place(need)
			socket.tooltip_text = "Opens with the library at level %d." % need
		face.mouse_filter = MOUSE_FILTER_IGNORE
		socket.add_child(face)
		face.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.add_child(socket)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(12, 0)
	row.add_child(gap2)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(column)
	var title := UiKit.short_label(skill.name, UiKit.LARGE, Tiles.TEXT if problem == "" else Tiles.TEXT_DIM)
	title.mouse_filter = MOUSE_FILTER_PASS
	title.tooltip_text = gem.tooltip_text
	column.add_child(title)
	column.add_child(UiKit.tag_icons(skill.tags, 16))
	if problem != "":
		column.add_child(UiKit.icon_text(Tiles.NO_FIT, problem.trim_suffix("."), Tiles.WARN, 16, UiKit.SMALL,
			"%s's %s does not work: %s" % [first, skill.name, problem.to_lower()]))
	return card


func _gem_card(item: Dictionary, f: Dictionary, room: int) -> Control:
	var gem := SkillRules.gem_info(item)
	var skill: Dictionary = f.get("skill", {})
	var first: String = f.name.split(" ")[0]
	var weapon := Stronghold.weapon_of(f.id)
	var card := _item_card(item)
	var line: HBoxContainer = card.get_child(0)
	var info: VBoxContainer = line.get_child(1)
	var sub: Label = info.get_child(1).get_child(0)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 6)
	buttons.add_theme_constant_override("v_separation", 4)
	info.add_child(buttons)
	var reasons := PackedStringArray()
	var count := " x%d" % int(item.stack_size) if int(item.get("stack_size", 1)) > 1 else ""
	match gem.kind:
		"skill":
			sub.text = count
			var tags := UiKit.tag_icons(gem.tags, 14)
			sub.get_parent().add_child(tags)
			sub.get_parent().move_child(tags, 0)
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
			sub.text = count.strip_edges()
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
			var cut := UiKit.quiet("Cut..." if _cutting != item.id else "Cut", func() -> void:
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
				sub.text = SkillRules.support_text(entry) + count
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
				sub.text = "engrave as" + count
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
		info.add_child(UiKit.icon_text(Tiles.NO_FIT, reasons[0], Tiles.WARN, 14, UiKit.SMALL))
	# The level is on the gem and its kind in its color: an empty word line goes.
	sub.get_parent().visible = sub.text != "" or sub.get_parent().get_child_count() > 1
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
	orbs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := int(ItemCraft.orb_of(a).forge)
		var fb := int(ItemCraft.orb_of(b).forge)
		return fa < fb if fa != fb else str(a.name) < str(b.name))
	# The item the last orb went on stays on top, with what changed and what to do next.
	if _last_item != "" and state.armory.has(_last_item):
		_body.add_child(_result_card(state.armory[_last_item], orbs, forge_level))
	_orb_picker(orbs, forge_level)
	_salvage_section(forge_level)


## The crafted item after an orb: its icon, name and mod pips; the orb and what it did; the wearer's power change
## or "Equip on X"; and the orbs that fit it next, one click each.
func _result_card(item: Dictionary, orbs: Array, forge_level: int) -> Control:
	var state: Dictionary = Stronghold.state
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 8)
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 8)
	style.border_color = Tiles.GOLD
	style.border_width_left = 3
	card.add_theme_stylebox_override("panel", style)
	ItemTip.attach(card, item)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	column.add_child(line)
	line.add_child(UiKit.item_icon(item, 32))
	var item_name := UiKit.short_label(item.name, UiKit.LARGE, Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	item_name.size_flags_horizontal = SIZE_EXPAND_FILL
	item_name.mouse_filter = MOUSE_FILTER_PASS
	line.add_child(item_name)
	line.add_child(UiKit.mod_pips(item, {}, 10.0))
	if _last_said != "":
		var did := HBoxContainer.new()
		did.add_theme_constant_override("separation", 6)
		column.add_child(did)
		if _last_orb_cell != Vector2i.ZERO:
			did.add_child(UiKit.icon(_last_orb_cell, 20))
		var said := _wrapped(_last_said.substr(0, 1).to_upper() + _last_said.substr(1), UiKit.BODY, Tiles.GOOD)
		said.size_flags_horizontal = SIZE_EXPAND_FILL
		did.add_child(said)
	var next := HFlowContainer.new()
	next.add_theme_constant_override("h_separation", 6)
	next.add_theme_constant_override("v_separation", 4)
	column.add_child(next)
	# For the fighters: the wearer's power change, or who it would make stronger now.
	var owner := Stronghold.worn_by(item.id)
	if owner != "":
		var f: Dictionary = state.fighters[owner]
		var worn := HBoxContainer.new()
		worn.add_theme_constant_override("separation", 4)
		worn.add_child(UiKit.portrait(f, 26, false, "%s wears it." % f.name.split(" ")[0]))
		if _last_power.size() == 3 and _last_power[0] == owner:
			var change := UiKit.delta(float(_last_power[1]), float(_last_power[2]), false, UiKit.BODY)
			change.size_flags_vertical = SIZE_SHRINK_CENTER
			worn.add_child(change)
		next.add_child(worn)
	else:
		var up := Stronghold.best_upgrade(item)
		if not up.is_empty():
			var f: Dictionary = state.fighters[up.fighter]
			var equip := UiKit.rich_button([UiKit.portrait(f, 22), "Equip on %s" % f.name.split(" ")[0], UiKit.delta(1.0, 1.0 + float(up.gain))],
				func() -> void: Stronghold.equip(up.fighter, item.id, up.slot))
			equip.tooltip_text = "Puts it on %s: %d%% more power." % [f.name.split(" ")[0], roundi(float(up.gain) * 100.0)]
			next.add_child(equip)
	# The orbs that fit it now, each a click away.
	if ItemCraft.can_craft(item):
		for orb_item in orbs:
			var orb := ItemCraft.orb_of(orb_item)
			if int(orb.forge) > forge_level or ItemCraft.orb_problem(item, orb) != "":
				continue
			var use := UiKit.rich_button([UiKit.item_icon(orb_item, 20), "x%d" % int(orb_item.get("stack_size", 1))],
				func() -> void: _try_orb(item, orb_item), "QuietButton")
			use.tooltip_text = "Use a %s on it: %s" % [orb_item.name, orb.text]
			next.add_child(use)
	if item.id == _flash_item:
		(func() -> void: UiKit.flash(card, 1.6)).call_deferred()
	return card


## The orb shelf, like PoE2's currency tab: a slot per orb kind in a fixed order with its stack count, a ghost
## slot for an orb you have none of, a padlock and the forge level for one the forge cannot use yet. Under it the
## picked orb's name and what it does as glyphs, then the items it fits, their mod dots showing what it would do.
func _orb_picker(orbs: Array, forge_level: int) -> void:
	var state: Dictionary = Stronghold.state
	if not orbs.is_empty() and (not state.armory.has(_orb) or ItemCraft.orb_of(state.armory[_orb]).is_empty()):
		_orb = orbs[0].id
		for orb_item in orbs:
			if int(ItemCraft.orb_of(orb_item).forge) <= forge_level:
				_orb = orb_item.id
				break
	var shelf := HFlowContainer.new()
	shelf.add_theme_constant_override("h_separation", 4)
	shelf.add_theme_constant_override("v_separation", 4)
	_body.add_child(shelf)
	var group := ButtonGroup.new()
	for orb_name in ItemCraft.ORBS:
		var kind: Dictionary = ItemCraft.ORBS[orb_name]
		var owned := orbs.filter(func(i: Dictionary) -> bool: return ItemCraft.orb_of(i).id == kind.id)
		if owned.is_empty():
			var ghost := UiKit.ghost(Vector2(44, 44), _orb_face(Tiles.ORB_ICONS[kind.id], 0, int(kind.forge) if int(kind.forge) > forge_level else 0,
				0.3), Tiles.TEXT_DIM)
			ghost.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			ghost.tooltip_text = "%s: none in the stash. %s" % ["An essence" if kind.id == "essence" else orb_name, kind.text]
			ghost.mouse_filter = MOUSE_FILTER_PASS
			shelf.add_child(ghost)
		for orb_item in owned:
			shelf.add_child(_orb_slot(orb_item, forge_level, group))
	if orbs.is_empty():
		_body.add_child(UiKit.tip(UiKit.label("%s on an orb in PoE2" % ItemBridge.hotkey, UiKit.SMALL, Tiles.TEXT_DIM),
			"No orbs in the stash yet. Hover an Orb of Transmutation, Augmentation, Regal or Alchemy in PoE2 and press %s." % ItemBridge.hotkey))
		return

	var picked: Dictionary = state.armory[_orb]
	var orb := ItemCraft.orb_of(picked)
	var verbs := HBoxContainer.new()
	verbs.add_theme_constant_override("separation", 6)
	_body.add_child(verbs)
	verbs.add_child(UiKit.label(picked.name, UiKit.BODY, Tiles.GOLD))
	for verb in ORB_VERBS.get(orb.id, []):
		match str(verb[0]):
			"rarity":
				verbs.add_child(UiKit.icon(Tiles.UPGRADE, 16))
				verbs.add_child(UiKit.label(str(verb[1]).to_lower(), UiKit.SMALL, Tiles.RARITY_COLORS.get(verb[1], Tiles.TEXT)))
			"plus":
				verbs.add_child(UiKit.label("+%d" % verb[1], UiKit.BODY, Tiles.GOOD))
			"minus":
				verbs.add_child(UiKit.label("-%d" % verb[1], UiKit.BODY, Tiles.WARN))
			"dice":
				verbs.add_child(UiKit.icon(Tiles.DICE, 16))
			"skull":
				verbs.add_child(UiKit.icon(Tiles.DANGER, 16, "", Tiles.BAD))
	UiKit.tip(verbs, "%s: %s" % [picked.name, orb.text])
	if int(orb.forge) > forge_level:
		var lock := HBoxContainer.new()
		lock.add_theme_constant_override("separation", 4)
		lock.add_child(UiKit.icon(Tiles.LOCKED, 16))
		lock.add_child(UiKit.icon(StrongholdRules.icon("forge"), 18))
		lock.add_child(UiKit.pips(int(orb.forge), StrongholdRules.max_level("forge"), Tiles.WARN, -1, 8.0))
		UiKit.tip(lock, "Upgrade the forge to level %d to use this orb." % orb.forge)
		verbs.add_child(lock)
		return

	var fits: Array = []
	var others := {}
	for item in state.armory.values():
		if not ItemCraft.can_craft(item) or item.id == _last_item:
			continue
		var problem := ItemCraft.orb_problem(item, orb)
		var owner := Stronghold.worn_by(item.id)
		if problem == "":
			fits.append(item)
		else:
			others[problem] = others.get(problem, 0) + 1
	if fits.is_empty():
		if _last_item == "":
			_body.add_child(UiKit.icon_text(Tiles.NO_FIT, "Nothing fits", Tiles.TEXT_DIM, 16, UiKit.SMALL,
				"Nothing in the armory fits this orb. %s" % _most_common(others)))
		return
	fits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa := Stronghold.worn_by(a.id) != ""
		var wb := Stronghold.worn_by(b.id) != ""
		return wa and not wb if wa != wb else int(a.get("item_level", 0)) > int(b.get("item_level", 0)))
	for item in fits.slice(0, 8):
		_body.add_child(_craft_row(item, picked, orb))
	if fits.size() > 8:
		_body.add_child(UiKit.tip(UiKit.label("+%d" % (fits.size() - 8), UiKit.SMALL, Tiles.TEXT_DIM),
			"%d more items this orb fits." % (fits.size() - 8)))


## One slot of the orb shelf: the orb, its stack count, a padlock while the forge is too low. Gold frame = picked.
func _orb_slot(orb_item: Dictionary, forge_level: int, group: ButtonGroup) -> Button:
	var orb := ItemCraft.orb_of(orb_item)
	var locked := int(orb.forge) > forge_level
	var slot := Button.new()
	slot.toggle_mode = true
	slot.button_group = group
	slot.focus_mode = FOCUS_NONE
	slot.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	slot.custom_minimum_size = Vector2(44, 44)
	var normal := UiKit.box(Color(Tiles.BUTTON, 0.55), 6, 0)
	normal.border_color = Color(Tiles.TEXT_DIM, 0.35)
	normal.set_border_width_all(1)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Tiles.BUTTON_HOVER
	var picked := normal.duplicate() as StyleBoxFlat
	picked.bg_color = Tiles.BUTTON_SELECTED
	picked.border_color = Tiles.GOLD
	picked.set_border_width_all(2)
	slot.add_theme_stylebox_override("normal", normal)
	slot.add_theme_stylebox_override("hover", hover)
	slot.add_theme_stylebox_override("pressed", picked)
	slot.add_theme_stylebox_override("hover_pressed", picked)
	var face := _orb_face(Tiles.item_icon(orb_item), int(orb_item.get("stack_size", 1)), int(orb.forge) if locked else 0,
		0.45 if locked else 1.0)
	face.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	slot.add_child(face)
	slot.button_pressed = orb_item.id == _orb
	slot.pressed.connect(func() -> void:
		_orb = orb_item.id
		_last_said = ""
		_last_item = ""
		refresh())
	slot.tooltip_text = "%s x%d\n%s%s" % [orb_item.name, int(orb_item.get("stack_size", 1)), orb.text,
		"\nNeeds the forge at level %d." % orb.forge if locked else ""]
	return slot


## What sits in an orb slot: the icon, the stack count top left (0 = none), the padlock and forge level bottom right.
func _orb_face(cell: Vector2i, stack: int, needs_level: int, alpha: float) -> Control:
	var face := Control.new()
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.custom_minimum_size = Vector2(44, 44)
	var icon := UiKit.icon(cell, 24)
	icon.modulate.a = alpha
	face.add_child(icon)
	# Offsets by hand: a fresh control's minimum size is not known yet, so the MINSIZE presets would place it wrong.
	icon.set_anchors_preset(PRESET_CENTER)
	icon.offset_left = -12.0
	icon.offset_top = -12.0
	icon.offset_right = 12.0
	icon.offset_bottom = 12.0
	if stack > 0:
		var count := UiKit.label(str(stack), UiKit.SMALL, Tiles.TEXT)
		count.add_theme_constant_override("outline_size", 4)
		count.add_theme_color_override("font_outline_color", Glyph.DARK)
		count.position = Vector2(3, -2)
		face.add_child(count)
	if needs_level > 0:
		var lock := HBoxContainer.new()
		lock.add_theme_constant_override("separation", 0)
		lock.mouse_filter = MOUSE_FILTER_IGNORE
		var level := UiKit.label(str(needs_level), UiKit.SMALL, Tiles.WARN)
		level.add_theme_constant_override("outline_size", 4)
		level.add_theme_color_override("font_outline_color", Glyph.DARK)
		lock.add_child(level)
		lock.add_child(UiKit.icon(Tiles.LOCKED, 12))
		face.add_child(lock)
		lock.set_anchors_preset(PRESET_BOTTOM_RIGHT)
		lock.offset_left = -2.0
		lock.offset_right = -2.0
		lock.offset_top = -1.0
		lock.offset_bottom = -1.0
		lock.grow_horizontal = GROW_DIRECTION_BEGIN
		lock.grow_vertical = GROW_DIRECTION_BEGIN
	return face


func _craft_row(item: Dictionary, orb_item: Dictionary, orb: Dictionary) -> Control:
	var card := _item_card(item, orb)
	var line: HBoxContainer = card.get_child(0)
	var use := UiKit.rich_button([UiKit.item_icon(orb_item, 18), "Use"], func() -> void: _try_orb(item, orb_item))
	use.size_flags_vertical = SIZE_SHRINK_CENTER
	use.tooltip_text = "Uses one %s on it." % orb_item.name
	line.add_child(use)
	if item.id == _flash_item:
		(func() -> void: UiKit.flash(card, 1.6)).call_deferred()
	return card


## Uses an orb on an item, asking first when it can go wrong: a Vaal orb, or chaos and annul on worn gear.
func _try_orb(item: Dictionary, orb_item: Dictionary) -> void:
	var orb := ItemCraft.orb_of(orb_item)
	var orb_id: String = orb_item.id
	var owner := Stronghold.worn_by(item.id)
	if orb.id == "vaal":
		Modal.ask(self, "Corrupt %s?" % item.name, "A Vaal orb does something good, nothing, or something bad. The item cannot be crafted after.",
			"Corrupt", func() -> void: _use_orb(item.id, orb_id))
	elif orb.id in ["chaos", "annul"] and owner != "":
		var who: String = Stronghold.state.fighters[owner].name.split(" ")[0]
		Modal.ask(self, "%s on %s's %s?" % [orb_item.name, who, item.name],
			"It takes a random mod off, so %s may get weaker." % who, "Use it", func() -> void: _use_orb(item.id, orb_id))
	else:
		_use_orb(item.id, orb_id)


func _use_orb(item_id: String, orb_id: String) -> void:
	var orb_item: Dictionary = Stronghold.state.armory[orb_id]
	var cell := Tiles.item_icon(orb_item)
	# In co-op on the joining PC the answer comes from the host a moment later.
	Stronghold.when_done(Stronghold.craft(item_id, orb_id), func(result: Dictionary) -> void:
		if result.get("ok", false):
			_last_said = str(result.result)
			_last_orb_cell = cell
			_last_power = [str(result.get("owner", "")), float(result.get("before", 0)), float(result.get("after", 0))]
			_last_item = item_id
			_flash_item = item_id
			refresh()
			_flash_item = "")


func _salvage_section(forge_level: int) -> void:
	var state: Dictionary = Stronghold.state
	var mult: float = StrongholdRules.info("forge", forge_level).salvage
	var anvil := StrongholdRules.icon("forge")
	_body.add_child(UiKit.tip(UiKit.heading("Salvage into iron"), UiKit.TIPS.salvage))
	if int(state.resources.iron) >= StrongholdRules.storage(state):
		_body.add_child(UiKit.icon_text(Tiles.IRON, "Full", Tiles.WARN, 20, UiKit.BODY,
			"The iron store is full. Spend or sell iron first, or salvaged items would be lost for nothing."))
		return
	var junk := Stronghold.junk()
	var junk_iron := 0
	for item_id in junk:
		junk_iron += ItemCraft.salvage_iron(state.armory[item_id], mult)
	if junk.is_empty():
		_body.add_child(UiKit.icon_text(anvil, "Nothing spare", Tiles.TEXT_DIM, 18, UiKit.SMALL,
			"Every normal or magic item still helps someone.", Color(Tiles.TEXT_DIM, 0.6)))
	else:
		# "[anvil] 2 spare > [iron] +13": what goes in, what comes out.
		var bulk := UiKit.rich_button([anvil, "%d spare" % junk.size(), UiKit.label(">", UiKit.BODY, Tiles.TEXT_DIM), Tiles.IRON,
			UiKit.label("+%d" % junk_iron, UiKit.BODY, Tiles.GOOD)], func() -> void: Stronghold.salvage_junk())
		bulk.tooltip_text = "Salvages %s: normal and magic gear nobody wears and nobody gets stronger from. Rares, uniques and flasks stay." % \
			UiKit.plural(junk.size(), "spare item")
		bulk.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_body.add_child(bulk)
	var spare: Array = state.armory.values().filter(func(i: Dictionary) -> bool:
		return ItemCraft.can_salvage(i) and not i.id in junk and Stronghold.worn_by(i.id) == "" and not i.get("trophy", false))
	if spare.is_empty():
		return
	spare.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("value", 0)) < int(b.get("value", 0)))
	for item in spare.slice(0, 6):
		var card := _item_card(item)
		var line: HBoxContainer = card.get_child(0)
		var iron := ItemCraft.salvage_iron(item, mult)
		var on_salvage := func() -> void:
			if item.get("rarity", "") in ["Rare", "Unique"]:
				Modal.ask(self, "Salvage %s?" % item.name, "It breaks down into %d iron. This cannot be undone." % iron, "Salvage",
					func() -> void: Stronghold.salvage(item.id), [[Tiles.item_icon(item), ""]], [[Tiles.IRON, "+%d" % iron]])
			else:
				Stronghold.salvage(item.id)
		var button := UiKit.rich_button([anvil, UiKit.label("+%d" % iron, UiKit.SMALL, Tiles.GOOD), Tiles.IRON], on_salvage, "QuietButton")
		button.tooltip_text = "Salvage it into %d iron." % iron
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(button)
		_body.add_child(card)
	if spare.size() > 6:
		_body.add_child(UiKit.tip(UiKit.label("+%d" % (spare.size() - 6), UiKit.SMALL, Tiles.TEXT_DIM),
			"%d more spare items, the least valuable shown first." % (spare.size() - 6)))


## An item as a small card: icon, name in its rarity color, and under it the mod dots (with what `orb` would do)
## and the face of whoever wears it; rarity and class for items the forge cannot work on. The HBox is child 0.
func _item_card(item: Dictionary, orb: Dictionary = {}) -> PanelContainer:
	var card := UiKit.panel(Tiles.PANEL_LIGHT, 6)
	ItemTip.attach(card, item)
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
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 6)
	sub.mouse_filter = MOUSE_FILTER_PASS
	text.add_child(sub)
	if ItemCraft.can_craft(item) and (item.rarity in ["Magic", "Rare"] or not orb.is_empty()):
		sub.add_child(UiKit.mod_pips(item, orb))
	else:
		var kind := UiKit.short_label("%s %s" % [item.rarity, item.item_class], UiKit.SMALL, Tiles.TEXT_DIM)
		kind.mouse_filter = MOUSE_FILTER_PASS
		sub.add_child(kind)
	var owner := Stronghold.worn_by(item.id)
	if owner != "":
		var f: Dictionary = Stronghold.state.fighters[owner]
		sub.add_child(UiKit.portrait(f, 20, false, "%s wears it." % f.name.split(" ")[0]))
	return card


static func _most_common(counts: Dictionary) -> String:
	var best := ""
	for key in counts:
		if best == "" or counts[key] > counts[best]:
			best = key
	return best


# --- Market -------------------------------------------------------------------

## The market: lot sizes, the keep's needs as one buy, then a row per resource: the stock, a price gauge with the
## cheap and dear zones and a marker, and Buy and Sell (a gold frame on the good deal).
func _market() -> void:
	var state: Dictionary = Stronghold.state
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_body.add_child(head)
	var heading := UiKit.tip(UiKit.heading("Trade"), UiKit.TIPS.swing)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(heading)
	# How much one click moves: one lot of 10, five lots, or ten.
	var group := ButtonGroup.new()
	for lots in [1, 5, 10]:
		var b := UiKit.toggle("x%d" % (lots * StrongholdRules.MARKET_LOT), group, func() -> void:
			_market_lots = lots
			refresh())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.button_pressed = lots == _market_lots
		b.tooltip_text = "Buy and sell %d per click." % (lots * StrongholdRules.MARKET_LOT)
		head.add_child(b)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(8, 0)
	head.add_child(gap)
	head.add_child(UiKit.icon(Tiles.TIME, 16, "New prices every hour", Tiles.GOLD))
	_market_label = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_market_label.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(_market_label, "New prices in this long.")
	head.add_child(_market_label)
	_market_hour = floori(float(state.clock) / 3600.0)
	_needs_button()
	var cap := StrongholdRules.storage(state)
	var amount := _market_lots * StrongholdRules.MARKET_LOT
	var span: float = StrongholdRules.MARKET_SWING[1] - StrongholdRules.MARKET_SWING[0]
	for key in StrongholdRules.MARKET_BASE:
		var prices := StrongholdRules.market_prices(state, key)
		var have := int(state.resources.get(key, 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		row.add_child(UiKit.icon(Tiles.RESOURCE_ICONS[key], 24, key.capitalize()))
		var stock := VBoxContainer.new()
		stock.add_theme_constant_override("separation", 0)
		stock.size_flags_vertical = SIZE_SHRINK_CENTER
		stock.add_child(UiKit.bar(float(have) / maxf(cap, 1.0), Tiles.WARN if have >= cap else Tiles.TEXT_DIM, 64.0, 5.0, have >= cap))
		stock.add_child(UiKit.label(UiKit.short(have), UiKit.SMALL, Tiles.WARN if have >= cap else Tiles.TEXT_DIM))
		UiKit.tip(stock, "%s: %d of %d in the stores." % [key.capitalize(), have, cap])
		row.add_child(stock)
		var swing := float(prices.swing)
		var mood: Array = StrongholdRules.market_mood(swing)
		var price_box := HBoxContainer.new()
		price_box.add_theme_constant_override("separation", 4)
		price_box.size_flags_horizontal = SIZE_EXPAND_FILL
		price_box.add_child(UiKit.gauge((swing - StrongholdRules.MARKET_SWING[0]) / span,
			(0.94 - StrongholdRules.MARKET_SWING[0]) / span, (1.06 - StrongholdRules.MARKET_SWING[0]) / span, 64.0))
		if mood[1] == "good":
			price_box.add_child(UiKit.icon(Tiles.WORSE, 16, "", Tiles.GOOD))
		elif mood[1] == "warn":
			price_box.add_child(UiKit.icon(Tiles.BETTER, 16, "", Tiles.WARN))
		UiKit.tip(price_box, "%s is %s this hour (%d%% of the usual price). %s" % [key.capitalize(), mood[0], roundi(swing * 100.0),
			UiKit.TIPS.swing])
		row.add_child(price_box)
		var buy_price: int = prices.buy * _market_lots
		var sell_price: int = prices.sell * _market_lots
		var buy := UiKit.rich_button(["Buy", Tiles.COIN, str(buy_price)], func() -> void: Stronghold.trade(key, _market_lots))
		buy.tooltip_text = "Buy %d %s for %d gold." % [amount, key, buy_price]
		if state.gold < buy_price:
			buy.disabled = true
			buy.tooltip_text = "Not enough gold: %d %s cost %d." % [amount, key, buy_price]
		elif have + amount > cap:
			buy.disabled = true
			buy.tooltip_text = "No room for %d more. Upgrade the keep for bigger stores." % amount
		elif mood[1] == "good":
			UiKit.outline(buy)
			buy.tooltip_text += " Cheap this hour."
		row.add_child(buy)
		var sell := UiKit.rich_button(["Sell", Tiles.COIN, str(sell_price)], func() -> void: Stronghold.trade(key, -_market_lots))
		sell.tooltip_text = "Sell %d %s for %d gold." % [amount, key, sell_price]
		if have < amount:
			sell.disabled = true
			sell.tooltip_text = "You need at least %d %s to sell." % [amount, key]
		elif mood[1] == "warn":
			UiKit.outline(sell)
			sell.tooltip_text += " Dear this hour: a good time to sell."
		row.add_child(sell)
	_tick()


## The keep's next stage and what it still lacks, with one click to buy all of it (gold aside).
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
	var box := UiKit.panel(Tiles.PANEL_LIGHT, 6)
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 6)
	style.border_color = Tiles.GOLD
	style.set_border_width_all(1)
	box.add_theme_stylebox_override("panel", style)
	_body.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(UiKit.icon(StrongholdRules.icon("keep", keep_level + 1), 26, "The keep's next stage: %s" % stage))
	row.add_child(UiKit.icon(Tiles.UPGRADE, 16))
	for key in lots:
		row.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS[key], str(int(lots[key]) * StrongholdRules.MARKET_LOT), Tiles.TEXT, 18,
			UiKit.BODY))
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)
	var b := UiKit.rich_button(["Buy", Tiles.COIN, str(price)], func() -> void:
		for key in lots:
			Stronghold.trade(key, int(lots[key])))
	b.disabled = state.gold < price
	b.tooltip_text = "Not enough gold for all of it." if b.disabled else \
		"Buy what the %s still needs: %s, in lots of %d at today's prices." % [stage, ", ".join(words), StrongholdRules.MARKET_LOT]
	row.add_child(b)


# --- Trophy hall --------------------------------------------------------------

## The trophy hall as a wall: a banner per castle (yours once taken, a dim "?" before), plaques for the uniques
## on display (empty ones dashed, locked ones with a padlock and the hall level), the company's total bonus,
## then the uniques in the armory with Put up.
func _trophies() -> void:
	var state: Dictionary = Stronghold.state
	var slots := StrongholdRules.trophy_slots(state)
	var shown: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return i.get("trophy", false))
	var wall := UiKit.panel(Color(Tiles.PANEL, 0.7), 10)
	_body.add_child(wall)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	wall.add_child(column)
	# Banners.
	var banners := HBoxContainer.new()
	banners.add_theme_constant_override("separation", 28)
	banners.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(banners)
	var taken: Array = state.get("banners", [])
	for location_id in WorldRules.CASTLES:
		var place: Dictionary = WorldRules.place(location_id)
		var hook := VBoxContainer.new()
		hook.add_theme_constant_override("separation", 0)
		hook.add_child(UiKit.bar(1.0, Tiles.TEXT_DIM, 44.0, 2.0))
		var flag := Control.new()
		flag.custom_minimum_size = Vector2(44, 34)
		var icon := UiKit.icon(Tiles.WON, 30, "", Color.WHITE if location_id in taken else Color(Tiles.TEXT_DIM, 0.35))
		icon.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE)
		flag.add_child(icon)
		if not location_id in taken:
			var unknown := UiKit.label("?", UiKit.BODY, Tiles.TEXT_DIM)
			unknown.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_MINSIZE)
			flag.add_child(unknown)
		hook.add_child(flag)
		UiKit.tip(hook, "Banner of %s: %s for every fighter." % [place.get("name", location_id), StrongholdRules.bonus_text(StrongholdRules.BANNER_BONUS)]
			if location_id in taken else "Take %s and its banner hangs here: %s for every fighter." % [place.get("name", location_id),
			StrongholdRules.bonus_text(StrongholdRules.BANNER_BONUS)])
		banners.add_child(hook)
	# Plaques: what hangs, the empty places, and the places a bigger hall opens.
	var plaques := HFlowContainer.new()
	plaques.add_theme_constant_override("h_separation", 8)
	plaques.add_theme_constant_override("v_separation", 8)
	column.add_child(plaques)
	for item in shown:
		var plaque := VBoxContainer.new()
		plaque.add_theme_constant_override("separation", 2)
		var take := UiKit.rich_button([UiKit.item_icon(item, 36)], func() -> void: Stronghold.display_trophy(item.id, false))
		UiKit.outline(take, Tiles.RARITY_COLORS.Unique)
		take.custom_minimum_size = Vector2(64, 60)
		take.tooltip_text = "%s: %s for every fighter.\nClick to take it down (back to the armory)." % [item.name,
			StrongholdRules.bonus_text(StrongholdRules.trophy_bonus(item))]
		plaque.add_child(take)
		var bonus := _bonus_row(StrongholdRules.trophy_bonus(item), UiKit.SMALL)
		bonus.alignment = BoxContainer.ALIGNMENT_CENTER
		plaque.add_child(bonus)
		plaques.add_child(plaque)
	for i in maxi(slots - shown.size(), 0):
		var ghost := UiKit.ghost(Vector2(64, 60), UiKit.label("+", UiKit.LARGE, Tiles.TEXT_DIM), Tiles.TEXT_DIM)
		(ghost.get_child(1) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ghost.tooltip_text = "An empty place. Put up a unique from the list below."
		ghost.mouse_filter = MOUSE_FILTER_PASS
		plaques.add_child(ghost)
	var max_slots: int = StrongholdRules.info("trophy_hall", StrongholdRules.max_level("trophy_hall")).slots
	for i in range(maxi(slots, shown.size()), max_slots):
		var need := 1
		while StrongholdRules.info("trophy_hall", need).slots <= i:
			need += 1
		var locked := UiKit.ghost(Vector2(64, 60), _locked_place(need), Color(Tiles.TEXT_DIM, 0.4))
		locked.tooltip_text = "Opens with the hall at level %d." % need
		locked.mouse_filter = MOUSE_FILTER_PASS
		plaques.add_child(locked)
	# What it all gives: the company = the bonuses.
	var total := StrongholdRules.company_bonus(state)
	if not total.is_empty():
		var sum := HBoxContainer.new()
		sum.add_theme_constant_override("separation", 8)
		sum.add_child(UiKit.icon(Tiles.WARBAND, 22))
		sum.add_child(UiKit.label("=", UiKit.BODY, Tiles.TEXT_DIM))
		sum.add_child(_bonus_row(total, UiKit.BODY))
		UiKit.tip(sum, "Every fighter gets: %s." % StrongholdRules.bonus_text(total))
		column.add_child(sum)

	var uniques: Array = state.armory.values().filter(func(i: Dictionary) -> bool:
		return i.get("rarity", "") == "Unique" and not i.get("trophy", false))
	if uniques.is_empty():
		_body.add_child(UiKit.tip(UiKit.label("No uniques waiting", UiKit.SMALL, Tiles.TEXT_DIM),
			"Any unique you bring over from PoE2 can hang here. %s" % UiKit.TIPS.trophy))
	for item in uniques:
		var card := _item_card(item)
		var line: HBoxContainer = card.get_child(0)
		var bonus := _bonus_row(StrongholdRules.trophy_bonus(item), UiKit.SMALL, Tiles.TEXT_DIM)
		bonus.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(bonus)
		var put := UiKit.rich_button([Tiles.UPGRADE, "Put up"], func() -> void: Stronghold.display_trophy(item.id, true))
		put.size_flags_vertical = SIZE_SHRINK_CENTER
		put.tooltip_text = "Hang it in the hall: %s for every fighter. It cannot be worn or sold while it hangs here." % \
			StrongholdRules.bonus_text(StrongholdRules.trophy_bonus(item))
		if Stronghold.worn_by(item.id) != "":
			put.disabled = true
			put.tooltip_text = "Someone wears it. Take it off in the Company tab first."
		elif shown.size() >= slots:
			put.disabled = true
			put.tooltip_text = "Every place is taken. Upgrade the hall or take something down."
		line.add_child(put)
		_body.add_child(card)


## Bonuses as icons and numbers: [sword] +4% [heart] +3%. The words are in the tooltip.
func _bonus_row(bonus: Dictionary, font_size: int, color: Color = Tiles.GOOD) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for key in bonus:
		row.add_child(UiKit.icon(BONUS_ICONS.get(key, Tiles.UNKNOWN), 14 if font_size <= UiKit.SMALL else 18))
		var value := UiKit.label("+%d%%" % roundi(float(bonus[key])), font_size, color)
		value.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(value)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(4, 0)
		row.add_child(gap)
	UiKit.tip(row, StrongholdRules.bonus_text(bonus))
	return row


func _locked_place(level: int) -> Control:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	var lock := UiKit.icon(Tiles.LOCKED, 20, "", Color(Tiles.TEXT_DIM, 0.8))
	lock.size_flags_horizontal = SIZE_SHRINK_CENTER
	col.add_child(lock)
	var l := UiKit.label(str(level), UiKit.SMALL, Tiles.TEXT_DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	return col


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := UiKit.label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A building under way: its icon, the level it goes to, a bar, the time left, and Cancel.
func _construction(building_id: String) -> Control:
	var b: Dictionary = Stronghold.state.buildings[building_id]
	var box := UiKit.panel(Tiles.PANEL_LIGHT, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var to := int(b.build.to)
	row.add_child(UiKit.icon(StrongholdRules.icon(b.kind, to), 26))
	var target := UiKit.pips(to, StrongholdRules.max_level(b.kind), Tiles.GOLD, to - 1, 8.0)
	target.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(target)
	var bar := UiKit.bar(0.0, Tiles.GOLD.darkened(0.25), 80.0, 8.0)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(bar)
	var left := UiKit.icon_text(Tiles.TIME, "", Tiles.TEXT_DIM, 16, UiKit.SMALL, "", Tiles.GOLD)
	row.add_child(left)
	var cancel := UiKit.quiet("Cancel", func() -> void: Stronghold.cancel_build(building_id))
	cancel.tooltip_text = "Stop and get back everything it cost."
	row.add_child(cancel)
	var what := StrongholdRules.building_name(b.kind).to_lower()
	if int(b.level) == 0:
		box.tooltip_text = ("Rebuilding the %s" if int(b.plot) < 0 else "Building the %s") % what
	else:
		box.tooltip_text = "Upgrading the %s to level %d" % [what, to]
	_countdowns.append({"building": building_id, "bar": bar, "label": left.get_child(1)})
	_tick()
	return box


## Plan it (starts by itself when a builder is free and the stores have enough), or Planned and Unplan.
func _plan_control(building_id: String) -> Control:
	var planned: Dictionary = Stronghold.state.get("plan", {})
	var what := StrongholdRules.building_name(Stronghold.state.buildings[building_id].kind).to_lower()
	if planned.get("building", "") == building_id:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(UiKit.icon_text(Tiles.TIME, "Planned", Tiles.GOLD, 18, UiKit.BODY,
			"Starts by itself as soon as a builder is free and the stores have enough.", Tiles.GOLD))
		var drop := UiKit.quiet("Unplan", func() -> void: Stronghold.plan(""))
		drop.tooltip_text = "Forget the plan."
		row.add_child(drop)
		row.size_flags_vertical = SIZE_SHRINK_CENTER
		return row
	var plan := UiKit.rich_button([Tiles.TIME, "Plan it"], func() -> void: Stronghold.plan(building_id))
	plan.tooltip_text = "The %s's upgrade starts by itself as soon as a builder is free and the stores have enough." % what
	if not planned.is_empty():
		var other: String = StrongholdRules.building_name(Stronghold.state.buildings.get(planned.building, {}).get("kind", "")).to_lower()
		plan.tooltip_text += "\nReplaces the plan for the %s." % other
	plan.size_flags_vertical = SIZE_SHRINK_CENTER
	return plan


## The price as cost chips (red with a have/need bar when short), then the hourglass and how long it takes.
func _cost_row(price: Dictionary, minutes: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UiKit.cost_row(price))
	row.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(minutes * 60.0), Tiles.TEXT_DIM, 16, UiKit.SMALL,
		"Takes %s to build." % UiKit.duration(minutes * 60.0), Tiles.GOLD))
	return row


## What stands in the way of building, as icons: the keep stage it needs (padlock and keep), all builders busy
## (shovel and when one is free), or about when the stores can pay it. null when nothing does.
func _blocks(kind: String, to: int, price: Dictionary) -> Control:
	var state: Dictionary = Stronghold.state
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var need := StrongholdRules.keep_needed(kind, to)
	if StrongholdRules.keep_level(state) < need:
		row.add_child(UiKit.icon(Tiles.LOCKED, 16))
		row.add_child(UiKit.icon(StrongholdRules.icon("keep", need), 20))
		row.add_child(UiKit.label(StrongholdRules.STAGES[need - 1], UiKit.SMALL, Tiles.WARN))
		UiKit.tip(row, "Needs the keep at %s." % StrongholdRules.STAGES[need - 1])
		return row
	if StrongholdRules.builders_busy(state) >= StrongholdRules.builders(state):
		var soonest := INF
		for b in state.buildings.values():
			if not b.build.is_empty():
				soonest = minf(soonest, float(b.build.end) - state.clock)
		row.add_child(UiKit.icon(Tiles.BUILDER, 18, "", Tiles.WARN))
		row.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(soonest), Tiles.WARN, 14, UiKit.SMALL, "", Tiles.WARN))
		UiKit.tip(row, "All builders are busy. One is free in %s." % UiKit.duration(soonest))
		return row
	if not StrongholdRules.can_afford(state, price):
		var wait := StrongholdRules.minutes_to_afford(state, price)
		if wait < INF:
			row.add_child(UiKit.icon_text(Tiles.TIME, "~" + UiKit.duration(wait * 60.0), Tiles.TEXT_DIM, 14, UiKit.SMALL, "", Tiles.TEXT_DIM))
			UiKit.tip(row, "The stronghold makes enough in about %s. Raids are faster." % UiKit.duration(wait * 60.0))
			return row
	return null


## A building's effects as icons and numbers. With `before` > 0 it shows the change: the old value, a gold
## chevron and the new value in gold.
## from_ruin: the change from a ruin (before 0) to its first level, with the ruin's numbers as the old values.
func _effects(kind: String, lvl: int, before: int, compact: bool = false, from_ruin: bool = false) -> Control:
	var flow: Container
	if compact:
		flow = HBoxContainer.new()
	else:
		flow = HFlowContainer.new()
	flow.add_theme_constant_override("separation", 10)
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 4)
	var shown := 0
	var old := {}
	for stat in StrongholdRules.effect_stats(kind, before):
		old[stat.key] = stat
	for stat in StrongholdRules.effect_stats(kind, lvl):
		if compact and (shown >= 2 or stat.key == "slots"):
			continue
		shown += 1
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		chip.add_child(UiKit.icon(stat.icon, 16 if compact else 20))
		var changed: bool = (before > 0 or from_ruin) and (not old.has(stat.key) or not is_equal_approx(float(old[stat.key].num), float(stat.num)))
		if changed and old.has(stat.key):
			chip.add_child(UiKit.label(str(old[stat.key].value), UiKit.BODY, Tiles.TEXT_DIM))
			chip.add_child(UiKit.icon(Tiles.BETTER, 14, "", Tiles.GOLD))
		chip.add_child(UiKit.label(str(stat.value), UiKit.SMALL if compact else UiKit.BODY, Tiles.GOLD if changed else Tiles.TEXT))
		UiKit.tip(chip, str(stat.tip))
		flow.add_child(chip)
	UiKit.tip(flow, StrongholdRules.effect_text(kind, lvl))
	return flow
