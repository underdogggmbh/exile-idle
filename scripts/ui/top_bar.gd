class_name TopBar
extends PanelContainer
## The strip across the top: gold and the resources, the tabs with their badges, Play together (LAN co-op),
## the Ctrl+B key, the paste button and the sound. The counters carry their own warnings: a thin bar under each resource shows how full
## the store is (orange with a tick when full), a red "!" means unpaid wages or hunger, an hourglass means it
## runs out within the hour. Clicking a counter goes where it can be fixed.

signal tab_selected(tab: String)
signal navigate(link: Dictionary)

const TABS := ["Company", "War Table", "Stronghold", "Tavern"]
const RESOURCE_ORDER := ["provisions", "timber", "stone", "iron"]
## Changes at least this big count up and pop; income ticking along just updates.
const COUNT_UP_MIN := 5.0
## Where a counter's click goes.
const COUNTER_LINKS := {
	"gold": {"tab": "War Table"}, "provisions": {"tab": "Tavern"}, "timber": {"tab": "Stronghold", "building": "keep"},
	"stone": {"tab": "Stronghold", "building": "keep"}, "iron": {"tab": "Stronghold", "building": "keep"},
}

var current_tab := "Company"

var _counters := {}
var _speed: Label
var _keycap: PanelContainer
var _key_light: TextureRect
var _mute: Button
var _coop: HBoxContainer
var _volume: HSlider
var _tab_buttons := {}
var _badges := {}
var _paste: Button


func _ready() -> void:
	custom_minimum_size = Vector2(0, 50)
	add_theme_stylebox_override("panel", UiKit.box(Tiles.PANEL, 0, 0))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	_add_counter(row, "gold", Tiles.COIN, UiKit.LARGE, Tiles.GOLD, 64)
	for key in RESOURCE_ORDER:
		_add_counter(row, key, Tiles.RESOURCE_ICONS[key], UiKit.BODY, Tiles.TEXT, 34)

	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)

	var group := ButtonGroup.new()
	for tab in TABS:
		var b := UiKit.toggle(tab, group, func() -> void: _choose(tab))
		b.custom_minimum_size = Vector2(100, 38)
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
	_coop = HBoxContainer.new()
	_coop.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_coop)
	row.add_child(_make_keycap())
	_paste = UiKit.button("Paste item", _on_paste)
	_paste.tooltip_text = "Copy an item in PoE2 with Ctrl+C, then click here. Does the same as %s." % ItemBridge.hotkey
	_paste.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_paste)

	var overlay := UiKit.quiet("", func() -> void: OverlayPanel.open(self))
	overlay.icon = Tiles.texture(Tiles.OVERLAY)
	overlay.add_theme_constant_override("icon_max_width", 18)
	overlay.custom_minimum_size = Vector2(30, 30)
	overlay.size_flags_vertical = SIZE_SHRINK_CENTER
	overlay.tooltip_text = "The overlay over PoE2: warbands, what waits and quips on PoE2's screen. On or off, size and place."
	row.add_child(overlay)

	_mute = UiKit.quiet("", func() -> void:
		Settings.set_muted(not Settings.muted)
		Sfx.preview())
	_mute.add_theme_constant_override("icon_max_width", 18)
	_mute.custom_minimum_size = Vector2(34, 30)
	_mute.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_mute)
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.custom_minimum_size = Vector2(50, 0)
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
	ItemBridge.item_received.connect(func(_item: Dictionary) -> void: press_keycap())
	ItemBridge.item_missed.connect(miss_keycap)
	Settings.sound_changed.connect(_refresh_sound)
	Net.status_changed.connect(_refresh_coop)
	_refresh_coop()
	_refresh()
	_refresh_helper()


func _add_counter(row: HBoxContainer, key: String, cell: Vector2i, font_size: int, color: Color, width: int) -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 1)
	holder.mouse_filter = MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	holder.size_flags_vertical = SIZE_SHRINK_CENTER
	holder.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			navigate.emit(COUNTER_LINKS[key]))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(line)
	line.add_child(UiKit.icon(cell, 24 if key == "gold" else 20))
	var amount := UiKit.label("0", font_size, color)
	amount.custom_minimum_size = Vector2(width, 0)
	line.add_child(amount)
	# Warnings sit right next to the number: a red "!" or an hourglass with the time left.
	var warn := HBoxContainer.new()
	warn.add_theme_constant_override("separation", 2)
	warn.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_child(warn)
	var fill: Glyph = null
	if key != "gold":
		fill = UiKit.bar(0.0, Tiles.TEXT_DIM, 54.0, 3.0)
		holder.add_child(fill)
	row.add_child(holder)
	_counters[key] = {"box": holder, "label": amount, "warn": warn, "bar": fill, "shown": _amount(key), "counting": false, "state": ""}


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
	_speed.text = "x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else ""


func select(tab: String) -> void:
	if _tab_buttons.has(tab):
		# button_pressed (not set_pressed_no_signal) so the group releases the other tabs.
		# It fires "toggled", not "pressed", so _choose does not run twice.
		_tab_buttons[tab].button_pressed = true
	_choose(tab)


## Where a tab button is on screen, for the guide's beacon.
func tab_rect(tab: String) -> Rect2:
	return _tab_buttons[tab].get_global_rect() if _tab_buttons.has(tab) else Rect2()


## Where the Ctrl+B key is on screen, for the guide's first step.
func keycap_rect() -> Rect2:
	return _keycap.get_global_rect()


func _choose(tab: String) -> void:
	current_tab = tab
	tab_selected.emit(tab)


func _refresh() -> void:
	var state: Dictionary = Stronghold.state
	var income := StrongholdRules.gold_per_minute(state) * 60.0
	var wages := Stronghold.wages_per_hour()
	var tip := "Gold\nIncome %d per hour, wages %d per hour." % [income, wages]
	var hours := Stronghold.gold_hours_left()
	if hours < INF:
		tip += "\nAt this rate your gold lasts %s. Raids bring more." % UiKit.duration(hours * 3600.0)
	var gold_state := ""
	if float(state.unpaid) > 0.5:
		gold_state = "bad"
		tip += "\n\nWages unpaid! Fighters fight worse until they are paid, and may leave. Raid or sell items for gold."
	elif hours < 1.0:
		gold_state = "time:%d" % roundi(hours * 3600.0)
	_set_counter(_counters.gold, tip + "\n\nClick to go raiding.", gold_state, -1.0)

	var made := StrongholdRules.production_per_hour(state)
	var cap := StrongholdRules.storage(state)
	for key in RESOURCE_ORDER:
		var have := int(state.resources.get(key, 0))
		var line := "%s: %d of %d (the keep's storage)" % [key.capitalize(), have, cap]
		if made.get(key, 0.0) > 0.0:
			line += "\n+%d per hour from the stronghold" % roundi(made[key])
		var warn := ""
		if key == "provisions":
			var eat := Stronghold.food_per_hour()
			var net: float = eat - float(made.get("provisions", 0.0))
			line += "\nFighters at home eat %s per hour. Raids pack some." % str(eat)
			if state.hungry:
				warn = "bad"
				line += "\n\nNo food! Hungry fighters fight worse. Build a farm or buy provisions at the tavern kitchen."
			elif net > 0.0 and have < net:
				warn = "time:%d" % roundi(have / net * 3600.0)
			line += "\n\nClick for the tavern kitchen."
		elif have >= cap:
			line += "\n\nFull: nothing more fits until you spend some or upgrade the keep."
		_set_counter(_counters[key], line, warn, float(have) / maxf(float(cap), 1.0))
	# What a new game does not need yet stays out of sight (RevealRules): tabs, counters, Play together.
	for key in RESOURCE_ORDER:
		_counters[key].box.visible = RevealRules.shown(state, key)
	_coop.visible = Net.status != "solo" or RevealRules.shown(state, "goals")
	var counts := StatusStrip.tab_counts()
	for tab in TABS:
		var shown := RevealRules.tab_shown(state, tab)
		_tab_buttons[tab].visible = shown
		var slot: Dictionary = counts.get(tab, {})
		var fresh := shown and RevealRules.gradual(state) and not Settings.visited_tabs.has(tab)
		_set_badge(tab, int(slot.get("count", 0)), bool(slot.get("bad", false)), fresh)


## Puts a counter's tooltip, warning and storage bar in place. Only rebuilds the warning when it changed.
func _set_counter(counter: Dictionary, tip: String, warn: String, fill: float) -> void:
	counter.box.tooltip_text = tip
	if counter.bar != null:
		var full := fill >= 1.0
		var bar: Glyph = counter.bar
		bar.set_param("fill", fill)
		bar.set_param("color", Tiles.WARN if full or warn != "" else Tiles.TEXT_DIM)
		bar.set_param("tick", full)
		var color := Tiles.WARN if full else Tiles.TEXT
		if counter.get("color", Color.BLACK) != color:
			counter.color = color
			counter.label.add_theme_color_override("font_color", color)
	if warn == counter.state:
		return
	counter.state = warn
	UiKit.clear(counter.warn)
	if warn == "bad":
		var mark := UiKit.label("!", UiKit.LARGE, Tiles.BAD)
		counter.warn.add_child(mark)
		(func() -> void: UiKit.pop(mark, 1.4)).call_deferred()
	elif warn.begins_with("time:"):
		counter.warn.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(float(warn.trim_prefix("time:"))), Tiles.WARN, 14,
			UiKit.SMALL, "", Tiles.WARN))


## fresh: the tab just appeared and this player has not opened it yet: it says "new".
func _set_badge(tab: String, count: int, bad: bool, fresh: bool = false) -> void:
	var key := "%d|%s|%s" % [count, bad, fresh]
	if _badges.has(tab) and _badges[tab].get_meta("key", "") == key:
		return
	if _badges.has(tab):
		_badges[tab].queue_free()
		_badges.erase(tab)
	if count <= 0 and not bad and not fresh:
		return
	var badge: Control
	if count <= 0 and not bad:
		badge = UiKit.panel(Tiles.GOLD, 0)
		var word := UiKit.label("new", UiKit.SMALL, Tiles.PANEL)
		word.add_theme_constant_override("line_spacing", -4)
		badge.add_child(word)
		(badge as PanelContainer).add_theme_stylebox_override("panel", _new_box())
		badge.tooltip_text = "New: you have not opened this tab yet."
		badge.mouse_filter = MOUSE_FILTER_PASS
		badge.set_meta("key", key)
		badge.set_anchors_preset(PRESET_TOP_RIGHT)
		badge.offset_left = -30
		badge.offset_right = 8
		badge.offset_top = -8
		badge.offset_bottom = 12
		badge.grow_horizontal = GROW_DIRECTION_BEGIN
		_tab_buttons[tab].add_child(badge)
		_badges[tab] = badge
		return
	badge = UiKit.badge(count, "bad" if bad else "gold")
	badge.set_meta("key", key)
	badge.set_anchors_preset(PRESET_TOP_RIGHT)
	badge.offset_left = -16
	badge.offset_right = 4
	badge.offset_top = -6
	badge.offset_bottom = 14
	badge.grow_horizontal = GROW_DIRECTION_BEGIN
	_tab_buttons[tab].add_child(badge)
	_badges[tab] = badge


static func _new_box() -> StyleBoxFlat:
	var b := UiKit.box(Tiles.GOLD, 8, 0)
	b.content_margin_left = 6
	b.content_margin_right = 6
	return b


# --- Play together -------------------------------------------------------------

## The gamepad button: alone it is just the icon; hosting it shows who is here (or an hourglass while
## nobody is), joined it shows whose stronghold this is, and a red "!" while the host is gone.
func _refresh_coop() -> void:
	UiKit.clear(_coop)
	_coop.visible = Net.status != "solo" or RevealRules.shown(Stronghold.state, "goals")
	var parts: Array = [Tiles.COOP]
	var tip := "Play together: host this stronghold for a friend on the LAN, or join theirs."
	match Net.status:
		"hosting":
			if Net.friends.is_empty():
				parts.append(UiKit.icon(Tiles.TIME, 14, "", Tiles.GOLD))
				tip = "Hosting. Waiting for your friend to join at %s." % ", ".join(Net.my_addresses())
			else:
				parts.append(UiKit.label(_short(", ".join(PackedStringArray(Net.friends.values()))), UiKit.SMALL, Tiles.GOOD))
				tip = "Hosting: %s here." % ", ".join(PackedStringArray(Net.friends.values()))
		"joining":
			parts.append(UiKit.icon(Tiles.TIME, 14, "", Tiles.GOLD))
			tip = "Joining %s." % Net.address
		"joined":
			parts.append(UiKit.label(_short(Net.host_name), UiKit.SMALL, Tiles.GOOD))
			tip = "On %s's stronghold. Everything you do happens there." % Net.host_name
		"lost":
			parts.append(UiKit.label("!", UiKit.BODY, Tiles.BAD))
			tip = "%s's stronghold is gone. Trying again every few seconds." % Net.host_name
	var b := UiKit.rich_button(parts, func() -> void: CoopPanel.open(self), "QuietButton")
	b.tooltip_text = tip + "\nClick for Play together."
	_coop.add_child(b)


static func _short(text: String) -> String:
	return text if text.length() <= 10 else text.left(9) + "."


# --- The Ctrl+B key ------------------------------------------------------------

## A keycap with a light: green ring = ready, hourglass = starting, warning sign = not running.
func _make_keycap() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_vertical = SIZE_SHRINK_CENTER
	row.mouse_filter = MOUSE_FILTER_PASS
	_keycap = PanelContainer.new()
	var style := UiKit.box(Tiles.BUTTON, 5, 0)
	style.border_color = Tiles.BUTTON_SELECTED
	style.border_width_bottom = 4
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	_keycap.add_theme_stylebox_override("panel", style)
	_keycap.mouse_filter = MOUSE_FILTER_IGNORE
	_keycap.add_child(UiKit.label(ItemBridge.hotkey, UiKit.SMALL, Tiles.TEXT))
	row.add_child(_keycap)
	_key_light = UiKit.icon(Tiles.HOTKEY_READY, 16)
	row.add_child(_key_light)
	return row


## The key presses down with the sound, so the player sees the game heard Ctrl+B.
func press_keycap() -> void:
	if not _keycap.is_inside_tree():
		return
	_keycap.offset_transform_enabled = true
	_keycap.offset_transform_position = Vector2(0, 3)
	var tween := _keycap.create_tween()
	tween.tween_property(_keycap, "offset_transform_position", Vector2.ZERO, 0.18).set_delay(0.08)


## Nothing was copied: the key blinks orange once.
func miss_keycap() -> void:
	if not _keycap.is_inside_tree():
		return
	_keycap.modulate = Tiles.WARN
	var tween := _keycap.create_tween()
	tween.tween_property(_keycap, "modulate", Color.WHITE, 0.6)


func _refresh_helper() -> void:
	var row: Control = _keycap.get_parent()
	# Paste is the way in only while Ctrl+B cannot be: hidden while the helper works.
	_paste.visible = not ItemBridge.last_error.is_empty()
	if not ItemBridge.last_error.is_empty():
		_key_light.texture = Tiles.texture(Tiles.WARNING)
		_key_light.modulate = Color.WHITE
		row.tooltip_text = "%s is off.\n%s\n\nCopy items with Ctrl+C in PoE2 and use Paste item instead." % [
			ItemBridge.hotkey, ItemBridge.last_error]
	elif not ItemBridge.helper_running:
		_key_light.texture = Tiles.texture(Tiles.TIME)
		_key_light.modulate = Tiles.TEXT_DIM
		row.tooltip_text = "The %s helper is starting." % ItemBridge.hotkey
	else:
		_key_light.texture = Tiles.texture(Tiles.HOTKEY_READY)
		_key_light.modulate = Color.WHITE
		row.tooltip_text = "%s is ready: hover an item in PoE2 and press it. It works while PoE2 is the active window." % ItemBridge.hotkey


func _refresh_sound() -> void:
	_mute.icon = Tiles.texture(Tiles.SOUND_OFF if Settings.muted else Tiles.SOUND_ON)
	_mute.tooltip_text = "Sound is off. Click to turn it on." if Settings.muted \
		else "Click to mute. Sounds play when an item arrives, a warband is back, or someone levels up."
	_volume.set_value_no_signal(0.0 if Settings.muted else Settings.volume)


func _on_paste() -> void:
	if not ItemBridge.submit_text(DisplayServer.clipboard_get()):
		Stronghold.notice.emit("The clipboard does not hold a PoE2 item. Hover one in PoE2 and press Ctrl+C first.")
