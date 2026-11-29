class_name TopBar
extends PanelContainer
## The strip across the top: resources, morale, the tabs, the hotkey status.

signal tab_selected(tab: String)

const TABS := ["Company", "War Table", "Tavern", "Stronghold"]
const RESOURCE_ORDER := ["provisions", "timber", "stone", "iron"]

var _gold: Label
var _resources := {}
var _morale: Label
var _speed: Label
var _helper: Label
var _tab_buttons := {}


func _ready() -> void:
	custom_minimum_size = Vector2(0, 52)
	add_theme_stylebox_override("panel", UiKit.box(Tiles.PANEL, 0, 0))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	row.add_child(Tiles.icon_rect(Tiles.COIN, 26))
	_gold = UiKit.label("0", 22, Tiles.GOLD)
	_gold.custom_minimum_size = Vector2(70, 0)
	_gold.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_gold)
	for key in RESOURCE_ORDER:
		var icon := Tiles.icon_rect(Tiles.RESOURCE_ICONS[key], 20)
		icon.tooltip_text = key.capitalize()
		row.add_child(icon)
		var amount := UiKit.label("0", 15)
		amount.custom_minimum_size = Vector2(34, 0)
		amount.tooltip_text = key.capitalize()
		amount.mouse_filter = MOUSE_FILTER_PASS
		row.add_child(amount)
		_resources[key] = amount
	_morale = UiKit.label("Unpaid wages!", 14, Tiles.BAD)
	_morale.tooltip_text = "Fighters fight worse until they are paid. After a long time someone deserts."
	_morale.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_morale)

	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)

	var group := ButtonGroup.new()
	for tab in TABS:
		var b := Button.new()
		b.text = tab
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 36)
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void: tab_selected.emit(tab))
		row.add_child(b)
		_tab_buttons[tab] = b
	_tab_buttons[TABS[0]].button_pressed = true

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer2)

	_speed = UiKit.label("", 14, Tiles.WARN)
	_speed.tooltip_text = "Test speed. Press F8 to change."
	_speed.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_speed)
	_helper = UiKit.label("", 13, Tiles.TEXT_DIM)
	_helper.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_helper)
	var paste := UiKit.button("Paste item", _on_paste)
	paste.tooltip_text = "Ctrl+C an item in PoE2, then click here. Same as the hotkey."
	paste.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(paste)

	Stronghold.changed.connect(_refresh)
	ItemBridge.status_changed.connect(_refresh_helper)
	_refresh()
	_refresh_helper()


## Gold moves every frame with income and wages; the rest only on changes.
func _process(_delta: float) -> void:
	_gold.text = UiKit.short(Stronghold.state.gold)
	_morale.visible = Stronghold.low_morale()
	_speed.text = "x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else ""


func select(tab: String) -> void:
	if _tab_buttons.has(tab):
		_tab_buttons[tab].button_pressed = true
	tab_selected.emit(tab)


func set_tab_badge(tab: String, count: int) -> void:
	if _tab_buttons.has(tab):
		_tab_buttons[tab].text = tab if count <= 0 else "%s (%d)" % [tab, count]


func _refresh() -> void:
	for key in RESOURCE_ORDER:
		_resources[key].text = UiKit.short(Stronghold.state.resources.get(key, 0))
	var income := StrongholdRules.gold_per_minute(Stronghold.state) * 60.0
	_gold.tooltip_text = "Gold\nIncome %d per hour, wages %d per hour" % [income, Stronghold.wages_per_hour()]
	var unread: int = Stronghold.state.reports.filter(func(r: Dictionary) -> bool: return not r.read).size()
	set_tab_badge("War Table", unread)


func _refresh_helper() -> void:
	if not ItemBridge.last_error.is_empty():
		_helper.text = "Hotkey off"
		_helper.tooltip_text = ItemBridge.last_error
	elif not ItemBridge.helper_running:
		_helper.text = "Hotkey starting"
		_helper.tooltip_text = ""
	else:
		_helper.text = "%s %s" % [ItemBridge.hotkey, "ready" if ItemBridge.poe_focused else "on"]
		_helper.tooltip_text = "Hover an item in PoE2 and press %s." % ItemBridge.hotkey


func _on_paste() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		Stronghold.notice.emit("The clipboard does not hold a PoE item.")
