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


static func primary(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "PrimaryButton")


## Small and dim, for actions that should not compete with the main one (Sell).
static func quiet(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "QuietButton")


static func danger(text: String, on_press: Callable) -> Button:
	return button(text, on_press, "DangerButton")


## A button whose color carries the risk: green when the odds are good, plain when risky,
## red when a loss is likely. chance is 0..1.
static func risk_button(text: String, chance: float, on_press: Callable) -> Button:
	if chance >= SAFE_CHANCE:
		return primary(text, on_press)
	if chance >= RISKY_CHANCE:
		var b := button(text, on_press)
		b.tooltip_text = "Risky: about %d%% to win." % roundi(chance * 100.0)
		return b
	var d := danger(text, on_press)
	d.tooltip_text = "A loss is likely: about %d%% to win." % roundi(chance * 100.0)
	return d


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


## A small round count, for the corner of a tab.
static func badge(count: int) -> PanelContainer:
	var p := PanelContainer.new()
	var style := box(Tiles.GOLD, 9, 0)
	style.content_margin_left = 6
	style.content_margin_right = 6
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(str(count), SMALL, Tiles.PANEL)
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
