extends "res://tests/test_base.gd"
## The overlay over PoE2 (docs/DESIGN.md, The overlay): what OverlayView.model shows for a state, which
## quip a news entry calls for, who says it, how often, and that every line fits the narrow card.
## Run: godot --headless --path . -s res://tests/test_overlay.gd


func _run() -> bool:
	_lines()
	_events()
	_gaps()
	_model()
	return true


func _hold() -> Node:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 11
	hold.state = hold.new_state()
	hold.state.resources.provisions = 200
	for f in hold.state.fighters.values():
		f.traits = []
		f.base_life = 70
	return hold


func _band(hold: Node) -> Array:
	var members: Array = []
	for f in hold.state.fighters.values():
		members.append({"id": f.id, "row": "front"})
	return members


func _lines() -> void:
	var too_long := PackedStringArray()
	var dashes := 0
	var placeless := true
	for event in Quips.LINES:
		var lines: Array = Quips.LINES[event]
		if lines.filter(func(l: String) -> bool: return not l.contains("{place}")).is_empty():
			placeless = false
		for l in lines:
			if l.format({"place": "Millbrook Farm"}).length() > 50:
				too_long.append(l)
			if l.contains(char(0x2014)) or l.contains(char(0x2013)):
				dashes += 1
	for background in Quips.BACKGROUND_LINES:
		for event in Quips.BACKGROUND_LINES[background]:
			for l in Quips.BACKGROUND_LINES[background][event]:
				if l.length() > 50:
					too_long.append(l)
				if not Quips.LINES.has(event):
					too_long.append("unknown event " + event)
	check("every quip fits two short lines on the card", ", ".join(too_long), "")
	check("no dashes in quips", dashes, 0)
	check("every kind of quip has a line that needs no place", placeless, true)
	check("every quip has a weight", Quips.LINES.keys().all(func(e: String) -> bool: return Quips.WEIGHT.has(e)), true)
	var first := Quips.line("win", 4, "witch", "Millbrook Farm")
	check("the same news picks the same line on both PCs", Quips.line("win", 4, "witch", "Millbrook Farm"), first)
	check("a line said lately is skipped", Quips.line("win", 4, "witch", "Millbrook Farm", [first]) != first, true)
	check("the place goes in", Quips.line("send", 0, "", "Wolfwood").contains("{place}"), false)
	check("no place: no line that needs one", Quips.line("raid_warning", 3, "", "").contains("{place}"), false)
	check("an unknown event says nothing", Quips.line("nothing", 1), "")


func _events() -> void:
	var hold := _hold()
	var s: Dictionary = hold.state
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		if CompanyRules.is_wearable(item):
			hold.add_item(item, "Test")
	for f in s.fighters.values():
		hold.equip_best(f.id)

	# A won raid: the best fighter of the warband speaks about the place.
	var band := _band(hold)
	hold.send_run("millbrook", band)
	hold.advance(30.0 * 60.0)
	var win: Dictionary = s.news.filter(func(n: Dictionary) -> bool: return n.kind == "win")[0]
	check("a won raid calls for a win quip", Quips.event_of(win), "win")
	var who := Quips.speaker(s, win, "win")
	check("someone who was there says it", band.any(func(m: Dictionary) -> bool: return m.id == who), true)
	check("about the place", Quips.place_of(s, win), "Millbrook Farm")

	# Keep going: the routine wins after the first are quiet, and only the small streak quip goes with them.
	hold.mark_reports_read()
	hold.send_run("millbrook", _band(hold), true)
	var quiet: Array = []
	for i in 12:
		hold.advance(10.0 * 60.0)
		hold.mark_reports_read()
		quiet = s.news.filter(func(n: Dictionary) -> bool: return n.kind == "win" and n.get("quiet", false))
		if not quiet.is_empty():
			break
	check("a routine win in a streak", quiet.is_empty(), false)
	if not quiet.is_empty():
		check("calls for the small streak quip", Quips.event_of(quiet[0]), "streak")
	for run_id in s.runs.keys():
		hold.keep_going(run_id, false)
	hold.advance(30.0 * 60.0)

	# Items: an upgrade, a stack of orbs, a gem, a waystone, and gear nobody needs.
	var flask := PoeItemParser.parse("Item Class: Life Flasks\nRarity: Normal\nLesser Life Flask\n--------\nRecovers 50 Life over 3 Seconds"
		+ "\nConsumes 10 of 50 Charges on use\n--------\nRequires: Level 1\n--------\nItem Level: 2")
	var arrived: Dictionary = hold.add_item(flask, "Test")
	var item_news: Dictionary = s.news[0]
	check("an item news entry", Quips.event_of(item_news) in Quips.ITEM_EVENTS, true)
	check("an upgrade calls for the upgrade quip", Quips.event_of(item_news), "upgrade" if not arrived.event.upgrade.is_empty() else "junk")
	if not arrived.event.upgrade.is_empty():
		check("the fighter who gets it says it", Quips.speaker(s, item_news, "upgrade"), str(arrived.event.upgrade.fighter))
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		if item.get("item_class", "") == "Stackable Currency":
			hold.add_item(item, "Test")
			check("orbs: the stash quip", Quips.event_of(s.news[0]), "stash")
			break
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		if WorldRules.is_waystone(item):
			hold.add_item(item, "Test")
			check("a waystone: the waystone quip", Quips.event_of(s.news[0]), "waystone")
			break
	var gems := PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/gems_guess.txt"))
	if not gems.is_empty():
		hold.add_item(PoeItemParser.parse(gems[0]), "Test")
		check("a gem: the gem quip", Quips.event_of(s.news[0]), "gem")

	# A level up: the fighter speaks.
	var f: Dictionary = s.fighters.values()[0]
	hold._level_news(f)
	check("a level up calls for the level quip", Quips.event_of(s.news[0]), "level")
	check("the one who leveled says it", Quips.speaker(s, s.news[0], "level"), str(f.id))

	# Raids on the stronghold, and news that says nothing.
	check("walls that held", Quips.event_of({"kind": "win", "about": "defense"}), "raid_held")
	check("raiders who got in", Quips.event_of({"kind": "loss", "about": "defense"}), "raid_lost")
	check("raiders coming, walls may fall", Quips.event_of({"kind": "raid"}), "raid_warning")
	check("a quiet heal says nothing", Quips.event_of({"kind": "healed", "quiet": true}), "")
	check("plain info says nothing", Quips.event_of({"kind": "info", "text": "Scouts are back from Wolfwood."}), "")
	check("a reveal says nothing", Quips.event_of(s.news.filter(func(n: Dictionary) -> bool:
		return n.get("parts", []).size() > 0 and str(n.parts[0][1]) == "unlocks").front() if s.news.any(func(n: Dictionary) -> bool:
		return n.get("parts", []).size() > 0 and str(n.parts[0][1]) == "unlocks") else {"kind": "info"}), "")
	hold.free()


func _gaps() -> void:
	check("a big quip may follow soon after another", Quips.may_speak("level", 15.0, INF), true)
	check("but not on top of one", Quips.may_speak("level", 3.0, INF), false)
	check("a normal quip waits a while after any quip", Quips.may_speak("win", 60.0, INF), false)
	check("and speaks after that", Quips.may_speak("win", 200.0, INF), true)
	check("routine talk needs a long silence", Quips.may_speak("streak", 300.0, INF), false)
	check("the same kind does not come right back", Quips.may_speak("win", 500.0, 30.0), false)
	check("bored at most every quarter hour", Quips.may_speak("idle", 2000.0, 600.0), false)


func _model() -> void:
	var view_script: GDScript = load("res://scripts/ui/overlay_view.gd")
	var hold := _hold()
	var s: Dictionary = hold.state
	var empty: Dictionary = view_script.model(s, [], {"kind": "goal", "short": "Raid Millbrook", "text": "Raid Millbrook"}, s.clock)
	check("nothing going on: no warbands", empty.runs.size(), 0)
	check("and no raiders", empty.raid.is_empty(), true)
	check("then the goal shows", str(empty.guide.get("short", "")), "Raid Millbrook")
	check("nothing next", float(empty.next), -1.0)

	var sent: Dictionary = hold.send_run("millbrook", _band(hold), true)
	var run: Dictionary = s.runs[sent.run]
	var span := float(run.end) - float(run.start)
	var attention := [{"icon": "report", "count": 2, "tone": "good", "text": "2 reports"},
		{"icon": "ready", "count": 0, "tone": "info", "text": "ready"}]
	var m: Dictionary = view_script.model(s, attention, {"kind": "goal", "short": "Raid Millbrook"}, float(run.start) + span * 0.1)
	check("one warband on the road", m.runs.size(), 1)
	check("named after the place", m.runs[0].name, "Millbrook Farm")
	check("walking out", m.runs[0].phase, "out")
	check("it keeps going", m.runs[0].repeat, true)
	check("what waits: only what has a count", m.waiting.size(), 1)
	check("something waits and a warband is out: no goal line", m.guide.is_empty(), true)
	check("the next thing is the warband", is_equal_approx(float(m.next), span * 0.9), true)
	m = view_script.model(s, [], {}, float(run.start) + span * 0.5)
	check("halfway: they fight", m.runs[0].phase, "fight")
	m = view_script.model(s, [], {}, float(run.start) + span * 0.8)
	check("then walk home", m.runs[0].phase, "back")
	check("with the time left", is_equal_approx(float(m.runs[0].left), span * 0.2), true)
	var step: Dictionary = view_script.model(s, attention, {"kind": "step", "short": "Equip it"}, s.clock)
	check("during the first steps the next step always shows", str(step.guide.get("short", "")), "Equip it")

	s.raid.incoming = {"place": RaidRules.raid_place("hideout"), "source": "hideout", "arrive": s.clock + 600.0,
		"seen": s.clock, "tribute": 50, "hold": 0.1, "warned_fall": false}
	m = view_script.model(s, [], {}, s.clock)
	check("raiders on their way", m.raid.is_empty(), false)
	check("the walls may fall", m.raid.tone, "bad")
	check("raiders count as the next thing too", float(m.next) <= 600.0, true)
	hold.free()
