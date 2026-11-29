class_name ItemTip
extends Control
## The item card in PoE2 style, shown as the tooltip wherever an item shows (docs/SHOW_DONT_TELL.md, C13):
## the name and base in the rarity color, the class and item level, properties, requirements (red when the
## fighter lacks them), the mods in magic blue (the forge's in gold, the ones the game does not use yet grey with
## "?"), and a footer for one fighter: the face, the power change and the three stats that change most.
##
## ItemTip.attach(control, item) puts it on any plain control (a button, a panel): this script is attached to
## that control, which keeps its own behavior, and the plain text stays as tooltip_text.
## Loaded early by UiKit, so it reaches the Stronghold autoload through UiKit.hold().

const STATS := ["dps", "life", "energy_shield", "armour", "evasion", "block", "crit"]


## Shows the item card as the control's tooltip. fighter_id: who the footer is for ("" = the wearer, else the
## fighter it helps most). extra: a line under the card (what a click does).
static func attach(c: Control, item: Dictionary, fighter_id: String = "", extra: String = "") -> void:
	c.tooltip_text = UiKit.item_tooltip(item) + ("\n\n" + extra if extra != "" else "")
	if c.get_script() == null:
		c.set_script(load("res://scripts/ui/item_tip.gd"))
	elif not c is ItemTip:
		return
	c.set_meta("tip_item", item)
	c.set_meta("tip_fighter", fighter_id)
	c.set_meta("tip_extra", extra)


func _make_custom_tooltip(_for_text: String) -> Object:
	var item: Dictionary = get_meta("tip_item", {})
	if item.is_empty():
		return null
	return card(item, str(get_meta("tip_fighter", "")), str(get_meta("tip_extra", "")))


static func card(item: Dictionary, fighter_id: String = "", extra: String = "") -> Control:
	var hold := UiKit.hold()
	var state: Dictionary = hold.state
	var rarity: String = item.get("rarity", "")
	var color: Color = Tiles.RARITY_COLORS.get(rarity, Tiles.TEXT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color8(14, 10, 14, 248)
	style.border_color = color
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.custom_minimum_size = Vector2(300, 0)
	panel.add_child(col)
	_center(col, str(item.get("name", "?")), UiKit.LARGE, color)
	if item.get("base_type", "") != "" and item.get("base_type", "") != item.get("name", ""):
		_center(col, str(item.base_type), UiKit.BODY, color.darkened(0.15))
	var kind := str(item.get("item_class", ""))
	if int(item.get("item_level", 0)) > 0:
		kind += ", item level %d" % int(item.item_level)
	_center(col, kind, UiKit.SMALL, Tiles.TEXT_DIM)

	# Who the footer is for: the one named, else the wearer, else the one it helps most.
	var who := fighter_id if state.fighters.has(fighter_id) else ""
	if who == "":
		who = hold.worn_by(item.get("id", ""))
	if who == "":
		who = str(hold.best_upgrade(item).get("fighter", ""))
	var attributes: Dictionary = hold.stats_of(who).get("attributes", {}) if who != "" else {}

	var props: Dictionary = item.get("properties", {})
	if not props.is_empty():
		_rule(col, color)
		for key in props:
			col.add_child(_line("%s: %s" % [key, props[key]], Tiles.TEXT))
	var req := CompanyRules.requirements(item)
	var needs := HBoxContainer.new()
	needs.add_theme_constant_override("separation", 6)
	for key in ["str", "dex", "int"]:
		if int(req[key]) > 0:
			var short := attributes.has(key) and int(attributes[key]) < int(req[key])
			needs.add_child(_line("%d %s" % [int(req[key]), key.capitalize()], Tiles.BAD if short else Tiles.TEXT, "", false))
	if needs.get_child_count() > 0:
		needs.add_child(_line("needed", Tiles.TEXT_DIM, "", false))
		col.add_child(needs)

	var mods: Array = item.get("mods", [])
	if not mods.is_empty():
		_rule(col, color)
		var unknown: Array = FighterStats.item_stats(item).unknown
		for mod in mods:
			var text := str(mod.text).replace("\n", " ")
			var mod_color: Color = Tiles.RARITY_COLORS.get("Magic", Tiles.TEXT)
			match str(mod.get("kind", "")):
				"crafted":
					mod_color = Tiles.GOLD
				"implicit", "enchant", "rune":
					mod_color = Tiles.TEXT
			if str(mod.text) in unknown or text in unknown:
				col.add_child(_line(text + "   ?", Tiles.TEXT_DIM, "The game does not use this mod yet."))
			else:
				col.add_child(_line(text, mod_color))
	var flask: Dictionary = FighterStats.item_stats(item).flask
	if float(flask.get("life", 0.0)) > 0.0:
		col.add_child(_line("Heals %d life during a fight" % roundi(flask.life), Tiles.GOOD))

	if who != "" and CompanyRules.is_wearable(item):
		_rule(col, color)
		col.add_child(_footer(item, state.fighters[who]))
	if extra != "":
		col.add_child(_line(extra, Tiles.TEXT_DIM))
	return panel


## For one fighter: face and name, the power change (or what stops them wearing it), and the top three stat changes.
static func _footer(item: Dictionary, f: Dictionary) -> Control:
	var hold := UiKit.hold()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	head.add_child(UiKit.portrait(f, 22))
	var for_who := _line("For %s" % str(f.name).split(" ")[0], Tiles.TEXT, "", false)
	for_who.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(for_who)
	var extra: Dictionary = hold.company_stats()
	var current: Dictionary = hold.stats_of(f.id)
	if hold.worn_by(item.get("id", "")) == f.id:
		head.add_child(_line("worn", Tiles.TEXT_DIM, "", false))
		return box
	var fit := FighterStats.best_fit(f, hold.state.armory, item, current, extra)
	if fit.problem != "":
		head.add_child(UiKit.icon_text(Tiles.NO_FIT, str(fit.problem).trim_suffix("."), Tiles.WARN, 14, UiKit.SMALL))
		return box
	var change := UiKit.delta(float(fit.power_before), float(fit.power_after), false, UiKit.BODY)
	change.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(change)
	var after := FighterStats.with_item(f, hold.state.armory, item, fit.slot, extra)
	var changes: Array = []
	for key in STATS:
		var a := float(current.get(key, 0.0))
		var b := float(after.get(key, 0.0))
		if absf(b - a) >= 0.5:
			changes.append({"key": key, "before": a, "after": b, "rank": absf(b - a) / maxf(absf(a), 1.0)})
	for element in ["fire", "cold", "lightning", "chaos"]:
		var a := float(current.get("resists", {}).get(element, 0.0))
		var b := float(after.get("resists", {}).get(element, 0.0))
		if absf(b - a) >= 0.5:
			changes.append({"key": element, "before": a, "after": b, "rank": absf(b - a) / 75.0})
	changes.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.rank) > float(y.rank))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for c in changes.slice(0, 3):
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		if Tiles.DAMAGE_ICONS.has(c.key) or c.key == "lightning":
			chip.add_child(UiKit.element_icon(c.key, 14))
		else:
			chip.add_child(UiKit.icon(Tiles.STAT_ICONS.get(c.key, Tiles.UNKNOWN), 14, "", Tiles.STAT_TINTS.get(c.key, Color.WHITE)))
		chip.add_child(UiKit.delta(float(c.before), float(c.after), true, UiKit.SMALL, str(c.key).capitalize()))
		row.add_child(chip)
	if row.get_child_count() > 0:
		box.add_child(row)
	return box


static func _center(col: VBoxContainer, text: String, font_size: int, color: Color) -> void:
	var l := UiKit.label(text, font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(l)


static func _line(text: String, color: Color, tip_text: String = "", wrap: bool = true) -> Label:
	var l := UiKit.label(text, UiKit.SMALL, color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tip_text != "":
		l.tooltip_text = tip_text
	return l


static func _rule(col: VBoxContainer, color: Color) -> void:
	var line := ColorRect.new()
	line.color = Color(color, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	col.add_child(line)
