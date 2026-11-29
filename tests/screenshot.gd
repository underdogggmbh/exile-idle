extends SceneTree
## Renders the main screen with the sample items at three stages and saves PNGs.
## Needs a display: xvfb-run godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
## Never saves the stronghold, so a real save file is left alone.

var _frame := 0
var _out := "user://"
var _hold: Node
var _bridge: Node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_hold = root.get_node("Stronghold")
	_bridge = root.get_node("ItemBridge")
	_hold.set_process(false)
	_hold.state = _hold.new_state()
	root.add_child(load("res://scenes/main.tscn").instantiate())


func _process(_delta: float) -> bool:
	_frame += 1
	var texts := PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt"))
	match _frame:
		5:
			for i in [10, 4, 1, 2]:
				_bridge.submit_text(texts[i])
		40:
			_shot("1_camp.png")
		42:
			for text in texts:
				_bridge.submit_text(text)
			for id in StrongholdRules.ORDER:
				_hold.state.buildings[id].level = {"treasury": 6, "bank": 5, "armory": 4, "trophy_hall": 3, "war_table": 2, "alchemist": 2, "war_room": 1}.get(id, _hold.state.buildings[id].level)
			_hold.state.gold = 5432.0
			_hold.changed.emit()
		80:
			_shot("2_keep.png")
		82:
			for id in StrongholdRules.ORDER:
				_hold.state.buildings[id].level = 10 if id != "market" else 6
			_hold.state.buildings.barracks.level = 7
			_hold.state.gold = 182400.0
			_hold.changed.emit()
		120:
			_shot("3_fortress.png")
			return true
	return false


func _shot(file: String) -> void:
	var path := _out.path_join(file)
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
