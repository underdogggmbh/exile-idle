class_name OverlayView
extends VBoxContainer
## What the overlay over PoE2 shows (OverlayWindow puts it on screen): a stack of small cards at the edge of
## PoE2's screen, read in a glance.
## - The glance card: what waits for you (icons and counts) or "Nothing waits" and when the next thing happens;
##   during the first steps, the next step too.
## - One card per warband out: where, how long, and a little track where the warband walks out to the place,
##   fights, and walks home.
## - Raiders on their way: from where, when, and whether the walls hold.
## - For a few seconds: what the item you just sent with Ctrl+B did, and a fighter's quip.
## Every card (and every line of what waits) carries a link: clicking it opens that place in the game window.
## The window does the clicking and dragging (OverlayWindow); this view says what is where (link_at) and
## lights up the card under the mouse (set_hover).

## The cards' width in overlay pixels (the window scales them).
const WIDTH := 264
const MAX_RUNS := 3
## Lines of "what waits" before "and N more".
const MAX_WAITING := 3
## The warband reaches the place and fights in this part of the trip (fraction of the whole run).
const FIGHT_FROM := 0.45
const FIGHT_TO := 0.55
const ITEM_SECONDS := 9.0
const CARD_ALPHA := 0.9

## Move mode: a frame and a Done button, so the player can drag the overlay into place.
var moving := false
var on_done := Callable()

var _model := {}
var _key := ""
var _persistent: VBoxContainer
var _transient: VBoxContainer
var _move_card: Control
## Per run id: {"track", "time"} to update once a second without rebuilding.
var _run_parts := {}
var _raid_time: Label
var _next_time: Label
var _hover_hint: Label
var _hint_card: Control
var _hovered: Control


## What to show, from the state alone (no autoloads), so tests can check it:
## {"waiting": [{icon, count, tone, text}], "next": seconds or -1, "runs": [...], "raid": {} or {...}, "guide": {}}.
## attention: Stronghold.attention(); guide: GuideRules.current(); shown only during the first steps or when
## nothing is going on.
static func model(state: Dictionary, attention: Array, guide: Dictionary, now: float) -> Dictionary:
	var waiting: Array = []
	for entry in attention:
		# Raiders have their own card.
		if int(entry.get("count", 0)) > 0 and str(entry.get("id", "")) != "raid":
			waiting.append({"icon": str(entry.get("icon", "unknown")), "count": int(entry.count), "tone": str(entry.tone),
				"text": str(entry.text), "link": entry.get("link", {})})
	var next := -1.0
	var runs: Array = []
	for run in state.get("runs", {}).values():
		var place: Dictionary = WorldRules.run_place(run)
		var span := maxf(float(run.end) - float(run.start), 1.0)
		var progress := clampf((now - float(run.start)) / span, 0.0, 1.0)
		var phase := "out" if progress < FIGHT_FROM else ("fight" if progress < FIGHT_TO else "back")
		runs.append({"id": str(run.id), "name": str(place.get("name", "Far lands")),
			"icon": WorldRules.KIND_ICONS.get(str(place.get("kind", "")), Tiles.WAYSTONE), "progress": progress, "phase": phase,
			"start": float(run.start), "end": float(run.end), "left": maxf(float(run.end) - now, 0.0),
			"repeat": bool(run.get("repeat", false)), "wins": int(run.get("streak", {}).get("wins", 0)),
			"members": run.members.size(), "link": {"tab": "War Table", "location": run.location}
				if WorldRules.LOCATIONS.has(str(run.location)) else {"tab": "War Table", "expeditions": true}})
		next = float(run.end) - now if next < 0.0 else minf(next, float(run.end) - now)
	runs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.end) < float(b.end))
	for b in state.get("buildings", {}).values():
		if not b.get("build", {}).is_empty():
			var left := float(b.build.end) - now
			next = left if next < 0.0 else minf(next, left)
	var raid := {}
	var incoming: Dictionary = state.get("raid", {}).get("incoming", {})
	if not incoming.is_empty():
		var verdict := RaidRules.verdict(float(incoming.get("hold", 0.0)))
		var source: Dictionary = WorldRules.LOCATIONS.get(str(incoming.get("source", "")), {})
		raid = {"name": str(source.get("name", incoming.place.name)), "left": maxf(float(incoming.arrive) - now, 0.0), "start": float(incoming.seen),
			"end": float(incoming.arrive), "hold": float(incoming.get("hold", 0.0)), "word": verdict[0], "tone": verdict[1],
			"link": {"tab": "Stronghold", "building": "walls"}}
		next = raid.left if next < 0.0 else minf(next, raid.left)
	var show_guide: bool = not guide.is_empty() and (guide.get("kind", "") == "step" or (waiting.is_empty() and runs.is_empty()))
	return {"waiting": waiting, "next": next, "runs": runs, "raid": raid, "guide": guide if show_guide else {}}


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 6)
	# The view takes the mouse (the window clicks and drags with it); everything inside lets it through.
	mouse_filter = MOUSE_FILTER_STOP
	_persistent = VBoxContainer.new()
	_persistent.add_theme_constant_override("separation", 6)
	_persistent.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_persistent)
	_transient = VBoxContainer.new()
	_transient.add_theme_constant_override("separation", 6)
	_transient.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_transient)
	# Below everything, so nothing moves when it shows: what clicking and dragging do, while the mouse is here.
	var hint := _card(Tiles.PANEL)
	hint.set_meta("kind", "hint")
	_hover_hint = UiKit.label("Click a card: open it in the game.\nDrag: move me.", UiKit.SMALL, Tiles.TEXT_DIM)
	hint.add_child(_hover_hint)
	hint.visible = false
	add_child(hint)
	_hint_card = hint


## Shows a new model. Rebuilds the cards only when what they say changed; times and tracks move in tick().
func show_model(m: Dictionary) -> void:
	_model = m
	var key := _key_of(m)
	if key == _key:
		tick(-1.0)
		return
	_key = key
	_rebuild()


## Once a second: the times count down and the warbands walk. now: the game clock (-1: keep the last).
func tick(now: float) -> void:
	if now >= 0.0:
		for run in _model.get("runs", []):
			var span := maxf(float(run.end) - float(run.start), 1.0)
			run.progress = clampf((now - float(run.start)) / span, 0.0, 1.0)
			run.phase = "out" if run.progress < FIGHT_FROM else ("fight" if run.progress < FIGHT_TO else "back")
			run.left = maxf(float(run.end) - now, 0.0)
		if not _model.get("raid", {}).is_empty():
			_model.raid.left = maxf(float(_model.raid.end) - now, 0.0)
	for run in _model.get("runs", []):
		var parts: Dictionary = _run_parts.get(run.id, {})
		if parts.is_empty():
			continue
		(parts.time as Label).text = UiKit.duration(float(run.left))
		var track: RunTrack = parts.track
		track.progress = float(run.progress)
		track.queue_redraw()
	if _raid_time != null and is_instance_valid(_raid_time) and not _model.get("raid", {}).is_empty():
		_raid_time.text = UiKit.duration(float(_model.raid.left))
	if _next_time != null and is_instance_valid(_next_time):
		var next := _soonest()
		_next_time.text = "next %s" % UiKit.duration(next) if next >= 0.0 else ""


func _soonest() -> float:
	var next := -1.0
	for run in _model.get("runs", []):
		next = float(run.left) if next < 0.0 else minf(next, float(run.left))
	if not _model.get("raid", {}).is_empty():
		next = float(_model.raid.left) if next < 0.0 else minf(next, float(_model.raid.left))
	if next < 0.0:
		return float(_model.get("next", -1.0))
	var builds := float(_model.get("next", -1.0))
	return next if builds < 0.0 else minf(next, builds)


## A fighter's quip: {"name", "background", "line", "hint"}. Shows for Quips.SHOW_SECONDS (longer with a hint).
func show_quip(quip: Dictionary) -> void:
	var card := _card(Tiles.PANEL_LIGHT, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(row)
	var face := UiKit.icon(Tiles.portrait_cell(str(quip.get("background", "castaway"))), 30, "",
		Tiles.portrait_tint(str(quip.get("background", "castaway"))))
	face.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(face)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(UiKit.label(str(quip.get("name", "")), UiKit.SMALL, Tiles.GOLD))
	var said := UiKit.label(str(quip.get("line", "")), UiKit.BODY, Tiles.TEXT)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(said)
	if str(quip.get("hint", "")) != "":
		var hint := UiKit.label(str(quip.hint), UiKit.SMALL, Tiles.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(hint)
	# One quip at a time: a new one replaces the last.
	for child in _transient.get_children():
		if child.get_meta("kind", "") == "quip":
			child.queue_free()
	card.set_meta("kind", "quip")
	card.set_meta("link", quip.get("link", {}))
	_add_transient(card, Quips.SHOW_SECONDS + (8.0 if str(quip.get("hint", "")) != "" else 0.0))


## What an item sent with Ctrl+B did, from its news entry (the same icons as the news bar).
func show_item(news: Dictionary) -> void:
	var card := _card(Tiles.PANEL, true)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(col)
	var parts: Array = news.get("parts", [])
	if parts.is_empty():
		var text := UiKit.label(str(news.get("text", "")), UiKit.BODY)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(text)
	else:
		var row := NewsBar.parts_row(parts, UiKit.BODY, true)
		col.add_child(row)
	var action: Dictionary = news.get("action", {})
	var hint := str(action.get("label", "")) if not action.is_empty() else ""
	if hint != "":
		col.add_child(UiKit.label("In the game: %s" % hint, UiKit.SMALL, Tiles.TEXT_DIM))
	for child in _transient.get_children():
		if child.get_meta("kind", "") == "item":
			child.queue_free()
	card.set_meta("kind", "item")
	card.set_meta("link", news.get("link", {}))
	_add_transient(card, ITEM_SECONDS)


## Every visible card's rectangle in this view's coordinates: the window takes clicks only there.
func card_rects() -> Array:
	var rects: Array = []
	for holder in [_persistent, _transient]:
		for child in holder.get_children():
			var c := child as Control
			if c != null and c.visible and not c.is_queued_for_deletion() and c.size.y > 0.0:
				rects.append(Rect2(c.position + holder.position, c.size))
	if _hint_card != null and _hint_card.visible and _hint_card.size.y > 0.0:
		rects.append(Rect2(_hint_card.position, _hint_card.size))
	return rects


## Where clicking at this point (view coordinates) goes in the game: the link of the smallest card or line
## under it, or {}.
func link_at(point: Vector2) -> Dictionary:
	var best := {}
	var best_area := INF
	var stack: Array = [_persistent, _transient]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		var c := node as Control
		if c == null or not c.is_visible_in_tree() or not c.has_meta("link"):
			continue
		var link: Dictionary = c.get_meta("link")
		var rect := Rect2(c.global_position - global_position, c.size)
		if not link.is_empty() and rect.has_point(point) and rect.get_area() < best_area:
			best = link
			best_area = rect.get_area()
	return best


## The card under the mouse lights up and the first card says what clicking and dragging do. point: view
## coordinates, or null when the mouse is elsewhere.
func set_hover(point: Variant) -> void:
	var card: Control = null
	if point != null:
		for holder in [_persistent, _transient]:
			for child in holder.get_children():
				var c := child as Control
				if c != null and c.visible and Rect2(c.position + holder.position, c.size).has_point(point):
					card = c
	_hint_card.visible = point != null and not moving
	if card == _hovered:
		return
	_light(_hovered, false)
	_hovered = card
	_light(card, true)


## A card the mouse is on gets a thin gold frame, if clicking it goes somewhere.
func _light(card: Control, on: bool) -> void:
	if card == null or not is_instance_valid(card):
		return
	var style := card.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return
	if not card.has_meta("rest"):
		card.set_meta("rest", [style.border_color, style.border_width_left])
	var rest: Array = card.get_meta("rest")
	var lit: bool = on and card.get_meta("kind", "") != "move"
	style.border_width_top = 2 if lit else 0
	style.border_width_right = 2 if lit else 0
	style.border_width_bottom = 2 if lit else 0
	style.border_width_left = maxi(int(rest[1]), 2) if lit else int(rest[1])
	style.border_color = Tiles.GOLD if lit else rest[0]


## The cards' outer bounds in this view's coordinates, or an empty rectangle.
func cards_bounds() -> Rect2:
	var out := Rect2()
	for r in card_rects():
		out = r if not out.has_area() else out.merge(r)
	return out


# --- Cards ----------------------------------------------------------------------

func _key_of(m: Dictionary) -> String:
	var runs := PackedStringArray()
	for run in m.get("runs", []):
		runs.append("%s/%s/%d/%s" % [run.id, run.name, run.wins, run.repeat])
	var waiting := PackedStringArray()
	for w in m.get("waiting", []):
		waiting.append("%s%d%s%s" % [w.icon, w.count, w.tone, w.text])
	var raid: Dictionary = m.get("raid", {})
	return "|".join([",".join(runs), ",".join(waiting), raid.get("name", ""), raid.get("word", ""),
		m.get("guide", {}).get("short", m.get("guide", {}).get("text", "")), moving, m.get("next", -1.0) >= 0.0])


func _rebuild() -> void:
	UiKit.clear(_persistent)
	_run_parts.clear()
	_raid_time = null
	_next_time = null
	_hovered = null
	if moving:
		_persistent.add_child(_move_header())
	_persistent.add_child(_glance_card())
	var runs: Array = _model.get("runs", [])
	for i in mini(runs.size(), MAX_RUNS):
		_persistent.add_child(_run_card(runs[i]))
	if not _model.get("raid", {}).is_empty():
		_persistent.add_child(_raid_card(_model.raid))
	tick(-1.0)


## A dark card with a little room inside. accent: a gold edge on the left (quips and items).
func _card(color: Color, accent: bool = false) -> PanelContainer:
	var card := PanelContainer.new()
	var style := UiKit.box(Color(color, CARD_ALPHA), 6, 0)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	if accent:
		style.border_color = Tiles.GOLD
		style.border_width_left = 3
	card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(WIDTH, 0)
	return card


func _glance_card() -> Control:
	var card := _card(Tiles.PANEL)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(row)
	# What waits, in words: the first few kinds, each with its icon (the same as the game's status chips).
	var waiting: Array = _model.get("waiting", [])
	if waiting.is_empty():
		row.add_child(UiKit.icon(Tiles.CAMPFIRE_ICON, 18))
		row.add_child(UiKit.short_label("Nothing waits", UiKit.BODY, Tiles.TEXT_DIM))
		row.set_meta("link", {"tab": "War Table"})
	else:
		_waiting_line(row, waiting[0])
	_next_time = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_next_time.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_next_time)
	for i in range(1, mini(waiting.size(), MAX_WAITING)):
		var more := HBoxContainer.new()
		more.add_theme_constant_override("separation", 6)
		more.mouse_filter = MOUSE_FILTER_IGNORE
		col.add_child(more)
		_waiting_line(more, waiting[i])
	if waiting.size() > MAX_WAITING:
		col.add_child(UiKit.label("and %d more in the game" % (waiting.size() - MAX_WAITING), UiKit.SMALL, Tiles.TEXT_DIM))
	var guide: Dictionary = _model.get("guide", {})
	if not guide.is_empty():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		col.add_child(line)
		var mark := UiKit.icon(guide.get("cell", Tiles.UNKNOWN), 18)
		mark.size_flags_vertical = SIZE_SHRINK_BEGIN
		line.add_child(mark)
		var next_step := UiKit.label(("Next: " if guide.get("kind", "") == "step" else "Goal: ") + str(guide.get("short", guide.text)),
			UiKit.BODY, Tiles.GOLD)
		next_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		next_step.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(next_step)
		line.set_meta("link", guide.get("link", {}))
	return card


func _waiting_line(row: HBoxContainer, w: Dictionary) -> void:
	row.set_meta("link", w.get("link", {}))
	var tone := str(w.tone)
	row.add_child(UiKit.icon(Tiles.named(str(w.icon)), 18, "", UiKit.tone_color(tone) if tone in ["bad", "warn"] else Color.WHITE))
	row.add_child(UiKit.short_label(str(w.text), UiKit.BODY, UiKit.tone_color(tone) if tone in ["bad", "warn"] else Tiles.TEXT))


func _run_card(run: Dictionary) -> Control:
	var card := _card(Tiles.PANEL)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(row)
	row.add_child(UiKit.icon(run.icon, 18))
	row.add_child(UiKit.short_label(str(run.name), UiKit.BODY, Tiles.TEXT))
	if run.repeat:
		# Keep going: the loop, and the wins so far.
		var loop := UiKit.loop(14, Tiles.GOOD)
		loop.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(loop)
		if int(run.wins) > 0:
			row.add_child(UiKit.label("x%d" % int(run.wins), UiKit.SMALL, Tiles.GOOD))
	var time := UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	row.add_child(time)
	var track := RunTrack.new()
	track.place_icon = run.icon
	track.progress = float(run.progress)
	col.add_child(track)
	_run_parts[run.id] = {"track": track, "time": time}
	card.set_meta("link", run.get("link", {}))
	return card


func _raid_card(raid: Dictionary) -> Control:
	var card := _card(Tiles.PANEL)
	var style: StyleBoxFlat = card.get_theme_stylebox("panel")
	style.border_color = UiKit.tone_color(str(raid.tone))
	style.border_width_left = 3
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(row)
	var shield := UiKit.shield(float(raid.hold), 20)
	shield.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(shield)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(UiKit.short_label(str(raid.name), UiKit.BODY, Tiles.TEXT))
	var verdict := {"good": "Raiders: the walls hold", "warn": "Raiders: the walls may hold", "bad": "Raiders: the walls may fall"}
	words.add_child(UiKit.label(verdict.get(str(raid.tone), str(raid.word)), UiKit.SMALL, UiKit.tone_color(str(raid.tone))))
	_raid_time = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_raid_time.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(_raid_time)
	card.set_meta("link", raid.get("link", {}))
	return card


func _move_header() -> Control:
	var card := _card(Tiles.PANEL_LIGHT, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var words := UiKit.label("Drag me where PoE2 has room, then Done.", UiKit.BODY, Tiles.GOLD)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	var done := UiKit.primary("Done", func() -> void:
		if on_done.is_valid():
			on_done.call())
	done.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(done)
	_move_card = card
	card.set_meta("kind", "move")
	return card


## Fades a card in, keeps it for some seconds, fades it out.
func _add_transient(card: Control, seconds: float) -> void:
	card.modulate.a = 0.0
	_transient.add_child(card)
	var tween := card.create_tween()
	tween.tween_property(card, "modulate:a", 1.0, 0.25)
	tween.tween_interval(seconds)
	tween.tween_property(card, "modulate:a", 0.0, 0.6)
	tween.tween_callback(card.queue_free)


## Out to the place and home again: a dotted road from home (left) to the place (right). The warband walks
## out, fights at the place (crossed swords), and walks back.
class RunTrack extends Control:
	var progress := 0.0
	var place_icon := Tiles.UNKNOWN

	func _init() -> void:
		custom_minimum_size = Vector2(0, 18)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h := size.y
		var icon := h - 2.0
		var left := icon + 4.0
		var right := size.x - icon - 4.0
		var mid := h * 0.5
		Glyph.draw_tile(self, Tiles.CAMPFIRE_ICON, Rect2(Vector2(0, 1), Vector2(icon, icon)), Color(Tiles.TEXT, 0.8))
		Glyph.draw_tile(self, place_icon, Rect2(Vector2(size.x - icon, 1), Vector2(icon, icon)), Color(Tiles.TEXT, 0.8))
		var x := left
		while x < right:
			draw_line(Vector2(x, mid), Vector2(minf(x + 3.0, right), mid), Color(Tiles.TEXT_DIM, 0.6), 1.0)
			x += 7.0
		var fighting := progress >= OverlayView.FIGHT_FROM and progress < OverlayView.FIGHT_TO
		var t := progress / 0.5 if progress < 0.5 else (1.0 - progress) / 0.5
		var at := lerpf(left, right, clampf(t, 0.0, 1.0))
		if fighting:
			Glyph.draw_tile(self, Tiles.FIGHT, Rect2(Vector2(right - icon, 0), Vector2(icon, icon)), Color.WHITE)
		else:
			# Faces the way it walks: out to the right, home to the left.
			var rect := Rect2(Vector2(at - icon * 0.5, 1), Vector2(icon, icon))
			if progress >= 0.5:
				draw_set_transform(Vector2(rect.position.x * 2.0 + icon, 0), 0.0, Vector2(-1, 1))
			Glyph.draw_tile(self, Tiles.WARBAND, rect, Tiles.GOLD)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
