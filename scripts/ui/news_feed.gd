class_name NewsFeed
extends Control
## All news, newest first, opened from the news bar. Unread entries are marked. Clicking an entry
## goes where it happened; buttons do the one action that fits (Equip, Send again, Undo).

signal navigate(link: Dictionary)

var bar: NewsBar
var _list: VBoxContainer
var _seen_before := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())

	var panel := UiKit.panel(Tiles.PANEL, 14)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -520
	panel.offset_right = -12
	panel.offset_top = -500
	panel.offset_bottom = -46
	# If the rows need more room, the panel grows to the left, never past the screen's right edge.
	panel.grow_horizontal = GROW_DIRECTION_BEGIN
	var style := UiKit.box(Tiles.PANEL, 8, 14)
	style.border_color = Tiles.BUTTON_HOVER
	style.set_border_width_all(1)
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 10
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := UiKit.label("News", UiKit.LARGE)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiKit.button("Close", close))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	Stronghold.changed.connect(func() -> void:
		if visible:
			_rebuild())


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	_seen_before = Settings.news_seen_id
	visible = true
	_rebuild()
	if not Stronghold.state.news.is_empty():
		Settings.mark_news_seen(int(Stronghold.state.news[0].id))


func close() -> void:
	visible = false
	if bar != null:
		bar._refresh()


func _rebuild() -> void:
	UiKit.clear(_list)
	var news: Array = Stronghold.state.news
	if news.is_empty():
		_list.add_child(UiKit.label("Nothing yet. Items you send and raids you finish show up here.", UiKit.BODY, Tiles.TEXT_DIM))
		return
	for entry in news:
		_list.add_child(_row(entry))


func _row(entry: Dictionary) -> Control:
	var unread := int(entry.id) > _seen_before
	var card := UiKit.panel(Tiles.PANEL_LIGHT if unread else Tiles.PANEL, 8)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.tooltip_text = str(entry.text) + "\n\nClick to go there."
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close()
			navigate.emit(entry.link))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(UiKit.dot(UiKit.tone_color(NewsBar.KIND_TONES.get(entry.kind, "info"))))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	# Icons and numbers when the news has them; the full sentence is the tooltip. Older news without parts
	# keeps its sentence.
	var parts: Array = entry.get("parts", [])
	if parts.is_empty():
		var line := UiKit.label(entry.text, UiKit.BODY, Tiles.TEXT if unread else Tiles.TEXT_DIM)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(line)
	else:
		var icons := NewsBar.parts_row(parts, UiKit.BODY, true)
		if not unread:
			icons.modulate = Color(1, 1, 1, 0.7)
		text.add_child(icons)
	var who := NewsBar.other_player(entry)
	text.add_child(UiKit.label(NewsBar._age_text(entry) + (", %s" % who if who != "" else "") + ("   new" if unread else ""), UiKit.SMALL,
		Tiles.GOLD if unread else Tiles.TEXT_DIM))
	var action: Dictionary = entry.get("action", {})
	if not action.is_empty() and NewsBar.action_possible(action):
		var b := UiKit.button(action.label, func() -> void: NewsBar.run_action(action, bar))
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(b)
	return card


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
