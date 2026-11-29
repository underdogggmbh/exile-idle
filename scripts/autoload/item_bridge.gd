extends Node
## Starts the Ctrl+B helper (bin/poe-hotkey.exe) and turns what it sends into parsed items.
## Available everywhere as the autoload "ItemBridge".

signal item_received(item: Dictionary)
signal item_missed
signal status_changed

const PORT := 47811
const HELPER_NAME := "poe-hotkey.exe"
## The helper reports in every 5 seconds. Silence for longer means it stopped.
const HEARTBEAT_TIMEOUT := 12.0

var helper_running := false
var poe_focused := false
var hotkey := "Ctrl+B"
var last_error := ""

var _udp := PacketPeerUDP.new()
var _helper_pid := -1
var _last_heard := -INF


func _ready() -> void:
	var err := _udp.bind(PORT, "127.0.0.1")
	if err != OK:
		_set_error("Port %d is in use. Is the game open twice?" % PORT)
		return
	_start_helper()


func _exit_tree() -> void:
	if _helper_pid > 0:
		OS.kill(_helper_pid)
	_udp.close()


func _process(_delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		if message is Dictionary:
			_handle(message)
	if helper_running and _now() - _last_heard > HEARTBEAT_TIMEOUT:
		helper_running = false
		status_changed.emit()


## Parses item text and announces it. Used by the helper and by the paste button.
## Returns false when the text is not a PoE item.
func submit_text(text: String) -> bool:
	var item := PoeItemParser.parse(text)
	if item.is_empty():
		return false
	item["building"] = ItemRules.building_for(item)
	item["value"] = ItemRules.value_of(item)
	item["received_at"] = Time.get_unix_time_from_system()
	item_received.emit(item)
	return true


func _handle(message: Dictionary) -> void:
	_last_heard = _now()
	var was_running := helper_running
	helper_running = true
	match message.get("type", ""):
		"hello":
			hotkey = message.get("hotkey", hotkey)
			last_error = ""
			status_changed.emit()
		"status":
			var focused: bool = message.get("poe_focused", false)
			if focused != poe_focused or not was_running:
				poe_focused = focused
				status_changed.emit()
		"item":
			if not submit_text(message.get("text", "")):
				item_missed.emit()
		"miss":
			item_missed.emit()
		"error":
			_set_error(message.get("message", "Unknown helper error"))


func _start_helper() -> void:
	if OS.get_name() != "Windows":
		_set_error("The %s helper only runs on Windows." % hotkey)
		return
	var path := _find_helper()
	if path.is_empty():
		_set_error("%s not found next to the game or in bin/." % HELPER_NAME)
		return
	var args := [
		"--port", str(PORT),
		"--parent", str(OS.get_process_id()),
		"--log", OS.get_user_data_dir().path_join("poe-hotkey.log"),
	]
	_helper_pid = OS.create_process(path, args)
	if _helper_pid <= 0:
		_set_error("Could not start %s." % HELPER_NAME)


func _find_helper() -> String:
	var candidates := [
		OS.get_executable_path().get_base_dir().path_join(HELPER_NAME),
		ProjectSettings.globalize_path("res://bin/" + HELPER_NAME),
	]
	for path: String in candidates:
		if FileAccess.file_exists(path):
			return path
	return ""


func _set_error(message: String) -> void:
	last_error = message
	push_warning("ItemBridge: " + message)
	status_changed.emit()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
