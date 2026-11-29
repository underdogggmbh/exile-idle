class_name NewsBar
extends PanelContainer
## The line along the bottom: the most important news of the last minute as icons and numbers
## ("[flag] Ashford Village [coin]+70 [food]+25"), its one-click action (Equip, Send again, Pay), and the
## scroll that opens all news with a count of what you have not seen. The sentence is the tooltip.
## Short messages, like why a click did nothing, show here too. It has its own space, so it never covers a button.

signal navigate(link: Dictionary)
signal feed_requested

const KIND_TONES := {
	"upgrade": "good", "win": "good", "level": "good", "loss": "bad", "bad": "bad", "built": "good", "keep": "good",
	"item": "info", "healed": "info", "scouts": "info", "info": "info", "raid": "bad", "raid_safe": "info",
}
const MESSAGE_SECONDS := 5.0

var _lead: HBoxContainer
var _line: HBoxContainer
var _text: Label
var _age: Label
var _action: Button
var _feed_button: Button
var _feed_badge: PanelContainer
var _shown := {}
## What the bar shows now, so the once-a-second tick only rebuilds it when something changed.
var _key := ""
var _message := ""
var _message_tone := "warn"
var _message_until := 0.0
var _ticker := Timer.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, 38)
	var style := UiKit.box(Tiles.PANEL, 0, 0)
	style.content_margin_left = 14
	style.content_margin_right = 14
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	_lead = HBoxContainer.new()
	row.add_child(_lead)
	# The news itself: icons and numbers when the news has them, else the sentence. Click to go there.
	var holder := HBoxContainer.new()
	holder.size_flags_horizontal = SIZE_EXPAND_FILL
	holder.clip_contents = true
	holder.mouse_filter = MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	holder.gui_input.connect(_on_text_input)
	row.add_child(holder)
	_line = HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	_line.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(_line)
	_text = UiKit.short_label("", UiKit.BODY)
	_text.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(_text)
	_age = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	_age.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_age)
	# A normal button: the screen above has the one green button.
	_action = UiKit.button("", _on_action)
	_action.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_action)
	_feed_button = UiKit.quiet("", func() -> void: feed_requested.emit())
	_feed_button.icon = Tiles.texture(Tiles.REPORT)
	_feed_button.add_theme_constant_override("icon_max_width", 20)
	_feed_button.custom_minimum_size = Vector2(44, 30)
	_feed_button.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_feed_button)

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_refresh)
	add_child(_ticker)
	Stronghold.news_added.connect(func(entry: Dictionary) -> void:
		if Stronghold.catching_up:
			return
		_message = ""
		_key = ""
		_refresh()
		# Routine news (a warband that keeps going won again) changes the line without drawing the eye.
		if not entry.get("quiet", false):
			UiKit.flash(self))
	Stronghold.notice.connect(show_message)
	Stronghold.changed.connect(func() -> void:
		_key = ""
		_refresh())
	_refresh()


## A short message for right now. Not kept in the news.
func show_message(text: String, tone: String = "warn") -> void:
	_message = text
	_message_tone = tone
	_message_until = Time.get_ticks_msec() / 1000.0 + MESSAGE_SECONDS
	_key = ""
	_refresh()
	UiKit.flash(self)


## Whether a news action still makes sense, so stale buttons disappear.
static func action_possible(action: Dictionary) -> bool:
	match action.get("type", ""):
		"equip":
			var f: Dictionary = Stronghold.state.fighters.get(action.fighter, {})
			return not f.is_empty() and Stronghold.state.armory.has(action.item) and Stronghold.worn_by(action.item) == ""
		"keep_going":
			return Stronghold.state.runs.has(action.run) and bool(Stronghold.state.runs[action.run].get("repeat", false)) != bool(action.on)
		"buy_back":
			return Stronghold.state.sold.any(func(e: Dictionary) -> bool: return str(e.item.id) == action.item)
		"send_run":
			return action.members.all(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
		"learn", "level_skill", "support":
			var f: Dictionary = Stronghold.state.fighters.get(action.fighter, {})
			return not f.is_empty() and Stronghold.state.armory.has(action.item)
		"tribute":
			var incoming: Dictionary = Stronghold.state.raid.incoming
			return not incoming.is_empty() and is_equal_approx(float(action.get("raid", -1.0)), float(incoming.seen)) \
				and Stronghold.state.gold >= int(incoming.tribute) and float(incoming.hold) < RaidRules.HOLD_ENOUGH
	return false


## In co-op: the other player's name when they did this, else "".
static func other_player(entry: Dictionary) -> String:
	var by := str(entry.get("by", ""))
	return by if by != "" and by != Stronghold.local_player and Net.status != "solo" else ""


## Runs a news action and says what happened.
static func run_action(action: Dictionary, bar: NewsBar) -> void:
	Stronghold.when_done(Stronghold.apply(action), func(result: Dictionary) -> void:
		if result.get("ok", false) and action.type == "send_run" and is_instance_valid(bar):
			bar.show_message("Warband sent to %s again." % WorldRules.place(action.location).get("name", "the same place"), "good")
		elif result.get("ok", false) and action.type == "keep_going" and is_instance_valid(bar):
			bar.show_message("They come home after this trip." if not action.on else "They keep going.", "good"))


## A news entry's parts as a row of icons, names and numbers. See Stronghold._news for the shapes.
## wrap: a flowing row that breaks into lines (the news feed), else one line (the bar).
static func parts_row(parts: Array, font_size: int = UiKit.BODY, wrap: bool = false) -> Container:
	var row: Container = HFlowContainer.new() if wrap else HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_theme_constant_override("h_separation", 6)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var px := font_size + 4
	for part in parts:
		var c: Control = null
		match str(part[0]):
			"icon":
				var tint := Tiles.GOLD if str(part[1]) in ["warband", "time"] else Color.WHITE
				c = UiKit.icon(Tiles.named(str(part[1])), px, "", tint)
			"cell":
				c = UiKit.icon(Vector2i(int(part[1]), int(part[2])), px)
			"gem":
				c = Glyph.make("gem", Vector2(px, px), {"color": str(part[1]), "level": int(part[2])})
			"text":
				c = UiKit.label(str(part[1]), font_size, Tiles.TEXT)
			"word":
				c = UiKit.label(str(part[1]), font_size, UiKit.tone_color(str(part[2])) if part.size() > 2 else Tiles.TEXT_DIM)
			"res":
				var amount := int(part[2])
				var color := Tiles.BAD if amount < 0 else (Tiles.GOLD if str(part[1]) == "gold" else Tiles.TEXT)
				c = UiKit.icon_text(Tiles.named(str(part[1])), "%+d" % amount, color, px - 2, font_size)
			"delta":
				c = UiKit.delta(float(part[1]), float(part[2]), false, font_size)
			"shield":
				c = Glyph.make("shield", Vector2(px, px), {"state": str(part[1])})
			"time":
				c = UiKit.icon_text(Tiles.TIME, UiKit.duration(float(part[1])), Tiles.TEXT, px - 2, font_size, "", Tiles.GOLD)
			"face":
				var face := HBoxContainer.new()
				face.add_theme_constant_override("separation", 3)
				face.add_child(UiKit.icon(Tiles.portrait_cell(str(part[1])), px, "", Tiles.portrait_tint(str(part[1]))))
				face.add_child(UiKit.label(str(part[2]), font_size, Tiles.TEXT))
				c = face
		if c != null:
			c.size_flags_vertical = SIZE_SHRINK_CENTER
			UiKit._ignore_mouse(c)
			row.add_child(c)
	return row


func _refresh() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var showing_message := _message != "" and now < _message_until
	var news: Array = Stronghold.state.news
	var top := {} if showing_message or news.is_empty() else UiKit.headline(news, Settings.news_seen_id)
	var key := "%s|%s|%s|%s" % [_message if showing_message else "", top.get("id", -1), Stronghold.state.gold, Stronghold.state.raid.incoming.get("hold", 0)]
	if key == _key:
		if not top.is_empty():
			_age.text = _age_text(top)
		_set_feed_badge(Stronghold.unread_news(Settings.news_seen_id))
		return
	_key = key
	UiKit.clear(_lead)
	UiKit.clear(_line)
	_shown = {}
	var holder: Control = _text.get_parent()
	_text.visible = true
	_text.remove_theme_color_override("font_color")
	if showing_message:
		_lead.add_child(UiKit.dot(UiKit.tone_color(_message_tone)))
		_text.text = _message
		_text.add_theme_color_override("font_color", UiKit.tone_color(_message_tone))
		holder.tooltip_text = _message
		_age.text = ""
		_action.visible = false
	else:
		_message = ""
		if news.is_empty():
			_lead.add_child(UiKit.dot(Tiles.TEXT_DIM))
			_text.text = "News shows up here: items, raids, level ups."
			holder.tooltip_text = ""
			_age.text = ""
			_action.visible = false
		else:
			_shown = top
			var parts: Array = _shown.get("parts", [])
			_lead.add_child(UiKit.dot(UiKit.tone_color(KIND_TONES.get(_shown.kind, "info"))))
			var who := other_player(_shown)
			if parts.is_empty():
				_text.text = ("%s: " % who if who != "" else "") + str(_shown.text)
			else:
				_text.visible = false
				if who != "":
					_line.add_child(UiKit.icon_text(Tiles.PERSON, who, Tiles.GOLD, 16, UiKit.SMALL, "%s did this." % who, Tiles.GOLD))
				_line.add_child(parts_row(parts))
			holder.tooltip_text = str(_shown.text) + "\n\nClick to go there."
			_age.text = _age_text(_shown)
			var action: Dictionary = _shown.get("action", {})
			_action.visible = not action.is_empty() and action_possible(action)
			if _action.visible:
				_action.text = action.label
	_set_feed_badge(Stronghold.unread_news(Settings.news_seen_id))


## A gold count on the news scroll: how much news this player has not seen.
func _set_feed_badge(unread: int) -> void:
	_feed_button.tooltip_text = "All news: everything that happened, newest first." + (
		"\n%d you have not seen." % unread if unread > 0 else "")
	if _feed_badge != null and int(_feed_badge.get_meta("count", -1)) == unread:
		return
	if _feed_badge != null:
		_feed_badge.queue_free()
		_feed_badge = null
	if unread <= 0:
		return
	_feed_badge = UiKit.badge(unread)
	_feed_badge.set_meta("count", unread)
	_feed_badge.set_anchors_preset(PRESET_TOP_RIGHT)
	_feed_badge.offset_left = -12
	_feed_badge.offset_right = 8
	_feed_badge.offset_top = -9
	_feed_badge.offset_bottom = 11
	_feed_badge.grow_horizontal = GROW_DIRECTION_BEGIN
	_feed_button.add_child(_feed_badge)


static func _age_text(entry: Dictionary) -> String:
	var seconds: float = Stronghold.state.clock - float(entry.at)
	return "just now" if seconds < 60.0 else "%s ago" % UiKit.duration(seconds)


func _on_action() -> void:
	if _shown.is_empty():
		return
	run_action(_shown.get("action", {}), self)


func _on_text_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _message == "" and not _shown.is_empty():
			Settings.mark_news_seen(int(Stronghold.state.news[0].id))
			navigate.emit(_shown.link)
			_key = ""
			_refresh()
