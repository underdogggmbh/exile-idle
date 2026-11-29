extends Node
## Settings for this PC only, not part of the shared game: sound, where the window sits, the guide,
## which news this player has seen. Saved in user://settings.cfg. Available as "Settings".

signal sound_changed

const PATH := "user://settings.cfg"
const DEFAULT_VOLUME := 0.5

var volume := DEFAULT_VOLUME
var muted := false
var guide_hidden := false
## The newest news entry this player has seen. Everything newer counts as unread.
var news_seen_id := 0
## Status chip kinds this player has clicked once. Until then a chip says its word ("reports 2"), after that
## the icon and the number are enough.
var learned_chips := {}

var _file := ConfigFile.new()


func _ready() -> void:
	if _file.load(PATH) == OK:
		volume = clampf(float(_file.get_value("sound", "volume", DEFAULT_VOLUME)), 0.0, 1.0)
		muted = bool(_file.get_value("sound", "muted", false))
		guide_hidden = bool(_file.get_value("ui", "guide_hidden", false))
		news_seen_id = int(_file.get_value("ui", "news_seen_id", 0))
		for chip_id in _file.get_value("ui", "learned_chips", []):
			learned_chips[str(chip_id)] = true
	_place_window.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	muted = volume <= 0.0
	sound_changed.emit()
	save()


func set_muted(value: bool) -> void:
	muted = value
	if not muted and volume <= 0.0:
		volume = DEFAULT_VOLUME
	sound_changed.emit()
	save()


func set_guide_hidden(value: bool) -> void:
	guide_hidden = value
	save()


func learn_chip(chip_id: String) -> void:
	if learned_chips.has(chip_id):
		return
	learned_chips[chip_id] = true
	save()


func mark_news_seen(news_id: int) -> void:
	if news_id > news_seen_id:
		news_seen_id = news_id
		save()


func save() -> void:
	if _test_run():
		return
	_file.set_value("sound", "volume", volume)
	_file.set_value("sound", "muted", muted)
	_file.set_value("ui", "guide_hidden", guide_hidden)
	_file.set_value("ui", "news_seen_id", news_seen_id)
	_file.set_value("ui", "learned_chips", learned_chips.keys())
	if _window_managed():
		var window := get_window()
		_file.set_value("window", "screen", window.current_screen)
		_file.set_value("window", "maximized", window.mode == Window.MODE_MAXIMIZED)
		if window.mode == Window.MODE_WINDOWED:
			_file.set_value("window", "position", window.position)
			_file.set_value("window", "size", window.size)
	_file.save(PATH)


## Opens the game where it was last time. On the very first start with two screens,
## it opens maximized on the screen that is not the main one, since PoE2 runs there.
func _place_window() -> void:
	if not _window_managed():
		return
	var window := get_window()
	var screen := int(_file.get_value("window", "screen", -1))
	if screen >= 0 and screen < DisplayServer.get_screen_count():
		if _file.has_section_key("window", "position"):
			var pos: Vector2i = _file.get_value("window", "position")
			var area := DisplayServer.screen_get_usable_rect(screen)
			if area.has_point(pos + Vector2i(40, 40)):
				window.size = _file.get_value("window", "size", window.size)
				window.position = pos
		if bool(_file.get_value("window", "maximized", false)):
			window.current_screen = screen
			window.mode = Window.MODE_MAXIMIZED
		return
	if DisplayServer.get_screen_count() > 1:
		window.current_screen = 1 if DisplayServer.get_primary_screen() == 0 else 0
		window.mode = Window.MODE_MAXIMIZED


## Not for headless runs, tests or screenshots with a set size.
func _window_managed() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return not ("--resolution" in OS.get_cmdline_args() or _test_run())


## Tests and screenshot scripts never touch the player's settings file.
func _test_run() -> bool:
	var args := OS.get_cmdline_args()
	return "-s" in args or "--script" in args
