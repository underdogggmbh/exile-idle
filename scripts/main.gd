extends Control
## Main screen: the top bar, one screen per tab, and news as small toasts in the corner.
## Items from the Ctrl+B helper (or the paste button) land in the armory.
## F8 cycles a test speed so raids and healing can be tried quickly.

const TOAST_SECONDS := 6.0
const MAX_TOASTS := 3
const TEST_SPEEDS := [1.0, 30.0, 300.0]

var _top: TopBar
var _company: CompanyScreen
var _war: WarTableScreen
var _tavern: TavernScreen
var _stronghold: Control
var _screens := {}
var _toasts: VBoxContainer


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Tiles.BACKGROUND
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var column := VBoxContainer.new()
	column.set_anchors_preset(PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)

	_top = TopBar.new()
	column.add_child(_top)

	var content := MarginContainer.new()
	content.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 12)
	column.add_child(content)

	_company = CompanyScreen.new()
	_war = WarTableScreen.new()
	_tavern = TavernScreen.new()
	_stronghold = _stronghold_view()
	_screens = {"Company": _company, "War Table": _war, "Tavern": _tavern, "Stronghold": _stronghold}
	for screen in _screens.values():
		content.add_child(screen)
	_on_tab("Company")

	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.anchor_left = 1.0
	_toasts.anchor_right = 1.0
	_toasts.anchor_top = 1.0
	_toasts.anchor_bottom = 1.0
	_toasts.grow_horizontal = GROW_DIRECTION_BEGIN
	_toasts.grow_vertical = GROW_DIRECTION_BEGIN
	_toasts.offset_right = -16
	_toasts.offset_bottom = -16
	_toasts.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_toasts)

	_top.tab_selected.connect(_on_tab)
	ItemBridge.item_received.connect(func(item: Dictionary) -> void: Stronghold.add_item(item, Stronghold.local_player))
	ItemBridge.item_missed.connect(func() -> void: toast("Nothing copied. Hover an item in PoE2, then press %s." % ItemBridge.hotkey))
	Stronghold.item_arrived.connect(_on_item_arrived)
	Stronghold.notice.connect(toast)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		var index := TEST_SPEEDS.find(Stronghold.time_scale)
		Stronghold.time_scale = TEST_SPEEDS[(index + 1) % TEST_SPEEDS.size()]
		toast("Test speed x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else "Normal speed")


func toast(text: String) -> void:
	var panel := UiKit.panel(Tiles.PANEL_LIGHT, 10)
	panel.custom_minimum_size = Vector2(300, 0)
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(Tiles.PANEL_LIGHT, 0.95), 6, 8))
	var label := UiKit.label(text, 14, Tiles.GOLD)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.custom_minimum_size = Vector2(284, 0)
	panel.add_child(label)
	_toasts.add_child(panel)
	while _toasts.get_child_count() > MAX_TOASTS:
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()
	var tween := panel.create_tween()
	tween.tween_interval(TOAST_SECONDS)
	tween.tween_property(panel, "modulate:a", 0.0, 0.6)
	tween.tween_callback(panel.queue_free)


func _on_tab(tab: String) -> void:
	for screen_name in _screens:
		_screens[screen_name].visible = screen_name == tab
	if tab == "War Table" and Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
		_war.show_reports()


func _on_item_arrived(event: Dictionary) -> void:
	var upgrade: Dictionary = event.get("upgrade", {})
	if upgrade.is_empty():
		toast("%s arrived in the armory." % event.name)
		return
	var fighter_name: String = Stronghold.state.fighters[upgrade.fighter].name.split(" ")[0]
	toast("%s arrived: +%d%% power for %s" % [event.name, roundi(upgrade.gain * 100.0), fighter_name])
	_company.select_fighter(upgrade.fighter)


func _stronghold_view() -> Control:
	var center := CenterContainer.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)
	var note := UiKit.label("The stronghold gets its real buildings in the next update: construction, workers, forge and more.", 15, Tiles.TEXT_DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	var map := MapView.new()
	map.CELL = Tiles.SIZE * 2
	map.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(map)
	return center
