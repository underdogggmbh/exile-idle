class_name UiKit
extends RefCounted
## Small helpers shared by all screens: labels, panels, number formatting, item tooltips.


static func label(text: String, font_size: int = 16, color: Color = Tiles.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func heading(text: String) -> Label:
	return label(text.to_upper(), 13, Tiles.TEXT_DIM)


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


static func button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## 1234 -> "1,234", 25300 -> "25.3k", 1200000 -> "1.2M"
static func short(value: float, decimals: int = 0) -> String:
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


## 45 -> "45s", 754 -> "12m", 3900 -> "1h 05m"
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
