class_name CompanyScreen
extends HBoxContainer
## Roster on the left, the selected fighter (paper doll and stats) in the middle, the armory on the right.

const FILTERS := {
	"Gear": ["weapon", "quiver", "armour", "jewellery", "flask"],
	"Weapons": ["weapon", "quiver"],
	"Armour": ["armour"],
	"Jewellery": ["jewellery"],
	"Flasks": ["flask"],
	"Stash": ["gem", "currency", "waystone", "other"],
}
## Paper doll layout, PoE style.
const DOLL := [
	["ring1", "helmet", "amulet"],
	["weapon", "body", "offhand"],
	["gloves", "belt", "boots"],
	["ring2", "flask1", "flask2"],
]
const RESISTS := [["fire", "Fire"], ["cold", "Cold"], ["lightning", "Lightning"], ["chaos", "Chaos"]]

var selected := ""
var _filter := "Gear"
var _slot_filter := ""
var _flash_item := ""
var _flagged := {}

var _roster: VBoxContainer
var _fighter_box: VBoxContainer
var _armory_list: VBoxContainer
## The first green Equip button, for the guide's beacon.
var _guide_equip: Button
var _armory_title: Label
var _filter_buttons := {}
var _status_label: Label
var _ticker := Timer.new()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_build()
	Stronghold.changed.connect(refresh)
	_ticker.wait_time = 5.0
	_ticker.autostart = true
	_ticker.timeout.connect(func() -> void:
		_refresh_roster()
		if is_instance_valid(_status_label) and Stronghold.state.fighters.has(selected):
			_status_label.text = status_text(Stronghold.state.fighters[selected]))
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
	_refresh_roster()
	_refresh_fighter()
	_refresh_armory()


# --- Layout -------------------------------------------------------------------

func _build() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(270, 0)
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
	_armory_title = UiKit.heading("Armory")
	right.add_child(_armory_title)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 4)
	filters.add_theme_constant_override("v_separation", 4)
	right.add_child(filters)
	var group := ButtonGroup.new()
	for filter_name in FILTERS:
		var b := UiKit.toggle(filter_name, group, func() -> void:
			_filter = filter_name
			_slot_filter = ""
			_refresh_armory())
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		if filter_name == "Stash":
			b.tooltip_text = UiKit.TIPS.stash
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
		var upgrades := 0 if f.status == "run" else Stronghold.upgrades_for(fighter_id, true).size()
		var card := _roster_card(fighter_id, upgrades)
		_roster.add_child(card)
		# A one-time flash when a fighter newly needs you (perk to pick, new upgrade). Then calm.
		var flag := "%d|%d" % [f.perk_choices.size(), upgrades]
		if _flagged.has(fighter_id) and _flagged[fighter_id] != flag and (not f.perk_choices.is_empty() or upgrades > 0):
			(func() -> void: UiKit.flash(card)).call_deferred()
		_flagged[fighter_id] = flag


func _roster_card(fighter_id: String, upgrade_count: int) -> Control:
	var f: Dictionary = Stronghold.state.fighters[fighter_id]
	var stats := Stronghold.stats_of(fighter_id)
	var card := UiKit.panel(Tiles.PANEL_LIGHT if fighter_id == selected else Tiles.PANEL, 8)
	if fighter_id == selected:
		var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 8)
		style.border_color = Tiles.GOLD
		style.border_width_left = 3
		card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			select_fighter(fighter_id))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(Tiles.icon_rect(Tiles.ROLE_ICONS[stats.role], 32))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	text.add_child(UiKit.short_label(f.name, UiKit.BODY))
	text.add_child(UiKit.label("Level %d %s" % [f.level, CompanyRules.BACKGROUNDS[f.background].name], UiKit.SMALL, Tiles.TEXT_DIM))
	var status := status_text(f)
	text.add_child(UiKit.tip(UiKit.short_label(status.trim_suffix(", training at home"), UiKit.SMALL, status_color(f)), status))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	row.add_child(right)
	var power := UiKit.label("power %s" % UiKit.short(stats.power), UiKit.SMALL, Tiles.GOLD)
	power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.tip(power, UiKit.TIPS.power)
	right.add_child(power)
	if upgrade_count > 0:
		var up := UiKit.label(UiKit.plural(upgrade_count, "upgrade"), UiKit.SMALL, Tiles.GOOD)
		up.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiKit.tip(up, UiKit.TIPS.upgrade)
		right.add_child(up)
	return card


# --- Selected fighter ---------------------------------------------------------

func _refresh_fighter() -> void:
	UiKit.clear(_fighter_box)
	_status_label = null
	if selected == "":
		_fighter_box.add_child(UiKit.label("No fighters yet. Hire some at the tavern.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	var f: Dictionary = Stronghold.state.fighters[selected]
	var stats := Stronghold.stats_of(selected)
	var bg: Dictionary = CompanyRules.BACKGROUNDS[f.background]

	var header := HBoxContainer.new()
	_fighter_box.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	titles.add_child(UiKit.short_label(f.name, UiKit.TITLE))
	var sub := UiKit.label("%s, level %d, wage %d gold per hour" % [bg.name, f.level, f.wage], UiKit.SMALL, Tiles.TEXT_DIM)
	UiKit.tip(sub, bg.text + "\n\n" + UiKit.TIPS.wage)
	titles.add_child(sub)
	var power_box := VBoxContainer.new()
	power_box.add_theme_constant_override("separation", 0)
	header.add_child(power_box)
	var power := UiKit.label(UiKit.short(stats.power), UiKit.HUGE, Tiles.GOLD)
	power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.tip(power, UiKit.TIPS.power)
	power_box.add_child(power)
	var power_word := UiKit.label("power", UiKit.SMALL, Tiles.TEXT_DIM)
	power_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	power_box.add_child(power_word)

	_fighter_box.add_child(_xp_row(f))
	if f.perk_choices.is_empty():
		_status_label = UiKit.label(status_text(f), UiKit.BODY, status_color(f))
		_fighter_box.add_child(_status_label)
	else:
		_fighter_box.add_child(_perk_picker(f))
	if Progression.is_wounded(f):
		_fighter_box.add_child(_care(f))

	var traits_row := HBoxContainer.new()
	traits_row.add_theme_constant_override("separation", 6)
	_fighter_box.add_child(traits_row)
	for trait_id in f.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = t.text
		chip.add_child(UiKit.label(t.name, UiKit.SMALL))
		traits_row.add_child(chip)
	var attrs: Dictionary = stats.attributes
	var attr_label := UiKit.label("   Str %d   Dex %d   Int %d" % [attrs.str, attrs.dex, attrs.int], UiKit.BODY)
	UiKit.tip(attr_label, "Strength: life. Dexterity: evasion and attack speed. Intelligence: energy shield and spells.\nItems need enough of them.")
	traits_row.add_child(attr_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	_fighter_box.add_child(body)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 10)
	body.add_child(left_column)
	left_column.add_child(_paper_doll(f))
	var upgrades := Stronghold.upgrades_for(selected).size() if f.status != "run" else 0
	if upgrades > 0:
		var best := UiKit.primary("Equip best (%d)" % upgrades, func() -> void: Stronghold.equip_best(selected))
		best.tooltip_text = "Puts on every armory item that makes %s stronger." % f.name.split(" ")[0]
		left_column.add_child(best)
	left_column.add_child(_focus_picker(f))
	left_column.add_child(_perk_list(f))
	body.add_child(_stat_sheet(stats))
	var first: String = f.name.split(" ")[0]
	var dismiss := UiKit.danger("Dismiss %s" % first, func() -> void:
		Modal.ask(self, "Dismiss %s?" % first,
			"%s leaves the company for good. Their gear stays in the armory." % f.name,
			"Dismiss", func() -> void: Stronghold.dismiss(f.id)))
	dismiss.size_flags_horizontal = SIZE_SHRINK_END
	_fighter_box.add_child(dismiss)


## Where a wounded fighter stands with the infirmary, and the flask button if there is a spare flask.
func _care(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var ward := StrongholdRules.infirmary(Stronghold.state)
	var text := "Build an infirmary in the stronghold to heal wounds faster."
	if not ward.is_empty():
		var in_bed := Stronghold.patients().any(func(p: Dictionary) -> bool: return p.id == f.id)
		text = "In an infirmary bed: heals %sx as fast." % String.num(ward.speed, 1).trim_suffix(".0") if in_bed \
			else "Waiting for an infirmary bed."
	var note := UiKit.short_label(text, UiKit.SMALL, Tiles.TEXT_DIM)
	row.add_child(note)
	var medicine := Stronghold.best_medicine()
	if not ward.is_empty() and not medicine.is_empty():
		var flask: Dictionary = Stronghold.state.armory[medicine.item]
		var treat := UiKit.button("Treat with a flask", func() -> void: Stronghold.treat(f.id, medicine.item))
		treat.tooltip_text = "Uses up the %s from the armory. The wound heals %d%% sooner." % [flask.name, roundi(medicine.cut * 100.0)]
		row.add_child(treat)
	return row


func _xp_row(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.label("Level %d" % f.level, UiKit.BODY))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(160, 10)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.max_value = Progression.xp_to_next(f.level)
	bar.value = f.xp
	row.add_child(bar)
	row.add_child(UiKit.label("%d / %d XP" % [f.xp, Progression.xp_to_next(f.level)], UiKit.SMALL, Tiles.TEXT_DIM))
	return row


func _focus_picker(f: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(UiKit.tip(UiKit.heading("Training at home"), UiKit.TIPS.training))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var group := ButtonGroup.new()
	for attribute in ["str", "dex", "int"]:
		var b := UiKit.toggle(attribute.capitalize(), group, func() -> void: Stronghold.set_focus(f.id, attribute))
		b.button_pressed = f.focus == attribute
		b.custom_minimum_size = Vector2(60, 0)
		b.tooltip_text = UiKit.TIPS.training
		row.add_child(b)
	return box


func _perk_list(f: Dictionary) -> Control:
	var flow := HFlowContainer.new()
	flow.custom_minimum_size = Vector2(198, 0)
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	for perk_id in f.perks:
		var perk: Dictionary = Progression.PERKS[perk_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = perk.text
		chip.add_child(UiKit.label(perk.name, UiKit.SMALL, Tiles.GOOD))
		flow.add_child(chip)
	return flow


func _perk_picker(f: Dictionary) -> Control:
	var panel := UiKit.panel(Tiles.PANEL_LIGHT, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	column.add_child(UiKit.label("New level! Pick one perk:", UiKit.BODY, Tiles.GOOD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	for perk_id in f.perk_choices[0]:
		var perk: Dictionary = Progression.PERKS[perk_id]
		var b := UiKit.button("%s\n%s" % [perk.name, perk.text], func() -> void: Stronghold.pick_perk(f.id, perk_id))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", UiKit.SMALL)
		b.tooltip_text = perk.text
		row.add_child(b)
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


func _paper_doll(f: Dictionary) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for row in DOLL:
		for slot in row:
			grid.add_child(_slot_button(f, slot))
	return grid


func _slot_button(f: Dictionary, slot: String) -> Control:
	var item_id: String = f.equipment.get(slot, "")
	var item: Dictionary = Stronghold.state.armory.get(item_id, {})
	var b := Button.new()
	b.custom_minimum_size = Vector2(60, 60)
	b.focus_mode = FOCUS_NONE
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.texture_filter = TEXTURE_FILTER_NEAREST
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
	if item.is_empty():
		b.icon = Tiles.texture(Tiles.SLOT_ICONS[slot])
		b.modulate = Color(1, 1, 1, 0.4)
		b.tooltip_text = "%s: empty\nClick to see items for this slot." % CompanyRules.SLOT_NAMES[slot]
		b.pressed.connect(func() -> void:
			_slot_filter = slot
			_refresh_armory())
	else:
		b.icon = Tiles.texture(Tiles.item_icon(item))
		style.border_color = Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT)
		style.set_border_width_all(2)
		b.tooltip_text = UiKit.item_tooltip(item) + "\n\nClick to take it off."
		b.pressed.connect(func() -> void: Stronghold.unequip(selected, slot))
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Tiles.BUTTON
	for state_name in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state_name, style)
	b.add_theme_stylebox_override("hover", hover)
	if f.status == "run":
		b.disabled = true
		b.tooltip_text += "\n\nLocked while on a raid."
	return b


func _stat_sheet(stats: Dictionary) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)

	col.add_child(UiKit.heading("Offence"))
	col.add_child(_stat_row("Damage per second", UiKit.short(stats.dps), Tiles.TEXT, _damage_breakdown(stats)))
	var f: Dictionary = Stronghold.state.fighters.get(selected, {})
	if stats.skill_name != "":
		var skill_tip: String = SkillRules.describe(f.get("skill", {})) if stats.skill_problem == "" else "Not working: " + stats.skill_problem.to_lower()
		var skill_value := "%s %d" % [stats.skill_name, stats.skill_level]
		if stats.skill_problem != "":
			skill_value += " (%s)" % stats.skill_problem.to_lower().trim_suffix(".")
		col.add_child(_stat_row("Skill", skill_value,
			Tiles.GOOD if stats.skill_problem == "" else Tiles.WARN, skill_tip + "\n" + UiKit.TIPS.skill))
	else:
		col.add_child(_stat_row("Skill", "none", Tiles.TEXT_DIM, "Teach a skill at the library with a PoE2 skill gem.\n" + UiKit.TIPS.skill))
	if stats.role == "caster" and stats.skill_name != "":
		col.add_child(_stat_row("Casts", "%.2f per second" % stats.speed))
	elif stats.role == "caster":
		col.add_child(_stat_row(stats.skill, "%.2f casts/s" % stats.speed))
	else:
		col.add_child(_stat_row("Attacks", "%.2f per second" % stats.speed))
	col.add_child(_stat_row("Critical hit", "%.1f%%" % stats.crit))
	var types := HFlowContainer.new()
	types.add_theme_constant_override("h_separation", 8)
	for kind in stats.dps_by_type:
		types.add_child(UiKit.label("%s %s" % [kind.capitalize(), UiKit.short(stats.dps_by_type[kind])], UiKit.SMALL, Tiles.DAMAGE_COLORS[kind]))
	col.add_child(types)

	col.add_child(UiKit.heading("Defence"))
	col.add_child(_stat_row("Life", UiKit.short(stats.life)))
	if stats.energy_shield > 0:
		col.add_child(_stat_row("Energy shield", UiKit.short(stats.energy_shield)))
	col.add_child(_stat_row("Armour", UiKit.short(stats.armour), Tiles.TEXT, "Less damage from hits, best against physical."))
	col.add_child(_stat_row("Evasion", UiKit.short(stats.evasion), Tiles.TEXT, "Chance to dodge attacks."))
	if stats.block > 0:
		col.add_child(_stat_row("Block", "%d%%" % stats.block))
	col.add_child(UiKit.tip(UiKit.heading("Resists (max 75%)"), "Less elemental and chaos damage taken. Scout a place to see what it deals."))
	var res := GridContainer.new()
	res.columns = 4
	res.add_theme_constant_override("h_separation", 8)
	for pair in RESISTS:
		var value: float = stats.resists_raw[pair[0]]
		var name_label := UiKit.label(pair[1], UiKit.SMALL, Tiles.DAMAGE_COLORS[pair[0]])
		name_label.size_flags_horizontal = SIZE_EXPAND_FILL
		res.add_child(name_label)
		res.add_child(UiKit.label("%d%%" % value, UiKit.SMALL, Tiles.BAD if value < 0 else Tiles.TEXT))
	col.add_child(res)

	var extras := PackedStringArray()
	if stats.life_on_kill > 0:
		extras.append("+%d life per kill" % stats.life_on_kill)
	if stats.life_regen > 0.05:
		extras.append("%.1f life per second" % stats.life_regen)
	if stats.move_speed != 0:
		extras.append("%+d%% travel speed" % stats.move_speed)
	if stats.rarity != 0:
		extras.append("%+d%% loot" % stats.rarity)
	if stats.flasks.size() > 0:
		extras.append(UiKit.plural(stats.flasks.size(), "flask"))
	if not extras.is_empty():
		col.add_child(UiKit.heading("Extras"))
		var extra := UiKit.label(", ".join(extras), UiKit.SMALL)
		extra.autowrap_mode = TextServer.AUTOWRAP_WORD
		col.add_child(extra)
	if not stats.unknown.is_empty():
		var u := UiKit.label("%s with no effect yet" % UiKit.plural(stats.unknown.size(), "mod"), UiKit.SMALL, Tiles.TEXT_DIM)
		UiKit.tip(u, "\n".join(stats.unknown))
		col.add_child(u)
	return col


func _stat_row(title: String, value: String, color: Color = Tiles.TEXT, tooltip: String = "") -> Control:
	var row := HBoxContainer.new()
	var l := UiKit.short_label(title, UiKit.SMALL, Tiles.TEXT_DIM)
	row.add_child(l)
	row.add_child(UiKit.label(value, UiKit.BODY, color))
	if tooltip != "":
		UiKit.tip(row, tooltip)
	return row


func _damage_breakdown(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in stats.hit_by_type:
		parts.append("%s: %d per hit" % [kind.capitalize(), stats.hit_by_type[kind]])
	return "\n".join(parts)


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
		_filter_buttons[filter_name].text = filter_name if n == 0 else "%s %d" % [filter_name, n]

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _sort_key(a) > _sort_key(b))

	var title := "Armory"
	if _slot_filter != "":
		title += ": items for the %s slot" % CompanyRules.SLOT_NAMES[_slot_filter].to_lower()
	elif not f.is_empty():
		title += ": best for %s first" % f.name.split(" ")[0]
	_armory_title.text = title.to_upper()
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


func _armory_row(row: Dictionary) -> Control:
	var item: Dictionary = row.item
	var fit: Dictionary = row.fit
	var card := UiKit.panel(Tiles.PANEL_LIGHT if item.get("fresh", false) else Tiles.PANEL, 6)
	card.tooltip_text = UiKit.item_tooltip(item)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	card.add_child(line)
	line.add_child(UiKit.item_icon(item, 28))

	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	line.add_child(text)
	var name_label := UiKit.short_label(item.name, UiKit.BODY, Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	name_label.mouse_filter = MOUSE_FILTER_PASS
	text.add_child(name_label)
	var sub: String = item.item_class
	if item.get("item_level", 0) > 0:
		sub += ", ilvl %d" % item.item_level
	if item.get("max_stack", 1) > 1:
		sub += ", %d" % item.stack_size
	text.add_child(UiKit.short_label(sub, UiKit.SMALL, Tiles.TEXT_DIM))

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
			equip.tooltip_text = "Takes it from %s." % Stronghold.state.fighters[row.owner].name.split(" ")[0]
		line.add_child(equip)
	if row.owner == "":
		var price := StrongholdRules.sell_price(Stronghold.state, item)
		var sell := UiKit.quiet("Sell %s" % UiKit.short(price), func() -> void: _sell(item, price))
		sell.tooltip_text = "Sell for %d gold. You can undo it in the news." % price
		sell.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(sell)
	return card


## Uniques ask first; everything else can be undone from the news.
func _sell(item: Dictionary, price: int) -> void:
	if item.get("rarity", "") == "Unique":
		Modal.ask(self, "Sell %s?" % item.name, "Uniques are rare. You get %d gold for it." % price, "Sell",
			func() -> void: Stronghold.sell(item.id), [[Tiles.item_icon(item), ""]], [[Tiles.COIN, "+%d" % price]])
	else:
		Stronghold.sell(item.id)


func _badge(item: Dictionary, fit: Dictionary, owner: String) -> Control:
	if item.get("trophy", false):
		return UiKit.tip(UiKit.label("On display in the trophy hall", UiKit.SMALL, Tiles.GOLD),
			"Take it down in the trophy hall to wear or sell it.\n" + UiKit.TIPS.trophy) as Label
	if owner != "":
		var who: String = Stronghold.state.fighters[owner].name.split(" ")[0]
		return UiKit.label("worn by %s" % who, UiKit.SMALL, Tiles.TEXT_DIM)
	if not CompanyRules.is_wearable(item):
		return UiKit.tip(UiKit.label(Stronghold.stash_use(item), UiKit.SMALL, Tiles.TEXT_DIM), UiKit.TIPS.stash) as Label
	if fit.is_empty():
		return UiKit.label("", UiKit.SMALL)
	if fit.problem != "":
		return UiKit.label(fit.problem, UiKit.SMALL, Tiles.WARN)
	var badge := UiKit.delta(fit.power_before, fit.power_after, false, UiKit.BODY)
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	UiKit.tip(badge, "For %s: power %d to %d.\n%s" % [Stronghold.state.fighters[selected].name, fit.power_before, fit.power_after, UiKit.TIPS.power])
	return badge

