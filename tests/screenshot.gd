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
	_hold._rng.seed = 5
	_hold.state = _hold.new_state()
	_hold.advance(1.0)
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
			var farmhand: Dictionary = _hold.state.fighters[_fighter("farmhand")]
			Progression.add_xp(farmhand, 400.0, _hold._rng)
			_main._company.select_fighter(farmhand.id)
		40:
			_shot("1_company.png")
		42:
			_hold.state.world.ashford.scouted = true
			_main._top.select("War Table")
			_main._war.selected = "ashford"
			_main._war._chosen = {_fighter("poacher"): "back", _fighter("witch"): "back"}
			_main._war.refresh()
		70:
			_shot("2_war_table.png")
		72:
			_hold.send_run("ashford", [{"id": _fighter("poacher"), "row": "back"}, {"id": _fighter("witch"), "row": "back"}])
			_hold.advance(5.0 * 60.0)
			_main._war.refresh()
		100:
			_shot("3_raid_under_way.png")
		102:
			_hold.advance(60.0 * 60.0)
			_main._war.show_reports()
		130:
			_shot("4_report.png")
		132:
			_main._top.select("Tavern")
		160:
			_shot("5_tavern.png")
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
