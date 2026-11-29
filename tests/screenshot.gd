extends SceneTree
## Renders the main screens and saves PNGs, walking through what a first-time player sees:
## a fresh start, the first items, a raid, the report, the tavern, the news and the welcome back card,
## then the stronghold, the forge, market and trophy hall, the second region and an expedition,
## the library, a raid on its way and the report after it.
## Needs a display: xvfb-run godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
## Never saves the game, so a real save file is left alone.

var _frame := 0
var _out := "user://"
var _hold: Node
var _bridge: Node
var _settings: Node
var _main: Node
var _modal: Node

const ORB := "Item Class: Stackable Currency\nRarity: Currency\n%s\n--------\nStack Size: %d/40\n--------\nAn orb."
const CUIRASS := "Item Class: Body Armours\nRarity: Normal\nRusted Cuirass\n--------\nArmour: 45\n--------\nRequires: Level 5, 10 Str\n--------\nItem Level: 40"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_hold = root.get_node("Stronghold")
	_bridge = root.get_node("ItemBridge")
	_settings = root.get_node("Settings")
	_settings.guide_hidden = false
	_settings.news_seen_id = 0
	_hold.set_process(false)
	_hold._rng.seed = 5
	_hold.state = _hold.new_state()
	_hold.away_report = {}
	_hold.advance(1.0)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		20:
			_shot("0_first_start.png")
		21:
			_main.go({"tab": "War Table"})
		36:
			_shot("0_first_war_table.png")
			_main.go({"tab": "Company"})
		42:
			for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
				_bridge.submit_text(text)
			_main.go({"tab": "Company", "fighter": _fighter("witch")})
		60:
			_shot("1_items_arrived.png")
		62:
			var poacher := _fighter("poacher")
			_hold.state.fighters[poacher].attributes.str = 30
			_hold.equip(poacher, _item("Dragon Core"), "weapon")
			_hold.equip(poacher, _item("Mind Gyre"), "ring1")
			_hold.equip(_fighter("witch"), _item("The Wicked Quill"), "weapon")
			_hold.equip(_fighter("witch"), _item("Vengeance Charm"), "amulet")
			_hold.equip(_fighter("witch"), _item("Greater Life Flask"), "flask1")
			var farmhand: Dictionary = _hold.state.fighters[_fighter("farmhand")]
			Progression.add_xp(farmhand, 400.0, _hold._rng)
			_hold.changed.emit()
			_main.go({"tab": "Company", "fighter": farmhand.id})
		80:
			_shot("2_company.png")
		82:
			_hold.state.world.ashford.scouted = true
			_main.go({"tab": "War Table", "location": "ashford"})
		100:
			_shot("3_war_table.png")
		102:
			_hold.send_run("ashford", [{"id": _fighter("poacher"), "row": "back"}, {"id": _fighter("witch"), "row": "back"}])
			_hold.advance(5.0 * 60.0)
			_main.go({"tab": "War Table", "location": "millbrook"})
		120:
			_shot("4_raid_under_way.png")
		122:
			_hold.advance(60.0 * 60.0)
			_main.go({"tab": "War Table", "reports": true})
		140:
			_shot("5_report.png")
		142:
			_hold.state.tavern.pool.push_front(CompanyRules.new_recruit(_hold._rng, "captive", []))
			_hold.changed.emit()
			_main.go({"tab": "Tavern"})
		160:
			_shot("6_tavern.png")
		162:
			_main._feed.open()
		180:
			_shot("7_news.png")
		182:
			_main._feed.close()
			_main.go({"tab": "Company"})
			_hold.away_report = {"seconds": 5.5 * 3600.0, "capped": false, "gold": 182.0, "first_news": 1}
			_main._welcome_back()
		200:
			_shot("8_welcome_back.png")
		202:
			for child in _main.get_children():
				if child is Modal:
					child.queue_free()
			_main.go({"tab": "Stronghold"})
		220:
			_shot("9_stronghold.png")
		222:
			_main.go({"tab": "Stronghold", "empty_plot": true})
		240:
			_shot("10_build_menu.png")
		242:
			_hold.state.gold = 2000.0
			_hold.build(0, "lumber_camp")
			_hold.advance(5.0 * 60.0)
			_hold.build(1, "quarry")
			_hold.advance(7.0 * 60.0)
			_hold.build(2, "farm")
			_hold.advance(2.0 * 60.0)
			_main.go({"tab": "Stronghold", "building": "p0"})
		260:
			_shot("11_lumber_camp.png")
		262:
			var s: Dictionary = _hold.state
			s.buildings.keep.level = 3
			s.workers = int(s.workers) + 4
			s.gold = 5000.0
			for key in ["timber", "stone", "iron"]:
				s.resources[key] = 900
			_hold.build(3, "infirmary")
			_hold.advance(10.0 * 60.0 + 1.0)
			_hold.upgrade_building("keep")
			_hold.build(4, "lumber_camp")
			_hold.advance(60.0)
			var farmhand: Dictionary = s.fighters[_fighter("farmhand")]
			farmhand.wound = {"name": "Broken arm", "until": s.clock + 3.0 * 3600.0}
			_main.go({"tab": "Stronghold", "building": "p3"})
		280:
			_shot("12_castle.png")
		282:
			_hold.unequip(_fighter("witch"), "flask1")
			_main.go({"tab": "Company", "fighter": _fighter("farmhand")})
		300:
			_shot("13_treat_wound.png")
			var s: Dictionary = _hold.state
			_hold.advance(5.0 * 3600.0)
			s.gold = 9000.0
			for key in ["timber", "stone", "iron"]:
				s.resources[key] = 900
			s.buildings.war_table.level = 2
			s.world.redcliff.beaten = 1
			_hold._raise_banner("redcliff")
			_hold.build(5, "forge")
			_hold.build(6, "market")
			_hold.advance(13.0 * 60.0)
			_hold.build(7, "trophy_hall")
			_hold.advance(16.0 * 60.0)
			for orb in [["Orb of Transmutation", 3], ["Regal Orb", 2], ["Exalted Orb", 1], ["Greater Essence of the Body", 1]]:
				_bridge.submit_text(ORB % orb)
			_bridge.submit_text(CUIRASS)
			_main.go({"tab": "Stronghold", "building": "p5"})
		310:
			_main._stronghold._use_orb(_item("Rusted Cuirass"), _item("Orb of Transmutation"))
		330:
			_shot("14_forge.png")
			_main.go({"tab": "Stronghold", "building": "p6"})
		350:
			_shot("15_market.png")
			_hold.unequip(_fighter("witch"), "weapon")
			_hold.display_trophy(_item("The Wicked Quill"), true)
			_main.go({"tab": "Stronghold", "building": "p7"})
		370:
			_shot("16_trophy_hall.png")
			_main.go({"tab": "War Table", "location": "cinder_mill"})
		390:
			_shot("17_ember_marches.png")
			_main.go({"tab": "War Table", "expeditions": true})
		410:
			_shot("18_expedition.png")
			_main._company._filter = "Stash"
			_main._company._filter_buttons["Stash"].button_pressed = true
			_main.go({"tab": "Company", "fighter": _fighter("witch")})
		430:
			_shot("19_stash.png")
			var s: Dictionary = _hold.state
			s.buildings.walls.level = 2
			_hold.build(8, "library")
			_hold.advance(13.0 * 60.0)
			for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/gems_guess.txt")):
				_bridge.submit_text(text)
			_hold.learn_skill(_fighter("witch"), _item("Unearth"))
			_hold.add_support(_fighter("witch"), _item("Uncut Support Gem (Level 1)"), "area")
			_main._stronghold._skill_fighter = _fighter("witch")
			_main.go({"tab": "Stronghold", "building": "p8"})
		450:
			_shot("20_library.png")
			var s: Dictionary = _hold.state
			s.raid.last = 0.0
			s.raid.threat = {"hideout": 150.0}
			_hold.advance(60.0)
			_main.go({"tab": "Stronghold", "building": "walls"})
		470:
			_shot("21_raid_coming.png")
			_hold.advance(46.0 * 60.0)
			_main.go({"tab": "War Table", "reports": true})
		490:
			_shot("22_raid_report.png")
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
