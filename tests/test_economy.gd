extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_economy.gd
## Plays 30 hours from the real start (Stronghold.new_game: one castaway, the tavern and barracks in ruins)
## with a simple player that checks in every 10 minutes: raids where it can win, builds and upgrades when a
## builder is free, hires when it can afford to, treats wounds.
## Prints a timeline so pacing can be tuned, and checks the keep upgrades land in sensible windows.

const HOURS := 30
const STEP := 60.0
const CHECK_IN_EVERY := 10 ## steps
const BUILD_ORDER := ["lumber_camp", "quarry", "farm", "infirmary", "forge", "library", "lumber_camp", "market", "quarry",
	"trophy_hall", "farm", "quarry", "lumber_camp"]

var hold: Node
var milestones := {}
var raid_log: Array = []


func _run() -> bool:
	hold = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 11
	hold.state = hold.new_game("Sim")
	hold.advance(1.0)
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		hold.add_item(PoeItemParser.parse(text), "Sim")

	print("\n hour  stage     gold  prov timber stone iron  fighters workers buildings  beaten")
	var steps := int(HOURS * 3600.0 / STEP)
	for i in steps:
		hold.advance(STEP)
		if i % CHECK_IN_EVERY == 0:
			_check_in()
		_note_milestones(i)
		if i % 120 == 0:
			_print_row(i)
	_print_row(steps)
	print("\n milestones (hours): ", milestones)
	print(" built: ", hold.state.buildings.values().map(func(b: Dictionary) -> String: return "%s %d" % [b.kind, b.level]))
	print(" raids on the stronghold: ", raid_log.size())
	for line in raid_log:
		print("   ", line)

	var keep2: float = milestones.get("keep 2", 99.0)
	var keep3: float = milestones.get("keep 3", 99.0)
	var keep4: float = milestones.get("keep 4", 99.0)
	check("the outpost comes in the first 3 hours", keep2 <= 3.0, true)
	check("but not in the first half hour", keep2 >= 0.5, true)
	check("the castle comes on day one (by hour 12)", keep3 <= 12.0, true)
	check("the fortress waits for day two (after hour 12)", keep4 >= 12.0, true)
	check("the fortress is reachable in the weekend", keep4 <= 28.0, true)
	check("gold never runs dry for long", hold.state.unpaid < 50.0, true)
	check("raids come, a handful in a weekend", raid_log.size() >= 3 and raid_log.size() <= 12, true)
	check("but not in the first two hours", raid_log.is_empty() or float(raid_log[0].split("h")[0]) >= 2.0, true)
	check("a careful player loses few of them", int(hold.state.raid.lost) <= raid_log.size() / 3, true)
	hold.free()
	return true


func _check_in() -> void:
	var s: Dictionary = hold.state
	for fighter_id in s.fighters:
		var f: Dictionary = s.fighters[fighter_id]
		while not f.perk_choices.is_empty():
			hold.pick_perk(fighter_id, f.perk_choices[0][0])
		hold.equip_best(fighter_id)
	var medicine: Dictionary = hold.best_medicine()
	if not medicine.is_empty() and not hold.patients().is_empty():
		hold.treat(hold.patients()[0].id, medicine.item)
	_build()
	_trade()
	_people()
	_defend()
	_raid()
	hold.mark_reports_read()


## Like a player following the guide: the keep comes first, empty plots get filled, and other upgrades
## only use what is left over after the keep's next price (unless they make what the keep is missing).
func _build() -> void:
	var s: Dictionary = hold.state
	for _i in 2:
		if StrongholdRules.builders_busy(s) >= StrongholdRules.builders(s):
			return
		# The guide's opening: the burned tavern and barracks stand again before anything else.
		if StrongholdRules.RUINS.any(func(kind: String) -> bool:
				return StrongholdRules.is_ruin(s, kind) and s.buildings[kind].build.is_empty() and hold.upgrade_building(kind).ok):
			continue
		if hold.upgrade_building("keep").ok:
			continue
		if StrongholdRules.level(s, "walls") < StrongholdRules.keep_level(s) and hold.upgrade_building("walls").ok:
			continue
		var keep_price := {}
		if StrongholdRules.keep_level(s) < StrongholdRules.max_level("keep"):
			keep_price = StrongholdRules.cost("keep", StrongholdRules.keep_level(s) + 1)
		var short: Dictionary = StrongholdRules.missing(s, keep_price)
		var done := false
		for plot in StrongholdRules.plots(s):
			if s.buildings.has("p%d" % plot):
				continue
			var kind := _next_kind(short)
			# Players fill empty plots as soon as they can afford it; only upgrades wait for the keep.
			if kind != "":
				done = hold.build(plot, kind).ok
			break
		if done:
			continue
		var ids: Array = ["war_table", "barracks", "tavern"] + s.buildings.keys()
		ids.sort_custom(func(a: String, b: String) -> bool: return _helps(s.buildings[a].kind, short) and not _helps(s.buildings[b].kind, short))
		for building_id in ids:
			var b: Dictionary = s.buildings[building_id]
			if building_id == "keep" or int(b.level) >= StrongholdRules.max_level(b.kind):
				continue
			var price := StrongholdRules.cost(b.kind, int(b.level) + 1)
			if (_fits(price, keep_price) or _helps(b.kind, short)) and hold.upgrade_building(building_id).ok:
				break
		return


## Like a player using the market: buys what the next keep stage still needs when the gold covers it,
## and sells what piles up past three quarters of the stores.
func _trade() -> void:
	var s: Dictionary = hold.state
	if StrongholdRules.single(s, "market").is_empty():
		return
	var keep_price := {}
	if StrongholdRules.keep_level(s) < StrongholdRules.max_level("keep"):
		keep_price = StrongholdRules.cost("keep", StrongholdRules.keep_level(s) + 1)
	var gap := StrongholdRules.missing(s, keep_price)
	var gold_needed: float = float(keep_price.get("gold", 0))
	for key in gap:
		if key == "gold":
			continue
		var lots := ceili(float(gap[key]) / StrongholdRules.MARKET_LOT)
		var price: int = StrongholdRules.market_prices(s, key).buy * lots
		if s.gold - price >= gold_needed:
			hold.trade(key, lots)
	if keep_price.is_empty() and s.gold > 1200.0:
		hold.hire_drill_master()
	var cap := StrongholdRules.storage(s)
	for key in StrongholdRules.RESOURCES:
		var extra := int(s.resources[key]) - roundi(cap * 0.75) - int(keep_price.get(key, 0))
		if extra >= StrongholdRules.MARKET_LOT:
			hold.trade(key, -(extra / StrongholdRules.MARKET_LOT))


## True if paying this still leaves enough for the keep.
func _fits(price: Dictionary, keep_price: Dictionary) -> bool:
	var s: Dictionary = hold.state
	for key in price:
		var have: float = s.gold if key == "gold" else float(s.resources.get(key, 0))
		if have - float(price[key]) < float(keep_price.get(key, 0)):
			return false
	return true


func _helps(kind: String, short: Dictionary) -> bool:
	var makes: String = StrongholdRules.BUILDINGS.get(kind, {}).get("makes", "")
	return makes != "" and short.has(makes)


func _next_kind(short: Dictionary) -> String:
	var counts := {}
	for b in hold.state.buildings.values():
		counts[b.kind] = counts.get(b.kind, 0) + 1
	if short.has("timber") and not counts.has("lumber_camp"):
		return "lumber_camp"
	if short.has("stone") and not counts.has("quarry"):
		return "quarry"
	var seen := {}
	for kind in BUILD_ORDER:
		seen[kind] = seen.get(kind, 0) + 1
		if counts.get(kind, 0) < seen[kind]:
			return kind
	return "lumber_camp"


func _people() -> void:
	var s: Dictionary = hold.state
	var pool: Array = s.tavern.pool
	for i in range(pool.size() - 1, -1, -1):
		if pool[i].background == "captive":
			if StrongholdRules.open_slots(s) > 0:
				hold.put_to_work(i)
			elif s.fighters.size() < hold.beds():
				hold.hire(i)
	for building_id in s.buildings:
		while StrongholdRules.workers_free(s) > 0 and hold.assign_workers(building_id, 1).ok:
			pass
	# Like the guide's first steps: a third fighter as soon as the tavern stands, then more once gold piles up.
	if s.fighters.size() < mini(hold.beds(), 8) and (s.gold > 400.0 or (s.fighters.size() < 3 and s.gold > 70.0)):
		var cheapest := -1
		for i in pool.size():
			if cheapest < 0 or pool[i].fee < pool[cheapest].fee:
				cheapest = i
		if cheapest >= 0:
			hold.hire(cheapest)


## Sends the ready fighters to the richest place they can probably beat.
## Like a player who reads the warning: pays the raiders off if the walls would fall, and keeps
## fighters home until they arrive.
func _defend() -> void:
	var s: Dictionary = hold.state
	if not s.raid.incoming.is_empty() and hold.hold_chance() < 0.5:
		hold.pay_tribute()


func _raid() -> void:
	var s: Dictionary = hold.state
	if s.runs.size() >= StrongholdRules.warbands(s) or not s.raid.incoming.is_empty():
		return
	var ready: Array = hold.ready_fighters()
	if ready.size() < mini(2, s.fighters.size()):
		return
	var members: Array = []
	for fighter_id in ready.slice(0, 6):
		members.append({"id": fighter_id, "row": "front" if hold.stats_of(fighter_id).role == "melee" else "back"})
	var band: Array = hold.warband(members)
	var best := ""
	var best_value := 0.0
	for location_id in WorldRules.LOCATIONS:
		if not hold.location_open(location_id) or hold.cleared(location_id) \
				or (WorldRules.LOCATIONS[location_id].get("once", false) and hold.run_to(location_id)):
			continue
		if Combat.win_chance(band, WorldRules.enemy_group(location_id), 6) < 0.8:
			continue
		var loc: Dictionary = WorldRules.LOCATIONS[location_id]
		var value := 0.0
		for key in loc.loot:
			value += float(loc.loot[key]) * {"gold": 1.0, "provisions": 0.5, "timber": 2.5, "stone": 2.5}.get(key, 1.5)
		value *= float(s.world[location_id].plunder) / WorldRules.run_minutes(location_id, 0.0)
		if value > best_value:
			best_value = value
			best = location_id
	if best == "":
		return
	if int(s.resources.provisions) < WorldRules.provisions_needed(best, members.size()):
		hold.buy_provisions(50)
	hold.send_run(best, members)


func _note_milestones(step: int) -> void:
	var hours := snappedf((step + 1) * STEP / 3600.0, 0.1)
	var s: Dictionary = hold.state
	var keep_level: int = StrongholdRules.keep_level(s)
	for lvl in range(2, keep_level + 1):
		if not milestones.has("keep %d" % lvl):
			milestones["keep %d" % lvl] = hours
	for location_id in s.world:
		if int(s.world[location_id].beaten) > 0 and not milestones.has(location_id):
			milestones[location_id] = hours
	var raids := int(s.raid.held) + int(s.raid.lost)
	if raids > raid_log.size():
		raid_log.append("%.1fh %s %s" % [hours, s.reports[0].location_name.trim_prefix("Raiders from "),
			"held" if s.reports[0].outcome == "victory" else "LOST %s" % str(s.reports[0].get("lost", {}))])


func _print_row(step: int) -> void:
	var s: Dictionary = hold.state
	var beaten := 0
	for place in s.world.values():
		if int(place.beaten) > 0:
			beaten += 1
	print(" %4.1f  %-8s %5d %5d %6d %5d %4d  %8d %7d %9d  %6d" % [
		step * STEP / 3600.0, StrongholdRules.stage(s), int(s.gold), int(s.resources.provisions), int(s.resources.timber),
		int(s.resources.stone), int(s.resources.iron), s.fighters.size(), int(s.workers), s.buildings.size(), beaten])
