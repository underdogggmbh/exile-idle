extends Control
## Milestone 1 test screen: every item you send from PoE2 shows up here with its building and value.
## The stronghold replaces this screen later.

const RARITY_COLORS := {
	"Normal": "c8c8c8",
	"Magic": "8888ff",
	"Rare": "ffff77",
	"Unique": "af6025",
	"Gem": "1ba29b",
	"Currency": "aa9e82",
}
const MAX_ENTRIES := 60
const MAX_MOD_LINES := 6

var _status: Label
var _flash: Label
var _totals: Label
var _list: VBoxContainer
var _items_by_building := {}
var _total_value := 0
var _flash_until := 0.0


func _ready() -> void:
	_build_ui()
	ItemBridge.item_received.connect(_on_item_received)
	ItemBridge.item_missed.connect(func() -> void: _show_flash("Nothing copied. Hover an item in PoE2, then press %s." % ItemBridge.hotkey))
	ItemBridge.status_changed.connect(_refresh_status)
	_refresh_status()
	_refresh_totals()


func _process(_delta: float) -> void:
	if _flash.visible and Time.get_ticks_msec() / 1000.0 > _flash_until:
		_flash.visible = false


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("16131a")
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := Label.new()
	title.text = "Exile Idle: item arrivals"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("a0a0a0"))
	column.add_child(_status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)

	var paste := Button.new()
	paste.text = "Paste item from clipboard"
	paste.tooltip_text = "For testing without the hotkey: Ctrl+C an item in PoE2, then click here."
	paste.pressed.connect(_on_paste_pressed)
	row.add_child(paste)

	_flash = Label.new()
	_flash.add_theme_color_override("font_color", Color("ff9966"))
	_flash.visible = false
	row.add_child(_flash)

	_totals = Label.new()
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(_totals)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)


func _on_item_received(item: Dictionary) -> void:
	print("Item arrived: %s (%s) -> %s, value %d" % [item.name, item.rarity, item.building, item.value])
	_items_by_building[item.building] = _items_by_building.get(item.building, 0) + 1
	_total_value += item.value
	_refresh_totals()
	_add_entry(item)


func _on_paste_pressed() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		_show_flash("The clipboard does not hold a PoE item.")


func _add_entry(item: Dictionary) -> void:
	var panel := PanelContainer.new()
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.text = _describe(item)
	panel.add_child(label)
	_list.add_child(panel)
	_list.move_child(panel, 0)
	while _list.get_child_count() > MAX_ENTRIES:
		var oldest := _list.get_child(_list.get_child_count() - 1)
		_list.remove_child(oldest)
		oldest.queue_free()


func _describe(item: Dictionary) -> String:
	var color: String = RARITY_COLORS.get(item.rarity, "ffffff")
	var text := "[color=#%s][b]%s[/b][/color]" % [color, _escape(item.name)]
	if item.base_type != item.name:
		text += "  [color=#888888]%s[/color]" % _escape(item.base_type)
	text += "\n[color=#cccccc]%s  |  %s  |  value %d[/color]" % [
		ItemRules.BUILDINGS.get(item.building, item.building), _details(item), item.value]
	var shown := 0
	for mod in item.mods:
		if shown >= MAX_MOD_LINES:
			text += "\n[color=#666666]...[/color]"
			break
		var tier := " (T%d)" % mod.tier if mod.tier > 0 else ""
		text += "\n[color=#7d7aa0]%s%s[/color]" % [_escape(mod.text.replace("\n", " ")), tier]
		shown += 1
	return text


func _details(item: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append(item.item_class)
	if item.item_level > 0:
		parts.append("ilvl %d" % item.item_level)
	if item.tier > 0:
		parts.append("tier %d" % item.tier)
	if item.max_stack > 1:
		parts.append("stack %d" % item.stack_size)
	if item.roll_quality >= 0.0:
		parts.append("rolls %d%%" % roundi(item.roll_quality * 100.0))
	return ", ".join(parts)


func _refresh_status() -> void:
	if not ItemBridge.last_error.is_empty():
		_status.text = "Hotkey helper: " + ItemBridge.last_error
	elif not ItemBridge.helper_running:
		_status.text = "Starting the hotkey helper..."
	elif ItemBridge.poe_focused:
		_status.text = "Ready. Hover an item in PoE2 and press %s." % ItemBridge.hotkey
	else:
		_status.text = "Helper running. %s works while PoE2 is the active window." % ItemBridge.hotkey


func _refresh_totals() -> void:
	if _items_by_building.is_empty():
		_totals.text = "No items yet."
		return
	var parts := PackedStringArray()
	for building in ItemRules.BUILDINGS:
		if _items_by_building.has(building):
			parts.append("%s %d" % [ItemRules.BUILDINGS[building], _items_by_building[building]])
	_totals.text = "Total value %d    %s" % [_total_value, "    ".join(parts)]


func _show_flash(message: String) -> void:
	_flash.text = message
	_flash.visible = true
	_flash_until = Time.get_ticks_msec() / 1000.0 + 4.0


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
