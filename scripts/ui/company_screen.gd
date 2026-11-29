class_name CompanyScreen
extends HBoxContainer
## Roster on the left, the selected fighter (paper doll and stats) in the middle, the armory on the right.
##
## Shown, not told (docs/SHOW_DONT_TELL.md): each fighter is a face with the level in a disc and one corner
## badge (crown = a perk to pick, hourglass = away, broken heart = wounded, bed = healing); power is the gold
## number in a gold frame; the doll's green arrows show where an upgrade waits; stats are icons and numbers;
## the attribute chips are the training toggles; hovering an armory row shows what the item would change.
## The sentences live in the tooltips.

const FILTERS := {
	"Gear": ["weapon", "quiver", "armour", "jewellery", "flask"],
	"Weapons": ["weapon", "quiver"],
	"Armour": ["armour"],
	"Jewellery": ["jewellery"],
	"Flasks": ["flask"],
	"Stash": ["gem", "currency", "waystone", "other"],
}
const FILTER_ICONS := {"Gear": Vector2i(38, 3), "Weapons": Vector2i(34, 7), "Armour": Vector2i(32, 1),
	"Jewellery": Vector2i(45, 6), "Flasks": Vector2i(40, 11), "Stash": Vector2i(8, 6)}
## Paper doll layout, PoE style.
const DOLL := [
	["ring1", "helmet", "amulet"],
	["weapon", "body", "offhand"],
	["gloves", "belt", "boots"],
	["ring2", "flask1", "flask2"],
]
const RESISTS := ["fire", "cold", "lightning", "chaos"]
## Each perk shows the icon of the stat it raises.
const PERK_ICONS := {
	"colossus": Vector2i(39, 10), "duelist": Vector2i(24, 20), "arcanist": Vector2i(33, 5), "brute_force": Vector2i(26, 11),
	"sharpshooter": Vector2i(38, 6), "bulwark": Vector2i(38, 4), "dodger": Vector2i(29, 11), "warded": Vector2i(39, 3),
	"hardened": Vector2i(41, 20), "killer": Vector2i(37, 11), "pathfinder": Vector2i(39, 1), "scavenger": Vector2i(41, 4),
	"quick_healer": Vector2i(43, 11), "bloodthirst": Vector2i(38, 11),
}
const BAD_TRAITS := ["fragile", "clumsy", "greedy"]
## Where a stash item is used: the building's own icon.
const USED_AT := {"orb": "forge", "waystone": "war_table", "gem": "library", "flask": "infirmary", "currency": "market"}

var selected := ""
var _filter := "Gear"
var _slot_filter := ""
var _flash_item := ""
var _flagged := {}
## The armory row under the mouse: the fighter panel shows what it would change.
var _preview_item := ""

var _roster: VBoxContainer
var _fighter_box: VBoxContainer
var _armory_list: VBoxContainer
## The first green Equip button, for the guide's beacon.
var _guide_equip: Button
var _armory_title: Label
var _armory_for: HBoxContainer
var _filter_buttons := {}
## The filter buttons: out of sight while the armory is a handful of gear (RevealRules "stash").
var _filters_row: HFlowContainer
var _ticker := Timer.new()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_build()
	Stronghold.changed.connect(refresh)
	_ticker.wait_time = 5.0
	_ticker.autostart = true
	_ticker.timeout.connect(_refresh_roster)
	add_child(_ticker)
	if not Stronghold.state.fighters.is_empty():
		selected = Stronghold.state.fighters.keys()[0]
	refresh()


## Where the guide's beacon goes here: the first green Equip button.
func guide_rect(step_id: String) -> Rect2:
	if step_id == "equip" and _guide_equip != null and is_instance_valid(_guide_equip) and _guide_equip.is_visible_in_tree():
		return _guide_equip.get_global_rect()
	return Rect2()


func select_fighter(fighter_id: String) -> void:
	selected = fighter_id
	_slot_filter = ""
	refresh()


## Flashes an item's row the next time the armory is drawn (it just arrived).
## Gear that lands while another filter is open switches to Gear, so the new item is in view.
## Stash items do not switch: the news line already says where they went.
func flash_item(item_id: String) -> void:
	var item: Dictionary = Stronghold.state.armory.get(item_id, {})
	_flash_item = item_id
	if CompanyRules.is_wearable(item) and not FILTERS[_filter].has(ItemStats.category(item)):
		_filter = "Gear"
		_filter_buttons[_filter].button_pressed = true
	_slot_filter = ""
	_refresh_armory()


func refresh() -> void:
	if selected == "" or not Stronghold.state.fighters.has(selected):
		selected = Stronghold.state.fighters.keys()[0] if not Stronghold.state.fighters.is_empty() else ""
	if _preview_item != "" and not Stronghold.state.armory.has(_preview_item):
		_preview_item = ""
	_refresh_roster()
	_refresh_fighter()
	_refresh_armory()


# --- Layout -------------------------------------------------------------------

func _build() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	add_child(left)
	left.add_child(UiKit.heading("Company"))
	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(roster_scroll)
	_roster = VBoxContainer.new()
	_roster.size_flags_horizontal = SIZE_EXPAND_FILL
	_roster.add_theme_constant_override("separation", 6)
	roster_scroll.add_child(_roster)

	var middle := UiKit.panel(Tiles.PANEL, 14)
	middle.custom_minimum_size = Vector2(470, 0)
	add_child(middle)
	var middle_scroll := ScrollContainer.new()
	middle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	middle.add_child(middle_scroll)
	var middle_margin := MarginContainer.new()
	middle_margin.size_flags_horizontal = SIZE_EXPAND_FILL
	middle_margin.add_theme_constant_override("margin_right", 14)
	middle_scroll.add_child(middle_margin)
	_fighter_box = VBoxContainer.new()
	_fighter_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_fighter_box.add_theme_constant_override("separation", 8)
	middle_margin.add_child(_fighter_box)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	add_child(right)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	right.add_child(head)
	_armory_title = UiKit.heading("Armory")
	_armory_title.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(_armory_title)
	_armory_for = HBoxContainer.new()
	_armory_for.add_theme_constant_override("separation", 6)
	head.add_child(_armory_for)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 4)
	filters.add_theme_constant_override("v_separation", 4)
	right.add_child(filters)
	_filters_row = filters
	var group := ButtonGroup.new()
	for filter_name in FILTERS:
		var b := UiKit.toggle("", group, func() -> void:
			_filter = filter_name
			_slot_filter = ""
			_refresh_armory())
		b.icon = Tiles.texture(FILTER_ICONS[filter_name])
		b.add_theme_constant_override("icon_max_width", 18)
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.custom_minimum_size = Vector2(46, 0)
		b.tooltip_text = filter_name if filter_name != "Stash" else "Stash\n" + UiKit.TIPS.stash
		filters.add_child(b)
		_filter_buttons[filter_name] = b
	_filter_buttons[_filter].button_pressed = true
	var armory_scroll := ScrollContainer.new()
	armory_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	armory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(armory_scroll)
	_armory_list = VBoxContainer.new()
	_armory_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_armory_list.add_theme_constant_override("separation", 4)
	armory_scroll.add_child(_armory_list)


# --- Roster -------------------------------------------------------------------

func _refresh_roster() -> void:
	UiKit.clear(_roster)
	for fighter_id in Stronghold.state.fighters:
		var f: Dictionary = Stronghold.state.fighters[fighter_id]
		var upgrades := Stronghold.upgrades_for(fighter_id, true).size()
		var card := _roster_card(fighter_id, upgrades)
		_roster.add_child(card)
		# A one-time flash when a fighter newly needs you (perk to pick, new upgrade). Then calm.
		var flag := "%d|%d" % [f.perk_choices.size(), upgrades]
		if _flagged.has(fighter_id) and _flagged[fighter_id] != flag and (not f.perk_choices.is_empty() or upgrades > 0):
			(func() -> void: UiKit.flash(card)).call_deferred()
		_flagged[fighter_id] = flag


## A face with its badges, the first name, the role, and when away or healing the time left.
## Power in its gold frame on the right, and a green arrow with the number of upgrades waiting.
func _roster_card(fighter_id: String, upgrade_count: int) -> Control:
	var f: Dictionary = Stronghold.state.fighters[fighter_id]
	var stats := Stronghold.stats_of(fighter_id)
	var card := UiKit.panel(Tiles.PANEL_LIGHT if fighter_id == selected else Tiles.PANEL, 7)
	if fighter_id == selected:
		var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 7)
		style.border_color = Tiles.GOLD
		style.border_width_left = 3
		card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.tooltip_text = "%s\n%s" % [f.name, status_text(f)]
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			select_fighter(fighter_id))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var face := UiKit.portrait(f, 44, false, status_text(f))
	face.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(face)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	text.add_child(UiKit.short_label(_first(f.name), UiKit.BODY))
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 4)
	text.add_child(under)
	under.add_child(UiKit.icon(Tiles.ROLE_ICONS[stats.role], 16, "", Color(1, 1, 1, 0.8)))
	var left := _time_left(f)
	if left != "":
		under.add_child(UiKit.icon_text(Tiles.TIME, left, Tiles.GOLD if f.status == "run" else Tiles.BAD, 14, UiKit.SMALL, "",
			Tiles.GOLD if f.status == "run" else Tiles.BAD))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	right.add_child(UiKit.power(stats.power, UiKit.BODY))
	if upgrade_count > 0:
		var up := UiKit.icon_text(Tiles.UPGRADE, str(upgrade_count), Tiles.GOOD, 16, UiKit.SMALL)
		up.alignment = BoxContainer.ALIGNMENT_END
		right.add_child(up)
	UiKit._ignore_mouse(row)
	return card


## "14m" while away, the healing time while wounded, "" otherwise.
func _time_left(f: Dictionary) -> String:
	if f.status == "run":
		var run: Dictionary = Stronghold.state.runs.get(f.run, {})
		return UiKit.duration(float(run.end) - Stronghold.state.clock) if not run.is_empty() else ""
	if Progression.is_wounded(f):
		return UiKit.duration(Stronghold.heal_seconds(f))
	return ""


# --- Selected fighter ---------------------------------------------------------

func _refresh_fighter() -> void:
	UiKit.clear(_fighter_box)
	if selected == "":
		_fighter_box.add_child(UiKit.label("No fighters yet. Hire some at the tavern.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	var f: Dictionary = Stronghold.state.fighters[selected]
	var stats := Stronghold.stats_of(selected)
	var bg: Dictionary = CompanyRules.BACKGROUNDS[f.background]
	var upgrades := Stronghold.upgrades_for(selected)
	# What the hovered armory item would change.
	var preview := {}
	var preview_slot := ""
	if _preview_item != "" and Stronghold.state.armory.has(_preview_item):
		var item: Dictionary = Stronghold.state.armory[_preview_item]
		var fit := FighterStats.best_fit(f, Stronghold.state.armory, item, stats, Stronghold.company_stats())
		if fit.problem == "" and not fit.get("worn", false):
			preview = FighterStats.with_item(f, Stronghold.state.armory, item, fit.slot, Stronghold.company_stats())
			preview_slot = fit.slot

	# Header: the face, the name, XP as a thin bar, the background and wage, and power.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_fighter_box.add_child(header)
	header.add_child(UiKit.portrait(f, 56, false, "%s\n%s" % [bg.text, status_text(f)]))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 3)
	header.add_child(titles)
	titles.add_child(UiKit.short_label(f.name, UiKit.TITLE))
	var xp := UiKit.bar(float(f.xp) / maxf(Progression.xp_to_next(f.level), 1.0), Tiles.GOOD.darkened(0.15), 200.0, 5.0)
	xp.mouse_filter = MOUSE_FILTER_PASS
	xp.tooltip_text = "%d / %d XP to level %d" % [f.xp, Progression.xp_to_next(f.level), f.level + 1]
	titles.add_child(xp)
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 10)
	titles.add_child(sub)
	sub.add_child(UiKit.tip(UiKit.label(bg.name, UiKit.SMALL, Tiles.TEXT_DIM), bg.text))
	sub.add_child(UiKit.icon_text(Tiles.COIN, "%d/h" % f.wage, Tiles.TEXT_DIM, 14, UiKit.SMALL, UiKit.TIPS.wage))
	var power_box := VBoxContainer.new()
	power_box.add_theme_constant_override("separation", 2)
	header.add_child(power_box)
	power_box.add_child(UiKit.power(stats.power, UiKit.HUGE))
	if not preview.is_empty():
		var d := UiKit.delta(stats.power, preview.power, false, UiKit.BODY)
		d.alignment = BoxContainer.ALIGNMENT_END
		power_box.add_child(d)

	if not f.perk_choices.is_empty():
		_fighter_box.add_child(_perk_picker(f, stats))
	if f.status == "run":
		_fighter_box.add_child(_away_row(f))
	if Progression.is_wounded(f):
		_fighter_box.add_child(_care(f))

	# The attributes are the training toggles: the trained one has the gold frame and chevron.
	var traits_row := HFlowContainer.new()
	traits_row.add_theme_constant_override("h_separation", 4)
	traits_row.add_theme_constant_override("v_separation", 4)
	_fighter_box.add_child(traits_row)
	var attrs: Dictionary = stats.attributes
	var meaning := {"str": "more life", "dex": "evasion and attack speed", "int": "energy shield and spells"}
	for attribute in ["str", "dex", "int"]:
		var chip := UiKit.attribute_chip(attribute, int(attrs[attribute]), f.focus == attribute, false,
			func() -> void: Stronghold.set_focus(f.id, attribute))
		chip.tooltip_text = "%s %d: %s. Items need enough of it.\n\n%s\nClick to train it." % [
			UiKit.ATTRIBUTE_NAMES[attribute], attrs[attribute], meaning[attribute], UiKit.TIPS.training]
		traits_row.add_child(chip)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(6, 0)
	traits_row.add_child(gap)
	for trait_id in f.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var chip := PanelContainer.new()
		var cs := UiKit.box(Tiles.PANEL_LIGHT, 4, 0)
		cs.content_margin_left = 7
		cs.content_margin_right = 7
		cs.content_margin_top = 2
		cs.content_margin_bottom = 3
		cs.border_color = Tiles.BAD if trait_id in BAD_TRAITS else Tiles.GOOD
		cs.border_width_bottom = 2
		chip.add_theme_stylebox_override("panel", cs)
		chip.tooltip_text = "%s: %s" % [t.name, t.text]
		chip.add_child(UiKit.label(t.name, UiKit.SMALL))
		chip.size_flags_vertical = SIZE_SHRINK_CENTER
		traits_row.add_child(chip)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	_fighter_box.add_child(body)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 10)
	body.add_child(left_column)
	var upgrade_slots := {}
	for u in upgrades:
		upgrade_slots[u.slot] = true
	left_column.add_child(_paper_doll(f, upgrade_slots, preview_slot))
	if upgrades.size() > 0:
		var best := UiKit.rich_button([Tiles.UPGRADE, "Equip best", str(upgrades.size())], func() -> void: Stronghold.equip_best(selected),
			"PrimaryButton")
		best.tooltip_text = "Puts on %s that make %s stronger." % [UiKit.plural(upgrades.size(), "item"), _first(f.name)]
		left_column.add_child(best)
	left_column.add_child(_perk_list(f))
	body.add_child(_stat_sheet(stats, preview))
	# Nobody dismisses the last fighter: the company would be gone.
	if Stronghold.state.fighters.size() <= 1:
		return
	var first := _first(f.name)
	var dismiss := UiKit.danger("Dismiss %s" % first, func() -> void:
		Modal.ask(self, "Dismiss %s?" % first,
			"%s leaves the company for good. Their gear stays in the armory." % f.name,
			"Dismiss", func() -> void: Stronghold.dismiss(f.id)))
	dismiss.size_flags_horizontal = SIZE_SHRINK_END
	_fighter_box.add_child(dismiss)


## Away: the hourglass, the time left and where.
func _away_row(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var run: Dictionary = Stronghold.state.runs.get(f.run, {})
	row.add_child(UiKit.icon_text(Tiles.WARBAND, _time_left(f), Tiles.GOLD, 18, UiKit.BODY, "", Tiles.GOLD))
	if not run.is_empty():
		row.add_child(UiKit.label(str(WorldRules.run_place(run).get("name", "")), UiKit.SMALL, Tiles.TEXT_DIM))
		row.add_child(WarTableScreen.keep_going_control(run))
	row.tooltip_text = status_text(f) + "\nGear changes count from their next fight."
	row.mouse_filter = MOUSE_FILTER_PASS
	return row


## A wound: the broken heart, its name and time left, the bed (lit when in an infirmary bed, with how much
## faster it heals there), and the flask button that shortens it.
func _care(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var ward := StrongholdRules.infirmary(Stronghold.state)
	var in_bed := Stronghold.in_bed(f)
	row.add_child(UiKit.icon(Tiles.WOUNDED, 20, "Wounded: weaker until healed."))
	row.add_child(UiKit.label(str(f.wound.name), UiKit.BODY, Tiles.BAD))
	row.add_child(UiKit.icon_text(Tiles.TIME, _time_left(f), Tiles.BAD, 14, UiKit.BODY, "", Tiles.BAD))
	var speed := String.num(float(ward.get("speed", 1.0)), 1).trim_suffix(".0")
	var bed_tip := "In an infirmary bed: heals %sx as fast." % speed if in_bed \
		else ("Waiting for an infirmary bed." if not ward.is_empty() else "Build an infirmary in the stronghold to heal wounds faster.")
	row.add_child(UiKit.icon(Tiles.BED, 22, bed_tip, Color.WHITE if in_bed else Color(1, 1, 1, 0.3)))
	if in_bed:
		row.add_child(UiKit.label("x%s" % speed, UiKit.SMALL, Tiles.TEXT_DIM))
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)
	var medicine := Stronghold.best_medicine()
	if not ward.is_empty() and not medicine.is_empty():
		var flask: Dictionary = Stronghold.state.armory[medicine.item]
		var treat := UiKit.rich_button([Tiles.FLASK, "-%d%%" % roundi(medicine.cut * 100.0)],
			func() -> void: Stronghold.treat(f.id, medicine.item))
		treat.tooltip_text = "Treat with the %s from the armory: the wound heals %d%% sooner." % [flask.name, roundi(medicine.cut * 100.0)]
		row.add_child(treat)
	return row


## Learned perks as small icon chips; the name and what it does on hover.
func _perk_list(f: Dictionary) -> Control:
	var flow := HFlowContainer.new()
	flow.custom_minimum_size = Vector2(198, 0)
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	for perk_id in f.perks:
		var perk: Dictionary = Progression.PERKS[perk_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = "%s: %s" % [perk.name, perk.text]
		chip.add_child(UiKit.icon(PERK_ICONS.get(perk_id, Tiles.UNKNOWN), 20))
		flow.add_child(chip)
	return flow


## A gold frame with three cards: the stat's icon and the big number, the name small, and the power it adds.
## The crown on the portrait and this frame say "choose"; the full sentence is the tooltip.
func _perk_picker(f: Dictionary, stats: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var ps := UiKit.box(Tiles.PANEL_LIGHT, 6, 8)
	ps.border_color = Tiles.GOLD
	ps.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", ps)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	row.add_child(UiKit.icon(Tiles.LEVEL_UP, 24, "Level %d! Pick one perk." % f.level))
	for perk_id in f.perk_choices[0]:
		var perk: Dictionary = Progression.PERKS[perk_id]
		var trial := f.duplicate(true)
		trial.perks.append(perk_id)
		var after := FighterStats.compute(trial, Stronghold.state.armory, Stronghold.company_stats())
		var card := PanelContainer.new()
		var cs := UiKit.box(Tiles.BUTTON, 6, 6)
		var hover := cs.duplicate() as StyleBoxFlat
		hover.bg_color = Tiles.BUTTON_HOVER
		card.add_theme_stylebox_override("panel", cs)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.mouse_filter = MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		card.tooltip_text = "%s: %s" % [perk.name, perk.text]
		card.mouse_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", hover))
		card.mouse_exited.connect(func() -> void: card.add_theme_stylebox_override("panel", cs))
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				Stronghold.pick_perk(f.id, perk_id))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(col)
		var top := HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override("separation", 6)
		col.add_child(top)
		top.add_child(UiKit.icon(PERK_ICONS.get(perk_id, Tiles.UNKNOWN), 22))
		# The perk's number, big ("+12%", "+10"); the sentence is the tooltip.
		var found := RegEx.create_from_string("[+-]?\\d+%?").search(str(perk.text))
		var number := found.get_string() if found != null else "+"
		if not number.begins_with("+") and not number.begins_with("-"):
			number = "+" + number
		top.add_child(UiKit.label(number, UiKit.LARGE))
		var name_label := UiKit.label(perk.name, UiKit.SMALL, Tiles.TEXT_DIM)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(name_label)
		var d := UiKit.delta(stats.power, after.power)
		d.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(d)
		UiKit._ignore_mouse(col)
		row.add_child(card)
	return panel


static func status_text(f: Dictionary) -> String:
	if f.status == "run":
		var run: Dictionary = Stronghold.state.runs.get(f.run, {})
		if not run.is_empty():
			return "Raiding %s, back in %s" % [WorldRules.run_place(run).get("name", "far lands"), UiKit.duration(float(run.end) - Stronghold.state.clock)]
		return "On a raid"
	if Progression.is_wounded(f):
		return "%s, heals in %s" % [f.wound.name, UiKit.duration(Stronghold.heal_seconds(f))]
	if not f.perk_choices.is_empty():
		return "Level up! Pick a perk"
	return "Ready, training at home"


static func status_color(f: Dictionary) -> Color:
	if f.status == "run":
		return Tiles.GOLD
	if Progression.is_wounded(f):
		return Tiles.BAD
	if not f.perk_choices.is_empty():
		return Tiles.GOOD
	return Tiles.TEXT_DIM


func _paper_doll(f: Dictionary, upgrade_slots: Dictionary, preview_slot: String) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for row in DOLL:
		for slot in row:
			grid.add_child(_slot_button(f, slot, upgrade_slots.has(slot), slot == preview_slot))
	return grid


## A doll slot: an empty slot is a dark well with the faint shape of what goes there; a filled one has the
## item on a rarity-tinted background. A green arrow in the corner means an upgrade for it waits in the
## armory; a green border shows where the hovered armory item would go.
func _slot_button(f: Dictionary, slot: String, has_upgrade: bool, previewed: bool) -> Control:
	var item_id: String = f.equipment.get(slot, "")
	var item: Dictionary = Stronghold.state.armory.get(item_id, {})
	var b := Button.new()
	b.custom_minimum_size = Vector2(56, 56)
	b.focus_mode = FOCUS_NONE
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.texture_filter = TEXTURE_FILTER_NEAREST
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
	if item.is_empty():
		style.bg_color = Tiles.BUTTON_SELECTED
		style.border_color = Color(Tiles.TEXT_DIM, 0.35)
		style.set_border_width_all(1)
		b.icon = Tiles.texture(Tiles.SLOT_ICONS[slot])
		b.add_theme_color_override("icon_normal_color", Color(0.55, 0.5, 0.5, 0.45))
		b.tooltip_text = "%s: empty\nClick to see items for this slot." % CompanyRules.SLOT_NAMES[slot]
		b.pressed.connect(func() -> void:
			_slot_filter = slot
			_refresh_armory())
	else:
		b.icon = Tiles.texture(Tiles.item_icon(item))
		var rarity: Color = Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT)
		style.bg_color = Tiles.PANEL_LIGHT.lerp(rarity, 0.14)
		style.border_color = rarity
		style.set_border_width_all(2)
		ItemTip.attach(b, item, selected, "Click to take it off.")
		b.pressed.connect(func() -> void: Stronghold.unequip(selected, slot))
	if previewed:
		style.border_color = Tiles.GOOD
		style.set_border_width_all(3)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Tiles.BUTTON
	for state_name in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state_name, style)
	b.add_theme_stylebox_override("hover", hover)
	if has_upgrade:
		var mark := Tiles.icon_rect(Tiles.UPGRADE, 16)
		mark.size = Vector2(16, 16)
		mark.position = Vector2(42, -4)
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(mark)
		b.tooltip_text += "\n\nAn upgrade for this slot waits in the armory."
	if f.status == "run":
		b.tooltip_text += "\n\nOut on a raid: a change counts from their next fight."
	return b


## Icons and numbers: DPS with a bar split by damage type, then skill, speed, crit, life, energy shield,
## armour, evasion, block, the resists filling toward their cap, and extras. With an armory row hovered,
## a chevron shows every value the item would change.
func _stat_sheet(stats: Dictionary, preview: Dictionary) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)

	var dps_row := HBoxContainer.new()
	dps_row.add_theme_constant_override("separation", 6)
	col.add_child(dps_row)
	dps_row.add_child(UiKit.label("DPS", UiKit.SMALL, Tiles.TEXT_DIM))
	var dps := UiKit.label(UiKit.short(stats.dps), UiKit.LARGE)
	dps.size_flags_horizontal = SIZE_EXPAND_FILL
	dps_row.add_child(dps)
	if not preview.is_empty():
		dps_row.add_child(UiKit.delta(stats.dps, preview.dps, false, UiKit.SMALL, "DPS"))
	UiKit.tip(dps_row, "Damage per second\n" + _damage_breakdown(stats))
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 2)
	split.custom_minimum_size = Vector2(0, 6)
	col.add_child(split)
	var types := HBoxContainer.new()
	types.add_theme_constant_override("separation", 8)
	col.add_child(types)
	for kind in stats.dps_by_type:
		var share: float = stats.dps_by_type[kind] / maxf(stats.dps, 0.01)
		var seg := ColorRect.new()
		seg.color = Tiles.DAMAGE_COLORS[kind]
		seg.size_flags_horizontal = SIZE_EXPAND_FILL
		seg.size_flags_stretch_ratio = maxf(share, 0.02)
		seg.mouse_filter = MOUSE_FILTER_IGNORE
		split.add_child(seg)
		var t := HBoxContainer.new()
		t.add_theme_constant_override("separation", 3)
		t.add_child(_element_icon(kind, 16))
		t.add_child(UiKit.label(UiKit.short(stats.dps_by_type[kind]), UiKit.SMALL, Tiles.DAMAGE_COLORS[kind]))
		UiKit.tip(t, "%s damage per second" % kind.capitalize())
		types.add_child(t)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	col.add_child(grid)
	var f: Dictionary = Stronghold.state.fighters.get(selected, {})
	# The skill row appears with skills (RevealRules "skills": a library, or a fighter who knows one).
	var skills_shown := RevealRules.shown(Stronghold.state, "skills")
	if stats.skill_name != "":
		var skill_tip: String = SkillRules.describe(f.get("skill", {})) if stats.skill_problem == "" else "Not working: " + stats.skill_problem.to_lower()
		var skill_row := HBoxContainer.new()
		skill_row.add_theme_constant_override("separation", 4)
		var gem := UiKit.gem(f.get("skill", {}), 18, stats.skill_problem != "")
		grid.add_child(gem)
		var skill_label := UiKit.short_label("%s %d" % [stats.skill_name, stats.skill_level], UiKit.BODY,
			Tiles.GOOD if stats.skill_problem == "" else Tiles.WARN)
		UiKit.tip(skill_label, skill_tip + "\n" + UiKit.TIPS.skill)
		grid.add_child(skill_label)
		grid.add_child(Control.new())
	elif skills_shown:
		grid.add_child(UiKit.icon(Tiles.UNKNOWN, 16, "", Color(1, 1, 1, 0.4)))
		grid.add_child(UiKit.tip(UiKit.label("no skill", UiKit.SMALL, Tiles.TEXT_DIM),
			"Teach a skill at the library with a PoE2 skill gem.\n" + UiKit.TIPS.skill))
		grid.add_child(Control.new())
	var speed_word := "Casts" if stats.role == "caster" else "Attacks"
	_stat(grid, "speed", "%.2f/s" % stats.speed, stats.speed, preview.get("speed", stats.speed), "%s per second" % speed_word)
	_stat(grid, "crit", "%.1f%%" % stats.crit, stats.crit, preview.get("crit", stats.crit), "Critical hit chance")
	_stat(grid, "life", UiKit.short(stats.life), stats.life, preview.get("life", stats.life), "Life")
	if stats.energy_shield > 0 or preview.get("energy_shield", 0.0) > 0:
		_stat(grid, "energy_shield", UiKit.short(stats.energy_shield), stats.energy_shield,
			preview.get("energy_shield", stats.energy_shield), "Energy shield")
	_stat(grid, "armour", UiKit.short(stats.armour), stats.armour, preview.get("armour", stats.armour),
		"Armour: less damage from hits, best against physical.")
	_stat(grid, "evasion", UiKit.short(stats.evasion), stats.evasion, preview.get("evasion", stats.evasion), "Evasion: chance to dodge attacks.")
	if stats.block > 0 or preview.get("block", 0) > 0:
		_stat(grid, "block", "%d%%" % stats.block, stats.block, preview.get("block", stats.block), "Block chance")

	# Resists: element icon, number, and a bar that fills toward the cap. They show once elemental enemies are
	# near (RevealRules "elements"), or earlier when gear already gives some.
	var res := GridContainer.new()
	res.columns = 4
	res.add_theme_constant_override("h_separation", 8)
	col.add_child(res)
	var any_resist := RESISTS.any(func(kind: String) -> bool:
		return float(stats.resists_raw[kind]) != 0.0 or float(preview.get("resists_raw", stats.resists_raw)[kind]) != 0.0)
	res.visible = any_resist or RevealRules.shown(Stronghold.state, "elements")
	for kind in RESISTS:
		var value: float = stats.resists_raw[kind]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 1)
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.mouse_filter = MOUSE_FILTER_PASS
		cell.tooltip_text = "%s resistance %d%% (max %d%%)\nLess %s damage taken. Scout a place to see what it deals." % [
			kind.capitalize(), value, FighterStats.RESIST_CAP, kind]
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 3)
		cell.add_child(top)
		top.add_child(_element_icon(kind, 16))
		var after: float = preview.get("resists_raw", stats.resists_raw)[kind]
		top.add_child(UiKit.label("%d" % value, UiKit.SMALL, Tiles.BAD if value < 0 else Tiles.TEXT))
		if after != value:
			top.add_child(UiKit.delta(value, after, true, UiKit.SMALL, "%s resistance" % kind.capitalize()))
		var meter := UiKit.bar(clampf(value / float(FighterStats.RESIST_CAP), 0.0, 1.0), Tiles.DAMAGE_COLORS[kind], 40.0, 3.0)
		meter.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.add_child(meter)
		UiKit._ignore_mouse(top)
		res.add_child(cell)

	var extras := HFlowContainer.new()
	extras.add_theme_constant_override("h_separation", 10)
	col.add_child(extras)
	if stats.life_on_kill > 0:
		_extra(extras, "life_on_kill", "+%d" % stats.life_on_kill, "+%d life per kill" % stats.life_on_kill)
	if stats.life_regen > 0.05:
		_extra(extras, "regen", "%.1f/s" % stats.life_regen, "%.1f life per second" % stats.life_regen)
	if stats.move_speed != 0:
		_extra(extras, "travel", "%+d%%" % stats.move_speed, "%+d%% travel speed" % stats.move_speed)
	if stats.rarity != 0:
		_extra(extras, "loot", "%+d%%" % stats.rarity, "%+d%% loot" % stats.rarity)
	if stats.flasks.size() > 0:
		_extra(extras, "flask", "x%d" % stats.flasks.size(), UiKit.plural(stats.flasks.size(), "flask"))
	if not stats.unknown.is_empty():
		_extra(extras, "unknown", str(stats.unknown.size()), "%s with no effect yet:\n%s" % [
			UiKit.plural(stats.unknown.size(), "mod"), "\n".join(stats.unknown)])
	return col


## One stat in the grid: its icon, the value, and the change the hovered item would make.
func _stat(grid: GridContainer, stat: String, value: String, before: float, after: float, tip: String) -> void:
	var tint: Color = Tiles.STAT_TINTS.get(stat, Color(1, 1, 1, 0.85))
	grid.add_child(UiKit.icon(Tiles.STAT_ICONS[stat], 16, tip, tint))
	var l := UiKit.label(value, UiKit.BODY)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	UiKit.tip(l, tip)
	grid.add_child(l)
	if not is_equal_approx(after, before) and before >= 0.0:
		grid.add_child(UiKit.delta(before, after, before <= 0.0, UiKit.SMALL, tip.get_slice(":", 0)))
	else:
		grid.add_child(Control.new())


func _extra(flow: HFlowContainer, stat: String, value: String, tip: String) -> void:
	var t := UiKit.icon_text(Tiles.STAT_ICONS[stat], value, Tiles.TEXT_DIM, 16, UiKit.SMALL, tip, Color(1, 1, 1, 0.8))
	flow.add_child(t)


static func _element_icon(kind: String, pixels: int) -> Control:
	if kind == "lightning":
		var bolt := Glyph.make("bolt", Vector2(pixels, pixels), {"color": Tiles.DAMAGE_COLORS.lightning})
		bolt.size_flags_vertical = SIZE_SHRINK_CENTER
		return bolt
	var tint := Color.WHITE
	if kind in ["cold", "chaos"]:
		tint = Tiles.DAMAGE_COLORS[kind].lightened(0.25)
	return UiKit.icon(Tiles.DAMAGE_ICONS.get(kind, Tiles.UNKNOWN), pixels, "", tint)


func _damage_breakdown(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in stats.hit_by_type:
		parts.append("%s: %d per hit" % [kind.capitalize(), stats.hit_by_type[kind]])
	return "\n".join(parts)


static func _first(full_name: String) -> String:
	return full_name.split(" ")[0]


# --- Armory -------------------------------------------------------------------

func _refresh_armory() -> void:
	UiKit.clear(_armory_list)
	_guide_equip = null
	var armory: Dictionary = Stronghold.state.armory
	var f: Dictionary = Stronghold.state.fighters.get(selected, {})
	var current := Stronghold.stats_of(selected) if not f.is_empty() else {}

	var rows: Array = []
	var counts := {}
	for item in armory.values():
		var category := ItemStats.category(item)
		for filter_name in FILTERS:
			if category in FILTERS[filter_name]:
				counts[filter_name] = counts.get(filter_name, 0) + 1
		if not _passes_filter(item):
			continue
		var fit := {}
		if not f.is_empty() and CompanyRules.is_wearable(item):
			fit = FighterStats.best_fit(f, armory, item, current, Stronghold.company_stats())
		rows.append({"item": item, "fit": fit, "owner": Stronghold.worn_by(item.id)})
	for filter_name in FILTERS:
		var n: int = counts.get(filter_name, 0)
		_filter_buttons[filter_name].text = "" if n == 0 else str(n)
	# A few pieces of gear need no filters; the stash filter comes with the first stash item.
	var stash_shown := RevealRules.shown(Stronghold.state, "stash")
	_filter_buttons["Stash"].visible = stash_shown
	_filters_row.visible = stash_shown or int(counts.get("Gear", 0)) >= 6 or _filter != "Gear"

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _sort_key(a) > _sort_key(b))

	# The heading says whose view this is with their face, and the slot filter as a chip that clears it.
	UiKit.clear(_armory_for)
	if _slot_filter != "":
		var chip := UiKit.pill(Tiles.SLOT_ICONS[_slot_filter], "", "info", func() -> void:
			_slot_filter = ""
			_refresh_armory())
		chip.text = "x"
		chip.tooltip_text = "Only items for the %s slot. Click to show all." % CompanyRules.SLOT_NAMES[_slot_filter].to_lower()
		_armory_for.add_child(chip)
	if not f.is_empty():
		_armory_for.add_child(UiKit.icon(Tiles.portrait_cell(f.background), 22, "Best for %s first; the changes are for %s." % [
			_first(f.name), _first(f.name)], Tiles.portrait_tint(f.background)))
	if rows.is_empty():
		if not armory.is_empty():
			_armory_list.add_child(UiKit.label("Nothing here for this filter.", UiKit.BODY, Tiles.TEXT_DIM))
			return
		# An empty armory shows where the first item will land: a dashed slot with the key that fills it.
		var inside := HBoxContainer.new()
		inside.add_theme_constant_override("separation", 8)
		for cell in [Tiles.CLASS_ICONS.Rings, Tiles.CLASS_ICONS["One Hand Swords"], Tiles.CLASS_ICONS.Helmets]:
			inside.add_child(UiKit.icon(cell, 22, "", Color(1, 1, 1, 0.35)))
		var key := UiKit.label(ItemBridge.hotkey, UiKit.SMALL, Tiles.TEXT)
		var cap := PanelContainer.new()
		var style := UiKit.box(Tiles.BUTTON, 5, 0)
		style.border_color = Tiles.BUTTON_SELECTED
		style.border_width_bottom = 4
		style.content_margin_left = 8
		style.content_margin_right = 8
		cap.add_theme_stylebox_override("panel", style)
		cap.add_child(key)
		cap.size_flags_vertical = SIZE_SHRINK_CENTER
		inside.add_child(cap)
		var lands := UiKit.label("in PoE2: your item lands here", UiKit.BODY, Tiles.TEXT_DIM)
		lands.size_flags_vertical = SIZE_SHRINK_CENTER
		inside.add_child(lands)
		var ghost := UiKit.ghost(Vector2(0, 54), inside)
		ghost.tooltip_text = "Hover an item in PoE2 and press %s. It lands here." % ItemBridge.hotkey
		_armory_list.add_child(ghost)
		return
	for row in rows:
		var card := _armory_row(row)
		_armory_list.add_child(card)
		if row.item.id == _flash_item:
			(func() -> void: UiKit.flash(card, 1.6)).call_deferred()
	_flash_item = ""


func _passes_filter(item: Dictionary) -> bool:
	if _slot_filter != "":
		return _slot_filter in CompanyRules.slots_for(item)
	return ItemStats.category(item) in FILTERS[_filter]


## New upgrades first, then by power gain, then newest. Worn items last.
func _sort_key(row: Dictionary) -> float:
	var key: float = row.item.get("arrived_at", 0.0) / 1e10
	var fit: Dictionary = row.fit
	if not fit.is_empty() and fit.problem == "" and not fit.get("worn", false) and fit.power_before > 0:
		key += float(fit.power_after - fit.power_before) / fit.power_before
	if row.item.get("fresh", false):
		key += 10.0
	if row.owner != "" or row.item.get("trophy", false):
		key -= 20.0
	return key


## One line per item: its icon (a gold dot when new), the name in its rarity color, what it means for the
## selected fighter, Equip and the sell price. The class, item level and mods are in the item's tooltip.
func _armory_row(row: Dictionary) -> Control:
	var item: Dictionary = row.item
	var fit: Dictionary = row.fit
	var card := UiKit.panel(Tiles.PANEL, 6)
	ItemTip.attach(card, item, selected)
	if CompanyRules.is_wearable(item):
		card.mouse_entered.connect(func() -> void:
			if _preview_item != item.id:
				_preview_item = item.id
				_refresh_fighter())
		card.mouse_exited.connect(func() -> void:
			if _preview_item == item.id and not card.get_global_rect().has_point(card.get_global_mouse_position()):
				_preview_item = ""
				_refresh_fighter())
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	card.add_child(line)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(28, 28)
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := UiKit.item_icon(item, 28)
	icon.size = Vector2(28, 28)
	holder.add_child(icon)
	if item.get("fresh", false):
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UiKit.box(Tiles.GOLD, 4))
		dot.size = Vector2(8, 8)
		dot.position = Vector2(-3, -3)
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		holder.add_child(dot)
	line.add_child(holder)
	var name_label := UiKit.short_label(item.name, UiKit.BODY, Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	name_label.mouse_filter = MOUSE_FILTER_PASS
	if int(item.get("max_stack", 1)) > 1:
		name_label.text += "  x%d" % int(item.stack_size)
	line.add_child(name_label)

	line.add_child(_badge(item, fit, row.owner))

	if item.get("trophy", false):
		return card
	if CompanyRules.is_wearable(item) and row.owner != selected and not fit.is_empty() and fit.problem == "":
		# Green only for a free item that helps. Taking gear from someone else stays a plain button.
		var gain: bool = fit.power_after > fit.power_before and row.owner == ""
		var equip := UiKit.primary("Equip", func() -> void: Stronghold.equip(selected, item.id, fit.slot)) if gain \
			else UiKit.button("Equip", func() -> void: Stronghold.equip(selected, item.id, fit.slot))
		equip.size_flags_vertical = SIZE_SHRINK_CENTER
		if gain and _guide_equip == null:
			_guide_equip = equip
		if row.owner != "":
			equip.tooltip_text = "Takes it from %s." % _first(Stronghold.state.fighters[row.owner].name)
		line.add_child(equip)
	if row.owner == "":
		var price := StrongholdRules.sell_price(Stronghold.state, item)
		var sell := UiKit.quiet(UiKit.short(price), func() -> void: _sell(item, price))
		sell.icon = Tiles.texture(Tiles.COIN)
		sell.add_theme_constant_override("icon_max_width", 14)
		sell.tooltip_text = "Sell for %d gold. You can undo it in the news." % price
		sell.size_flags_vertical = SIZE_SHRINK_CENTER
		sell.custom_minimum_size = Vector2(62, 0)
		sell.mouse_entered.connect(func() -> void: sell.text = "Sell %s" % UiKit.short(price))
		sell.mouse_exited.connect(func() -> void: sell.text = UiKit.short(price))
		line.add_child(sell)
	return card


## Uniques ask first; everything else can be undone from the news.
func _sell(item: Dictionary, price: int) -> void:
	if item.get("rarity", "") == "Unique":
		Modal.ask(self, "Sell %s?" % item.name, "Uniques are rare. You get %d gold for it." % price, "Sell",
			func() -> void: Stronghold.sell(item.id), [[Tiles.item_icon(item), ""]], [[Tiles.COIN, "+%d" % price]])
	else:
		Stronghold.sell(item.id)


## What an item means here, without a sentence: the trophy cup, the wearer's face, the building that uses a
## stash item (dim with a padlock when it is not built), what is missing to wear it, or the power change.
func _badge(item: Dictionary, fit: Dictionary, owner: String) -> Control:
	if item.get("trophy", false):
		return UiKit.icon(Vector2i(40, 16), 20, "On display in the trophy hall. Take it down there to wear or sell it.\n" + UiKit.TIPS.trophy, Tiles.GOLD)
	if owner != "":
		var wearer: Dictionary = Stronghold.state.fighters[owner]
		return UiKit.icon(Tiles.portrait_cell(wearer.background), 24, "Worn by %s" % wearer.name, Tiles.portrait_tint(wearer.background))
	if not CompanyRules.is_wearable(item):
		return _stash_badge(item)
	if fit.is_empty():
		return Control.new()
	if fit.problem != "":
		return _problem_badge(item, fit.problem)
	var badge := UiKit.delta(fit.power_before, fit.power_after, false, UiKit.BODY)
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(badge, "For %s: power %d to %d.\n%s" % [Stronghold.state.fighters[selected].name, fit.power_before, fit.power_after, UiKit.TIPS.power])
	return badge


## A stash item points at the building that uses it: that building's own icon, dim with a padlock until it stands.
func _stash_badge(item: Dictionary) -> Control:
	var use := ""
	if not ItemCraft.orb_of(item).is_empty():
		use = "forge"
	else:
		use = USED_AT.get(ItemStats.category(item), "")
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = MOUSE_FILTER_PASS
	box.tooltip_text = Stronghold.stash_use(item) + "\n\n" + UiKit.TIPS.stash
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	if use == "":
		return box
	var s: Dictionary = Stronghold.state
	var built := false
	match use:
		"war_table":
			built = StrongholdRules.level(s, "war_table") >= Stronghold.EXPEDITION_WAR_TABLE
		"infirmary":
			built = not StrongholdRules.infirmary(s).is_empty()
		_:
			built = not StrongholdRules.single(s, use).is_empty()
	if not built:
		box.add_child(UiKit.icon(Tiles.LOCKED, 14))
	box.add_child(UiKit.icon(StrongholdRules.icon(use, 1), 22, "", Color.WHITE if built else Color(1, 1, 1, 0.4)))
	return box


## Can not wear it: the no-entry sign, then what is missing: attribute chips, or the weapon it needs.
func _problem_badge(item: Dictionary, problem: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = MOUSE_FILTER_PASS
	box.tooltip_text = problem
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	box.add_child(UiKit.icon(Tiles.NO_FIT, 16))
	if problem.begins_with("Needs"):
		var req := CompanyRules.requirements(item)
		var have: Dictionary = Stronghold.stats_of(selected).attributes
		for key in ["str", "dex", "int"]:
			if int(have[key]) < int(req[key]):
				var chip := UiKit.attribute_chip(key, int(req[key]), false, true)
				chip.mouse_filter = MOUSE_FILTER_IGNORE
				box.add_child(chip)
	elif problem.to_lower().contains("bow"):
		box.add_child(UiKit.icon(Tiles.CLASS_ICONS.Bows, 18, "", Tiles.WARN))
	else:
		box.add_child(UiKit.label(problem, UiKit.SMALL, Tiles.WARN))
	return box
