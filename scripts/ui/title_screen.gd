class_name TitleScreen
extends Control
## The first thing every start shows, over the game: your stronghold by night, your name, and what to do:
## Continue (or pick the LAN session up again), New stronghold, Play together, the story, Quit.
## On a first start there is nothing to continue, so naming a new stronghold is the green button.
## Enter presses the green button. The game behind it keeps running (raids never start while it is open).

## How it closed: "continue", "new" (a new game started: the story comes next), "joined" (on a friend's
## stronghold), "hosting".
signal closed(how: String)

## Go: Continue, Begin.
const GO := Vector2i(29, 20)
const NAMES := ["Saltmarsh", "Driftwood Hold", "Gull Rock", "Wreckers' Rest", "Greyhaven", "Cold Harbor", "Ashen Cove",
	"Kelp Hollow", "Stormwatch", "Brine Keep"]

var _backdrop: StoryScene
var _panel: VBoxContainer
var _name_edit: LineEdit
var _stronghold_edit: LineEdit
var _primary: Button
var _naming := false
var _waiting := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_backdrop = StoryScene.new()
	_backdrop.scene = "title"
	_backdrop.cover = true
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_backdrop)
	# Darker on the left, fading out to the right, so the words read well over the picture.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(Tiles.PANEL, 0.86))
	gradient.set_color(1, Color(Tiles.PANEL, 0.0))
	gradient.add_point(0.62, Color(Tiles.PANEL, 0.78))
	var fade := GradientTexture2D.new()
	fade.gradient = gradient
	fade.width = 256
	fade.height = 4
	var shade := TextureRect.new()
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.anchor_bottom = 1.0
	shade.offset_right = 760.0
	add_child(shade)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	column.position = Vector2(64, 48)
	column.custom_minimum_size = Vector2(440, 0)
	add_child(column)
	var title := UiKit.label("EXILE IDLE", 56, Tiles.GOLD)
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Tiles.PANEL)
	column.add_child(title)
	var tagline := UiKit.label("A mercenary company, armed with your PoE2 loot.", UiKit.LARGE, Tiles.TEXT)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(tagline)
	_panel = VBoxContainer.new()
	_panel.add_theme_constant_override("separation", 12)
	column.add_child(_panel)

	var version := UiKit.label("v%s" % str(ProjectSettings.get_setting("application/config/version", "")), UiKit.SMALL, Tiles.TEXT_DIM)
	version.anchor_top = 1.0
	version.anchor_bottom = 1.0
	version.offset_left = 64.0
	version.offset_top = -34.0
	add_child(version)

	Net.status_changed.connect(_on_net)
	Stronghold.changed.connect(_refresh_backdrop)
	_naming = not Stronghold.has_save()
	Stronghold.hold_saves = _naming
	_build()


func _build() -> void:
	UiKit.clear(_panel)
	_primary = null
	_refresh_backdrop()
	_name_row()
	if _waiting:
		_waiting_box()
	elif _naming:
		_new_box()
	else:
		_continue_box()
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 10)
	_panel.add_child(more)
	if not _naming and not _waiting:
		var fresh := _big("New stronghold", Tiles.TENT, func() -> void:
			_naming = true
			_build())
		fresh.tooltip_text = "Start again from the shore, with a new name."
		more.add_child(fresh)
	var together := _big("Play together", Tiles.COOP, func() -> void: CoopPanel.open(self))
	together.tooltip_text = "Host your stronghold for a friend on this network, or join theirs."
	more.add_child(together)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_panel.add_child(row)
	var story := UiKit.quiet("The story", _replay_story)
	story.tooltip_text = "How you got here, in five pictures."
	row.add_child(story)
	var quit := UiKit.quiet("Quit", func() -> void:
		Stronghold.save_game()
		get_tree().quit())
	row.add_child(quit)


## Your name: shown on the items you send and what you do, for your friend to see.
func _name_row() -> void:
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 10)
	_panel.add_child(who)
	who.add_child(UiKit.icon(Tiles.PERSON, 22))
	who.add_child(UiKit.label("Your name", UiKit.BODY, Tiles.TEXT_DIM))
	_name_edit = LineEdit.new()
	_name_edit.text = Settings.player_name
	_name_edit.placeholder_text = Stronghold._default_player_name()
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(220, 0)
	_name_edit.tooltip_text = "Your name: on the items you send and on what you do. Your friend sees it."
	_name_edit.text_changed.connect(func(text: String) -> void:
		Settings.set_player_name(text)
		if Stronghold.net_role != "client":
			Stronghold.local_player = Stronghold.own_name())
	_name_edit.text_submitted.connect(func(_text: String) -> void: _press_primary())
	who.add_child(_name_edit)


## Your stronghold as it stands, and Continue. After a restart in co-op: host again, or join the friend again.
func _continue_box() -> void:
	var s: Dictionary = Stronghold.state
	var card := UiKit.panel(Color(Tiles.PANEL_LIGHT, 0.92), 12)
	_panel.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.add_child(UiKit.icon(StrongholdRules.icon("keep", StrongholdRules.keep_level(s)), 44))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(UiKit.short_label(str(s.get("name", "Your stronghold")), UiKit.LARGE, Tiles.GOLD))
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 12)
	words.add_child(facts)
	facts.add_child(UiKit.label(StrongholdRules.stage(s), UiKit.BODY, Tiles.TEXT))
	facts.add_child(UiKit.icon_text(Tiles.PERSON, str(s.fighters.size()), Tiles.TEXT, 16, UiKit.BODY,
		UiKit.plural(s.fighters.size(), "fighter")))
	facts.add_child(UiKit.icon_text(Tiles.COIN, UiKit.short(float(s.gold)), Tiles.GOLD, 16, UiKit.BODY, "Gold"))
	var waiting := Stronghold.attention().size()
	if waiting > 0:
		facts.add_child(UiKit.icon_text(Tiles.WAITING, str(waiting), Tiles.GOLD, 16, UiKit.BODY,
			"%s for you." % UiKit.plural(waiting, "thing waits") if waiting == 1 else "%d things wait for you." % waiting, Tiles.GOLD))

	match Net.resume_mode():
		"join":
			var host := Settings.last_host_name if Settings.last_host_name != "" else Settings.last_host
			_primary = _big("Join %s again" % host, Tiles.COOP, _resume, "PrimaryButton")
			_primary.tooltip_text = "Back to %s's stronghold at %s, where you played last time." % [host, Settings.last_host]
			_panel.add_child(_primary)
			var alone := UiKit.quiet("Play my own stronghold", func() -> void:
				Net.stop()
				_close("continue"))
			alone.size_flags_horizontal = SIZE_SHRINK_BEGIN
			_panel.add_child(alone)
		"host":
			_primary = _big("Continue and host", GO, _resume, "PrimaryButton")
			_primary.tooltip_text = "Your friend can join again, like last time."
			_panel.add_child(_primary)
			var alone := UiKit.quiet("Continue alone", func() -> void:
				Net.stop()
				_close("continue"))
			alone.size_flags_horizontal = SIZE_SHRINK_BEGIN
			_panel.add_child(alone)
		_:
			_primary = _big("Continue", GO, func() -> void: _close("continue"), "PrimaryButton")
			_primary.tooltip_text = "Back to your stronghold. Enter does it too."
			_panel.add_child(_primary)
	_primary.size_flags_horizontal = SIZE_SHRINK_BEGIN


## Naming a new stronghold, then Begin. Over an existing one it asks first: the old one is put aside.
func _new_box() -> void:
	var box := UiKit.panel(Color(Tiles.PANEL_LIGHT, 0.92), 12)
	_panel.add_child(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	column.add_child(UiKit.icon_text(Tiles.TENT, "A new stronghold", Tiles.GOLD, 22, UiKit.LARGE))
	var line := UiKit.label("You start on a cold shore with one other survivor and nothing else.", UiKit.BODY, Tiles.TEXT_DIM)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	row.add_child(UiKit.label("Its name", UiKit.BODY, Tiles.TEXT_DIM))
	_stronghold_edit = LineEdit.new()
	_stronghold_edit.text = NAMES[randi() % NAMES.size()]
	_stronghold_edit.max_length = 24
	_stronghold_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_stronghold_edit.tooltip_text = "Your friend sees this name when you host."
	_stronghold_edit.text_submitted.connect(func(_text: String) -> void: _press_primary())
	row.add_child(_stronghold_edit)
	var dice := UiKit.button("", func() -> void: _stronghold_edit.text = NAMES[randi() % NAMES.size()])
	dice.icon = Tiles.texture(Tiles.DICE)
	dice.tooltip_text = "Another name."
	row.add_child(dice)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_primary = _big("Begin", GO, _begin, "PrimaryButton")
	buttons.add_child(_primary)
	if Stronghold.has_save():
		var back := UiKit.quiet("Back", func() -> void:
			_naming = false
			_build())
		buttons.add_child(back)


## Looking for the friend's stronghold after a restart: the address, and Play alone.
func _waiting_box() -> void:
	var host := Settings.last_host_name if Settings.last_host_name != "" else Settings.last_host
	var row := UiKit.icon_text(Tiles.TIME, "Looking for %s's stronghold at %s" % [host, Settings.last_host], Tiles.TEXT, 20,
		UiKit.BODY, "It answers as soon as their game is open and hosting.", Tiles.GOLD)
	_panel.add_child(row)
	var alone := UiKit.button("Play my own stronghold", func() -> void:
		Net.stop()
		_waiting = false
		_close("continue"))
	alone.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_panel.add_child(alone)


func _begin() -> void:
	var stronghold_name := _stronghold_edit.text.strip_edges()
	if stronghold_name == "":
		stronghold_name = NAMES[0]
	var start := func() -> void:
		Net.stop()
		Stronghold.start_new_game(stronghold_name)
		Settings.set_guide_hidden(false)
		_close("new")
	if not Stronghold.has_save():
		start.call()
		return
	var s: Dictionary = Stronghold.state
	Modal.ask(self, "Start over?", "%s (%s, %s) is put aside as a copy, and a new stronghold starts on the shore." % [
		s.get("name", "Your stronghold"), StrongholdRules.stage(s), UiKit.plural(s.fighters.size(), "fighter")],
		"Start over", start)


func _resume() -> void:
	if Net.resume_mode() == "host":
		Net.resume()
		_close("hosting")
		return
	Net.resume()
	_waiting = true
	_build()


func _on_net() -> void:
	if not is_inside_tree():
		return
	match Net.status:
		"joined":
			_close("joined")
		"hosting":
			_close("hosting")
		"solo":
			if _waiting:
				_waiting = false
				_build()


func _replay_story() -> void:
	var story := StoryIntro.new()
	story.last_words = "Back"
	add_child(story)


func _refresh_backdrop() -> void:
	if not is_inside_tree():
		return
	var s: Dictionary = Stronghold.state
	_backdrop.stage = StrongholdRules.keep_level(s)
	_backdrop.ruins = StrongholdRules.RUINS.any(func(kind: String) -> bool: return StrongholdRules.is_ruin(s, kind))
	_backdrop.people = s.fighters.values().map(func(f: Dictionary) -> String: return str(f.background))
	_backdrop.queue_redraw()


## A title button: an icon and words, bigger than the game's own buttons.
func _big(text: String, cell: Vector2i, on_press: Callable, variation: String = "") -> Button:
	var b := UiKit.button(text, on_press, variation)
	b.icon = Tiles.texture(cell)
	b.texture_filter = TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", 20)
	b.add_theme_constant_override("h_separation", 8)
	b.add_theme_font_size_override("font_size", UiKit.LARGE if variation == "PrimaryButton" else UiKit.BODY)
	b.custom_minimum_size = Vector2(240 if variation == "PrimaryButton" else 0, 48 if variation == "PrimaryButton" else 40)
	return b


func _press_primary() -> void:
	if _primary != null and is_instance_valid(_primary) and not _primary.disabled:
		_primary.pressed.emit()


func _close(how: String) -> void:
	if not is_inside_tree():
		return
	Stronghold.hold_saves = false
	closed.emit(how)
	queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		for child in get_children() + get_parent().get_children():
			if child is StoryIntro or child is Modal:
				return
		_press_primary()
		get_viewport().set_input_as_handled()
