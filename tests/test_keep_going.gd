extends "res://tests/test_base.gd"
## The second screen helpers (docs/DESIGN.md, Pace): warbands that keep going after each win until something
## needs the player, quiet routine news, gear for fighters who are out, and a planned upgrade that starts by
## itself. tests/test_pace.gd measures what they do for a player who looks rarely.
## Run: godot --headless --path . -s res://tests/test_keep_going.gd


func _run() -> bool:
	_streak()
	_stops()
	_elsewhere()
	_plans()
	return true


func _hold() -> Node:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 5
	hold.state = hold.new_state()
	hold.state.resources.provisions = 200
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		hold.add_item(PoeItemParser.parse(text), "Test")
	for f in hold.state.fighters.values():
		f.traits = []
		f.base_life = 70
		hold.equip_best(f.id)
	return hold


func _band(hold: Node) -> Array:
	var members: Array = []
	for f in hold.state.fighters.values():
		members.append({"id": f.id, "row": "front"})
	return members


func _streak() -> void:
	var hold := _hold()
	var s: Dictionary = hold.state
	var sent: Dictionary = hold.send_run("millbrook", _band(hold), true)
	check("a warband sent to keep going", s.runs[sent.run].get("repeat", false), true)
	check("the send counts once", int(s.stats.runs_sent), 1)
	hold.advance(10.0 * 60.0)
	check("after the first win they went back by themselves", s.runs.size(), 1)
	var second: Dictionary = s.runs.values()[0]
	check("to the same place", second.location, "millbrook")
	check("one win in the streak so far", int(second.streak.wins), 1)
	check("still one send by the player", int(s.stats.runs_sent), 1)
	check("the first report waits to be read", s.reports[0].read, false)
	check("its news offers Stop", s.news[0].action.get("type", ""), "keep_going")
	var news_before: int = s.news.size()
	hold.mark_reports_read()
	hold.advance(10.0 * 60.0)
	check("a second win: still going", int(s.runs.values()[0].streak.wins), 2)
	check("the routine report files itself", s.reports[0].read, true)
	check("its news is quiet", s.news[0].get("quiet", false), true)
	check("and replaces the streak's line instead of adding one", s.news.size(), news_before)
	check("the line counts the streak", str(s.news[0].text).contains("2 wins in a row"), true)
	# Gear for a fighter who is out: it counts from their next fight.
	var away: String = s.fighters.keys()[0]
	check("they are out", s.fighters[away].status, "run")
	var flask := PoeItemParser.parse("Item Class: Life Flasks\nRarity: Normal\nLesser Life Flask\n--------\nRecovers 50 Life over 3 Seconds"
		+ "\nConsumes 10 of 50 Charges on use\n--------\nRequires: Level 1\n--------\nItem Level: 2")
	var arrived: Dictionary = hold.add_item(flask, "Test")
	var put_on: Dictionary = hold.equip(away, arrived.event.item_id, "flask2")
	check("gear goes on a fighter who is out", put_on.get("ok", false), true)
	var unequip_slot := ""
	for slot in s.fighters[away].equipment:
		if s.fighters[away].equipment[slot] != "":
			unequip_slot = slot
	check("and comes off one too", hold.unequip(away, unequip_slot).get("ok", false), true)
	# Stop: home after this trip.
	var run_id: String = s.runs.keys()[0]
	check("stop the streak", hold.keep_going(run_id, false).ok, true)
	hold.advance(10.0 * 60.0)
	check("they came home", s.runs.size(), 0)
	check("everyone is back", s.fighters.values().all(func(f: Dictionary) -> bool: return f.status == "idle"), true)
	hold.free()


func _stops() -> void:
	# A fight that goes wrong brings them home with the reason.
	var hold := _hold()
	var s: Dictionary = hold.state
	var weak: Array = [_band(hold)[0]]
	for item_slot in s.fighters[weak[0].id].equipment:
		s.fighters[weak[0].id].equipment[item_slot] = ""
	hold.send_run("redcliff" if hold.location_open("redcliff") else "stonewatch", weak, true)
	hold.advance(90.0 * 60.0)
	check("a lost fight ends the streak", s.runs.size(), 0)
	check("the report says why", str(s.reports[0].get("stopped", "")) != "", true)
	check("and waits to be read", s.reports[0].read, false)
	hold.free()

	# Raiders the walls may not hold: the warband stays home for them.
	hold = _hold()
	s = hold.state
	hold.send_run("millbrook", _band(hold), true)
	s.raid.incoming = {"place": RaidRules.raid_place("hideout"), "source": "hideout", "arrive": s.clock + 7200.0,
		"seen": s.clock, "tribute": 50, "hold": 0.1, "warned_fall": false}
	hold.advance(10.0 * 60.0)
	check("raiders on their way: they come home", s.runs.size(), 0)
	check("and say so", str(s.reports[0].get("stopped", "")).contains("raiders"), true)
	hold.free()

	# A wounded fighter stays home and heals; the others go on while they still win easily, and the healed one
	# rejoins when the warband is back.
	hold = _hold()
	s = hold.state
	var band := _band(hold)
	hold.send_run("millbrook", band, true)
	hold.advance(10.0 * 60.0)
	var hurt: Dictionary = s.fighters[band[0].id]
	hurt.status = "idle"
	hurt.wound = Progression.make_wound(false, s.clock, 0.0, hold._rng)
	var out: Dictionary = s.runs.values()[0]
	out.members = out.members.filter(func(m: Dictionary) -> bool: return m.id != hurt.id)
	hurt.run = ""
	hold.advance(10.0 * 60.0)
	check("the rest went on without the wounded one", s.runs.size(), 1)
	check("who stayed home", s.runs.values()[0].members.any(func(m: Dictionary) -> bool: return m.id == hurt.id), false)
	check("the wound's news is quiet: they rejoin by themselves", hold.in_streak(hurt.id), true)
	hurt.wound.until = s.clock
	hold.advance(30.0 * 60.0)
	check("healed, they rejoined the warband", s.runs.values()[0].members.any(func(m: Dictionary) -> bool: return m.id == hurt.id), true)
	hold.free()


func _elsewhere() -> void:
	var hold := _hold()
	var s: Dictionary = hold.state
	var sent: Dictionary = hold.send_run("millbrook", _band(hold), true)
	check("send them on to another place after this trip", hold.keep_going(sent.run, true, "toll_road").ok, true)
	hold.advance(10.0 * 60.0)
	check("they went on to the toll road", s.runs.values()[0].location, "toll_road")
	check("a new streak there", int(s.runs.values()[0].streak.wins), 0)
	check("the news says where they went", str(s.news[0].text).contains("Old Toll Road"), true)
	check("not to a one-fight place", hold.keep_going(s.runs.keys()[0], true, "shore").get("ok", true), false)
	hold.free()


func _plans() -> void:
	var hold := _hold()
	var s: Dictionary = hold.state
	s.gold = 10.0
	check("the keep's next stage is too dear now", StrongholdRules.upgrade_problem(s, "keep") != "", true)
	check("plan it", hold.plan("keep").ok, true)
	check("it waits", s.plan.get("building", ""), "keep")
	check("the guide looks past a planned keep", GuideRules.current(s).get("id", "") != "keep_2", true)
	s.gold = 500.0
	s.resources.timber = 200
	hold.advance(1.0)
	check("enough in the stores: it started by itself", s.buildings.keep.build.is_empty(), false)
	check("and the plan is done", s.plan.is_empty(), true)
	check("the news says so, quietly", s.news[0].get("quiet", false), true)
	check("a building under construction can't be planned", hold.plan("keep").get("ok", true), false)
	check("unplan works", hold.plan("").ok, true)
	hold.free()
