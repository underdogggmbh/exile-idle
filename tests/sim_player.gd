extends RefCounted
## A simple simulated player for the pacing tests (tests/test_economy.gd, tests/test_pace.gd). Each check_in()
## it does what the guide and the status strip ask, in this order: perks and gear, medicine, building, the
## market, people, the walls, raids, reports. budget caps the clicks of one check-in (a 30 second look is
## about 8), so a busy PoE2 player who glances rarely can be compared with one who looks all the time.

const BUILD_ORDER := ["lumber_camp", "quarry", "farm", "infirmary", "forge", "library", "lumber_camp", "market", "quarry",
	"trophy_hall", "farm", "quarry", "lumber_camp"]

var hold: Node
var budget := 999
## Sends warbands that keep going (the game's default), or one trip at a time.
var keep_going := true
## Plans the keep's next stage when it cannot start yet.
var plan_keep := true
## Clicks this check-in and in total.
var used := 0
var clicks := 0
var check_ins := 0
## When each streak last looked for a richer place (game clock), so a look is not spent on it every time.
var _retargeted := {}
## Win chances seen during one look: [warband ids, place] -> chance.
var _chances := {}


func _init(stronghold: Node) -> void:
	hold = stronghold


func check_in() -> void:
	used = 0
	_chances.clear()
	check_ins += 1
	var s: Dictionary = hold.state
	for fighter_id in s.fighters:
		var f: Dictionary = s.fighters[fighter_id]
		while not f.perk_choices.is_empty() and _left():
			_did(hold.pick_perk(fighter_id, f.perk_choices[0][0]))
		if _left() and not hold.upgrades_for(fighter_id).is_empty():
			_did(hold.equip_best(fighter_id))
	var medicine: Dictionary = hold.best_medicine()
	if not medicine.is_empty() and not hold.patients().is_empty() and _left():
		_did(hold.treat(hold.patients()[0].id, medicine.item))
	_build()
	_trade()
	_people()
	_defend()
	_raid()
	if s.reports.any(func(r: Dictionary) -> bool: return not r.read):
		hold.mark_reports_read()
	clicks += used


func _left() -> bool:
	return used < budget


func _did(result: Dictionary) -> bool:
	if result.get("ok", false):
		used += 1
		return true
	return false


## Like a player following the guide: ruins first, then the keep; empty plots get filled, and other upgrades
## only use what is left over after the keep's next price (unless they make what the keep is missing).
func _build() -> void:
	var s: Dictionary = hold.state
	# The keep's next stage, planned once: it starts by itself when the stores and a builder allow.
	if plan_keep and s.plan.is_empty() and StrongholdRules.plan_problem(s, "keep") == "" \
			and StrongholdRules.upgrade_problem(s, "keep") != "" and _left():
		_did(hold.plan("keep"))
	for _i in 2:
		if StrongholdRules.builders_busy(s) >= StrongholdRules.builders(s) or not _left():
			return
		if StrongholdRules.RUINS.any(func(kind: String) -> bool:
				return StrongholdRules.is_ruin(s, kind) and s.buildings[kind].build.is_empty() and _did(hold.upgrade_building(kind))):
			continue
		if _did(hold.upgrade_building("keep")):
			continue
		if StrongholdRules.level(s, "walls") < StrongholdRules.keep_level(s) and _did(hold.upgrade_building("walls")):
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
			if kind != "":
				done = _did(hold.build(plot, kind))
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
			if (_fits(price, keep_price) or _helps(b.kind, short)) and _did(hold.upgrade_building(building_id)):
				break
		return


## Like a player using the market: buys what the next keep stage still needs when the gold covers it,
## and sells what piles up past three quarters of the stores.
func _trade() -> void:
	var s: Dictionary = hold.state
	if StrongholdRules.single(s, "market").is_empty() or not _left():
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
		if s.gold - price >= gold_needed and _left():
			_did(hold.trade(key, lots))
	if keep_price.is_empty() and s.gold > 1200.0 and _left():
		_did(hold.hire_drill_master())
	var cap := StrongholdRules.storage(s)
	for key in StrongholdRules.RESOURCES:
		var extra := int(s.resources[key]) - roundi(cap * 0.75) - int(keep_price.get(key, 0))
		if extra >= StrongholdRules.MARKET_LOT and _left():
			_did(hold.trade(key, -(extra / StrongholdRules.MARKET_LOT)))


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
		if not _left():
			return
		if pool[i].background in ["captive", "castaway"]:
			if pool[i].background == "captive" and StrongholdRules.open_slots(s) > 0:
				_did(hold.put_to_work(i))
			elif s.fighters.size() < hold.beds():
				_did(hold.hire(i))
	for building_id in s.buildings:
		while StrongholdRules.workers_free(s) > 0 and hold.assign_workers(building_id, 1).ok:
			pass
	# Like the guide's first steps: a third fighter as soon as the tavern stands, then more once gold piles up.
	if s.fighters.size() < mini(hold.beds(), 8) and (s.gold > 400.0 or (s.fighters.size() < 3 and s.gold > 70.0)) and _left():
		var cheapest := -1
		for i in pool.size():
			if cheapest < 0 or pool[i].fee < pool[cheapest].fee:
				cheapest = i
		if cheapest >= 0:
			_did(hold.hire(cheapest))


## Like a player who reads the warning: pays the raiders off if the walls would fall.
func _defend() -> void:
	var s: Dictionary = hold.state
	if not s.raid.incoming.is_empty() and hold.hold_chance() < 0.5 and _left():
		_did(hold.pay_tribute())


## Sends the ready fighters to the richest place they can probably beat, a warband per free war table slot.
## A warband that keeps going raids its place until stopped: it is called home when a much richer place is
## within its reach.
func _raid() -> void:
	var s: Dictionary = hold.state
	for run in s.runs.values():
		var streak_id := str(run.get("streak", {}).get("id", run.id))
		if run.get("repeat", false) and _left() and float(s.clock) - float(_retargeted.get(streak_id, -INF)) >= 3600.0:
			_retargeted[streak_id] = float(s.clock)
			var best := _best_place(run.get("roster", run.members))
			var now: String = run.get("next", run.location)
			if best != "" and best != now and _value(best) > _value(now) * 1.5:
				_did(hold.keep_going(run.id, true, best))
	while s.runs.size() < StrongholdRules.warbands(s) and (s.raid.incoming.is_empty() or hold.hold_chance() >= 0.5) and _left():
		var ready: Array = hold.ready_fighters()
		if ready.is_empty() or ready.size() < mini(2, s.fighters.size()) and not s.runs.is_empty():
			return
		var members: Array = []
		for fighter_id in ready.slice(0, 6):
			members.append({"id": fighter_id, "row": "front" if hold.stats_of(fighter_id).role == "melee" else "back"})
		var best := _best_place(members)
		if best == "":
			return
		if int(s.resources.provisions) < WorldRules.provisions_needed(best, members.size()):
			hold.buy_provisions(50)
		if not _did(hold.send_run(best, members, keep_going)):
			return


## Loot per minute at a place, with what is left there now.
func _value(location_id: String) -> float:
	var loc: Dictionary = WorldRules.LOCATIONS[location_id]
	var value := 0.0
	for key in loc.loot:
		value += float(loc.loot[key]) * {"gold": 1.0, "provisions": 0.5, "timber": 2.5, "stone": 2.5}.get(key, 1.5)
	return value * float(hold.state.world[location_id].plunder) / WorldRules.run_minutes(location_id, 0.0)


func _best_place(members: Array) -> String:
	var s: Dictionary = hold.state
	var band: Array = hold.warband(members)
	var best := ""
	var best_value := 0.0
	for location_id in WorldRules.LOCATIONS:
		if not hold.location_open(location_id) or hold.cleared(location_id) \
				or (WorldRules.LOCATIONS[location_id].get("once", false) and hold.run_to(location_id)):
			continue
		var key := "%s|%s" % [str(members.map(func(m: Dictionary) -> String: return m.id)), location_id]
		if not _chances.has(key):
			_chances[key] = Combat.win_chance(band, WorldRules.enemy_group(location_id), 6)
		if _chances[key] < 0.8:
			continue
		var value := _value(location_id)
		if value > best_value:
			best_value = value
			best = location_id
	return best
