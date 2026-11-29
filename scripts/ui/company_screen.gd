class_name CompanyScreen
extends HBoxContainer
## Roster on the left, the selected fighter (paper doll and stats) in the middle, the armory on the right.

const FILTERS := {
	"All": [],
	"Weapons": ["weapon", "quiver"],
	"Armour": ["armour"],
	"Jewellery": ["jewellery"],
	"Flasks": ["flask"],
	"Other": ["gem", "currency", "waystone", "other"],
}
## Paper doll layout, PoE style.
const DOLL := [
	["ring1", "helmet", "amulet"],
	["weapon", "body", "offhand"],
	["gloves", "belt", "boots"],
	["ring2", "flask1", "flask2"],
]
const NOT_WEARABLE_USE := {
	"gem": "Library (coming)", "currency": "Forge (coming)", "waystone": "War table (coming)", "other": "Market (coming)",
}

var selected := ""
var _filter := "All"
var _slot_filter := ""

var _roster: VBoxContainer
var _fighter_box: VBoxContainer
var _armory_list: VBoxContainer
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


func select_fighter(fighter_id: String) -> void:
	selected = fighter_id
	_slot_filter = ""
	refresh()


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
	middle.custom_minimum_size = Vector2(460, 0)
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
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 4)
	right.add_child(filters)
	var group := ButtonGroup.new()
	for filter_name in FILTERS:
		var b := Button.new()
		b.text = filter_name
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = FOCUS_NONE
		b.pressed.connect(func() -> void:
			_filter = filter_name
			_slot_filter = ""
			_refresh_armory())
		filters.add_child(b)
		_filter_buttons[filter_name] = b
	_filter_buttons["All"].button_pressed = true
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
	var upgrades := {}
	for item in Stronghold.state.armory.values():
		var target: String = item.get("upgrade_for", "")
		if item.get("fresh", false) and target != "":
			upgrades[target] = upgrades.get(target, 0) + 1
	for fighter_id in Stronghold.state.fighters:
		_roster.add_child(_roster_card(fighter_id, upgrades.get(fighter_id, 0)))


func _roster_card(fighter_id: String, upgrade_count: int) -> Control:
	var f: Dictionary = Stronghold.state.fighters[fighter_id]
	var stats := Stronghold.stats_of(fighter_id)
	var card := UiKit.panel(Tiles.PANEL_LIGHT if fighter_id == selected else Tiles.PANEL, 8)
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
	var name_label := UiKit.label(f.name, 15)
	name_label.clip_text = true
	text.add_child(name_label)
	text.add_child(UiKit.label("Level %d %s" % [f.level, CompanyRules.BACKGROUNDS[f.background].name], 12, Tiles.TEXT_DIM))
	var status := UiKit.label(status_text(f), 12, status_color(f))
	status.clip_text = true
	text.add_child(status)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 0)
	row.add_child(right)
	var power := UiKit.label(UiKit.short(stats.power), 16, Tiles.GOLD)
	power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(power)
	if upgrade_count > 0:
		var up := UiKit.label("%d new" % upgrade_count, 12, Tiles.GOOD)
		up.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		up.tooltip_text = "New items in the armory that make this fighter stronger."
		up.mouse_filter = MOUSE_FILTER_PASS
		right.add_child(up)
	return card


# --- Selected fighter ---------------------------------------------------------

func _refresh_fighter() -> void:
	UiKit.clear(_fighter_box)
	if selected == "":
		_fighter_box.add_child(UiKit.label("No fighters yet.", 16, Tiles.TEXT_DIM))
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
	titles.add_child(UiKit.label(f.name, 22))
	var sub := UiKit.label("%s, level %d, %d gold per hour" % [bg.name, f.level, f.wage], 13, Tiles.TEXT_DIM)
	sub.tooltip_text = bg.text
	sub.mouse_filter = MOUSE_FILTER_PASS
	titles.add_child(sub)
	var power_box := VBoxContainer.new()
	power_box.add_theme_constant_override("separation", 0)
	header.add_child(power_box)
	var power := UiKit.label(UiKit.short(stats.power), 26, Tiles.GOLD)
	power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	power.tooltip_text = "Power: damage and survivability combined. Higher is better."
	power.mouse_filter = MOUSE_FILTER_PASS
	power_box.add_child(power)
	var power_word := UiKit.label("power", 11, Tiles.TEXT_DIM)
	power_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	power_box.add_child(power_word)

	_fighter_box.add_child(_xp_row(f))
	if f.perk_choices.is_empty():
		_status_label = UiKit.label(status_text(f), 14, status_color(f))
		_fighter_box.add_child(_status_label)
	else:
		_fighter_box.add_child(_perk_picker(f))

	var traits_row := HBoxContainer.new()
	traits_row.add_theme_constant_override("separation", 6)
	_fighter_box.add_child(traits_row)
	for trait_id in f.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = t.text
		chip.add_child(UiKit.label(t.name, 13))
		traits_row.add_child(chip)
	var attrs: Dictionary = stats.attributes
	traits_row.add_child(UiKit.label("   Str %d   Dex %d   Int %d" % [attrs.str, attrs.dex, attrs.int], 14))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	_fighter_box.add_child(body)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 10)
	body.add_child(left_column)
	left_column.add_child(_paper_doll(f))
	left_column.add_child(_focus_picker(f))
	left_column.add_child(_perk_list(f))
	body.add_child(_stat_sheet(stats))
	var dismiss := UiKit.button("Dismiss %s" % f.name.split(" ")[0], func() -> void: Stronghold.dismiss(f.id))
	dismiss.tooltip_text = "Let them go. Their gear stays in the armory."
	dismiss.size_flags_horizontal = SIZE_SHRINK_END
	_fighter_box.add_child(dismiss)


func _xp_row(f: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.label("Level %d" % f.level, 14))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(160, 10)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.max_value = Progression.xp_to_next(f.level)
	bar.value = f.xp
	bar.add_theme_stylebox_override("background", UiKit.box(Tiles.PANEL_LIGHT, 3))
	bar.add_theme_stylebox_override("fill", UiKit.box(Tiles.GOOD.darkened(0.3), 3))
	row.add_child(bar)
	row.add_child(UiKit.label("%d / %d XP" % [f.xp, Progression.xp_to_next(f.level)], 12, Tiles.TEXT_DIM))
	return row


func _focus_picker(f: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var title := UiKit.heading("Training")
	title.tooltip_text = "Idle fighters drill in the barracks for XP. Each level adds %d to the trained attribute." % Progression.ATTRIBUTE_PER_LEVEL
	title.mouse_filter = MOUSE_FILTER_PASS
	box.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var group := ButtonGroup.new()
	for attribute in ["str", "dex", "int"]:
		var b := Button.new()
		b.text = attribute.capitalize()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = FOCUS_NONE
		b.button_pressed = f.focus == attribute
		b.custom_minimum_size = Vector2(58, 0)
		b.pressed.connect(func() -> void: Stronghold.set_focus(f.id, attribute))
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
		chip.add_child(UiKit.label(perk.name, 12, Tiles.GOOD))
		flow.add_child(chip)
	return flow


func _perk_picker(f: Dictionary) -> Control:
	var panel := UiKit.panel(Tiles.PANEL_LIGHT, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	column.add_child(UiKit.label("New level: pick a perk", 14, Tiles.GOOD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	for perk_id in f.perk_choices[0]:
		var perk: Dictionary = Progression.PERKS[perk_id]
		var b := UiKit.button(perk.name, func() -> void: Stronghold.pick_perk(f.id, perk_id))
		b.tooltip_text = perk.text
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(b)
	var hint := UiKit.label(" / ".join(f.perk_choices[0].map(func(p: String) -> String: return Progression.PERKS[p].text)), 12, Tiles.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(hint)
	return panel


static func status_text(f: Dictionary) -> String:
	if f.status == "run":
		var run: Dictionary = Stronghold.state.runs.get(f.run, {})
		if not run.is_empty():
			return "Raiding %s, back in %s" % [WorldRules.LOCATIONS[run.location].name, UiKit.duration(float(run.end) - Stronghold.state.clock)]
		return "On a raid"
	if Progression.is_wounded(f):
		return "%s, heals in %s" % [f.wound.name, UiKit.duration(float(f.wound.until) - Stronghold.state.clock)]
	if not f.perk_choices.is_empty():
		return "Level up! Pick a perk"
	return "Ready"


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
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 10)
	if item.is_empty():
		b.icon = Tiles.texture(Tiles.SLOT_ICONS[slot])
		b.modulate = Color(1, 1, 1, 0.35)
		b.tooltip_text = "%s (empty)\nClick to show items for this slot." % CompanyRules.SLOT_NAMES[slot]
		b.pressed.connect(func() -> void:
			_slot_filter = slot
			_refresh_armory())
	else:
		b.icon = Tiles.texture(Tiles.item_icon(item))
		style.border_color = Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT)
		style.set_border_width_all(2)
		b.tooltip_text = UiKit.item_tooltip(item) + "\n\nClick to take it off."
		b.pressed.connect(func() -> void: Stronghold.unequip(selected, slot))
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state_name, style)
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
	if stats.role == "caster":
		col.add_child(_stat_row(stats.skill, "%.2f casts/s" % stats.speed))
	else:
		col.add_child(_stat_row("Attacks", "%.2f per second" % stats.speed))
	col.add_child(_stat_row("Critical hit", "%.1f%%" % stats.crit))
	var types := HBoxContainer.new()
	types.add_theme_constant_override("separation", 8)
	for kind in stats.dps_by_type:
		var l := UiKit.label("%s %s" % [kind.capitalize(), UiKit.short(stats.dps_by_type[kind])], 12, Tiles.DAMAGE_COLORS[kind])
		types.add_child(l)
	col.add_child(types)

	col.add_child(UiKit.heading("Defence"))
	col.add_child(_stat_row("Life", UiKit.short(stats.life)))
	if stats.energy_shield > 0:
		col.add_child(_stat_row("Energy shield", UiKit.short(stats.energy_shield)))
	col.add_child(_stat_row("Armour", UiKit.short(stats.armour)))
	col.add_child(_stat_row("Evasion", UiKit.short(stats.evasion)))
	if stats.block > 0:
		col.add_child(_stat_row("Block", "%d%%" % stats.block))
	var res := HBoxContainer.new()
	res.add_theme_constant_override("separation", 10)
	var res_label := UiKit.label("Resists", 14, Tiles.TEXT_DIM)
	res_label.size_flags_horizontal = SIZE_EXPAND_FILL
	res.add_child(res_label)
	for kind in ["fire", "cold", "lightning", "chaos"]:
		var value: float = stats.resists_raw[kind]
		var l := UiKit.label("%d%%" % value, 14, Tiles.DAMAGE_COLORS[kind] if value >= 0 else Tiles.BAD)
		l.tooltip_text = "%s resistance (max 75%%)" % kind.capitalize()
		l.mouse_filter = MOUSE_FILTER_PASS
		res.add_child(l)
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
		extras.append("%d flask%s" % [stats.flasks.size(), "s" if stats.flasks.size() > 1 else ""])
	if not extras.is_empty():
		col.add_child(UiKit.heading("Extras"))
		var extra := UiKit.label(", ".join(extras), 13)
		extra.autowrap_mode = TextServer.AUTOWRAP_WORD
		col.add_child(extra)
	if not stats.unknown.is_empty():
		var u := UiKit.label("%d mods have no effect yet" % stats.unknown.size(), 12, Tiles.TEXT_DIM)
		u.tooltip_text = "\n".join(stats.unknown)
		u.mouse_filter = MOUSE_FILTER_PASS
		col.add_child(u)
	return col


func _stat_row(title: String, value: String, color: Color = Tiles.TEXT, tooltip: String = "") -> Control:
	var row := HBoxContainer.new()
	var l := UiKit.label(title, 14, Tiles.TEXT_DIM)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	var v := UiKit.label(value, 14, color)
	row.add_child(v)
	if tooltip != "":
		row.tooltip_text = tooltip
		row.mouse_filter = MOUSE_FILTER_PASS
	return row


func _damage_breakdown(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in stats.hit_by_type:
		parts.append("%s: %d per hit" % [kind.capitalize(), stats.hit_by_type[kind]])
	return "\n".join(parts)


# --- Armory -------------------------------------------------------------------

func _refresh_armory() -> void:
	UiKit.clear(_armory_list)
	var armory: Dictionary = Stronghold.state.armory
	var f: Dictionary = Stronghold.state.fighters.get(selected, {})
	var current := Stronghold.stats_of(selected) if not f.is_empty() else {}

	var rows: Array = []
	for item in armory.values():
		if not _passes_filter(item):
			continue
		var fit := {}
		if not f.is_empty() and CompanyRules.is_wearable(item):
			fit = FighterStats.best_fit(f, armory, item, current)
		rows.append({"item": item, "fit": fit, "owner": Stronghold.worn_by(item.id)})

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _sort_key(a) > _sort_key(b))

	var title := "Armory: %d items" % armory.size()
	if _slot_filter != "":
		title += ", showing %s" % CompanyRules.SLOT_NAMES[_slot_filter].to_lower()
	_armory_title.text = title.to_upper()
	if rows.is_empty():
		var hint := "Nothing here yet. Hover an item in PoE2 and press %s." % ItemBridge.hotkey if armory.is_empty() else "Nothing that fits."
		_armory_list.add_child(UiKit.label(hint, 15, Tiles.TEXT_DIM))
		return
	for row in rows:
		_armory_list.add_child(_armory_row(row))


func _passes_filter(item: Dictionary) -> bool:
	if _slot_filter != "":
		return _slot_filter in CompanyRules.slots_for(item)
	var allowed: Array = FILTERS[_filter]
	return allowed.is_empty() or ItemStats.category(item) in allowed


## New upgrades first, then by power gain, then newest.
func _sort_key(row: Dictionary) -> float:
	var key: float = row.item.get("arrived_at", 0.0) / 1e10
	var fit: Dictionary = row.fit
	if not fit.is_empty() and fit.problem == "" and not fit.get("worn", false) and fit.power_before > 0:
		key += float(fit.power_after - fit.power_before) / fit.power_before
	if row.item.get("fresh", false):
		key += 10.0
	if row.owner != "":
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
	line.add_child(Tiles.icon_rect(Tiles.item_icon(item), 28))

	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	line.add_child(text)
	var name_label := UiKit.label(item.name, 15, Tiles.RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	name_label.clip_text = true
	name_label.mouse_filter = MOUSE_FILTER_PASS
	text.add_child(name_label)
	var sub: String = item.item_class
	if item.get("item_level", 0) > 0:
		sub += ", ilvl %d" % item.item_level
	if item.get("max_stack", 1) > 1:
		sub += ", %d" % item.stack_size
	text.add_child(UiKit.label(sub, 12, Tiles.TEXT_DIM))

	var badge := _badge(item, fit, row.owner)
	line.add_child(badge)

	if CompanyRules.is_wearable(item) and row.owner != selected and not fit.is_empty() and fit.problem == "":
		var equip := UiKit.button("Equip", func() -> void: Stronghold.equip(selected, item.id, fit.slot))
		line.add_child(equip)
	if row.owner == "":
		var sell := UiKit.button("Sell %s" % UiKit.short(StrongholdRules.sell_price(item)), func() -> void: Stronghold.sell(item.id))
		sell.tooltip_text = "Sell for gold."
		line.add_child(sell)
	return card


func _badge(item: Dictionary, fit: Dictionary, owner: String) -> Label:
	if owner != "":
		var who: String = Stronghold.state.fighters[owner].name.split(" ")[0]
		return UiKit.label("worn by %s" % who, 13, Tiles.TEXT_DIM)
	if not CompanyRules.is_wearable(item):
		return UiKit.label(NOT_WEARABLE_USE.get(ItemStats.category(item), ""), 13, Tiles.TEXT_DIM)
	if fit.is_empty():
		return UiKit.label("", 13)
	if fit.problem != "":
		var l := UiKit.label(fit.problem, 13, Tiles.WARN)
		return l
	var change := UiKit.percent_change(fit.power_before, fit.power_after)
	var color := Tiles.GOOD if fit.power_after > fit.power_before else (Tiles.BAD if fit.power_after < fit.power_before else Tiles.TEXT_DIM)
	var badge := UiKit.label("%s power" % change, 14, color)
	badge.tooltip_text = "For %s: power %d to %d" % [Stronghold.state.fighters[selected].name, fit.power_before, fit.power_after]
	badge.mouse_filter = MOUSE_FILTER_PASS
	return badge
