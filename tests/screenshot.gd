extends SceneTree
## Renders the main screens with the sample items and saves PNGs.
## Needs a display: xvfb-run godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
## Never saves the game, so a real save file is left alone.

var _frame := 0
var _out := "user://"
var _hold: Node
var _bridge: Node
var _main: Node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_hold = root.get_node("Stronghold")
	_bridge = root.get_node("ItemBridge")
	_hold.set_process(false)
	_hold.state = _hold.new_state()
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		5:
			for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
				_bridge.submit_text(text)
		10:
			var poacher := _fighter("poacher")
			_hold.state.fighters[poacher].attributes.str = 30
			_hold.equip(poacher, _item("Dragon Core"), "weapon")
			_hold.equip(poacher, _item("Mind Gyre"), "ring1")
			_hold.equip(_fighter("witch"), _item("The Wicked Quill"), "weapon")
			_hold.equip(_fighter("witch"), _item("Vengeance Charm"), "amulet")
			_hold.equip(_fighter("witch"), _item("Greater Life Flask"), "flask1")
			_main._company.select_fighter(poacher)
		40:
			_shot("1_company.png")
		42:
			_main._company.select_fighter(_fighter("farmhand"))
		70:
			_shot("2_farmhand.png")
		72:
			_main._top.select("Stronghold")
		100:
			_shot("3_stronghold.png")
			return true
	return false


func _fighter(background: String) -> String:
	for fighter_id in _hold.state.fighters:
		if _hold.state.fighters[fighter_id].background == background:
			return fighter_id
	return ""


func _item(item_name: String) -> String:
	for item in _hold.state.armory.values():
		if item.name == item_name:
			return item.id
	return ""


func _shot(file: String) -> void:
	var path := _out.path_join(file)
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
