class_name StoryIntro
extends Control
## The story before a new game, in five pictures: exiled, the wreck, the burned fort, the two worlds (PoE2 and
## Ctrl+B), and the road north. Plays once after New stronghold (and for a friend who joins first); the title
## screen replays it. Next with Enter, Space or the right arrow, back with the left arrow, Escape skips.

signal finished

const PAGES := [
	{"scene": "ship", "title": "Exiled",
		"text": "The crown sends everyone it fears across the sea to Wraeclast. This time that was you, chained in the hold with the rest."},
	{"scene": "wreck", "title": "The wreck",
		"text": "A storm broke the ship on the rocks. You crawled ashore with nothing. One other prisoner made it. The drowned did not stay down."},
	{"scene": "fort", "title": "A burned fort",
		"text": "Above the beach stands a fort somebody gave up on. The tavern has no roof, the barracks fell in, the fire is cold. Nobody is coming for you. So you build."},
	{"scene": "worlds", "title": "Two worlds",
		"text": "Out there you fight through Wraeclast: that is PoE2. Hover anything you find and press %s. It lands here and arms your company. Even plain gear helps at first."},
	{"scene": "road", "title": "The road north",
		"text": "Raid farms, roads and castles. Hire fighters, rebuild, and grow the camp into a fortress. Far in the north the Frost King waits. Playing with a friend? One of you hosts, and you both fill the same stronghold."},
]

## The last button's words: "Begin" before a new game, "Back" when replayed from the title.
var last_words := "Begin"
var _page := 0
var _scene: StoryScene
var _title: Label
var _text: Label
var _dots: Glyph
var _next: Button
var _back: Button
var _card: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color8(16, 12, 20)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(760, 0)
	center.add_child(column)
	_card = column

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(Tiles.PANEL, 4, 4))
	frame.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(frame)
	_scene = StoryScene.new()
	# Exactly three times the 240 x 120 canvas: crisp pixels, nothing spilling over the edge.
	_scene.custom_minimum_size = Vector2(720, 360)
	_scene.hotkey = _hotkey()
	frame.add_child(_scene)

	_title = UiKit.label("", UiKit.HUGE, Tiles.GOLD)
	column.add_child(_title)
	_text = UiKit.label("", UiKit.LARGE, Tiles.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Room for three lines on every page, so the buttons never move.
	_text.custom_minimum_size = Vector2(760, 92)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_text)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var skip := UiKit.quiet("Skip the story", _finish)
	skip.tooltip_text = "Straight to the game. The title screen has the story too."
	row.add_child(skip)
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(gap)
	_dots = UiKit.pips(1, PAGES.size(), Tiles.GOLD, -1, 10.0)
	_dots.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_dots)
	var gap2 := Control.new()
	gap2.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(gap2)
	_back = UiKit.button("Back", func() -> void: _go(_page - 1))
	_back.custom_minimum_size = Vector2(100, 40)
	row.add_child(_back)
	_next = UiKit.primary("Next", func() -> void: _go(_page + 1))
	_next.custom_minimum_size = Vector2(140, 40)
	row.add_child(_next)
	_show()


func _hotkey() -> String:
	var bridge := get_node_or_null("/root/ItemBridge")
	return str(bridge.get("hotkey")) if bridge != null else "Ctrl+B"


func _go(page: int) -> void:
	if page >= PAGES.size():
		_finish()
		return
	_page = clampi(page, 0, PAGES.size() - 1)
	_show()


func _show() -> void:
	var page: Dictionary = PAGES[_page]
	_scene.scene = page.scene
	_scene.queue_redraw()
	_title.text = page.title
	var text: String = page.text
	_text.text = text % _hotkey() if text.contains("%s") else text
	_dots.set_param("filled", _page + 1)
	# Back keeps its place on the first page (just hidden), so nothing jumps.
	_back.modulate.a = 1.0 if _page > 0 else 0.0
	_back.disabled = _page == 0
	_back.mouse_filter = MOUSE_FILTER_STOP if _page > 0 else MOUSE_FILTER_IGNORE
	_next.text = last_words if _page == PAGES.size() - 1 else "Next"
	# A soft fade into each picture; nothing flashes.
	_card.modulate.a = 0.0
	create_tween().tween_property(_card, "modulate:a", 1.0, 0.25)


func _finish() -> void:
	finished.emit()
	queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT:
			_go(_page + 1)
		KEY_LEFT:
			_go(_page - 1)
		KEY_ESCAPE:
			_finish()
		_:
			return
	get_viewport().set_input_as_handled()
