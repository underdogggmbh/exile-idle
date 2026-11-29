extends "res://tests/screenshot.gd"
## The overlay over PoE2 (OverlayWindow) as a player sees it: its hello, warbands on the road with a quip,
## what an item sent with Ctrl+B did, raiders on their way, and Move it. Saves the overlay's own picture (with
## its see-through parts) as ov*.png, plus the settings panel in the game window.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tests/screenshot_overlay.gd -- --out=DIR
## tests/overlay_backdrop.py then puts the overlay pictures on a stand-in for PoE2's screen.

var _overlay: Node
var _start := Vector2i.ZERO


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_hold = root.get_node("Stronghold")
	_net = root.get_node("Net")
	_bridge = root.get_node("ItemBridge")
	_settings = root.get_node("Settings")
	_hold.set_process(false)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			_settings.guide_hidden = false
			_settings.overlay_on = true
			_settings.overlay_quips = true
			_settings.overlay_hello = false
			_settings.overlay_screen = -1
			_settings.overlay_size = 1.0
			_hold._rng.seed = 5
			_hold.state = _hold.new_state()
			_hold.away_report = {}
			for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_normal.txt")):
				var item := PoeItemParser.parse(text)
				if CompanyRules.is_wearable(item):
					_hold.add_item(item, "Kai")
			for f in _hold.state.fighters.values():
				_hold.equip_best(f.id)
			_hold.state.resources.provisions = 200
			_hold.advance(1.0)
			_main = load("res://scenes/main.tscn").instantiate()
			_main.show_title = false
			root.add_child(_main)
		4:
			_overlay = _main.overlay
			_overlay.always_show = true
		24:
			_overlay_shot("ov1_hello.png")
			# Two warbands out: one keeps going at Millbrook, one on the road to the toll road.
			var ids: Array = _hold.state.fighters.keys()
			_hold.send_run("millbrook", [{"id": ids[0], "row": "front"}], true)
			_hold.advance(5.0 * 60.0)
			_overlay.set("_last_quip_at", -INF)
			_hold.send_run("toll_road", [{"id": ids[1], "row": "front"}, {"id": ids[2], "row": "back"}])
			_hold.advance(2.0 * 60.0)
		44:
			_overlay_shot("ov2_warbands.png")
			# Ctrl+B in PoE2: an item lands and someone likes it.
			_overlay.set("_last_quip_at", -INF)
			for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
				var item := PoeItemParser.parse(text)
				if CompanyRules.is_wearable(item):
					var arrived: Dictionary = _hold.add_item(item, "Kai")
					if not arrived.event.upgrade.is_empty():
						break
		64:
			_overlay_shot("ov3_item.png")
			# Raiders on their way: the walls may fall.
			_hold.state.raid.incoming = {"place": RaidRules.raid_place("hideout"), "source": "hideout",
				"arrive": _hold.state.clock + 9.0 * 60.0, "seen": _hold.state.clock, "tribute": 60, "hold": 0.2, "warned_fall": false}
			_overlay.set("_last_quip_at", -INF)
			_hold._news("Raiders from the Bandit Hideout are coming.", "raid", {"tab": "Stronghold", "building": "walls"})
			_hold.changed.emit()
		84:
			_overlay_shot("ov4_raid.png")
			# The mouse over a warband's card: it lights up and the first card says what clicking does.
			DisplayServer.warp_mouse(_card_on_screen(1))
		96:
			print("hover: hint shown ", _overlay.view.get("_hint_card").visible, ", card lit ", _overlay.view.get("_hovered") != null)
			_overlay_shot("ov4b_hover.png")
			# A click on it: the game window goes to that warband's place, PoE2 keeps the focus.
			_click(_card_local(1))
		100:
			print("click: the game shows ", _main.get("_top").current_tab)
			# A drag on the first card moves the whole overlay and it stays there.
			_start = Vector2i(_overlay.position)
			DisplayServer.warp_mouse(_card_on_screen(0))
			_press(_card_local(0), true)
		104:
			DisplayServer.warp_mouse(_card_on_screen(0) + Vector2i(150, 80))
			var motion := InputEventMouseMotion.new()
			motion.position = _card_local(0) + Vector2(150, 80)
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			_overlay.push_input(motion)
		108:
			_press(_card_local(0), false)
		112:
			print("drag: moved by ", Vector2i(_overlay.position) - _start, ", kept at ", _settings.overlay_offset)
			_overlay_shot("ov4c_moved.png")
			_settings.set_overlay_place(-1, Vector2i.ZERO)
			# Step aside (an option): the mouse near makes it vanish and let every click through.
			_settings.overlay_step_aside = true
		118:
			DisplayServer.warp_mouse(_card_on_screen(0))
		130:
			print("step aside, mouse near: out of the way ", _overlay.get("_ducked"), ", takes clicks on ",
				_overlay.mouse_passthrough_polygon)
			DisplayServer.warp_mouse(Vector2i(1000, 600))
		180:
			print("mouse gone: back ", not _overlay.get("_ducked"), ", takes clicks on ", _overlay.mouse_passthrough_polygon)
			_settings.overlay_step_aside = false
			_overlay.start_move()
		196:
			_overlay_shot("ov5_move.png")
			_overlay.finish_move()
			OverlayPanelShot.open(_main)
		216:
			_shot("overlay_panel.png")
			return true
	return false


## A card's middle in the overlay window, and on the screen.
func _card_local(index: int) -> Vector2:
	var rects: Array = _overlay.view.card_rects()
	var r: Rect2 = rects[mini(index, rects.size() - 1)]
	return _overlay.view.position + r.get_center()


func _card_on_screen(index: int) -> Vector2i:
	return Vector2i(_overlay.position) + Vector2i(_card_local(index) * _overlay.content_scale_factor)


func _press(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	_overlay.push_input(event)


func _click(at: Vector2) -> void:
	DisplayServer.warp_mouse(Vector2i(_overlay.position) + Vector2i(at))
	_press(at, true)
	_press(at, false)


## The overlay's own picture, see-through where there are no cards.
func _overlay_shot(file: String) -> void:
	var image: Image = _overlay.get_texture().get_image()
	var path := _out.path_join(file)
	image.save_png(path)
	var pos: Vector2i = _overlay.position
	print("saved ", path, " at ", pos.x, ",", pos.y, " size ", image.get_size(), " native ", not _overlay.is_embedded(),
		" windows ", DisplayServer.get_window_list().size())


## The settings panel, reached by path (it names autoloads).
class OverlayPanelShot:
	static func open(from: Node) -> void:
		load("res://scripts/ui/overlay_panel.gd").open(from)
