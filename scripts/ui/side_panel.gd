class_name SidePanel
extends PanelContainer
## Right side of the screen: gold and income, the stage, recent arrivals, and the selected building.

const RARITY_COLORS := {
	"Normal": Color8(200, 200, 200),
	"Magic": Color8(136, 136, 255),
	"Rare": Color8(255, 255, 119),
	"Unique": Color8(220, 130, 60),
	"Gem": Color8(27, 162, 155),
	"Currency": Color8(190, 175, 140),
}
const FEED_ROWS := 5
const NOTICE_SECONDS := 5.0

var selected := ""

var _gold: Label
var _income: Label
var _army: Label
var _stage: Label
var _stage_bar: ProgressBar
var _notice: Label
var _feed: VBoxContainer
var _detail_icon: TextureRect
var _detail_title: Label
var _detail_effect: Label
var _detail_takes: Label
var _upgrade: Button
var _items: VBoxContainer
var _helper: Label
var _notice_until := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(560, 720)
	add_theme_stylebox_override("panel", _box(Tiles.PANEL, 0))
	_build()
	Stronghold.changed.connect(_refresh)
	Stronghold.notice.connect(show_notice)
	ItemBridge.status_changed.connect(_refresh_helper)
	ItemBridge.item_missed.connect(func() -> void: show_notice("Nothing copied. Hover an item in PoE2, then press %s." % ItemBridge.hotkey))
	_refresh()
	_refresh_helper()


func _process(_delta: float) -> void:
	var state := Stronghold.state
	_gold.text = _short(state.gold)
	if selected != "":
		_upgrade.disabled = not StrongholdRules.can_upgrade(state, selected)
	if _notice.visible and Time.get_ticks_msec() / 1000.0 > _notice_until:
		_notice.visible = false


func select(id: String) -> void:
	selected = id
	_refresh_detail()


func show_notice(text: String) -> void:
	_notice.text = text
	_notice.visible = true
	_notice_until = Time.get_ticks_msec() / 1000.0 + NOTICE_SECONDS


# --- Layout ---------------------------------------------------------------------

func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	# Gold, income, army
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	column.add_child(top)
	top.add_child(Tiles.icon_rect(Tiles.COIN, 40))
	_gold = _label("0", 36, Tiles.GOLD)
	top.add_child(_gold)
	_income = _label("", 16, Tiles.TEXT_DIM)
	_income.size_flags_horizontal = SIZE_EXPAND_FILL
	_income.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_income)
	top.add_child(Tiles.icon_rect(Tiles.SWORD, 28))
	_army = _label("0", 20)
	_army.tooltip_text = "Army strength: attack plus defense. It matters for the siege finale."
	_army.mouse_filter = MOUSE_FILTER_PASS
	top.add_child(_army)

	# Stage
	var stage_row := HBoxContainer.new()
	column.add_child(stage_row)
	_stage = _label("", 16)
	_stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage_row.add_child(_stage)
	_stage_bar = ProgressBar.new()
	_stage_bar.custom_minimum_size = Vector2(200, 14)
	_stage_bar.show_percentage = false
	_stage_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_stage_bar.add_theme_stylebox_override("background", _box(Tiles.PANEL_LIGHT, 3))
	_stage_bar.add_theme_stylebox_override("fill", _box(Tiles.GOLD.darkened(0.25), 3))
	stage_row.add_child(_stage_bar)

	_notice = _label("", 16, Tiles.GOLD)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD
	_notice.visible = false
	column.add_child(_notice)

	column.add_child(_heading("Arrivals"))
	_feed = VBoxContainer.new()
	_feed.add_theme_constant_override("separation", 4)
	_feed.custom_minimum_size = Vector2(0, FEED_ROWS * 34)
	column.add_child(_feed)

	# Selected building
	var detail := PanelContainer.new()
	detail.add_theme_stylebox_override("panel", _box(Tiles.PANEL_LIGHT, 6, 12))
	detail.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(detail)
	var detail_column := VBoxContainer.new()
	detail_column.add_theme_constant_override("separation", 6)
	detail.add_child(detail_column)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	detail_column.add_child(title_row)
	_detail_icon = Tiles.icon_rect(Tiles.UNKNOWN, 32)
	title_row.add_child(_detail_icon)
	_detail_title = _label("", 22)
	_detail_title.size_flags_horizontal = SIZE_EXPAND_FILL
	title_row.add_child(_detail_title)
	_upgrade = Button.new()
	_upgrade.focus_mode = FOCUS_NONE
	_upgrade.pressed.connect(func() -> void: Stronghold.upgrade(selected))
	title_row.add_child(_upgrade)

	_detail_effect = _label("", 16)
	detail_column.add_child(_detail_effect)
	_detail_takes = _label("", 14, Tiles.TEXT_DIM)
	detail_column.add_child(_detail_takes)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_column.add_child(scroll)
	_items = VBoxContainer.new()
	_items.size_flags_horizontal = SIZE_EXPAND_FILL
	_items.add_theme_constant_override("separation", 2)
	scroll.add_child(_items)

	# Hotkey helper status and a manual paste for testing
	var footer := HBoxContainer.new()
	column.add_child(footer)
	_helper = _label("", 13, Tiles.TEXT_DIM)
	_helper.size_flags_horizontal = SIZE_EXPAND_FILL
	_helper.clip_text = true
	footer.add_child(_helper)
	var paste := Button.new()
	paste.text = "Paste item"
	paste.focus_mode = FOCUS_NONE
	paste.tooltip_text = "Ctrl+C an item in PoE2, then click here. Same as the hotkey."
	paste.pressed.connect(_on_paste)
	footer.add_child(paste)


# --- Refresh ------------------------------------------------------------------

func _refresh() -> void:
	var state := Stronghold.state
	_income.text = "+%s / min" % _short(StrongholdRules.gold_per_minute(state), 1)
	_army.text = _short(StrongholdRules.attack(state) + StrongholdRules.defense(state))

	var stage := StrongholdRules.stage_index(state)
	var levels := StrongholdRules.total_levels(state)
	var stages := StrongholdRules.STAGES
	if stage + 1 < stages.size():
		var low: int = stages[stage].levels
		var high: int = stages[stage + 1].levels
		_stage.text = "%s    next: %s at %d levels" % [stages[stage].name, stages[stage + 1].name, high]
		_stage_bar.max_value = high - low
		_stage_bar.value = levels - low
	else:
		_stage.text = "%s    the stronghold is complete" % stages[stage].name
		_stage_bar.max_value = 1
		_stage_bar.value = 1
	_refresh_feed()
	_refresh_detail()


func _refresh_feed() -> void:
	for child in _feed.get_children():
		child.queue_free()
	var recent: Array = Stronghold.state.recent
	if recent.is_empty():
		_feed.add_child(_label("Nothing yet. Hover an item in PoE2 and press %s." % ItemBridge.hotkey, 15, Tiles.TEXT_DIM))
		return
	for i in mini(recent.size(), FEED_ROWS):
		_feed.add_child(_feed_row(recent[i]))


func _feed_row(event: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(Tiles.icon_rect(StrongholdRules.BUILDINGS[event.building].icon, 24))
	var name_label := _label(event.name, 16, RARITY_COLORS.get(event.rarity, Tiles.TEXT))
	name_label.clip_text = true
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(name_label)
	var where := StrongholdRules.building_name(event.building)
	if event.get("unlocked", false):
		where += " (new!)"
	row.add_child(_label("%s, %s" % [where, event.by], 13, Tiles.TEXT_DIM))
	row.add_child(_label("+%d" % event.gold, 16, Tiles.GOLD))
	return row


func _refresh_detail() -> void:
	for child in _items.get_children():
		child.queue_free()
	var state := Stronghold.state
	if selected == "":
		_detail_icon.texture = Tiles.texture(Tiles.UNKNOWN)
		_detail_title.text = "Pick a building"
		_detail_effect.text = "Click a building on the map to see what it holds."
		_detail_takes.text = ""
		_upgrade.visible = false
		return

	var info: Dictionary = StrongholdRules.BUILDINGS[selected]
	var level := StrongholdRules.level(state, selected)
	_detail_icon.texture = Tiles.texture(info.icon)
	_detail_title.text = info.name + ("  Lv %d" % level if level > 0 else "  (not built)")
	_detail_effect.text = StrongholdRules.effect_text(state, selected)
	_detail_takes.text = "Takes: " + info.takes
	_upgrade.visible = level > 0
	if level >= StrongholdRules.MAX_LEVEL:
		_upgrade.text = "Max level"
	else:
		_upgrade.text = "Upgrade  %s gold" % _short(StrongholdRules.upgrade_cost(state, selected))

	var ids: Array = state.buildings[selected].items
	if ids.is_empty() and level > 0 and selected != "market":
		_items.add_child(_label("Empty. Items you send land here.", 14, Tiles.TEXT_DIM))
	for i in range(ids.size() - 1, -1, -1):
		_items.add_child(_item_row(state.items[ids[i]]))


func _item_row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_label := _label(item.name, 15, RARITY_COLORS.get(item.rarity, Tiles.TEXT))
	name_label.clip_text = true
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.mouse_filter = MOUSE_FILTER_PASS
	var tooltip := "%s\nItem level %d, value %d\nSent by %s" % [item.base, item.item_level, item.value, item.by]
	if not item.mods.is_empty():
		tooltip += "\n\n" + "\n".join(item.mods)
	name_label.tooltip_text = tooltip
	row.add_child(name_label)
	row.add_child(_label("value %d" % item.value, 13, Tiles.TEXT_DIM))
	var sell := Button.new()
	sell.text = "Sell +%d" % StrongholdRules.sell_price(item)
	sell.focus_mode = FOCUS_NONE
	sell.tooltip_text = "Sell for gold. The building loses this item's power."
	sell.pressed.connect(func() -> void: Stronghold.sell(item.id))
	row.add_child(sell)
	return row


func _refresh_helper() -> void:
	if not ItemBridge.last_error.is_empty():
		_helper.text = "Hotkey: " + ItemBridge.last_error
	elif not ItemBridge.helper_running:
		_helper.text = "Hotkey helper starting..."
	elif ItemBridge.poe_focused:
		_helper.text = "%s ready in PoE2." % ItemBridge.hotkey
	else:
		_helper.text = "%s works while PoE2 is the active window." % ItemBridge.hotkey


func _on_paste() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		show_notice("The clipboard does not hold a PoE item.")


# --- Helpers ------------------------------------------------------------------

func _label(text: String, font_size: int = 16, color: Color = Tiles.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _heading(text: String) -> Label:
	var label := _label(text.to_upper(), 13, Tiles.TEXT_DIM)
	return label


func _box(color: Color, radius: int, padding: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box


## 1234 -> "1,234", 25300 -> "25.3k", 1200000 -> "1.2M"
static func _short(value: float, decimals: int = 0) -> String:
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
