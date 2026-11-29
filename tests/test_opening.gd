extends "res://tests/test_base.gd"
## The story's opening (Stronghold.new_game): one castaway, the burned tavern and barracks, the wreck on the
## shore, and the guide's first eight steps in order. Older saves keep their old six steps.
## Run: godot --headless --path . -s res://tests/test_opening.gd


func _run() -> bool:
	_opening()
	_ruins()
	_saves()
	return true


func _opening() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_game("Saltmarsh")
	var s: Dictionary = hold.state
	check("a new game starts on the shore", s.start, "shore")
	check("with the name it was given", s.name, "Saltmarsh")
	check("one castaway, nobody else", s.fighters.size(), 1)
	var first: Dictionary = s.fighters.values()[0]
	check("the castaway is a castaway", first.background, "castaway")
	check("with nothing on", first.equipment.values().all(func(id: String) -> bool: return id == ""), true)
	check("no timber at all", int(s.resources.timber), 0)
	check("a little food", int(s.resources.provisions), 20)
	check("the tavern is a ruin", StrongholdRules.is_ruin(s, "tavern"), true)
	check("the barracks too", StrongholdRules.is_ruin(s, "barracks"), true)
	check("the keep is a camp", StrongholdRules.stage(s), "Camp")
	check("three can sleep by the fire", hold.beds(), 3)
	check("nobody comes to a burned tavern", StrongholdRules.tavern_faces(s), 0)
	# What the screens show grows with the game: at first only the company.
	check("a new game starts with only the company on screen", RevealRules.tab_shown(s, "War Table"), false)
	check("no stronghold tab yet", RevealRules.tab_shown(s, "Stronghold"), false)
	check("no tavern tab yet", RevealRules.tab_shown(s, "Tavern"), false)
	check("the map shows only the nearest places", RevealRules.place_seen(s, "millbrook") and not RevealRules.place_seen(s, "toll_road"), true)
	check("the build list shows only what the camp can build",
		RevealRules.kind_seen(s, "lumber_camp") and not RevealRules.kind_seen(s, "forge"), true)
	check("the first news says what happened", str(s.news[0].text).contains("washed up"), true)
	hold.advance(1.0)
	check("so the tavern stays empty", s.tavern.pool.size(), 0)

	# 1. An item. No PoE2 item at hand: the club from the wreck.
	check("guide step 1: an item from PoE2", GuideRules.current(s).id, "item")
	check("of eight steps", GuideRules.current(s).count, 8)
	var club: Dictionary = hold.take_club()
	check("the club from the wreck", club.get("ok", false), true)
	check("it is in the armory", s.armory.values().any(func(i: Dictionary) -> bool: return i.name == "Wooden Club"), true)
	check("it does not count as a PoE2 item", int(s.stats.items_sent), 0)
	check("there is only one club", hold.take_club().get("ok", true), false)
	check("it is an upgrade for the castaway", s.news[0].action.get("type", ""), "equip")

	# 2. Equip it.
	check("guide step 2: equip it", GuideRules.current(s).id, "equip")
	check("equip the club", hold.apply(s.news[0].action).ok, true)
	check("the castaway holds the club", first.equipment.weapon != "", true)

	# 3. Clear the wreck: harmless, one fight only.
	check("guide step 3: clear the wreck", GuideRules.current(s).id, "shore")
	check("equipped: the war table appears", RevealRules.tab_shown(s, "War Table"), true)
	check("with the food raids need", RevealRules.shown(s, "provisions"), true)
	check("and says so in the news", s.news.any(func(n: Dictionary) -> bool: return str(n.text).begins_with("The war table is open")), true)
	check("the step names the castaway", GuideRules.current(s).text.contains(str(first.name).split(" ")[0]), true)
	check("the wreck looks easy", hold.difficulty("shore").word, "Easy")
	var members: Array = [{"id": first.id, "row": "front"}]
	check("send the castaway", hold.send_run("shore", members).ok, true)
	check("guide moves on while they are out", GuideRules.current(s).id, "report")
	hold.advance(10.0 * 60.0)
	check("the drowned are beaten", int(s.world.shore.beaten), 1)
	check("a second survivor crawled out", s.fighters.size(), 2)
	var second: Dictionary = s.fighters.values().filter(func(f: Dictionary) -> bool: return f.id != first.id)[0]
	check("another castaway", second.background, "castaway")
	check("the report says so", str(s.reports[0].notes).contains("crawled out of the wreck"), true)
	check("timber from the hull, enough for the tavern", int(s.resources.timber) >= 30, true)
	check("the drowned hold no grudge", s.raid.threat.has("shore"), false)
	check("the wreck is picked clean", hold.cleared("shore"), true)
	check("so nobody goes again", hold.send_run("shore", members).get("ok", true), false)

	# 4. The report.
	check("timber from the wreck shows in the top bar", RevealRules.shown(s, "timber"), true)
	check("the stronghold waits for the report", RevealRules.tab_shown(s, "Stronghold"), false)
	hold.mark_reports_read()
	hold.advance(1.0)
	check("report read: the stronghold appears", RevealRules.tab_shown(s, "Stronghold"), true)
	# 5. Rebuild the tavern.
	check("guide step 5: rebuild the tavern", GuideRules.current(s).id, "tavern")
	check("the tavern can be rebuilt now", StrongholdRules.upgrade_problem(s, "tavern"), "")
	check("rebuild it", hold.upgrade_building("tavern").ok, true)
	check("the tavern tab appears while it goes up", RevealRules.tab_shown(s, "Tavern"), true)
	check("guide: hire once it stands", GuideRules.current(s).text.contains("once the tavern stands"), true)
	check("still nobody while it is rebuilt", StrongholdRules.tavern_faces(s), 0)
	hold.advance(3.0 * 60.0)
	check("the tavern stands", int(s.buildings.tavern.level), 1)
	check("new faces came at once", s.tavern.pool.size(), StrongholdRules.tavern_faces(s))
	check("the first one is cheap", int(s.tavern.pool[0].fee) <= 55, true)
	check("the news says it stands again", s.news.any(func(n: Dictionary) -> bool: return str(n.text).contains("stands again")), true)
	check("rebuilding counts no plot", int(s.stats.plots_built), 0)

	# 6. Hire.
	check("guide step 6: hire", GuideRules.current(s).id, "hire")
	check("the gold covers the first face", s.gold >= float(s.tavern.pool[0].fee), true)
	check("hire them", hold.hire(0).ok, true)
	check("three now, every bed by the fire taken", s.fighters.size(), 3)

	# 7. Raid Millbrook.
	check("guide step 7: raid Millbrook", GuideRules.current(s).id, "raid")
	var band: Array = []
	for fighter_id in hold.ready_fighters():
		band.append({"id": fighter_id, "row": "front"})
	check("send all three", hold.send_run("millbrook", band).ok, true)

	# 8. Build a lumber camp.
	check("guide step 8: a lumber camp", GuideRules.current(s).id, "build")
	s.gold = maxf(s.gold, 100.0)
	check("Keep going shows up with Millbrook", RevealRules.shown(s, "keep_going"), true)
	check("build it", hold.build(0, "lumber_camp").ok, true)
	check("a building that makes things: workers show up", RevealRules.shown(s, "workers"), true)
	check("first steps done", RevealRules.shown(s, "goals"), true)
	check("now the build list also shows what the outpost adds",
		RevealRules.kind_seen(s, "forge") and not RevealRules.kind_seen(s, "trophy_hall"), true)
	check("raids stay out of sight in a camp", RevealRules.shown(s, "raids"), false)
	check("stone too", RevealRules.shown(s, "stone"), false)
	check("first steps done, the barracks next", GuideRules.current(s).id, "rebuild_barracks")
	check("the goal says what it gives", GuideRules.current(s).text.contains("beds"), true)
	hold.advance(30.0 * 60.0)
	check("Millbrook is angry now", float(s.raid.threat.get("millbrook", 0.0)) > 0.0, true)
	check("Millbrook taken: the next places appear on the map", RevealRules.place_seen(s, "toll_road"), true)
	check("and the news names them", s.news.any(func(n: Dictionary) -> bool: return str(n.text).begins_with("New on the map")), true)
	check("still not the far ones", RevealRules.place_seen(s, "ashford"), false)
	hold.free()


func _ruins() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_game()
	var s: Dictionary = hold.state
	s.gold = 500.0
	s.resources.timber = 200
	check("a ruin can't be torn down", hold.demolish("barracks").get("ok", true), false)
	check("start the barracks", hold.upgrade_building("barracks").ok, true)
	check("call it off", hold.cancel_build("barracks").ok, true)
	check("the ruin is still there", s.buildings.has("barracks"), true)
	check("still a ruin", StrongholdRules.is_ruin(s, "barracks"), true)
	check("the price came back", s.gold, 500.0)
	check("rebuild it for real", hold.upgrade_building("barracks").ok, true)
	hold.advance(10.0 * 60.0)
	check("the barracks stand", int(s.buildings.barracks.level), 1)
	check("six beds", hold.beds(), 6)
	check("its goal is gone", GuideRules.current(s).id != "rebuild_barracks", true)
	# The plain start the other tests use.
	var classic: Dictionary = hold.new_state()
	check("the plain test start keeps three fighters", classic.fighters.size(), 3)
	check("and every building standing", classic.buildings.values().all(func(b: Dictionary) -> bool: return int(b.level) == 1), true)
	check("it is not from the shore", GuideRules.from_shore(classic), false)
	check("it shows everything from the start", RevealRules.tab_shown(classic, "Tavern") and RevealRules.place_seen(classic, "redcliff"), true)
	check("its guide skips the shore", GuideRules.steps_for(classic).map(func(st: Dictionary) -> String: return st.id),
		["item", "equip", "raid", "build", "report", "hire"])
	hold.free()


func _saves() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_game("Driftwood")
	var copy: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(hold.state)))
	check("a saved opening keeps its start", copy.start, "shore")
	check("and its ruins", int(copy.buildings.tavern.level), 0)
	check("and its name", copy.name, "Driftwood")
	# Starting over from the title: the news numbers go on, so this PC's "seen" marks still line up.
	hold.state.next_news_id = 57
	hold.start_new_game("Second Try")
	check("a new stronghold from the title", hold.state.name, "Second Try")
	check("its first news goes on from the old numbers", int(hold.state.news[0].id), 57)
	check("and so does the next one", int(hold.state.next_news_id), 58)
	var old: Dictionary = hold.new_state()
	old.erase("start")
	old.version = 8
	old.world.erase("shore")
	var upgraded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(old)))
	check("an older save counts as the old start", upgraded.start, "classic")
	check("and gets the wreck on its map", upgraded.world.has("shore"), true)
	check("its guide still starts at the item", GuideRules.current(upgraded).id, "item")
	hold.free()
