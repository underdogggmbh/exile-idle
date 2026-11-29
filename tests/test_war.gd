extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_war.gd
## Fights, raids, wounds, levels, the tavern, wages and save upgrades. Also prints a balance table:
## win chance per location for a fresh company and for one geared with the sample items.

func _run() -> bool:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 42
	hold.state = hold.new_state()
	_fix_company(hold)

	# --- Fights -------------------------------------------------------------------
	var fresh := _all_members(hold)
	print("Win chance, fresh unarmed company of 3:")
	_print_table(hold, fresh)
	check("fresh company beats the farm", Combat.win_chance(hold.warband(fresh), WorldRules.enemy_group("millbrook")) >= 0.75, true)
	check("fresh company can't take Stonewatch", Combat.win_chance(hold.warband(fresh), WorldRules.enemy_group("stonewatch")), 0.0)

	_gear_up(hold)
	var geared := _all_members(hold)
	print("\nWin chance, company with the sample items:")
	_print_table(hold, geared)
	check("sample gear beats the bandit hideout", Combat.win_chance(hold.warband(geared), WorldRules.enemy_group("hideout")) >= 0.75, true)

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ashford := Combat.simulate(hold.warband(fresh), WorldRules.enemy_group("ashford"), rng)
	check("report has notes", ashford.notes.size() >= 2, true)
	print("\nAshford report, geared company: ", " ".join(ashford.notes))

	# --- Raids ------------------------------------------------------------------------
	hold.state = hold.new_state()
	_fix_company(hold)
	hold.advance(1.0)
	check("tavern filled on first tick", hold.state.tavern.pool.size(), StrongholdRules.tavern_faces(hold.state))

	var members := _all_members(hold)
	hold.state.resources.provisions = 0
	check("no provisions, no raid", hold.send_run("millbrook", members).ok, false)
	hold.state.resources.provisions = 60
	var sent: Dictionary = hold.send_run("millbrook", members)
	check("raid sent", sent.ok, true)
	check("fighters are away", hold.state.fighters.values().all(func(f: Dictionary) -> bool: return f.status == "run"), true)
	check("can't equip someone on a raid", hold.unequip(members[0].id, "weapon").ok, false)
	check("can't send them twice", hold.send_run("millbrook", members).ok, false)
	check("redcliff is locked", hold.location_open("redcliff"), false)

	var gold_before: float = hold.state.gold
	var provisions_before: int = hold.state.resources.provisions
	hold.advance(sent.minutes * 60.0 + 1.0)
	check("raid finished", hold.state.runs.size(), 0)
	check("report written", hold.state.reports.size(), 1)
	var report: Dictionary = hold.state.reports[0]
	check("fighters are back", hold.state.fighters.values().all(func(f: Dictionary) -> bool: return f.status == "idle"), true)
	check("they earned xp", hold.state.fighters.values().all(func(f: Dictionary) -> bool: return f.xp > 0 or f.level > 1), true)
	if report.outcome == "victory":
		check("farm plundered", hold.state.world.millbrook.plunder < 1.0, true)
		check("loot arrived", hold.state.gold > gold_before or hold.state.resources.provisions > provisions_before, true)
	check("place is scouted after a raid", hold.state.world.millbrook.scouted, true)
	print("Millbrook raid: %s, loot %s" % [report.outcome, report.loot])

	# --- Defeat and wounds ---------------------------------------------------------
	hold.state.resources.provisions = 100
	for f in hold.state.fighters.values():
		f.wound = {}
	var lost: Dictionary = hold.send_run("stonewatch", _all_members(hold))
	hold.advance(lost.minutes * 60.0 + 1.0)
	check("stonewatch beats the fresh company", hold.state.reports[0].outcome != "victory", true)
	var wounded: Array = hold.state.fighters.values().filter(func(f: Dictionary) -> bool: return Progression.is_wounded(f))
	check("someone got wounded", wounded.size() > 0, true)
	if not wounded.is_empty():
		var w: Dictionary = wounded[0]
		check("wounded can't go raiding", hold.is_available(w.id), false)
		hold.advance(4.0 * 3600.0)
		check("wounds heal with time", Progression.is_wounded(hold.state.fighters[w.id]), false)

	# --- Levels and perks ------------------------------------------------------------
	var f1: Dictionary = hold.state.fighters.values()[0]
	var str_before: int = f1.attributes.str
	f1.focus = "str"
	var gained: int = Progression.add_xp(f1, 2000.0, rng)
	check("big xp gives levels", gained >= 2, true)
	check("focus attribute grows", f1.attributes.str, str_before + gained * Progression.ATTRIBUTE_PER_LEVEL)
	check("one perk choice per level", f1.perk_choices.size(), gained)
	var perk: String = f1.perk_choices[0][0]
	check("pick a perk", hold.pick_perk(f1.id, perk).ok, true)
	check("perk is kept", perk in f1.perks, true)
	check("can't pick a perk that wasn't offered", hold.pick_perk(f1.id, "not_a_perk").ok, false)

	# --- Tavern, beds and wages ------------------------------------------------------
	hold.state.gold = 10000.0
	var count_before: int = hold.state.fighters.size()
	check("hire works", hold.hire(0).ok, true)
	check("company grew", hold.state.fighters.size(), count_before + 1)
	while hold.state.fighters.size() < hold.beds():
		hold.state.tavern.pool.append(CompanyRules.new_recruit(rng, "farmhand"))
		hold.hire(hold.state.tavern.pool.size() - 1)
	hold.state.tavern.pool.append(CompanyRules.new_recruit(rng, "farmhand"))
	check("beds limit hiring", hold.hire(0).ok, false)

	hold.state.gold = 0.0
	hold.advance(3600.0)
	check("unpaid wages pile up", hold.state.unpaid > 0.0, true)
	check("unpaid means low morale", hold.low_morale(), true)
	var size_before: int = hold.state.fighters.size()
	hold.advance(20.0 * 3600.0)
	check("long unpaid wages make someone desert", hold.state.fighters.size() < size_before, true)
	check("21 hours without buying food leaves them hungry", hold.state.hungry, true)
	hold.state.gold = 100000.0
	hold.state.resources.provisions = 200
	hold.advance(60.0)
	check("paying up and feeding them fixes morale", hold.low_morale(), false)

	# --- Save upgrade from version 2 ------------------------------------------------
	var old: Dictionary = hold.new_state()
	for key in ["clock", "resources", "renown", "unpaid", "tavern", "runs", "reports", "world", "next_run_id"]:
		old.erase(key)
	old.version = 2
	for f in old.fighters.values():
		for key in ["focus", "perks", "perk_choices", "run"]:
			f.erase(key)
	var upgraded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(old)))
	check("upgraded save has a clock", upgraded.clock, 0.0)
	check("upgraded save keeps fighters", upgraded.fighters.size(), 3)
	check("upgraded fighters get a focus", upgraded.fighters.values()[0].has("focus"), true)
	check("upgraded save has the world", upgraded.world.size(), WorldRules.LOCATIONS.size())

	# --- Catch up after the game was closed ------------------------------------------
	hold.state = hold.new_state()
	_fix_company(hold)
	hold.state.resources.provisions = 100
	var away: Dictionary = hold.send_run("millbrook", _all_members(hold))
	hold.catch_up(away.minutes * 60.0 + 60.0)
	check("raids finish while the game is closed", hold.state.runs.size(), 0)

	hold.free()
	_regions_and_expeditions()
	return true


## Fixed attributes so the test does not depend on random rolls.
func _fix_company(hold: Node) -> void:
	for f in hold.state.fighters.values():
		f.traits = []
		f.base_life = 55
		match f.background:
			"farmhand":
				f.attributes = {"str": 24, "dex": 11, "int": 8}
			"poacher":
				f.attributes = {"str": 13, "dex": 26, "int": 10}
			"witch":
				f.attributes = {"str": 8, "dex": 10, "int": 30}


func _all_members(hold: Node) -> Array:
	var members: Array = []
	for f in hold.state.fighters.values():
		var row := "back" if f.background in ["poacher", "witch"] else "front"
		members.append({"id": f.id, "row": row})
	return members


func _gear_up(hold: Node) -> void:
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		hold.add_item(PoeItemParser.parse(text), "Test")
	var by_name := {}
	for item in hold.state.armory.values():
		by_name[item.name] = item.id
	for f in hold.state.fighters.values():
		match f.background:
			"poacher":
				f.attributes.str = 30
				hold.equip(f.id, by_name["Dragon Core"], "weapon")
				hold.equip(f.id, by_name["Mind Gyre"], "ring1")
			"witch":
				hold.equip(f.id, by_name["The Wicked Quill"], "weapon")
				hold.equip(f.id, by_name["Vengeance Charm"], "amulet")
				hold.equip(f.id, by_name["Greater Life Flask"], "flask1")
			"farmhand":
				f.attributes.dex = 50
				hold.equip(f.id, by_name["Honed Rider Bow of Ease"], "weapon")
				hold.equip(f.id, by_name["Gleaming Two-Point Quiver"], "offhand")


func _print_table(hold: Node, members: Array) -> void:
	var band: Array = hold.warband(members)
	for f in band:
		print("  %-22s %-7s power %4d  dps %4d  life %4d" % [f.name.left(22), f.stats.role, f.stats.power, f.stats.dps, f.stats.life])
	for location_id in WorldRules.LOCATIONS:
		var loc: Dictionary = WorldRules.LOCATIONS[location_id]
		print("  tier %2d %-18s %-12s %3d%%" % [loc.tier, loc.name, WorldRules.region_of(location_id),
			roundi(Combat.win_chance(band, WorldRules.enemy_group(location_id), 20) * 100.0)])


## Regions 2 and 3 open with castles and the war table; a waystone becomes a one-time expedition.
func _regions_and_expeditions() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 9
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	check("three regions", WorldRules.REGION_ORDER.size(), 3)
	check("every place has a region", WorldRules.LOCATIONS.keys().all(func(id: String) -> bool:
		return WorldRules.REGIONS.has(WorldRules.region_of(id))), true)
	check("the borderlands are open", hold.region_open("borderlands"), true)
	check("the marches are closed at first", hold.region_open("marches"), false)
	check("so is a place in them", hold.location_open("cinder_mill"), false)
	check("the reason names Redcliff and the war table", hold.locked_reason("cinder_mill").contains("Redcliff")
		and hold.locked_reason("cinder_mill").contains("war table"), true)
	s.world.redcliff.beaten = 1
	check("still closed with a level 1 war table", hold.region_open("marches"), false)
	s.buildings.war_table.level = 2
	check("open with Redcliff taken and war table 2", hold.region_open("marches"), true)
	check("Blackfort waits for the quarry", hold.location_open("blackfort"), false)
	check("the peaks need Blackfort", hold.region_open("peaks"), false)
	check("the Frost King is deadly for a young company", hold.difficulty("frostspire").word, "Deadly")

	var waystone: Dictionary = {}
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		if ItemStats.category(item) == "waystone":
			waystone = item
	var trip := WorldRules.expedition(waystone)
	check("a tier 15 waystone makes a tier 13 expedition", trip.tier, 13)
	check("pack size adds enemies", trip.effects.pack > 0.3, true)
	check("extra packs add more", trip.effects.pack > 0.8, true)
	check("the curse lowers your resists", trip.effects.get("curse_res", 0.0), -20.0)
	check("item rarity adds loot", trip.effects.rarity > 0.1, true)
	var count := 0
	for entry in trip.enemies:
		count += int(entry[1])
	check("more enemies than the base five", count > 5, true)
	check("every mod line is explained", trip.lines.all(func(l: Dictionary) -> bool: return l.effect != ""), true)
	check("the same waystone gives the same expedition", WorldRules.expedition(waystone).enemies, trip.enemies)
	var band: Array = hold.warband([{"id": s.fighters.keys()[0], "row": "front"}])
	var cursed: Array = WorldRules.cursed_warband(band, trip)
	check("the curse is on a copy", band[0].stats.resists.fire != cursed[0].stats.resists.fire or band[0].stats.resists_raw.fire < -55, true)

	var stone_id: String = hold.add_item(waystone, "Dani").event.item_id
	var members: Array = []
	for fighter_id in hold.ready_fighters():
		members.append({"id": fighter_id, "row": "front"})
	s.resources.provisions = 200
	s.buildings.war_table.level = 1
	check("expeditions need war table 2", hold.send_expedition(stone_id, members).ok, false)
	s.buildings.war_table.level = 2
	check("send the expedition", hold.send_expedition(stone_id, members).ok, true)
	check("the waystone is used up", s.armory.has(stone_id), false)
	var run: Dictionary = s.runs.values()[0]
	check("the run carries its place", run.place.kind, "expedition")
	hold.advance(3.0 * 3600.0)
	check("the expedition comes back", s.runs.is_empty(), true)
	check("it has a report", s.reports[0].location_name.begins_with("Expedition"), true)
	check("no send again for a used waystone", s.news[0].get("action", {}).is_empty() or s.news[0].kind not in ["win", "loss"], true)
	hold.free()
