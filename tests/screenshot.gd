extends SceneTree
## Renders the main screens and saves PNGs, walking through what a first-time player sees:
## a fresh start, the first items, a raid, the report, the tavern, the news and the welcome back card,
## then the stronghold, the forge, market and trophy hall, the second region and an expedition,
## the library, a raid on its way and the report after it.
## Needs a display: xvfb-run godot --path . -s res://tests/screenshot.gd -- --out=/some/folder
## Every shot is also measured: nothing may reach past the 1280 px the game is laid out in, and the words
## visible at rest are counted (docs/SHOW_DONT_TELL.md). With --check it runs headless, saves no pictures,
## and the exit code is the number of shots where something sticks out (tests/run_all.sh runs it).
## Headless, the window is 1024x600, which the stretch settings lay out as 1280x750: the width is the real one.
## Never saves the game, so a real save file is left alone.

var _frame := 0
var _out := "user://"
var _check := false
var _layout: Array = []
var _hold: Node
var _net: Node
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
		if arg == "--check":
			_check = true
	_hold = root.get_node("Stronghold")
	_net = root.get_node("Net")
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
	# This walk starts in the game; tests/screenshot_opening.gd shows the title, the story and the first steps.
	_main.show_title = false
	_main.show_overlay = false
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
			# The PoE2-style item card, as the tooltip shows it (C13), beside the armory.
			var wand: Dictionary = _hold.state.armory.values().filter(func(i: Dictionary) -> bool:
				return str(i.name).begins_with("Apprentice"))[0]
			var tip := ItemTip.card(wand, _fighter("farmhand"))
			tip.name = "ItemCardShot"
			tip.top_level = true
			_main.add_child(tip)
			tip.position = Vector2(420, 140)
		88:
			_shot("2b_item_card.png")
			_main.get_node("ItemCardShot").queue_free()
		90:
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
			_hold.away_report = {"seconds": 5.5 * 3600.0, "capped": false, "gold": 182.0, "first_news": 1,
				"stores": {"provisions": 20, "timber": 9, "stone": 0, "iron": 0}}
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
			farmhand.wound = {"name": "Broken arm", "start": s.clock - 3600.0, "until": s.clock + 3.0 * 3600.0}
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
			_main._war._map.show_region("peaks")
			_main._war.refresh()
		400:
			_shot("17b_locked_region.png")
			_main.go({"tab": "War Table", "expeditions": true})
		415:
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
			s.raid.threat = {"hideout": 38.0, "ashford": 21.0, "millbrook": 9.0}
			_main.go({"tab": "Stronghold", "building": "walls"})
		460:
			_shot("20b_rivals.png")
			var s: Dictionary = _hold.state
			s.raid.threat = {"hideout": 150.0}
			_hold.advance(60.0)
			_main.go({"tab": "Stronghold", "building": "walls"})
		470:
			_shot("21_raid_coming.png")
			_hold.advance(46.0 * 60.0)
			_main.go({"tab": "War Table", "reports": true})
		490:
			_shot("22_raid_report.png")
			_main.go({"tab": "Stronghold", "building": "walls"})
		510:
			_shot("23_last_attack.png")
			# Play together: a stronghold heard on the network, then hosting, then this PC joined to Ari's.
			_net.found = {"192.168.1.20": {"name": "Ari", "stronghold": "Ash Hollow", "friends": 0, "same_build": true,
				"seen": Time.get_ticks_msec() / 1000.0 + 1000.0}}
			_main.go({"tab": "Company"})
			load("res://scripts/ui/coop_panel.gd").open(_main)
		525:
			_shot("24_play_together.png")
			_close_modals()
			_net.found = {}
			_net.port = 47931
			_net.host()
			load("res://scripts/ui/coop_panel.gd").open(_main)
		540:
			_shot("25_hosting.png")
			_close_modals()
			_net.leave()
			_net.status = "joined"
			_net.host_name = "Ari"
			_net.status_changed.emit()
			_hold.state.news[0].by = "Ari"
			_hold.changed.emit()
		555:
			_shot("26_joined.png")
			_net.status = "solo"
			_net.host_name = ""
			_net.status_changed.emit()
			_report_layout()
			return true
	return false


func _close_modals() -> void:
	for node in _main.get_tree().get_nodes_in_group("modal_host"):
		for child in node.get_children():
			if child is Modal:
				child.queue_free()
	for child in _main.get_children():
		if child is Modal:
			child.queue_free()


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
	_measure(file)
	if _check:
		return
	var path := _out.path_join(file)
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


## What sticks out past the screen, and how many words are visible, for one shot.
func _measure(file: String) -> void:
	var screen := root.get_visible_rect()
	var worst := {"right": screen.end.x, "path": ""}
	var words := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CanvasItem and not node.is_visible_in_tree():
			continue
		if node is Control:
			var c: Control = node
			var rect := c.get_global_rect()
			if c is ScrollContainer:
				# What scrolls may extend past its box; only the box itself must fit.
				if rect.end.x > worst.right + 0.5:
					worst = {"right": rect.end.x, "path": str(c.get_path())}
				words += _words_inside(c, rect)
				continue
			if rect.size.x > 0.0 and rect.end.x > worst.right + 0.5 and not c.clip_contents:
				worst = {"right": rect.end.x, "path": str(c.get_path())}
			if rect.intersects(screen):
				words += _words_of(c)
		for child in node.get_children():
			stack.append(child)
	var over := float(worst.right) - screen.end.x
	_layout.append({"file": file, "words": words, "over": over, "path": worst.path})


func _words_inside(scroll: ScrollContainer, box: Rect2) -> int:
	var count := 0
	var stack: Array = scroll.get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CanvasItem and not node.is_visible_in_tree():
			continue
		if node is Control and node.get_global_rect().intersects(box):
			count += _words_of(node)
		for child in node.get_children():
			stack.append(child)
	return count


## Words a player reads in this control's own text (numbers do not count).
static func _words_of(c: Control) -> int:
	var text := ""
	if c is Label:
		text = c.text
	elif c is Button:
		text = c.text
	elif c is RichTextLabel:
		text = c.get_parsed_text()
	var count := 0
	for word in text.split(" ", false):
		if RegEx.create_from_string("[A-Za-z]").search(word) != null:
			count += 1
	return count


func _report_layout() -> void:
	var bad := 0
	print("\nLayout at %s: words at rest, and anything past the right edge" % str(root.get_visible_rect().size))
	for entry in _layout:
		var note := ""
		if float(entry.over) > 0.5:
			bad += 1
			note = "   PAST THE EDGE by %d px: %s" % [ceili(entry.over), entry.path]
		print("  %-26s %4d words%s" % [entry.file, entry.words, note])
	if _check:
		print("LAYOUT %s: %d shots stick out" % ["FAIL" if bad > 0 else "OK", bad])
		quit(bad)
