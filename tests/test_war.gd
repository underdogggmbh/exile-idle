extends SceneTree
## Run: godot --headless --path . -s res://tests/test_war.gd
## Fights, raids, wounds, levels, the tavern, wages and save upgrades. Also prints a balance table:
## win chance per location for a fresh company and for one geared with the sample items.

var failures := 0


func _init() -> void:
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
	check("tavern filled on first tick", hold.state.tavern.pool.size(), Stronghold.TAVERN_SIZE)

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
	while hold.state.fighters.size() < Stronghold.BEDS:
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
	hold.state.gold = 100000.0
	hold.advance(60.0)
	check("paying up fixes morale", hold.low_morale(), false)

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
	print("\n%s: %d failed checks" % ["FAIL" if failures else "OK", failures])
	quit(failures)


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
		print("  tier %d %-18s %3d%%" % [loc.tier, loc.name, roundi(Combat.win_chance(band, WorldRules.enemy_group(location_id), 20) * 100.0)])


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool = is_equal_approx(got, expected) if got is float or expected is float else got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
