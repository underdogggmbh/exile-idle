class_name TopBar
extends PanelContainer
## The strip across the top: gold, the company, tabs, the latest news, and the hotkey status.

signal tab_selected(tab: String)

const TABS := ["Company", "Stronghold"]
const NOTICE_SECONDS := 7.0

var _gold: Label
var _income: Label
var _company: Label
var _notice: Label
var _helper: Label
var _tab_buttons := {}
var _notice_until := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(0, 56)
	add_theme_stylebox_override("panel", UiKit.box(Tiles.PANEL, 0, 0))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	row.add_child(Tiles.icon_rect(Tiles.COIN, 30))
	_gold = UiKit.label("0", 26, Tiles.GOLD)
	row.add_child(_gold)
	_income = UiKit.label("", 13, Tiles.TEXT_DIM)
	row.add_child(_income)
	row.add_child(_spacer(18))
	row.add_child(Tiles.icon_rect(Tiles.ROLE_ICONS.melee, 26))
	_company = UiKit.label("", 16)
	row.add_child(_company)
	row.add_child(_spacer(18))

	var group := ButtonGroup.new()
	for tab in TABS:
		var b := Button.new()
		b.text = tab
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size = Vector2(110, 36)
		b.pressed.connect(func() -> void: tab_selected.emit(tab))
		row.add_child(b)
		_tab_buttons[tab] = b
	_tab_buttons[TABS[0]].button_pressed = true

	_notice = UiKit.label("", 15, Tiles.GOLD)
	_notice.size_flags_horizontal = SIZE_EXPAND_FILL
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.clip_text = true
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_notice)

	_helper = UiKit.label("", 13, Tiles.TEXT_DIM)
	row.add_child(_helper)
	var paste := UiKit.button("Paste item", _on_paste)
	paste.tooltip_text = "Ctrl+C an item in PoE2, then click here. Same as the hotkey."
	row.add_child(paste)

	Stronghold.changed.connect(_refresh)
	Stronghold.notice.connect(show_notice)
	ItemBridge.status_changed.connect(_refresh_helper)
	ItemBridge.item_missed.connect(func() -> void: show_notice("Nothing copied. Hover an item in PoE2, then press %s." % ItemBridge.hotkey))
	_refresh()
	_refresh_helper()


func _process(_delta: float) -> void:
	_gold.text = UiKit.short(Stronghold.state.gold)
	if _notice.text != "" and Time.get_ticks_msec() / 1000.0 > _notice_until:
		_notice.text = ""


func select(tab: String) -> void:
	if _tab_buttons.has(tab):
		_tab_buttons[tab].button_pressed = true
	tab_selected.emit(tab)


func show_notice(text: String) -> void:
	_notice.text = text
	_notice_until = Time.get_ticks_msec() / 1000.0 + NOTICE_SECONDS


func _refresh() -> void:
	_income.text = "+%s/min" % UiKit.short(StrongholdRules.gold_per_minute(Stronghold.state), 1)
	_company.text = "%d fighters" % Stronghold.state.fighters.size()


func _refresh_helper() -> void:
	if not ItemBridge.last_error.is_empty():
		_helper.text = ItemBridge.last_error
		_helper.tooltip_text = ItemBridge.last_error
	elif not ItemBridge.helper_running:
		_helper.text = "Hotkey starting..."
	elif ItemBridge.poe_focused:
		_helper.text = "%s ready" % ItemBridge.hotkey
	else:
		_helper.text = "%s in PoE2" % ItemBridge.hotkey
	_helper.mouse_filter = MOUSE_FILTER_PASS


func _on_paste() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		show_notice("The clipboard does not hold a PoE item.")


func _spacer(width: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 0)
	return c
