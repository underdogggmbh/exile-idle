extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_stronghold.gd
## Feeds the sample items into a fresh game and checks the armory, equipping, selling,
## duplicates and the save round trip. Exits with the number of failed checks.

func _run() -> bool:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var items := _sample_items()
	var by_name := {}
	for item in items:
		by_name[item.name] = item

	check("starts with three fighters", hold.state.fighters.size(), 3)
	check("starting gold", hold.state.gold, Stronghold.STARTING_GOLD)
	check("armory starts empty", hold.state.armory.size(), 0)

	var result: Dictionary = hold.add_item(by_name["Mind Gyre"], "Dani")
	check("ring accepted", result.ok, true)
	check("ring is in the armory", hold.state.armory.size(), 1)
	check("ring is an upgrade for someone", result.event.upgrade.is_empty(), false)
	check("same ring again is a duplicate", hold.add_item(by_name["Mind Gyre"], "Tom").ok, false)

	var exalt_result: Dictionary = hold.add_item(by_name["Exalted Orb"], "Tom")
	check("exalt accepted", exalt_result.ok, true)
	check("exalt is not gear", exalt_result.event.upgrade, {})
	check("double press ignored", hold.add_item(by_name["Exalted Orb"], "Tom").get("reason", ""), "double press")

	for item in items:
		hold.add_item(item, "Dani")
	check("all samples in the armory (ring and exalt once)", hold.state.armory.size(), 13)

	var ring_id: String = result.event.item_id
	var target: String = result.event.upgrade.fighter
	var before: int = hold.stats_of(target).power
	var equipped: Dictionary = hold.equip(target, ring_id)
	check("equip works", equipped.ok, true)
	check("ring went into a ring slot", equipped.slot in ["ring1", "ring2"], true)
	check("ring is worn", hold.worn_by(ring_id), target)
	check("ring made them stronger", hold.stats_of(target).power > before, true)
	check("worn ring can't be sold", hold.sell(ring_id).ok, false)

	var other: String = ""
	for fighter_id in hold.state.fighters:
		if fighter_id != target:
			other = fighter_id
			break
	hold.equip(other, ring_id, "ring1")
	check("ring moves to the other fighter", hold.worn_by(ring_id), other)
	check("first fighter lost it", ring_id in hold.state.fighters[target].equipment.values(), false)

	check("unequip works", hold.unequip(other, "ring1").ok, true)
	check("ring back in the armory", hold.worn_by(ring_id), "")
	var gold_before: float = hold.state.gold
	check("sell works", hold.sell(ring_id).ok, true)
	check("sell pays", hold.state.gold > gold_before, true)
	check("sold ring is gone", hold.state.armory.has(ring_id), false)

	var crossbow_id := _id_of(hold, "Dragon Core")
	var witch := _fighter_with_background(hold, "witch")
	var problem: Dictionary = hold.equip(witch, crossbow_id, "weapon")
	check("witch is too weak for the crossbow", problem.ok, false)

	var bow_id := _id_of(hold, "Honed Rider Bow of Ease")
	var quiver_id := _id_of(hold, "Gleaming Two-Point Quiver")
	var poacher := _fighter_with_background(hold, "poacher")
	hold.state.fighters[poacher].attributes = {"str": 40, "dex": 60, "int": 10}
	check("poacher takes the bow", hold.equip(poacher, bow_id, "weapon").ok, true)
	check("and the quiver", hold.equip(poacher, quiver_id, "offhand").ok, true)
	check("crossbow replaces bow and drops the quiver", hold.equip(poacher, crossbow_id, "weapon").ok, true)
	check("quiver came off", hold.state.fighters[poacher].equipment.offhand, "")

	var round_trip: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(hold.state)))
	check("save keeps the armory", round_trip.armory.size(), hold.state.armory.size())
	check("save keeps worn gear", round_trip.fighters[poacher].equipment.weapon, crossbow_id)
	check("save keeps levels as ints", typeof(round_trip.fighters[poacher].level), TYPE_INT)
	check("re-read item keeps its id", round_trip.armory[crossbow_id].id, crossbow_id)
	check("re-read item keeps its stats", FighterStats.compute(round_trip.fighters[poacher], round_trip.armory).power,
		hold.stats_of(poacher).power)

	hold.free()
	_second_screen_layer(by_name)
	_save_safety()
	_stronghold_buildings(by_name)
	_review_two_fixes(by_name)
	_show_dont_tell()
	return true


## Review 3 (show, don't tell): the news bar picks the important news of a burst, news carries icon parts
## that survive a save, and the status strip's entries have icons.
func _show_dont_tell() -> void:
	var burst := [{"id": 3, "kind": "item", "at": 100.0}, {"id": 2, "kind": "upgrade", "at": 99.0},
		{"id": 1, "kind": "item", "at": 98.0}]
	check("a burst shows its most important news", UiKit.headline(burst, 0).id, 2)
	check("news already seen does not win", UiKit.headline(burst, 2).id, 3)
	var old := [{"id": 5, "kind": "item", "at": 500.0}, {"id": 4, "kind": "raid", "at": 100.0}]
	check("news from long before is not part of the burst", UiKit.headline(old, 0).id, 5)

	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	hold.send_run("millbrook", [{"id": hold.state.fighters.keys()[0], "row": "front"}])
	hold.advance(3600.0)
	var win: Dictionary = hold.state.news.filter(func(n: Dictionary) -> bool: return n.kind in ["win", "loss"])[0]
	check("a fight's news has icon parts", win.has("parts"), true)
	var loaded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(hold.state)))
	var again: Dictionary = loaded.news.filter(func(n: Dictionary) -> bool: return n.id == win.id)[0]
	check("the parts survive a save", again.get("parts", []).size(), win.parts.size())
	check("every chip names its icon", hold.attention().all(func(e: Dictionary) -> bool: return e.has("icon") and e.has("word")), true)
	hold.free()


## Phase 3: plots, construction, workers, storage, the infirmary, captives as workers, building effects.
func _stronghold_buildings(by_name: Dictionary) -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	check("starts as a camp", StrongholdRules.stage(s), "Camp")
	check("camp has 4 plots", StrongholdRules.plots(s), 4)
	check("starts with 4 workers", StrongholdRules.workers_free(s), 4)
	check("core buildings stand", s.buildings.keys(), ["keep", "barracks", "tavern", "war_table", "walls"])
	check("six beds to start", hold.beds(), 6)

	check("no lumber camp on a locked plot", hold.build(5, "lumber_camp").ok, false)
	var gold_before: float = s.gold
	check("build a lumber camp", hold.build(0, "lumber_camp").ok, true)
	check("building costs gold", s.gold, gold_before - 40.0)
	check("one builder is busy", StrongholdRules.builders_busy(s), 1)
	check("the only builder is busy", hold.build(1, "farm").get("reason", ""), "All builders are busy.")
	check("cancel gives everything back", hold.cancel_build("p0").ok, true)
	check("gold is back", s.gold, gold_before)
	check("the plot is empty again", s.buildings.has("p0"), false)

	hold.build(0, "lumber_camp")
	hold.advance(4.0 * 60.0 + 1.0)
	check("the lumber camp is done", StrongholdRules.level(s, "p0"), 1)
	check("workers start on their own", s.buildings.p0.workers, 3)
	check("one worker stays idle", StrongholdRules.workers_free(s), 1)
	check("news says it is built", s.news[0].kind, "built")
	check("no fourth worker in three slots", hold.assign_workers("p0", 1).ok, false)
	var timber_before: int = s.resources.timber
	hold.advance(3600.0)
	check("three workers cut 45 timber an hour", int(s.resources.timber) - timber_before, 45)

	s.gold = 5000.0
	s.resources.timber = 240
	s.resources.stone = 0
	hold.advance(3600.0)
	check("timber stops at the storage cap", s.resources.timber, StrongholdRules.storage(s))
	check("a full store shows up", _attention_ids(hold).has("full"), true)

	s.resources.stone = 100
	check("upgrade the keep", hold.upgrade_building("keep").ok, true)
	hold.advance(15.0 * 60.0 + 1.0)
	check("the keep is an outpost", StrongholdRules.stage(s), "Outpost")
	check("an outpost has 6 plots", StrongholdRules.plots(s), 6)
	check("settlers arrive with the upgrade", int(s.workers), 6)
	check("fighters at home eat", hold.food_per_hour(), 4.5)
	check("plot 5 is open now", hold.build(5, "farm").ok, true)
	hold.advance(5.0 * 60.0 + 1.0)
	check("the farm took the idle workers", s.buildings.p5.workers, 3)
	check("assign takes a worker out", hold.assign_workers("p5", -1).ok, true)
	check("and puts it back", hold.assign_workers("p5", 1).ok, true)

	# Building effects
	check("tavern level 1 has 4 faces", StrongholdRules.tavern_faces(s), 4)
	hold.upgrade_building("tavern")
	hold.advance(10.0 * 60.0 + 1.0)
	check("tavern level 2 has 5 faces", StrongholdRules.tavern_faces(s), 5)
	hold.upgrade_building("barracks")
	hold.advance(12.0 * 60.0 + 1.0)
	check("barracks level 2 has 8 beds", hold.beds(), 8)
	check("two warbands at once to start", StrongholdRules.warbands(s), 2)

	# Infirmary and flasks
	var fighter_id: String = s.fighters.keys()[0]
	s.fighters[fighter_id].wound = {"name": "Broken arm", "until": s.clock + 7200.0}
	var flask_id: String = hold.add_item(by_name["Greater Life Flask"], "Dani").event.item_id
	check("no treatment without an infirmary", hold.treat(fighter_id, flask_id).ok, false)
	s.resources.stone = 100
	s.resources.timber = 200
	check("build an infirmary", hold.build(1, "infirmary").ok, true)
	check("only one infirmary", StrongholdRules.build_problem(s, 2, "infirmary") != "", true)
	hold.advance(10.0 * 60.0 + 1.0)
	check("the infirmary stands", StrongholdRules.infirmary(s).is_empty(), false)
	check("the wounded fighter gets a bed", hold.patients().size(), 1)
	var left_before: float = float(s.fighters[fighter_id].wound.until) - s.clock
	hold.advance(600.0)
	var left_after: float = float(s.fighters[fighter_id].wound.until) - s.clock
	check("a bed heals 1.5x as fast", is_equal_approx(left_before - left_after, 900.0), true)
	check("a spare flask is medicine", hold.best_medicine().get("item", ""), flask_id)
	check("treat with the flask", hold.treat(fighter_id, flask_id).ok, true)
	check("the flask is used up", s.armory.has(flask_id), false)
	check("the wound is shorter", float(s.fighters[fighter_id].wound.until) - s.clock < left_after * 0.8, true)

	# Captives become workers
	var captive := CompanyRules.new_recruit(hold._rng, "captive", [])
	s.tavern.pool.push_front(captive)
	var workers_before := int(s.workers)
	check("put a captive to work", hold.put_to_work(0).ok, true)
	check("one more worker", int(s.workers), workers_before + 1)
	check("only captives can be put to work", hold.put_to_work(0).ok, false)

	check("demolish frees the plot", hold.demolish("p5").ok, true)
	check("the core stays", hold.demolish("keep").ok, false)

	var old: Dictionary = JSON.parse_string(JSON.stringify(s))
	old.version = 4
	old.buildings = {"armory": {"level": 3, "items": []}}
	old.erase("workers")
	var migrated: Dictionary = hold._normalize(old)
	check("old saves get the new core buildings", migrated.buildings.has("keep"), true)
	check("old saves lose the prototype buildings", migrated.buildings.has("armory"), false)
	check("old saves get workers", migrated.workers, StrongholdRules.STARTING_WORKERS)
	var round_trip: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	check("a save keeps the buildings", round_trip.buildings.size(), s.buildings.size())
	check("a save keeps levels as ints", typeof(round_trip.buildings.keep.level), TYPE_INT)
	hold.free()


## News, undo, equip best, what needs attention, the first steps guide and map difficulty.
func _second_screen_layer(by_name: Dictionary) -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	check("guide starts at step one", GuideRules.current(hold.state).id, "item")
	check("step one names the hotkey", GuideRules.current(hold.state).text.contains("Ctrl+B"), true)
	check("without the helper, step one points at Paste item",
		GuideRules.current(hold.state, "Ctrl+B", false).text.contains("Paste item"), true)

	var added: Dictionary = hold.add_item(by_name["Mind Gyre"], "Dani")
	check("an item makes news", hold.state.news.size(), 1)
	check("upgrade news offers to equip", hold.state.news[0].action.get("type", ""), "equip")
	check("guide moves on to equipping", GuideRules.current(hold.state).id, "equip")
	check("attention lists the upgrade", _attention_ids(hold).has("upgrades"), true)
	check("attention lists ready fighters", _attention_ids(hold).has("ready"), true)
	check("the news action equips the item", hold.apply(hold.state.news[0].action).ok, true)
	check("the ring is worn now", hold.worn_by(added.event.item_id) != "", true)
	check("no upgrade waits after equipping", _attention_ids(hold).has("upgrades"), false)
	check("guide moves on to the raid", GuideRules.current(hold.state).id, "raid")

	var exalt_id: String = hold.add_item(by_name["Exalted Orb"], "Tom").event.item_id
	var gold_before: float = hold.state.gold
	check("sell the exalt", hold.sell(exalt_id).ok, true)
	check("selling offers an undo", hold.state.news[0].action.get("type", ""), "buy_back")
	check("undo buys it back", hold.buy_back(exalt_id).ok, true)
	check("the exalt is back", hold.state.armory.has(exalt_id), true)
	check("the gold is back", hold.state.gold, gold_before)
	check("undo works only once", hold.buy_back(exalt_id).ok, false)

	for item in by_name.values():
		hold.add_item(item, "Dani")
	var poacher := _fighter_with_background(hold, "poacher")
	hold.state.fighters[poacher].attributes = {"str": 40, "dex": 60, "int": 10}
	var power_before: int = hold.stats_of(poacher).power
	var best: Dictionary = hold.equip_best(poacher)
	check("equip best puts something on", best.get("count", 0) > 0, true)
	check("equip best makes them stronger", hold.stats_of(poacher).power > power_before, true)
	check("nothing better is left for them", hold.upgrades_for(poacher).size(), 0)

	var members: Array = []
	for fighter_id in hold.ready_fighters():
		members.append({"id": fighter_id, "row": "front"})
	hold.state.resources.provisions = 100
	check("send a raid", hold.send_run("millbrook", members).ok, true)
	check("guide moves on to building", GuideRules.current(hold.state).id, "build")
	check("build a lumber camp", hold.build(0, "lumber_camp").ok, true)
	check("guide waits for the report", GuideRules.current(hold.state).id, "report")
	hold.advance(60.0 * 60.0)
	check("a finished raid makes news", hold.state.news[0].kind in ["win", "loss"], true)
	check("raid news offers to send again", hold.state.news[0].action.get("type", ""), "send_run")
	check("attention lists the report", _attention_ids(hold).has("reports"), true)
	hold.mark_reports_read()
	check("reading reports clears it", _attention_ids(hold).has("reports"), false)
	check("guide moves on to hiring", GuideRules.current(hold.state).id, "hire")
	hold.state.gold = 1000.0
	check("hire someone", hold.hire(0).ok, true)
	check("first steps done, goals next", GuideRules.current(hold.state).kind, "goal")
	check("news never grows past its limit", hold.state.news.size() <= hold.MAX_NEWS, true)

	var easy: Dictionary = hold.difficulty("millbrook")
	check("difficulty has a word", easy.word in ["Easy", "Fair", "Risky", "Deadly"], true)
	check("the keep looks deadly for a young company", hold.difficulty("redcliff").word, "Deadly")
	check("difficulty is cached", hold.difficulty("millbrook") == easy, true)

	var old: Dictionary = JSON.parse_string(JSON.stringify(hold.state))
	old.version = 3
	old.stats = {"items_sent": 5, "gold_earned": 10.0, "by_player": {}}
	for key in ["news", "sold", "next_news_id"]:
		old.erase(key)
	var migrated: Dictionary = hold._normalize(old)
	check("old saves get news", migrated.news, [])
	check("old saves get a news counter", migrated.next_news_id, 1)
	check("old saves with gear skip the equip step", migrated.stats.equips, 1)
	check("old saves with reports skip the raid step", migrated.stats.runs_sent, 1)
	hold.free()


## The save survives a crash between its two steps, and a broken save is kept, never deleted.
func _save_safety() -> void:
	var path := "user://test_save.json"
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	hold.state.gold = 4321.0
	hold.save_game(path)
	var other: Node = load("res://scripts/autoload/stronghold.gd").new()
	check("save loads", other.load_game(path), true)
	check("save keeps the gold", roundi(other.state.gold), 4321)

	DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".tmp"))
	check("a save left as .tmp still loads", other.load_game(path), true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))

	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ this is not json")
	file.close()
	check("a broken save does not load", other.load_game(path), false)
	var kept := false
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("test_save.broken-"):
			kept = true
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + name))
	check("the broken save is kept as a copy", kept, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	hold.free()
	other.free()


func _attention_ids(hold: Node) -> Array:
	return hold.attention().map(func(entry: Dictionary) -> String: return entry.id)


func _id_of(hold: Node, item_name: String) -> String:
	for item in hold.state.armory.values():
		if item.name == item_name:
			return item.id
	return ""


func _fighter_with_background(hold: Node, background: String) -> String:
	for fighter_id in hold.state.fighters:
		if hold.state.fighters[fighter_id].background == background:
			return fighter_id
	return ""


func _sample_items() -> Array:
	var items := []
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		items.append(PoeItemParser.parse(text))
	return items


## Fixes from the review of phases 3 to 5 (docs/UX_REVIEW.md, review 2).
func _review_two_fixes(by_name: Dictionary) -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	s.tavern.next_refresh = 1e12

	# 28: hunger stays on while the stores are empty, with one news line, also after time away.
	s.resources.provisions = 0
	for i in 3600:
		hold.advance(2.0)
	check("hungry while there is no food", s.hungry, true)
	check("so morale is low", hold.low_morale(), true)
	var hunger_news := func() -> int:
		return s.news.filter(func(n: Dictionary) -> bool: return n.text.begins_with("The provisions ran out")).size()
	check("one news line for it", hunger_news.call(), 1)
	hold.catch_up(8.0 * 3600.0)
	check("time away does not flood the news", hunger_news.call() <= 5, true)
	s.resources.provisions = 100
	s.gold = 1000.0
	hold.advance(2.0)
	check("food in the stores ends it", s.hungry, false)

	# 29: income alone tells the screens when something becomes affordable.
	var fresh: Node = load("res://scripts/autoload/stronghold.gd").new()
	fresh.state = fresh.new_state()
	fresh.state.tavern.next_refresh = 1e12
	fresh.state.gold = 30.0
	for f in fresh.state.fighters.values():
		f.wage = 0
	fresh.advance(1.0)
	var changes := [0]
	fresh.changed.connect(func() -> void: changes[0] += 1)
	for i in 30:
		fresh.advance(60.0)
	check("a lumber camp became affordable by income", StrongholdRules.can_afford(fresh.state, StrongholdRules.cost("lumber_camp", 1)), true)
	check("and the screens heard about it", changes[0] > 0, true)
	fresh.free()

	# 37: a refund may go past the storage cap.
	s.resources.timber = 250
	check("build a farm", hold.build(0, "farm").ok, true)
	s.resources.timber = 250
	hold.cancel_build("p0")
	check("cancel gives back all the timber, even past the cap", int(s.resources.timber), 270)

	# 39: bad news first in the attention row.
	s.hungry = true
	s.reports.append({"read": false})
	check("bad news comes first", hold.attention()[0].tone, "bad")
	s.reports.clear()

	# 40: heal time counts the infirmary bed.
	s.resources.timber = 400
	s.resources.stone = 400
	check("build an infirmary", hold.build(1, "infirmary").ok, true)
	hold.advance(10.0 * 60.0 + 1.0)
	var patient: Dictionary = s.fighters.values()[0]
	patient.wound = {"name": "Broken arm", "until": s.clock + 3600.0, "stats": {}, "serious": true}
	check("in a bed a 60 minute wound heals in 40", is_equal_approx(hold.heal_seconds(patient), 2400.0), true)

	# 38, 30, 32, 44: the trophy hall, upgrade numbers with its bonus, trophies are never upgrades.
	s.buildings.keep.level = 3
	s.resources.iron = 400
	check("build a trophy hall", hold.build(2, "trophy_hall").ok, true)
	hold.advance(15.0 * 60.0 + 1.0)
	var quill: Dictionary = hold.add_item(by_name["The Wicked Quill"], "Dani").event
	var flask: Dictionary = hold.add_item(by_name["Greater Life Flask"], "Dani").event
	check("put the quill on display", hold.display_trophy(quill.item_id, true).ok, true)
	check("a trophy is never an upgrade", hold.upgrades_for(s.fighters.keys()[1]).any(
		func(u: Dictionary) -> bool: return u.item == quill.item_id), false)
	s.banners.append("redcliff")
	s.banners.append("blackfort")
	var someone: String = s.fighters.keys()[1]
	var fit := FighterStats.best_fit(s.fighters[someone], s.armory, s.armory[flask.item_id], hold.stats_of(someone), hold.company_stats())
	check("upgrade numbers start from the power the roster shows", fit.power_before, hold.stats_of(someone).power)
	check("both sides count the banners, so a flask does not look like a loss", fit.power_after >= fit.power_before, true)
	hold.display_trophy(quill.item_id, false)
	check("tear down the trophy hall", hold.demolish("p2").ok, true)
	check("its trophies go back to the armory", s.armory.values().any(func(i: Dictionary) -> bool: return i.get("trophy", false)), false)

	# 43: items PoE2 corrupted cannot be crafted.
	var corrupted: Dictionary = s.armory[flask.item_id].duplicate(true)
	corrupted.item_class = "Body Armours"
	corrupted.flags = ["Corrupted"]
	check("a corrupted item cannot be crafted", ItemCraft.can_craft(corrupted), false)
	hold.free()

	# 41: the drill master is a gold sink with a use.
	var d: Node = load("res://scripts/autoload/stronghold.gd").new()
	d.state = d.new_state()
	d.state.gold = 1000.0
	d.state.tavern.next_refresh = 1e12
	var learner: Dictionary = d.state.fighters.values()[0]
	var slow: Node = load("res://scripts/autoload/stronghold.gd").new()
	slow.state = d.state.duplicate(true)
	check("hire a drill master", d.hire_drill_master().ok, true)
	check("it costs per fighter", is_equal_approx(d.state.gold, 1000.0 - StrongholdRules.drill_master_cost(d.state)), true)
	d.advance(1800.0)
	slow.advance(1800.0)
	check("fighters drill faster with one", float(learner.xp) > float(slow.state.fighters[learner.id].xp) or int(learner.level) > 1, true)
	d.hire_drill_master()
	d.hire_drill_master()
	check("up to three hours ahead", d.hire_drill_master().ok, false)
	d.free()
	slow.free()

	# 35: the guide asks to free a plot when none is left.
	var g: Node = load("res://scripts/autoload/stronghold.gd").new()
	g.state = g.new_state()
	var gs: Dictionary = g.state
	for key in ["items_sent", "equips", "runs_sent", "built", "reports_read", "hired"]:
		gs.stats[key] = 1
	gs.world.wolfwood.beaten = 1
	gs.buildings.keep.level = 2
	gs.buildings.walls.level = 2
	for plot in StrongholdRules.plots(gs):
		gs.buildings["p%d" % plot] = {"kind": "lumber_camp", "level": 1, "plot": plot, "workers": 0, "build": {}}
	check("no free plot: the guide says how to get one", str(GuideRules.current(gs).id).begins_with("plot_for_"), true)
	g.free()
