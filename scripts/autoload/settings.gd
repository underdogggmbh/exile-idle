extends Node
## Settings for this PC only, not part of the shared game: sound, where the window sits, the guide,
## which news this player has seen, this player's name, the last host joined for LAN co-op and the overlay.
## Saved in user://settings.cfg. Available as "Settings".

signal sound_changed
## The overlay's settings changed (on or off, quips, size, place).
signal overlay_changed

const PATH := "user://settings.cfg"
const DEFAULT_VOLUME := 0.5

var volume := DEFAULT_VOLUME
var muted := false
var guide_hidden := false
## The newest news entry this player has seen. Everything newer counts as unread. Kept apart for this PC's own
## stronghold and the one it joins in co-op, whose news count on their own.
var news_seen_id: int:
	get:
		return int(_seen.get(_world(), 0))
var _seen := {"own": 0}
## Status chip kinds this player has clicked once. Until then a chip says its word ("reports 2"), after that
## the icon and the number are enough.
var learned_chips := {}
## This player's name in co-op ("Found by", who did what). Empty: the PC's user name.
var player_name := ""
## The address of the last stronghold this PC joined, and its host's name, to offer it again.
var last_host := ""
var last_host_name := ""
## The story at the start was shown on this PC (it plays once; the title screen replays it).
var intro_seen := false
## Warbands sent from this PC keep going after each win (the toggle on the war table's send bar).
var keep_going := true
## Explanation cards this player has seen (IntroCard), and tabs they have opened (a new tab says "new" until then).
var seen_cards := {}
var visited_tabs := {}
## "host" or "join" while this PC plays together: the game picks it up again after a restart (a crash, a
## pull of a new build), so the LAN session goes on by itself. "" after Stop hosting, Leave or Play alone.
var coop_mode := ""
## The overlay over PoE2 (OverlayWindow): shown or not, with quips or not, its size (0.85, 1 or 1.25), and
## where it sits: a screen and the offset from that screen's top left corner in pixels. Screen -1: not placed
## yet, so it goes on the screen PoE2 most likely runs on. overlay_hello: its first hello was said.
var overlay_on := true
var overlay_quips := true
var overlay_size := 1.0
var overlay_screen := -1
var overlay_offset := Vector2i.ZERO
var overlay_hello := false
## The overlay vanishes while the mouse is near, so it never takes a click from PoE2 (off: it stays, clicks open
## things in the game and drags move it).
var overlay_step_aside := false

var _file := ConfigFile.new()


func _ready() -> void:
	if _file.load(PATH) == OK:
		volume = clampf(float(_file.get_value("sound", "volume", DEFAULT_VOLUME)), 0.0, 1.0)
		muted = bool(_file.get_value("sound", "muted", false))
		guide_hidden = bool(_file.get_value("ui", "guide_hidden", false))
		_seen.own = int(_file.get_value("ui", "news_seen_id", 0))
		if _file.has_section_key("coop", "news_seen_joined"):
			_seen.joined = int(_file.get_value("coop", "news_seen_joined", 0))
		for chip_id in _file.get_value("ui", "learned_chips", []):
			learned_chips[str(chip_id)] = true
		player_name = str(_file.get_value("coop", "player_name", ""))
		last_host = str(_file.get_value("coop", "last_host", ""))
		last_host_name = str(_file.get_value("coop", "last_host_name", ""))
		intro_seen = bool(_file.get_value("ui", "intro_seen", false))
		keep_going = bool(_file.get_value("ui", "keep_going", true))
		for card_key in _file.get_value("ui", "seen_cards", []):
			seen_cards[str(card_key)] = true
		for tab in _file.get_value("ui", "visited_tabs", []):
			visited_tabs[str(tab)] = true
		coop_mode = str(_file.get_value("coop", "mode", ""))
		overlay_on = bool(_file.get_value("overlay", "on", true))
		overlay_quips = bool(_file.get_value("overlay", "quips", true))
		overlay_size = clampf(float(_file.get_value("overlay", "size", 1.0)), 0.7, 1.6)
		overlay_screen = int(_file.get_value("overlay", "screen", -1))
		overlay_offset = _file.get_value("overlay", "offset", Vector2i.ZERO)
		overlay_hello = bool(_file.get_value("overlay", "hello", false))
		overlay_step_aside = bool(_file.get_value("overlay", "step_aside", false))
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


func set_player_name(value: String) -> void:
	player_name = value.strip_edges().left(20)
	save()


func set_last_host(value: String, host_player: String = "") -> void:
	last_host = value
	if host_player != "":
		last_host_name = host_player
	save()


func see_card(card_key: String) -> void:
	seen_cards[card_key] = true
	save()


func visit_tab(tab: String) -> void:
	if not visited_tabs.has(tab):
		visited_tabs[tab] = true
		save()


func set_keep_going(value: bool) -> void:
	keep_going = value
	save()


func set_intro_seen(value: bool) -> void:
	intro_seen = value
	save()


func set_overlay_on(value: bool) -> void:
	overlay_on = value
	overlay_changed.emit()
	save()


func set_overlay_quips(value: bool) -> void:
	overlay_quips = value
	overlay_changed.emit()
	save()


func set_overlay_step_aside(value: bool) -> void:
	overlay_step_aside = value
	overlay_changed.emit()
	save()


func set_overlay_size(value: float) -> void:
	overlay_size = clampf(value, 0.7, 1.6)
	overlay_changed.emit()
	save()


## Where the overlay sits: screen -1 puts it back on its own choice.
func set_overlay_place(screen: int, offset: Vector2i) -> void:
	overlay_screen = screen
	overlay_offset = offset
	overlay_changed.emit()
	save()


func see_overlay_hello() -> void:
	overlay_hello = true
	save()


func set_coop_mode(value: String) -> void:
	if coop_mode != value:
		coop_mode = value
		save()


func mark_news_seen(news_id: int) -> void:
	if news_id > news_seen_id:
		_seen[_world()] = news_id
		save()


## First time on a friend's stronghold: their old news counts as seen, so only what happens from now on is new.
func start_joined_news(newest_id: int) -> void:
	if not _seen.has("joined"):
		_seen.joined = newest_id
		save()


func _world() -> String:
	var hold := get_node_or_null("/root/Stronghold")
	return "joined" if hold != null and hold.get("net_role") == "client" else "own"


func save() -> void:
	if _test_run():
		return
	_file.set_value("sound", "volume", volume)
	_file.set_value("sound", "muted", muted)
	_file.set_value("ui", "guide_hidden", guide_hidden)
	_file.set_value("ui", "news_seen_id", int(_seen.own))
	if _seen.has("joined"):
		_file.set_value("coop", "news_seen_joined", int(_seen.joined))
	_file.set_value("ui", "learned_chips", learned_chips.keys())
	_file.set_value("coop", "player_name", player_name)
	_file.set_value("coop", "last_host", last_host)
	_file.set_value("coop", "last_host_name", last_host_name)
	_file.set_value("ui", "intro_seen", intro_seen)
	_file.set_value("ui", "keep_going", keep_going)
	_file.set_value("ui", "seen_cards", seen_cards.keys())
	_file.set_value("ui", "visited_tabs", visited_tabs.keys())
	_file.set_value("coop", "mode", coop_mode)
	_file.set_value("overlay", "on", overlay_on)
	_file.set_value("overlay", "quips", overlay_quips)
	_file.set_value("overlay", "size", overlay_size)
	_file.set_value("overlay", "screen", overlay_screen)
	_file.set_value("overlay", "offset", overlay_offset)
	_file.set_value("overlay", "hello", overlay_hello)
	_file.set_value("overlay", "step_aside", overlay_step_aside)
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
