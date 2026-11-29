extends "res://tests/screenshot.gd"
## The opening as a first-time player sees it: the title screen on a first start, the story in five pictures,
## then the guide's first steps from the shore (the club from the wreck, the drowned, the burned tavern, hiring,
## Millbrook, the first plot), and the title again for a returning player and for one who played together.
## Same measuring and --check as tests/screenshot.gd:
##   xvfb-run godot --path . -s res://tests/screenshot_opening.gd -- --out=/some/folder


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
	_hold.set_process(false)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		2:
			# After the autoloads' own start (the plain test state, this PC's settings): a first start from the shore.
			_settings.guide_hidden = false
			_settings.news_seen_id = 0
			_settings.intro_seen = false
			_settings.player_name = ""
			_settings.coop_mode = ""
			_settings.seen_cards = {}
			_settings.visited_tabs = {}
			_hold._rng.seed = 9
			_hold.pretend_saved = false
			_hold.state = _hold.new_game()
			_hold.away_report = {}
			_hold.advance(1.0)
			seed(4)
			_main = load("res://scenes/main.tscn").instantiate()
			_main.show_overlay = false
			root.add_child(_main)
		20:
			_shot("o01_title_first_start.png")
			_title().get("_name_edit").text = "Kai"
			_settings.player_name = "Kai"
			_title()._begin()
		34:
			_shot("o02_story_exiled.png")
			_story()._go(1)
		44:
			_shot("o03_story_wreck.png")
			_story()._go(2)
		54:
			_shot("o04_story_fort.png")
			_story()._go(3)
		64:
			_shot("o05_story_two_worlds.png")
			_story()._go(4)
		74:
			_shot("o06_story_road.png")
			_story()._finish()
		90:
			_shot("o07_first_step.png")
			_hold.take_club()
		104:
			_shot("o08_equip_the_club.png")
			_got_it()
			_hold.apply(_hold.state.news[0].action)
			_main.go(GuideRules.current(_hold.state).link)
		120:
			_shot("o09_clear_the_wreck.png")
			_got_it()
			var first: String = _hold.state.fighters.keys()[0]
			_hold.send_run("shore", [{"id": first, "row": "front"}])
			_hold.advance(60.0)
			_main.go({"tab": "War Table", "location": "shore"})
		134:
			_shot("o10_on_the_beach.png")
			_hold.advance(10.0 * 60.0)
			_main.go({"tab": "War Table", "reports": true})
		150:
			_shot("o11_survivor_report.png")
			_hold.mark_reports_read()
			_main.go(GuideRules.current(_hold.state).link)
		166:
			_shot("o12_burned_tavern.png")
			_hold.upgrade_building("tavern")
			_main.go({"tab": "Tavern"})
		180:
			_shot("o13_tavern_rebuilding.png")
			_got_it()
			_hold.advance(3.0 * 60.0)
		194:
			_shot("o14_first_faces.png")
			_got_it()
			_hold.hire(0)
			_main.go(GuideRules.current(_hold.state).link)
		210:
			_shot("o15_raid_millbrook.png")
			var band: Array = []
			for fighter_id in _hold.ready_fighters():
				band.append({"id": fighter_id, "row": "front"})
			_hold.send_run("millbrook", band, true)
			_main.go(GuideRules.current(_hold.state).link)
		226:
			_shot("o16_first_plot.png")
			_hold.build(0, "lumber_camp")
			_main.go({"tab": "Stronghold", "building": ""})
		242:
			_shot("o17_goal_barracks.png")
			_got_it()
			_main.go({"tab": "Stronghold", "building": "barracks"})
		256:
			_shot("o18_fallen_barracks.png")
			# The barracks planned while the stores are short: it starts by itself later.
			_hold.state.gold = 10.0
			_hold.plan("barracks")
			_main.go({"tab": "Stronghold", "building": "barracks"})
		266:
			_shot("o18b_planned.png")
			# Millbrook won twice in a row: the warband keeps going, one news line for the streak.
			_hold.state.gold = 200.0
			_hold.advance(19.0 * 60.0)
			_main.go({"tab": "War Table", "location": "millbrook"})
		282:
			_shot("o18c_keeps_going.png")
			_main.go({"tab": "War Table", "location": "toll_road"})
		296:
			_shot("o18d_here_next.png")
		298:
			# A returning player: the title with Continue, then one who played together last time.
			_hold.pretend_saved = true
			_hold.advance(9.0 * 60.0)
			_main.go({"tab": "Company"})
			_open_title()
		314:
			_shot("o19_title_continue.png")
			_title().queue_free()
			_settings.coop_mode = "join"
			_settings.last_host = "192.168.1.20"
			_settings.last_host_name = "Ari"
		318:
			_open_title()
		332:
			_shot("o20_title_rejoin.png")
			_settings.coop_mode = ""
			_title()._replay_story()
		346:
			_shot("o21_story_from_title.png")
			_report_layout()
			return true
	return false


## The title and story scripts name autoloads, so this file finds them by script path instead of class name
## (it is compiled before the autoloads exist).
const TITLE_SCRIPT := "res://scripts/ui/title_screen.gd"
const STORY_SCRIPT := "res://scripts/ui/story_intro.gd"


func _title() -> Node:
	for child in _main.get_children():
		if child.get_script() != null and child.get_script().resource_path == TITLE_SCRIPT and not child.is_queued_for_deletion():
			return child
	return null


func _story() -> Node:
	for node in [_main] + _main.get_children():
		for child in node.get_children():
			if child.get_script() != null and child.get_script().resource_path == STORY_SCRIPT and not child.is_queued_for_deletion():
				return child
	return null


## The player reads the card on top and clicks Got it.
func _got_it() -> void:
	var slot: Node = _main.get("_card_slot")
	if slot.get_child_count() > 0:
		var card: Node = slot.get_child(0)
		card.on_done.call(card.key)


func _open_title() -> void:
	var title: Node = load(TITLE_SCRIPT).new()
	title.closed.connect(_main._on_title_closed)
	_main.add_child(title)
