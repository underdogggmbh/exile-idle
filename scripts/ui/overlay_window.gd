class_name OverlayWindow
extends Window
## The overlay over PoE2 (docs/DESIGN.md, The overlay): a second, see-through window from the same game that
## sits on top of PoE2's screen and shows OverlayView: what waits, warbands on the road, raiders, what the last
## Ctrl+B item did, and the fighters' quips.
##
## PoE2 comes first, so the window:
## - never takes focus (unfocusable: shown without activating, clicks do not activate it either);
## - takes clicks only on its cards (mouse_passthrough_polygon; on Windows everything outside is not part of
##   the window at all, so clicks there reach PoE2). A click on a card opens that place in the game window, a
##   drag moves the overlay. With "step aside" on it vanishes while the mouse is near instead;
## - shows only while PoE2 is in front (the Ctrl+B helper reports it); without the helper, while the game
##   itself is not in front;
## - never plays a sound and redraws at most once a second.
## PoE2 must run in Windowed Fullscreen (or Windowed) for any overlay to show on top of it.
## Per PC: placement, size and quips live in Settings, nothing in the shared state.

## The window's size before scaling: the cards' width plus a little room, tall enough for every card.
const BASE := Vector2(OverlayView.WIDTH + 12, 600)
## Overlay pixels around the cards where the mouse makes it vanish, and for how long after it leaves.
const DUCK_MARGIN := 24.0
const DUCK_HOLD := 1.2
## News older than this (game seconds) makes no quip: after loading, catching up or joining.
const NEWS_FRESH := 180.0
## A quip waiting while the overlay is hidden (the player was in the game window) is said when PoE2 is back
## in front, if it is not older than this (real seconds).
const PENDING_SECONDS := 120.0
## Real seconds with no warband out before someone says they are bored.
const IDLE_AFTER := 300.0
## Overlay pixels the mouse moves with the button down before a press becomes a drag.
const DRAG_START := 6.0

var view: OverlayView
## Moving it into place: it takes the mouse everywhere and shows a Done button.
var moving := false
## True while the title or the story covers the game. main sets it.
var covered := Callable()
## Screenshots and tests: shown without PoE2 in front.
var always_show := false
## Where clicking a card goes: main.go(link), so the game window shows it.
var open_link := Callable()

var _last_news_id := -1
var _known_runs := {}
var _ducked := false
var _duck_until := 0.0
var _last_quip_at := -INF
var _event_at := {}
var _recent_lines: Array = []
## The best quip that came up while the overlay was hidden: {"event", "news", "speaker", "place", "at"}.
var _pending := {}
var _no_run_since := 0.0
var _poll := 0.0
var _second := 0.0
## A press on the overlay: {"at", "from", "local", "moved"} until the button is let go.
var _drag := {}


func _init() -> void:
	# Hidden first: force_native can only change while the window is not shown.
	visible = false
	title = "Exile Idle overlay"
	force_native = true
	transparent = true
	transparent_bg = true
	borderless = true
	always_on_top = true
	unfocusable = true
	unresizable = true
	wrap_controls = false


func _ready() -> void:
	add_to_group("overlay")
	theme = UiKit.theme()
	view = OverlayView.new()
	view.position = Vector2(6, 6)
	view.on_done = finish_move
	add_child(view)
	view.resized.connect(_update_region)
	view.gui_input.connect(_on_view_input)
	Stronghold.changed.connect(_refresh)
	Settings.overlay_changed.connect(_on_settings)
	ItemBridge.status_changed.connect(_update_shown)
	_last_news_id = _newest_news_id()
	for run_id in Stronghold.state.runs:
		_known_runs[run_id] = true
	_no_run_since = _now()
	_update_shown()


func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.1:
		return
	_poll = 0.0
	_update_shown()
	if not visible:
		return
	if moving or not _drag.is_empty():
		pass
	elif Settings.overlay_step_aside:
		_duck_check()
	else:
		_hover_check()
	# Cards come and go (quips fade out): the clickable part follows them.
	_update_region()
	_second += 0.1
	if _second >= 1.0:
		_second = 0.0
		view.tick(Stronghold.state.clock)
		_idle_check()


# --- Shown or not, and where ------------------------------------------------------

func _should_show() -> bool:
	if moving:
		return true
	if not Settings.overlay_on:
		return false
	if always_show:
		return true
	if covered.is_valid() and covered.call():
		return false
	if ItemBridge.helper_running:
		return ItemBridge.poe_focused
	return not get_tree().root.has_focus()


func _update_shown() -> void:
	var want := _should_show()
	if want == visible:
		return
	if want:
		_place()
		visible = true
		_refresh()
		_greet()
		_say_pending()
	else:
		visible = false
		_ducked = false
		view.modulate.a = 1.0


## The overlay's scale: bigger on bigger screens, times the player's size.
func overlay_scale() -> float:
	var height := float(DisplayServer.screen_get_size(overlay_screen()).y)
	return clampf(height / 1080.0, 1.0, 2.5) * Settings.overlay_size


## The screen it sits on: where the player put it, else the screen the game window is not on (PoE2 runs on
## the other one), else the only one.
func overlay_screen() -> int:
	var count := DisplayServer.get_screen_count()
	if Settings.overlay_screen >= 0 and Settings.overlay_screen < count:
		return Settings.overlay_screen
	var mine := get_tree().root.current_screen
	if count > 1:
		var primary := DisplayServer.get_primary_screen()
		if mine != primary:
			return primary
		return 1 if mine == 0 else 0
	return maxi(mine, 0)


func _place() -> void:
	var s := overlay_scale()
	content_scale_factor = s
	size = Vector2i(BASE * s)
	var screen := overlay_screen()
	var origin := DisplayServer.screen_get_position(screen)
	var area := DisplayServer.screen_get_size(screen)
	var offset := Settings.overlay_offset
	if Settings.overlay_screen < 0 or Settings.overlay_screen != screen:
		# Not placed yet: the left edge, a fifth down, clear of PoE2's buffs and globes.
		offset = Vector2i(roundi(12.0 * s), roundi(area.y * 0.2))
	offset = offset.clamp(Vector2i.ZERO, (area - Vector2i(roundi(OverlayView.WIDTH * s * 0.5), roundi(60.0 * s))).max(Vector2i.ZERO))
	position = origin + offset


func _on_settings() -> void:
	if visible:
		_place()
		_refresh()
	_update_shown()


# --- What it shows ------------------------------------------------------------------

func _refresh() -> void:
	var state: Dictionary = Stronghold.state
	var candidates: Array = []
	_watch_news(state, candidates)
	_watch_runs(state, candidates)
	if not visible:
		_keep_pending(candidates)
		return
	var guide := GuideRules.current(state, ItemBridge.hotkey, ItemBridge.last_error.is_empty())
	view.show_model(OverlayView.model(state, Stronghold.attention(), guide, float(state.clock)))
	_speak_best(candidates)
	_update_region.call_deferred()


func _newest_news_id() -> int:
	var news: Array = Stronghold.state.news
	return int(news[0].id) if not news.is_empty() else -1


## New news since last time: item cards for this PC's own Ctrl+B, and quip candidates.
func _watch_news(state: Dictionary, candidates: Array) -> void:
	var newest := _newest_news_id()
	if newest < _last_news_id:
		# Another stronghold (a new game, joining a friend): start counting from here.
		_last_news_id = newest
		return
	var fresh: Array = []
	for n in state.news:
		if int(n.id) <= _last_news_id:
			break
		fresh.push_front(n)
	_last_news_id = newest
	for n in fresh:
		if float(state.clock) - float(n.get("at", 0.0)) > NEWS_FRESH:
			continue
		var event := Quips.event_of(n)
		if event in Quips.ITEM_EVENTS:
			if NewsBar.other_player(n) != "":
				continue
			if visible:
				view.show_item(n)
		if event != "":
			candidates.append({"event": event, "news": n, "speaker": "", "place": ""})


## A warband the player just sent (not one that went back by itself): someone in it says something.
func _watch_runs(state: Dictionary, candidates: Array) -> void:
	var now_runs := {}
	for run in state.runs.values():
		now_runs[run.id] = true
		if _known_runs.has(run.id) or run.get("auto", false) or run.members.is_empty():
			continue
		var seed_value := int(str(run.id).trim_prefix("r"))
		var who: String = str(run.members[seed_value % run.members.size()].id)
		candidates.append({"event": "send", "news": {"id": seed_value}, "speaker": who,
			"place": str(WorldRules.run_place(run).get("name", "")), "link": {"tab": "War Table", "location": run.location}
				if WorldRules.LOCATIONS.has(str(run.location)) else {"tab": "War Table", "expeditions": true}})
	_known_runs = now_runs
	if not state.runs.is_empty():
		_no_run_since = _now()


func _weight(event: String) -> int:
	return {"big": 3, "normal": 2, "small": 1}.get(Quips.WEIGHT.get(event, "normal"), 2)


## While hidden, the most important candidate waits for PoE2 to be back in front.
func _keep_pending(candidates: Array) -> void:
	for c in candidates:
		if _pending.is_empty() or _weight(c.event) >= _weight(_pending.event) or _now() - float(_pending.at) > PENDING_SECONDS:
			_pending = c.duplicate()
			_pending.at = _now()


func _say_pending() -> void:
	if _pending.is_empty():
		return
	var waiting := _pending
	_pending = {}
	if _now() - float(waiting.at) <= PENDING_SECONDS:
		_speak_best([waiting])


## Of everything that just happened, the most important one may speak (Quips.may_speak).
func _speak_best(candidates: Array) -> void:
	if candidates.is_empty() or not Settings.overlay_quips:
		return
	var best: Dictionary = candidates[0]
	for c in candidates:
		if _weight(c.event) >= _weight(best.event):
			best = c
	var now := _now()
	if not Quips.may_speak(best.event, now - _last_quip_at, now - float(_event_at.get(best.event, -INF))):
		return
	var state: Dictionary = Stronghold.state
	var who: String = best.speaker if best.speaker != "" else Quips.speaker(state, best.news, best.event)
	if not state.fighters.has(who):
		return
	var f: Dictionary = state.fighters[who]
	var place: String = best.place if best.place != "" else Quips.place_of(state, best.news)
	var text := Quips.line(best.event, int(best.news.get("id", 0)), str(f.background), place, _recent_lines)
	if text == "":
		return
	var link: Dictionary = best.news.get("link", {})
	if best.has("link"):
		link = best.link
	if link.is_empty():
		link = {"tab": "Company", "fighter": who}
	say({"name": Quips.first_name(str(f.name)), "background": str(f.background), "line": text, "link": link})
	_event_at[best.event] = now


## Shows a quip and remembers it, so the same line does not come back soon.
func say(quip: Dictionary) -> void:
	view.show_quip(quip)
	_last_quip_at = _now()
	_recent_lines.push_front(str(quip.line))
	if _recent_lines.size() > 8:
		_recent_lines.resize(8)
	_update_region.call_deferred()


## The first time this PC sees the overlay: hello, and where to move or hide it.
func _greet() -> void:
	if Settings.overlay_hello or Stronghold.state.fighters.is_empty():
		return
	Settings.see_overlay_hello()
	var f: Dictionary = Stronghold.state.fighters.values()[0]
	say({"name": Quips.first_name(str(f.name)), "background": str(f.background),
		"line": Quips.line("hello", 0, str(f.background)),
		"hint": "Drag me anywhere. Click a card to open it in the game. Size and quips: the overlay button at the top of the game."})


## Nobody out for a while and fighters ready: someone at home grumbles, now and then.
func _idle_check() -> void:
	var state: Dictionary = Stronghold.state
	if not state.runs.is_empty() or _now() - _no_run_since < IDLE_AFTER:
		return
	if GuideRules.current(state).get("kind", "") == "step":
		return
	var ready: Array = Stronghold.ready_fighters()
	if ready.is_empty():
		return
	var seed_value := int(_now() / 60.0)
	_speak_best([{"event": "idle", "news": {"id": seed_value}, "speaker": str(ready[seed_value % ready.size()]), "place": ""}])


# --- Out of the way ------------------------------------------------------------------

## The cards on screen, in screen pixels.
func cards_on_screen() -> Rect2:
	var bounds := view.cards_bounds()
	if not bounds.has_area():
		return Rect2()
	var s := content_scale_factor
	return Rect2(Vector2(position) + (view.position + bounds.position) * s, bounds.size * s)


## The mouse over the cards: the one under it lights up and the first card says what clicking does.
func _hover_check() -> void:
	if _ducked:
		_ducked = false
		view.modulate.a = 1.0
	var cards := cards_on_screen()
	var mouse := Vector2(DisplayServer.mouse_get_position())
	if cards.has_area() and cards.has_point(mouse):
		view.set_hover((mouse - Vector2(position)) / content_scale_factor - view.position)
	else:
		view.set_hover(null)


## With "step aside" on (Settings.overlay_step_aside): the mouse near the cards makes them vanish and let every
## click through, and they come back a moment after it left.
func _duck_check() -> void:
	var cards := cards_on_screen()
	if not cards.has_area():
		return
	var near := cards.grow(DUCK_MARGIN * content_scale_factor).has_point(Vector2(DisplayServer.mouse_get_position()))
	if near:
		_duck_until = _now() + DUCK_HOLD
	var want := near or _now() < _duck_until
	if want == _ducked:
		return
	_ducked = want
	if want:
		view.modulate.a = 0.0
	else:
		view.create_tween().tween_property(view, "modulate:a", 1.0, 0.3)
	_update_region()


## Clicks land only on the cards (all of them while moving, none while out of the way). Set only when it
## changed: on Windows it is the window's shape.
func _update_region() -> void:
	if not visible or view == null:
		return
	var polygon := PackedVector2Array()
	var bounds := view.cards_bounds()
	if moving:
		pass
	elif _ducked or not bounds.has_area():
		# A tiny corner: on Windows the rest is not part of the window, so it neither shows nor takes clicks.
		polygon = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)])
	else:
		var s := content_scale_factor
		var r := Rect2((view.position + bounds.position) * s, bounds.size * s).grow(1.0)
		polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	if polygon != mouse_passthrough_polygon:
		mouse_passthrough_polygon = polygon


# --- Moving it --------------------------------------------------------------------------

## Shows the overlay even without PoE2 in front, with a Done button, so it can be dragged into place from the
## game window. Dragging works any time without this; this is for when PoE2 is not running.
func start_move() -> void:
	moving = true
	_ducked = false
	view.modulate.a = 1.0
	view.moving = true
	_update_shown()
	_place()
	_refresh()
	_update_region()


func finish_move() -> void:
	if not moving:
		return
	moving = false
	_drag = {}
	view.moving = false
	_keep_place()
	_refresh()
	_update_shown()


## Remembers where the overlay is now: its screen and the offset from that screen's corner.
func _keep_place() -> void:
	var screen := DisplayServer.get_screen_from_rect(Rect2(cards_on_screen().position, Vector2(4, 4)))
	if screen < 0:
		screen = current_screen
	Settings.set_overlay_place(screen, position - DisplayServer.screen_get_position(screen))


## Press and let go on a card: the game window goes there (PoE2 keeps the focus). Press and drag: the whole
## overlay moves (screen coordinates, so it can go to another screen too) and stays where it is let go.
func _on_view_input(event: InputEvent) -> void:
	var mouse := DisplayServer.mouse_get_position()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = {"at": mouse, "from": mouse - position, "local": event.position, "moved": false}
		elif not _drag.is_empty():
			var was: Dictionary = _drag
			_drag = {}
			if was.moved:
				_keep_place()
			elif open_link.is_valid():
				var link := view.link_at(was.local)
				if not link.is_empty():
					open_link.call(link)
	elif event is InputEventMouseMotion and not _drag.is_empty():
		if not _drag.moved and Vector2(mouse - Vector2i(_drag.at)).length() > DRAG_START * content_scale_factor:
			_drag.moved = true
		if _drag.moved:
			position = mouse - Vector2i(_drag.from)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
