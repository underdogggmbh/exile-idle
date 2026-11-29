class_name UiKit
extends RefCounted
## Shared look and helpers for every screen: the Theme, text sizes, buttons, small feedback effects,
## number formatting, item tooltips and the words a new player needs explained.

## Text sizes at the 1280x720 base (x1.5 on a 1080p screen). Nothing smaller than SMALL.
const SMALL := 14
const BODY := 16
const LARGE := 20
const TITLE := 24
const HUGE := 30

## Win chances for button colors: at or above SAFE the button is green, below RISKY it is red.
const SAFE_CHANCE := 0.55
const RISKY_CHANCE := 0.2

## Plain explanations, used as tooltips wherever the word shows up.
const TIPS := {
	"power": "Power: damage and toughness together. Higher is better.",
	"loot_left": "How much is left to take here. Every win takes some, and it grows back over time.",
	"difficulty": "A rough guess from your company's strength. Scout the place for the exact win chance.",
	"front": "Front line: takes the melee hits. Good for fighters with lots of life and armour.",
	"back": "Back line: safer from melee. Good for bows and spells.",
	"training": "Fighters at home drill for XP. Each level adds %d to the attribute they train." % Progression.ATTRIBUTE_PER_LEVEL,
	"upgrade": "Items in the armory that make this fighter stronger.",
	"stash": "Currency, gems and waystones. Orbs work at the forge, waystones open expeditions at the war table, gems wait for the library.\nSpare flasks work as medicine in the infirmary.",
	"provisions": "Provisions: food for raids. Every raid packs some. Buy more at the tavern kitchen.",
	"wage": "Wages are paid from gold every hour. Unpaid fighters fight worse and may leave.",
	"storage": "The keep decides how much of each resource fits. Raids and workers cannot add more once it is full.",
	"workers": "Laborers for the farms, lumber camps and quarries. Captives can be put to work at the tavern, and every keep upgrade brings settlers.",
	"builders": "Each builder works on one construction at a time. The keep brings a second builder at the Castle stage.",
	"orbs": "Real PoE2 currency from the stash. Each orb used at the forge is gone, like in PoE2.",
	"salvage": "Breaking gear down gives iron. Rare and unique items give more, and so do higher item levels.",
	"swing": "Prices change every hour. Cheap is a good time to buy, dear a good time to sell.",
	"trophy": "A unique on display helps every fighter. It cannot be worn or sold while it hangs here.",
	"banner": "Every castle you take leaves its banner. While a trophy hall stands, each one helps every fighter.",
	"expedition": "One trip through a PoE2 waystone. Its tier sets how hard it is, its mods change the fight and the loot.",
	"region": "Each region opens with a war table upgrade and the castle of the region before it.",
	"raid": "Places you beat get angry. When the anger boils over, the angriest place attacks the stronghold. You see the raiders coming, and nothing happens while the game is closed.",
	"skill": "A skill learned at the library from a PoE2 gem. Spells make a fighter a caster, area skills hit more enemies, minion skills bring minions.",
	"support": "Support gems change a skill: more damage, speed, area, an element, life leech. The library's level sets how many fit.",
}

static var _theme: Theme


## The Stronghold autoload. UiKit is loaded before autoloads exist (tests, the classes that autoloads use),
## so it never names the autoload directly.
static func hold() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Stronghold")


static func label(text: String, font_size: int = BODY, color: Color = Tiles.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if font_size != BODY:
		l.add_theme_font_size_override("font_size", font_size)
	if color != Tiles.TEXT:
		l.add_theme_color_override("font_color", color)
	return l


## A label that ends in "..." instead of spilling out when the space is too small.
static func short_label(text: String, font_size: int = BODY, color: Color = Tiles.TEXT) -> Label:
	var l := label(text, font_size, color)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 40
	return l


static func heading(text: String) -> Label:
	return label(text.to_upper(), SMALL, Tiles.TEXT_DIM)


static func tip(control: Control, text: String) -> Control:
	control.tooltip_text = text
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	return control


static func box(color: Color, radius: int = 6, padding: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(padding)
	return b


static func panel(color: Color = Tiles.PANEL_LIGHT, padding: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, 6, padding))
	return p


## A normal button. Use primary() for the one main action on a screen.
static func button(text: String, on_press: Callable, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(on_press)
	return b


## A button that holds icons and colored parts, not just text: [Tiles cell, "Hire", UiKit.delta(...)].
## Strings become labels, Vector2i cells become icons, Controls go in as they are.
static func rich_button(parts: Array, on_press: Callable, variation: String = "") -> Button:
	var b := button("", on_press, variation)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text_color: Color = {"PrimaryButton": Color.WHITE, "QuietButton": Tiles.TEXT_DIM, "DangerButton": Tiles.BAD}.get(variation, Tiles.TEXT)
	var font_size := SMALL if variation == "QuietButton" else BODY
	for part in parts:
		var c: Control
		if part is String:
			c = label(part, font_size, text_color)
		elif part is Vector2i:
			c = Tiles.icon_rect(part, 18)
		else:
			c = part
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_ignore_mouse(c)
		row.add_child(c)
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void: b.custom_minimum_size = row.get_combined_minimum_size() + Vector2(24, 10)
	row.minimum_size_changed.connect(fit)
	fit.call()
	# Labels do not follow the button's disabled look, so the whole row dims instead.
	b.draw.connect(func() -> void: row.modulate.a = 0.45 if b.disabled else 1.0)
	return b


static func _ignore_mouse(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in c.get_children():
		if child is Control:
			_ignore_mouse(child)


static func primary(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "PrimaryButton")


## Small and dim, for actions that should not compete with the main one (Sell).
static func quiet(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "QuietButton")


static func danger(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "DangerButton")


## A button whose color carries the risk: green when the odds are good, plain when risky,
## red with a skull when a loss is likely. chance is 0..1. parts (optional) make it a rich_button.
static func risk_button(text: String, chance: float, on_press: Callable, parts: Array = []) -> Button:
	var variation := "PrimaryButton" if chance >= SAFE_CHANCE else ("" if chance >= RISKY_CHANCE else "DangerButton")
	var content: Array = parts if not parts.is_empty() else [text]
	if variation == "DangerButton":
		content = [Tiles.LOST] + content
	var b := rich_button(content, on_press, variation) if not parts.is_empty() or variation == "DangerButton" \
		else button(text, on_press, variation)
	if variation == "":
		b.tooltip_text = "Risky: about %d%% to win." % roundi(chance * 100.0)
	elif variation == "DangerButton":
		b.tooltip_text = "A loss is likely: about %d%% to win." % roundi(chance * 100.0)
	return b


## A toggle button for tabs, filters and choices. Selected ones get gold text and a gold line.
static func toggle(text: String, group: ButtonGroup, on_press: Callable) -> Button:
	var b := button(text, on_press)
	b.toggle_mode = true
	b.button_group = group
	return b


static func tone_color(tone: String) -> Color:
	match tone:
		"good":
			return Tiles.GOOD
		"warn":
			return Tiles.WARN
		"bad":
			return Tiles.BAD
		"gold":
			return Tiles.GOLD
	return Tiles.TEXT


## A small rounded button tinted by tone, for the status strip.
static func chip(text: String, tone: String, on_press: Callable) -> Button:
	var b := button(text, on_press)
	var color := tone_color(tone)
	var normal := box(Color(color, 0.16), 12, 0)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(color, 0.32)
	for state_name in ["normal", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(state_name, normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_pressed_color", color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", SMALL)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## A small round count, for the corner of a tab or a chip. tone "bad" is red and shows "!" when
## something bad waits there, so red is never the only sign.
static func badge(count: int, tone: String = "gold") -> PanelContainer:
	var p := PanelContainer.new()
	var bad := tone == "bad"
	var style := box(Tiles.BAD if bad else Tiles.GOLD, 9, 0)
	style.content_margin_left = 6
	style.content_margin_right = 6
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label("!" if bad else str(count), SMALL, Color.WHITE if bad else Tiles.PANEL)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


## A colored dot, for news lines.
static func dot(color: Color, size: float = 10.0) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(size + 4, size + 4)
	var rect := Panel.new()
	rect.custom_minimum_size = Vector2(size, size)
	rect.add_theme_stylebox_override("panel", box(color, int(size / 2.0)))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rect)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return holder


# --- The visual language (docs/SHOW_DONT_TELL.md) ----------------------------------
# One shape per meaning, used on every screen. Words go into the tooltips.

const ATTRIBUTE_COLORS := {"str": Color8(220, 90, 80), "dex": Color8(110, 200, 110), "int": Color8(110, 150, 240)}
const ATTRIBUTE_NAMES := {"str": "Strength", "dex": "Dexterity", "int": "Intelligence"}
## Difficulty words as 0 to 3 skulls. Easy shows none.
const DANGER_SKULLS := {"Easy": 0, "Fair": 1, "Risky": 2, "Deadly": 3}


## An icon with its meaning on hover. Every icon that carries meaning gets a tip.
static func icon(cell: Vector2i, pixels: int = 20, tip_text: String = "", tint: Color = Color.WHITE) -> TextureRect:
	var r := Tiles.icon_rect(cell, pixels, tint)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tip_text != "":
		tip(r, tip_text)
	else:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## An icon and a short text side by side, the basic unit of the visual language ("[coin] 140").
static func icon_text(cell: Vector2i, text: String, color: Color = Tiles.TEXT, pixels: int = 18, font_size: int = BODY,
		tip_text: String = "", tint: Color = Color.WHITE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(icon(cell, pixels, "", tint))
	var l := label(text, font_size, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	if tip_text != "":
		tip(row, tip_text)
	return row


## A status pill: icon + a few characters. fill >= 0 adds a bar along the bottom (on its way).
## outlined marks something bad, so red never carries the meaning alone.
static func pill(cell: Vector2i, text: String, tone: String, on_press: Callable, fill: float = -1.0, outlined: bool = false,
		tint: Color = Color.WHITE) -> Pill:
	var p := Pill.new()
	p.text = text
	p.icon = Tiles.texture(cell)
	p.focus_mode = Control.FOCUS_NONE
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.pressed.connect(on_press)
	var color := tone_color(tone)
	var normal := box(Color(color, 0.14), 12, 0)
	normal.content_margin_left = 8
	normal.content_margin_right = 10
	normal.content_margin_top = 3
	normal.content_margin_bottom = 7 if fill >= 0.0 else 3
	if outlined:
		normal.border_color = color
		normal.set_border_width_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(color, 0.3)
	for state_name in ["normal", "pressed", "hover_pressed", "focus"]:
		p.add_theme_stylebox_override(state_name, normal)
	p.add_theme_stylebox_override("hover", hover)
	for key in ["font_color", "font_pressed_color", "font_hover_pressed_color"]:
		p.add_theme_color_override(key, color)
	p.add_theme_color_override("font_hover_color", Color.WHITE)
	for key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		p.add_theme_color_override(key, tint)
	p.add_theme_font_size_override("font_size", SMALL)
	p.add_theme_constant_override("icon_max_width", 18)
	p.add_theme_constant_override("h_separation", 5)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.fill = fill
	return p


## Better or worse: a chevron and a number, green up or red down; a dim "=" when nothing changes.
## Percent by default; absolute shows the plain difference ("12"). what names the value for the tooltip.
static func delta(before: float, after: float, absolute: bool = false, font_size: int = SMALL, what: String = "Power") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var diff := after - before
	var shown := diff if absolute or before <= 0.0 else diff / before * 100.0
	var px := maxi(14, font_size)
	if absf(shown) < 0.5:
		row.add_child(label("=", font_size, Tiles.TEXT_DIM))
	else:
		var up := shown > 0.0
		row.add_child(icon(Tiles.BETTER if up else Tiles.WORSE, px, "", Tiles.GOOD if up else Tiles.BAD))
		var text := short(absf(shown)) if absolute else ("%d%%" % roundi(absf(shown)) if before > 0.0 else "new")
		var l := label(text, font_size, Tiles.GOOD if up else Tiles.BAD)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
	row.tooltip_text = "%s: %s > %s" % [what, short(before, 1), short(after, 1)]
	return row


## Pips: filled = done or reached, hollow = left, half = in progress.
## The keep going mark: a loop with an arrowhead.
static func loop(pixels: int = 18, color: Color = Tiles.GOLD) -> Glyph:
	return Glyph.make("loop", Vector2(pixels, pixels), {"color": color})


static func pips(filled: int, total: int, color: Color = Tiles.GOLD, half: int = -1, pip: float = 10.0) -> Glyph:
	return Glyph.make("pips", Vector2(Glyph.pips_width(total, pip), pip + 2.0),
		{"filled": filled, "total": total, "color": color, "half": half, "pip": pip})


## A thin bar: how full, or how far along.
static func bar(fill: float, color: Color = Tiles.GOLD, width: float = 40.0, height: float = 3.0, tick: bool = false) -> Glyph:
	return Glyph.make("bar", Vector2(width, height), {"fill": fill, "color": color, "tick": tick})


## A ring that fills clockwise: time running, as on the maps.
static func ring(fill: float, pixels: int = 24, color: Color = Tiles.GOLD) -> Glyph:
	return Glyph.make("ring", Vector2(pixels, pixels), {"fill": fill, "color": color})


## An item's mods as dots (see Glyph.draw_mods). With an orb, the dots show what it would do: the rings it fills,
## or the mods it would take off or reroll. Nothing for a normal item without an orb.
static func mod_pips(item: Dictionary, orb: Dictionary = {}, pip: float = 9.0) -> Glyph:
	var normal := 0
	var forge := 0
	for mod in item.get("mods", []):
		match str(mod.get("kind", "")):
			"prefix", "suffix", "explicit":
				normal += 1
			"crafted":
				forge += 1
	var rarity: String = item.get("rarity", "Normal")
	var add := 0
	var change := ""
	match str(orb.get("id", "")):
		"transmute":
			rarity = "Magic"
			add = 1
		"augment", "exalt":
			add = 1
		"regal", "essence":
			rarity = "Rare"
			add = 1
		"alchemy":
			rarity = "Rare"
			add = 4
		"chaos", "annul":
			change = "remove"
		"divine":
			change = "reroll"
		"vaal":
			change = "corrupt"
	var room: int = ItemCraft.MAX_MODS.get(rarity, 0)
	var count := maxi(room, normal + forge)
	var g := Glyph.make("mods", Vector2(Glyph.mods_width(count, pip), pip + 6.0), {"normal": normal, "forge": forge, "room": room,
		"add": add, "change": change, "color": Tiles.RARITY_COLORS.get(item.get("rarity", ""), Tiles.TEXT), "pip": pip})
	var words := "%d of %d mods" % [normal + forge, room] if room > 0 else "%d mods" % (normal + forge)
	if forge > 0:
		words += " (%d from the forge, in gold)" % forge
	g.tooltip_text = words
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


## A damage element as its icon (lightning is drawn as a bolt).
static func element_icon(kind: String, pixels: int = 16) -> Control:
	if kind == "lightning":
		var bolt := Glyph.make("bolt", Vector2(pixels, pixels), {"color": Tiles.DAMAGE_COLORS.lightning})
		bolt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return bolt
	var tint := Color.WHITE
	if kind in ["cold", "chaos"]:
		tint = Tiles.DAMAGE_COLORS[kind].lightened(0.25)
	return icon(Tiles.DAMAGE_ICONS.get(kind, Tiles.UNKNOWN), pixels, "", tint)


## Skill gem tags as icons (spell, attack, minion, area, projectile, chain, weapons, elements); the full tag
## line is the tooltip. Tags without an icon are only in the tooltip.
static func tag_icons(tags: Array, pixels: int = 16) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var shown := {}
	for tag in tags:
		var t := str(tag)
		var element := str(SkillRules.ELEMENT_TAGS.get(t, ""))
		var cell: Vector2i = Tiles.TAG_ICONS.get(t, Vector2i(-1, -1))
		if element != "":
			row.add_child(element_icon(element, pixels))
		elif cell.x >= 0 and not shown.has(cell):
			shown[cell] = true
			row.add_child(icon(cell, pixels))
	tip(row, ", ".join(PackedStringArray(tags.map(func(t: Variant) -> String: return str(t)))))
	return row


## An empty gem socket: a gold ring.
static func socket(pixels: int = 28, color: Color = Tiles.GOLD) -> Glyph:
	var g := Glyph.make("socket", Vector2(pixels, pixels), {"color": color})
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


## A price gauge with its marker: value, low and high as 0..1 (see Glyph.draw_gauge).
static func gauge(value: float, low: float, high: float, width: float = 70.0) -> Glyph:
	var g := Glyph.make("gauge", Vector2(width, 14.0), {"value": value, "low": low, "high": high})
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


## A gold outline on a button: the good deal, the picked one.
static func outline(b: Button, color: Color = Tiles.GOLD) -> Button:
	for state_name in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := box(Tiles.BUTTON if state_name == "normal" else Tiles.BUTTON_HOVER, 6, 0)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		style.border_color = color
		style.set_border_width_all(2)
		b.add_theme_stylebox_override(state_name, style)
	return b


## The walls against raiders with this hold chance: whole, cracked or split.
static func shield(hold: float, pixels: int = 24) -> Glyph:
	var verdict := RaidRules.verdict(hold)
	var g := Glyph.make("shield", Vector2(pixels, pixels), {"state": verdict[2]})
	g.tooltip_text = "The walls: %s (they hold in %d%% of fights)" % [str(verdict[0]).to_lower(), roundi(hold * 100.0)]
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	return g


## A gem drawn in its attribute color. Takes a gem item or a learned skill ({name, tags, level}).
static func gem(gem_item: Dictionary, pixels: int = 28, broken: bool = false) -> Glyph:
	var info := SkillRules.gem_info(gem_item) if gem_item.has("item_class") else gem_item
	var g := Glyph.make("gem", Vector2(pixels, pixels), {"color": SkillRules.gem_color(gem_item),
		"level": int(info.get("level", 0)), "small": str(info.get("kind", "")).contains("support"), "broken": broken})
	return g


## An item's icon: gems are drawn, everything else comes from the sheet.
static func item_icon(item: Dictionary, pixels: int = 28) -> Control:
	if not SkillRules.gem_info(item).is_empty():
		return gem(item, pixels)
	var r := Tiles.icon_rect(Tiles.item_icon(item), pixels)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Power: a gold number in a gold frame. The word "power" lives in the tooltip.
static func power(value: float, font_size: int = BODY) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Tiles.GOLD, 0.08)
	style.border_color = Tiles.GOLD
	style.set_border_width_all(2 if font_size >= LARGE else 1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", style)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var l := label(short(value), font_size, Tiles.GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	tip(p, TIPS.power)
	return p


## An attribute as a chip: "Str 24" with a red, green or blue stripe (never the text color, so it does not
## clash with good and bad). trained = gold frame and an up chevron. missing = a requirement not met.
static func attribute_chip(key: String, value: int, trained: bool = false, missing: bool = false,
		on_press: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = "%s %d" % [key.capitalize(), value]
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", SMALL)
	var style := box(Color(Tiles.BAD, 0.2) if missing else Tiles.PANEL_LIGHT, 4, 0)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 4
	style.border_color = ATTRIBUTE_COLORS[key]
	style.border_width_bottom = 3
	if trained:
		style.border_width_left = 1
		style.border_width_right = 1
		style.border_width_top = 1
		style.border_color = Tiles.GOLD
		b.icon = Tiles.texture(Tiles.BETTER)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_theme_constant_override("icon_max_width", 12)
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			b.add_theme_color_override(k, Tiles.GOLD)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Tiles.BUTTON_HOVER
	for state_name in ["normal", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state_name, style)
	b.add_theme_stylebox_override("hover", hover if on_press.is_valid() else style)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, Tiles.BAD if missing else Tiles.TEXT)
	if on_press.is_valid():
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(on_press)
	b.tooltip_text = ATTRIBUTE_NAMES[key] + (": not enough" if missing else "")
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## How dangerous a place looks: 0 to 3 skulls, toned. Easy shows nothing. The word is in the tooltip.
static func danger_skulls(word: String, pixels: int = 18) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var tones := {"Fair": Tiles.TEXT, "Risky": Tiles.WARN, "Deadly": Tiles.BAD}
	for i in int(DANGER_SKULLS.get(word, 0)):
		row.add_child(icon(Tiles.DANGER, pixels, "", tones.get(word, Tiles.TEXT)))
	tip(row, "%s. %s" % [word, TIPS.difficulty])
	return row


## A cost: the resource icon and the amount, red with a have/need bar under it when you are short.
static func cost_chip(key: String, need: int) -> VBoxContainer:
	var state: Dictionary = hold().state
	var have := float(state.gold) if key == "gold" else float(state.resources.get(key, 0))
	var enough := have >= need
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.add_child(icon_text(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), short(need), Tiles.TEXT if enough else Tiles.BAD, 18, BODY))
	if not enough:
		var b := bar(have / maxf(need, 1.0), Tiles.BAD, 30.0, 3.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(b)
	tip(col, "%s: %s needed, you have %s." % [key.capitalize(), short(need), short(have)] if not enough else "%s %s" % [short(need), key])
	return col


## A whole price as cost chips: {"gold": 300, "timber": 80}.
static func cost_row(price: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for key in price:
		if int(price[key]) > 0:
			row.add_child(cost_chip(key, int(price[key])))
	return row


## A fighter's face with the level and the badge that matters now (perk, away, wounded, in bed).
## tip_text is what the face says on hover (screens pass the status line).
static func portrait(f: Dictionary, pixels: int = 40, recruit: bool = false, tip_text: String = "") -> Portrait:
	return Portrait.new().setup(f, pixels, recruit, tip_text)


## Portrait and first name, for warbands, reports and raids.
static func token(f: Dictionary, pixels: int = 40) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.add_child(portrait(f, pixels))
	var l := label(str(f.get("name", "")).split(" ")[0], SMALL)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	return col


## A dashed slot where something will appear. content (optional) sits inside.
static func ghost(min_size: Vector2, content: Control = null, color: Color = Tiles.GOLD) -> PanelContainer:
	var p := PanelContainer.new()
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", empty)
	p.custom_minimum_size = min_size
	p.add_child(Glyph.make("ghost", Vector2.ZERO, {"color": Color(color, 0.8)}))
	if content != null:
		p.add_child(content)
	return p


## What a choice gives and gets, for modals: [[cell, text], ...] -> [[cell, text], ...].
static func trade_row(give: Array, get_back: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for part in give:
		row.add_child(icon_text(part[0], part[1], Tiles.TEXT, 24, LARGE))
	var arrow := label(">", LARGE, Tiles.TEXT_DIM)
	row.add_child(arrow)
	for part in get_back:
		row.add_child(icon_text(part[0], part[1], Tiles.GOOD if str(part[1]).begins_with("+") else Tiles.TEXT, 24, LARGE))
	return row


## Which news wins the bar when several arrive together (a burst of Ctrl+B): the most important one shows.
const NEWS_PRIORITY := {
	"raid": 6, "bad": 5, "loss": 5, "win": 4, "level": 3, "keep": 3, "upgrade": 3, "built": 2, "raid_safe": 2,
	"healed": 1, "scouts": 1, "item": 1, "info": 0,
}
## News this close together (game seconds) counts as one burst.
const BURST_SECONDS := 60.0


## The news the bar shows: of the unseen news in the latest burst, the most important one; else the newest.
static func headline(news: Array, seen_id: int) -> Dictionary:
	if news.is_empty():
		return {}
	var best: Dictionary = news[0]
	var newest_at := float(news[0].at)
	for entry in news:
		if float(entry.at) < newest_at - BURST_SECONDS:
			break
		if int(entry.id) <= seen_id:
			continue
		if int(NEWS_PRIORITY.get(entry.kind, 0)) > int(NEWS_PRIORITY.get(best.kind, 0)):
			best = entry
	return best


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


# --- Feedback ----------------------------------------------------------------
# Small and short on purpose: the game sits next to PoE2, so nothing shakes or flashes hard.

## A quick swell that settles back. Uses the offset transform, which containers leave alone.
static func pop(c: Control, amount: float = 1.25, seconds: float = 0.3) -> void:
	if not c.is_inside_tree():
		return
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.offset_transform_scale = Vector2(amount, amount)
	var tween := c.create_tween()
	tween.tween_property(c, "offset_transform_scale", Vector2.ONE, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Brightens a control for a moment, then fades back.
static func flash(c: CanvasItem, seconds: float = 0.9) -> void:
	if not c.is_inside_tree():
		return
	c.modulate = Color(1.5, 1.4, 1.1)
	var tween := c.create_tween()
	tween.tween_property(c, "modulate", Color.WHITE, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Three soft breaths to point at the next step, then it stays a little brighter. No endless loop, so
## nothing redraws while PoE2 needs the frames. Returns the tween so it can be stopped.
static func pulse(c: CanvasItem) -> Tween:
	var tween := c.create_tween().set_loops(3)
	tween.tween_property(c, "modulate", Color(1.35, 1.25, 0.9), 0.7).set_trans(Tween.TRANS_SINE)
	tween.tween_property(c, "modulate", Color(1.12, 1.08, 0.97), 0.7).set_trans(Tween.TRANS_SINE)
	return tween


# --- Numbers -----------------------------------------------------------------

## 1234 -> "1,234", 25300 -> "25.3k", 1200000 -> "1.2M"
static func short(value: float, decimals: int = 0) -> String:
	if value < 0.0:
		return "-" + short(-value, decimals)
	if value >= 1_000_000.0:
		return "%.1fM" % (value / 1_000_000.0)
	if value >= 10_000.0:
		return "%.1fk" % (value / 1000.0)
	if decimals > 0 and value < 100.0:
		return ("%." + str(decimals) + "f") % value
	var whole := str(int(value))
	var out := ""
	while whole.length() > 3:
		out = "," + whole.right(3) + out
		whole = whole.left(whole.length() - 3)
	return whole + out


## 45 -> "45s", 754 -> "13m", 3900 -> "1h 05m"
static func duration(seconds: float) -> String:
	var s := maxi(0, int(ceil(seconds)))
	if s < 60:
		return "%ds" % s
	if s < 3600:
		return "%dm" % ceili(s / 60.0)
	return "%dh %02dm" % [s / 3600, (s % 3600) / 60]


static func percent_change(before: float, after: float) -> String:
	if before <= 0.0:
		return "new"
	var change := (after - before) / before * 100.0
	return "%+d%%" % roundi(change)


static func plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]


## Full tooltip text for an item, PoE style, with mods we don't use yet marked.
static func item_tooltip(item: Dictionary) -> String:
	var lines := PackedStringArray()
	lines.append(item.get("name", "?"))
	if item.get("base_type", "") != item.get("name", ""):
		lines.append(item.base_type)
	var sub := "%s, %s" % [item.get("rarity", ""), item.get("item_class", "")]
	if item.get("item_level", 0) > 0:
		sub += ", item level %d" % item.item_level
	lines.append(sub)
	var req := CompanyRules.requirements(item)
	var req_parts := PackedStringArray()
	for key in ["str", "dex", "int"]:
		if req[key] > 0:
			req_parts.append("%d %s" % [req[key], key.capitalize()])
	if not req_parts.is_empty():
		lines.append("Needs " + ", ".join(req_parts))
	var props: Dictionary = item.get("properties", {})
	if not props.is_empty():
		lines.append("")
		for key in props:
			lines.append("%s: %s" % [key, props[key]])
	var stats := FighterStats.item_stats(item)
	var unknown: Array = stats.unknown
	if not item.get("mods", []).is_empty():
		lines.append("")
		for mod in item.mods:
			var text := str(mod.text).replace("\n", " ")
			if text in unknown:
				text += "   (no effect yet)"
			lines.append(text)
	if stats.flask.get("life", 0.0) > 0.0:
		lines.append("")
		lines.append("Heals %d life during a fight" % stats.flask.life)
	if item.has("by"):
		lines.append("")
		lines.append("Found by %s" % item.by)
	return "\n".join(lines)


# --- Theme -------------------------------------------------------------------

## One Theme for the whole game, set on the window, so sizes and colors change in one place.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = BODY
	t.set_color("font_color", "Label", Tiles.TEXT)

	_button_type(t, "Button", Tiles.BUTTON, Tiles.BUTTON_HOVER, Tiles.TEXT)
	_button_type(t, "PrimaryButton", Tiles.PRIMARY, Tiles.PRIMARY_HOVER, Color.WHITE)
	_button_type(t, "QuietButton", Color(Tiles.BUTTON, 0.45), Tiles.BUTTON, Tiles.TEXT_DIM)
	t.set_font_size("font_size", "QuietButton", SMALL)
	_button_type(t, "DangerButton", Color(Tiles.BUTTON, 0.6), Color8(120, 60, 66), Tiles.BAD)

	t.set_stylebox("panel", "PanelContainer", box(Tiles.PANEL, 6, 12))
	var tooltip := box(Tiles.PANEL, 6, 10)
	tooltip.border_color = Tiles.BUTTON_HOVER
	tooltip.set_border_width_all(1)
	t.set_stylebox("panel", "TooltipPanel", tooltip)
	t.set_color("font_color", "TooltipLabel", Tiles.TEXT)
	t.set_font_size("font_size", "TooltipLabel", 15)

	t.set_stylebox("background", "ProgressBar", box(Tiles.PANEL_LIGHT, 3))
	t.set_stylebox("fill", "ProgressBar", box(Tiles.GOOD.darkened(0.3), 3))

	for bar in ["VScrollBar", "HScrollBar"]:
		var track := box(Color(0, 0, 0, 0.18), 4, 3)
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("grabber", bar, box(Tiles.BUTTON, 4, 3))
		t.set_stylebox("grabber_highlight", bar, box(Tiles.BUTTON_HOVER, 4, 3))
		t.set_stylebox("grabber_pressed", bar, box(Tiles.BUTTON_HOVER, 4, 3))

	var slider := box(Tiles.BUTTON, 3, 0)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", box(Tiles.GOLD.darkened(0.3), 3, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(Tiles.GOLD.darkened(0.15), 3, 3))

	# Check boxes would otherwise pick up the button boxes; they only need the tick.
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var empty := StyleBoxEmpty.new()
		empty.set_content_margin_all(4)
		t.set_stylebox(state_name, "CheckBox", empty)
	t.set_color("font_color", "CheckBox", Tiles.TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	_theme = t
	return t


static func _button_type(t: Theme, type_name: String, normal_color: Color, hover_color: Color, text: Color) -> void:
	if type_name != "Button":
		t.set_type_variation(type_name, "Button")
	var normal := box(normal_color, 6, 0)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = hover_color
	# Selected toggles (tabs, filters): dark with a gold line underneath.
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Tiles.BUTTON_SELECTED
	selected.border_color = Tiles.GOLD
	selected.border_width_bottom = 3
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(normal_color, normal_color.a * 0.45)
	t.set_stylebox("normal", type_name, normal)
	t.set_stylebox("hover", type_name, hover)
	t.set_stylebox("pressed", type_name, selected)
	t.set_stylebox("hover_pressed", type_name, selected)
	t.set_stylebox("disabled", type_name, disabled)
	t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
	t.set_color("font_color", type_name, text)
	t.set_color("font_hover_color", type_name, Color.WHITE)
	t.set_color("font_pressed_color", type_name, Tiles.GOLD)
	t.set_color("font_hover_pressed_color", type_name, Tiles.GOLD)
	t.set_color("font_disabled_color", type_name, Color(Tiles.TEXT_DIM, 0.6))
