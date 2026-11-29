class_name Modal
extends Control
## A box in the middle of the screen that waits for an answer: "are you sure?" and "welcome back".
## Escape or Cancel closes it.

const HOST_GROUP := "modal_host"


## Asks before something that cannot be undone. on_ok runs only if the player agrees.
static func ask(from: Node, title: String, text: String, ok_text: String, on_ok: Callable) -> Modal:
	var modal := Modal.new()
	var body := UiKit.label(text, UiKit.BODY)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cancel := UiKit.button("Cancel", modal.close)
	var ok := UiKit.danger(ok_text, func() -> void:
		modal.close()
		on_ok.call())
	modal._build(title, body, [cancel, ok])
	_host(from).add_child(modal)
	return modal


## Shows a few lines and one button.
static func inform(from: Node, title: String, lines: Array, button_text: String = "Got it") -> Modal:
	var modal := Modal.new()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	for line in lines:
		var l := UiKit.label(str(line), UiKit.BODY)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	var ok := UiKit.primary(button_text, modal.close)
	modal._build(title, body, [ok])
	_host(from).add_child(modal)
	return modal


static func _host(from: Node) -> Node:
	var host := from.get_tree().get_first_node_in_group(HOST_GROUP)
	return host if host != null else from.get_tree().root


func close() -> void:
	queue_free()


func _build(title: String, body: Control, buttons: Array) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := UiKit.panel(Tiles.PANEL, 22)
	panel.custom_minimum_size = Vector2(460, 0)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(UiKit.label(title, UiKit.LARGE, Tiles.GOLD))
	body.custom_minimum_size.x = 416
	column.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for b in buttons:
		b.custom_minimum_size = Vector2(110, 36)
		row.add_child(b)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
