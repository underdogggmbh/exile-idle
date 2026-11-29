class_name TopBar
extends PanelContainer
## The strip across the top: gold and resources, the tabs with their badges, the Ctrl+B state,
## the paste button and the sound.

signal tab_selected(tab: String)

const TABS := ["Company", "War Table", "Stronghold", "Tavern"]
const RESOURCE_ORDER := ["provisions", "timber", "stone", "iron"]
## Changes at least this big count up and pop; income ticking along just updates.
const COUNT_UP_MIN := 5.0

var current_tab := "Company"

var _counters := {}
var _morale: Label
var _speed: Label
var _helper: Label
var _helper_dot: HBoxContainer
var _mute: Button
var _volume: HSlider
var _tab_buttons := {}
var _badges := {}
var _pulse: Tween
var _pulsing := ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, 50)
	add_theme_stylebox_override("panel", UiKit.box(Tiles.PANEL, 0, 0))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	_add_counter(row, "gold", Tiles.COIN, UiKit.LARGE, Tiles.GOLD, 72)
	for key in RESOURCE_ORDER:
		_add_counter(row, key, Tiles.RESOURCE_ICONS[key], UiKit.BODY, Tiles.TEXT, 34)
	UiKit.tip(_counters.provisions.box, UiKit.TIPS.provisions)
	_morale = UiKit.label("Wages unpaid!", UiKit.SMALL, Tiles.BAD)
	UiKit.tip(_morale, "Low morale: fighters fight worse until they are paid and fed. Unpaid for long, someone leaves.")
	row.add_child(_morale)

	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)

	var group := ButtonGroup.new()
	for tab in TABS:
		var b := UiKit.toggle(tab, group, func() -> void: _choose(tab))
		b.custom_minimum_size = Vector2(110, 38)
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		b.tooltip_text = "Key %d" % (TABS.find(tab) + 1)
		row.add_child(b)
		_tab_buttons[tab] = b
	_tab_buttons[TABS[0]].button_pressed = true

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer2)

	_speed = UiKit.label("", UiKit.SMALL, Tiles.WARN)
	UiKit.tip(_speed, "Test speed. Press F8 to change.")
	row.add_child(_speed)
	_helper_dot = HBoxContainer.new()
	row.add_child(_helper_dot)
	_helper = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_helper.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_helper)
	var paste := UiKit.button("Paste item", _on_paste)
	paste.tooltip_text = "Copy an item in PoE2 with Ctrl+C, then click here. Does the same as %s." % ItemBridge.hotkey
	paste.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(paste)

	_mute = UiKit.quiet("", func() -> void:
		Settings.set_muted(not Settings.muted)
		Sfx.preview())
	_mute.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_mute)
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.custom_minimum_size = Vector2(80, 0)
	_volume.size_flags_vertical = SIZE_SHRINK_CENTER
	_volume.focus_mode = FOCUS_NONE
	_volume.tooltip_text = "Volume"
	_volume.value = Settings.volume
	_volume.drag_ended.connect(func(_changed: bool) -> void:
		Settings.set_volume(_volume.value)
		Sfx.preview())
	row.add_child(_volume)
	_refresh_sound()

	Stronghold.changed.connect(_refresh)
	ItemBridge.status_changed.connect(_refresh_helper)
	Settings.sound_changed.connect(_refresh_sound)
	_refresh()
	_refresh_helper()


func _add_counter(row: HBoxContainer, key: String, cell: Vector2i, font_size: int, color: Color, width: int) -> void:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 6)
	holder.mouse_filter = MOUSE_FILTER_PASS
	holder.tooltip_text = key.capitalize()
	holder.add_child(Tiles.icon_rect(cell, 24 if key == "gold" else 20))
	var amount := UiKit.label("0", font_size, color)
	amount.custom_minimum_size = Vector2(width, 0)
	amount.mouse_filter = MOUSE_FILTER_PASS
	holder.add_child(amount)
	row.add_child(holder)
	_counters[key] = {"box": holder, "label": amount, "shown": _amount(key), "counting": false}


func _amount(key: String) -> float:
	if key == "gold":
		return float(Stronghold.state.gold)
	return float(Stronghold.state.resources.get(key, 0))


## Gold moves every frame with income and wages. Big changes count up and pop so loot gets noticed.
func _process(_delta: float) -> void:
	for key in _counters:
		var counter: Dictionary = _counters[key]
		var target := _amount(key)
		if counter.counting:
			pass
		elif absf(target - counter.shown) >= COUNT_UP_MIN:
			counter.counting = true
			if target > counter.shown:
				UiKit.pop(counter.label, 1.3)
			var tween := create_tween()
			tween.tween_method(func(v: float) -> void: counter.shown = v, counter.shown, target, 0.7) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_callback(func() -> void: counter.counting = false)
		else:
			counter.shown = target
		counter.label.text = UiKit.short(counter.shown)
		if key != "gold":
			# Only restyle when it changes: a theme override every frame would redraw every frame.
			var full := target >= StrongholdRules.storage(Stronghold.state)
			if counter.get("full", false) != full:
				counter.full = full
				counter.label.add_theme_color_override("font_color", Tiles.WARN if full else Tiles.TEXT)
	_morale.visible = Stronghold.low_morale()
	_morale.text = "Hungry!" if Stronghold.state.hungry else "Wages unpaid!"
	_speed.text = "x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else ""


func select(tab: String) -> void:
	if _tab_buttons.has(tab):
		# button_pressed (not set_pressed_no_signal) so the group releases the other tabs.
		# It fires "toggled", not "pressed", so _choose does not run twice.
		_tab_buttons[tab].button_pressed = true
	_choose(tab)


## Points at a tab with a soft pulse while it holds the next first step. "" stops it.
func point_at(tab: String) -> void:
	if tab == _pulsing:
		return
	if _pulse != null:
		_pulse.kill()
	if _tab_buttons.has(_pulsing):
		_tab_buttons[_pulsing].modulate = Color.WHITE
	_pulsing = ""
	if _tab_buttons.has(tab) and tab != current_tab:
		_pulsing = tab
		_pulse = UiKit.pulse(_tab_buttons[tab])


func _choose(tab: String) -> void:
	current_tab = tab
	if tab == _pulsing:
		point_at("")
	tab_selected.emit(tab)


func _refresh() -> void:
	var income := StrongholdRules.gold_per_minute(Stronghold.state) * 60.0
	var wages := Stronghold.wages_per_hour()
	var tip := "Gold\nIncome %d per hour, wages %d per hour." % [income, wages]
	var hours := Stronghold.gold_hours_left()
	if hours < INF:
		tip += "\nAt this rate your gold lasts %s. Raids bring more." % UiKit.duration(hours * 3600.0)
	_counters.gold.box.tooltip_text = tip
	var made := StrongholdRules.production_per_hour(Stronghold.state)
	var cap := StrongholdRules.storage(Stronghold.state)
	for key in RESOURCE_ORDER:
		var line := "%s: %d of %d (the keep's storage)" % [key.capitalize(), int(Stronghold.state.resources.get(key, 0)), cap]
		if made.get(key, 0.0) > 0.0:
			line += "\n+%d per hour from the stronghold" % roundi(made[key])
		if key == "provisions":
			line += "\nFighters at home eat %s per hour. Raids pack some." % str(Stronghold.food_per_hour())
		_counters[key].box.tooltip_text = line
	var counts := StatusStrip.tab_counts()
	for tab in TABS:
		_set_badge(tab, int(counts.get(tab, 0)))


func _set_badge(tab: String, count: int) -> void:
	if _badges.has(tab):
		_badges[tab].queue_free()
		_badges.erase(tab)
	if count <= 0:
		return
	var badge := UiKit.badge(count)
	badge.set_anchors_preset(PRESET_TOP_RIGHT)
	badge.offset_left = -16
	badge.offset_right = 4
	badge.offset_top = -6
	badge.offset_bottom = 14
	badge.grow_horizontal = GROW_DIRECTION_BEGIN
	_tab_buttons[tab].add_child(badge)
	_badges[tab] = badge


func _refresh_helper() -> void:
	UiKit.clear(_helper_dot)
	var color := Tiles.TEXT_DIM
	if not ItemBridge.last_error.is_empty():
		_helper.text = "%s off" % ItemBridge.hotkey
		_helper.tooltip_text = "%s\n\nCopy items with Ctrl+C in PoE2 and use Paste item instead." % ItemBridge.last_error
		color = Tiles.WARN
	elif not ItemBridge.helper_running:
		_helper.text = "%s starting" % ItemBridge.hotkey
		_helper.tooltip_text = "The hotkey helper is starting."
	else:
		_helper.text = "%s ready" % ItemBridge.hotkey
		_helper.tooltip_text = "Hover an item in PoE2 and press %s. It works while PoE2 is the active window." % ItemBridge.hotkey
		color = Tiles.GOOD
	_helper.add_theme_color_override("font_color", color)
	_helper_dot.add_child(UiKit.dot(color, 8))


func _refresh_sound() -> void:
	_mute.text = "Sound off" if Settings.muted else "Sound"
	_mute.tooltip_text = "Click to turn sounds on." if Settings.muted else "Click to mute. Sounds play when an item arrives, a warband is back, or someone levels up."
	_volume.set_value_no_signal(0.0 if Settings.muted else Settings.volume)


func _on_paste() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		Stronghold.notice.emit("The clipboard does not hold a PoE2 item. Hover one in PoE2 and press Ctrl+C first.")
