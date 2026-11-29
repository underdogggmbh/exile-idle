class_name NewsBar
extends PanelContainer
## The line along the bottom: the latest news, with its one-click action (Equip, Send again, Undo),
## and the button that opens all news. Short messages, like why a click did nothing, show here too.
## It has its own space, so it never covers a button.

signal navigate(link: Dictionary)
signal feed_requested

const KIND_TONES := {
	"upgrade": "good", "win": "good", "level": "good", "loss": "bad", "bad": "bad", "built": "good", "keep": "good",
	"item": "info", "healed": "info", "scouts": "info", "info": "info", "raid": "bad", "raid_safe": "info",
}
const MESSAGE_SECONDS := 5.0

var _dot_holder: HBoxContainer
var _text: Label
var _age: Label
var _action: Button
var _feed_button: Button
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
	_dot_holder = HBoxContainer.new()
	row.add_child(_dot_holder)
	_text = UiKit.short_label("", UiKit.BODY)
	_text.mouse_filter = MOUSE_FILTER_STOP
	_text.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_text.gui_input.connect(_on_text_input)
	row.add_child(_text)
	_age = UiKit.label("", UiKit.SMALL, Tiles.TEXT_DIM)
	row.add_child(_age)
	# A normal button: the screen above has the one green button.
	_action = UiKit.button("", _on_action)
	_action.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_action)
	_feed_button = UiKit.button("All news", func() -> void: feed_requested.emit())
	_feed_button.size_flags_vertical = SIZE_SHRINK_CENTER
	_feed_button.tooltip_text = "Everything that happened, newest first."
	row.add_child(_feed_button)

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_refresh)
	add_child(_ticker)
	Stronghold.news_added.connect(func(_entry: Dictionary) -> void:
		if Stronghold.catching_up:
			return
		_message = ""
		_refresh()
		UiKit.flash(self))
	Stronghold.notice.connect(show_message)
	Stronghold.changed.connect(_refresh)
	_refresh()


## A short message for right now. Not kept in the news.
func show_message(text: String, tone: String = "warn") -> void:
	_message = text
	_message_tone = tone
	_message_until = Time.get_ticks_msec() / 1000.0 + MESSAGE_SECONDS
	_refresh()
	UiKit.flash(self)


## Whether a news action still makes sense, so stale buttons disappear.
static func action_possible(action: Dictionary) -> bool:
	match action.get("type", ""):
		"equip":
			var f: Dictionary = Stronghold.state.fighters.get(action.fighter, {})
			return not f.is_empty() and f.status != "run" and Stronghold.state.armory.has(action.item) \
				and Stronghold.worn_by(action.item) == ""
		"buy_back":
			return Stronghold.state.sold.any(func(e: Dictionary) -> bool: return str(e.item.id) == action.item)
		"send_run":
			return action.members.all(func(m: Dictionary) -> bool: return Stronghold.is_available(m.id))
		"learn", "level_skill", "support":
			var f: Dictionary = Stronghold.state.fighters.get(action.fighter, {})
			return not f.is_empty() and f.status != "run" and Stronghold.state.armory.has(action.item)
		"tribute":
			var incoming: Dictionary = Stronghold.state.raid.incoming
			return not incoming.is_empty() and is_equal_approx(float(action.get("raid", -1.0)), float(incoming.seen)) \
				and Stronghold.state.gold >= int(incoming.tribute) and float(incoming.hold) < RaidRules.HOLD_ENOUGH
	return false


## Runs a news action and says what happened.
static func run_action(action: Dictionary, bar: NewsBar) -> void:
	var result := Stronghold.apply(action)
	if result.get("ok", false) and action.type == "send_run":
		bar.show_message("Warband sent to %s again." % WorldRules.place(action.location).get("name", "the same place"), "good")


func _refresh() -> void:
	UiKit.clear(_dot_holder)
	var now := Time.get_ticks_msec() / 1000.0
	if _message != "" and now < _message_until:
		_dot_holder.add_child(UiKit.dot(UiKit.tone_color(_message_tone)))
		_text.text = _message
		_text.add_theme_color_override("font_color", UiKit.tone_color(_message_tone))
		_text.tooltip_text = _message
		_age.text = ""
		_action.visible = false
	else:
		_message = ""
		_text.remove_theme_color_override("font_color")
		var news: Array = Stronghold.state.news
		if news.is_empty():
			_dot_holder.add_child(UiKit.dot(Tiles.TEXT_DIM))
			_text.text = "News shows up here: items, raids, level ups."
			_text.tooltip_text = ""
			_age.text = ""
			_action.visible = false
		else:
			var latest: Dictionary = news[0]
			_dot_holder.add_child(UiKit.dot(UiKit.tone_color(KIND_TONES.get(latest.kind, "info"))))
			_text.text = latest.text
			_text.tooltip_text = latest.text + "\n\nClick to go there."
			_age.text = _age_text(latest)
			var action: Dictionary = latest.get("action", {})
			_action.visible = not action.is_empty() and action_possible(action)
			if _action.visible:
				_action.text = action.label
	var unread := Stronghold.unread_news(Settings.news_seen_id)
	_feed_button.text = "All news (%d new)" % unread if unread > 1 else "All news"


static func _age_text(entry: Dictionary) -> String:
	var seconds: float = Stronghold.state.clock - float(entry.at)
	return "just now" if seconds < 60.0 else "%s ago" % UiKit.duration(seconds)


func _on_action() -> void:
	if Stronghold.state.news.is_empty():
		return
	run_action(Stronghold.state.news[0].action, self)


func _on_text_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _message == "" and not Stronghold.state.news.is_empty():
			Settings.mark_news_seen(int(Stronghold.state.news[0].id))
			navigate.emit(Stronghold.state.news[0].link)
			_refresh()
