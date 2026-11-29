class_name OverlayPanel
extends VBoxContainer
## Settings for the overlay over PoE2 (OverlayWindow), per PC: on or off, quips, size, and Move it.

const SIZES := [["Small", 0.85], ["Normal", 1.0], ["Large", 1.25]]


static func open(from: Node) -> Modal:
	return Modal.custom(from, "Overlay over PoE2", OverlayPanel.new(), [UiKit.button("Close", func() -> void: pass)], Tiles.OVERLAY)


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(460, 0)
	var about := UiKit.label("A small window on PoE2's screen: warbands on the road, what waits for you, what your %s item did, "
		% ItemBridge.hotkey + "and what the company has to say. Click a card to open it here in the game, drag it to move "
		+ "it. It never takes focus from PoE2, and clicks next to it go to PoE2.", UiKit.BODY, Tiles.TEXT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(about)

	var on := CheckButton.new()
	on.text = "Show it while PoE2 is in front"
	on.button_pressed = Settings.overlay_on
	on.focus_mode = FOCUS_NONE
	on.toggled.connect(func(value: bool) -> void: Settings.set_overlay_on(value))
	add_child(on)
	var quips := CheckButton.new()
	quips.text = "Quips: the fighters say a few words now and then"
	quips.button_pressed = Settings.overlay_quips
	quips.focus_mode = FOCUS_NONE
	quips.toggled.connect(func(value: bool) -> void: Settings.set_overlay_quips(value))
	add_child(quips)
	var aside := CheckButton.new()
	aside.text = "Step aside when the mouse comes near"
	aside.tooltip_text = "It vanishes while your mouse is close, so it never takes a click in PoE2. Then it can't be clicked or dragged."
	aside.button_pressed = Settings.overlay_step_aside
	aside.focus_mode = FOCUS_NONE
	aside.toggled.connect(func(value: bool) -> void: Settings.set_overlay_step_aside(value))
	add_child(aside)

	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	add_child(size_row)
	size_row.add_child(UiKit.label("Size", UiKit.BODY, Tiles.TEXT_DIM))
	var group := ButtonGroup.new()
	for entry in SIZES:
		var scale: float = entry[1]
		var b := UiKit.toggle(str(entry[0]), group, func() -> void: Settings.set_overlay_size(scale))
		b.button_pressed = is_equal_approx(Settings.overlay_size, scale)
		size_row.add_child(b)

	var place_row := HBoxContainer.new()
	place_row.add_theme_constant_override("separation", 8)
	add_child(place_row)
	var move := UiKit.primary("Move it", func() -> void:
		var overlay := get_tree().get_first_node_in_group("overlay") as OverlayWindow
		if overlay != null:
			overlay.start_move()
		for node in get_tree().get_nodes_in_group(Modal.HOST_GROUP):
			for child in node.get_children():
				if child is Modal:
					child.close())
	move.tooltip_text = "Shows the overlay even without PoE2, with a Done button. Drag it where PoE2 has room, then click Done.\n" \
		+ "While PoE2 runs you can also just drag it."
	place_row.add_child(move)
	var reset := UiKit.button("Back to the left edge", func() -> void: Settings.set_overlay_place(-1, Vector2i.ZERO))
	reset.tooltip_text = "Puts it back where it starts: the left edge of PoE2's screen."
	place_row.add_child(reset)

	var note := UiKit.label("PoE2 needs Windowed Fullscreen (Options, Graphics) for any overlay to show on top of it.",
		UiKit.SMALL, Tiles.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
