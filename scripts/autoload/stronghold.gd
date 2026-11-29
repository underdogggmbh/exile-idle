extends Node
## The shared game state: the company, the armory, raids, the tavern, resources. Available as "Stronghold".
## Every change goes through apply(). In LAN co-op (Net) the host owns this state; on the PC that joined,
## net_role is "client": apply() sends the action to the host and returns {"ok", "pending", "request"} (use
## when_done() for the real result), time does not run, nothing is saved, and the state is a mirror that
## mirror_full() and mirror_patch() keep up to date.
##
## Time: state.clock counts game seconds. It runs with real time (times time_scale for testing),
## and catches up for the time the game was closed, so raids finish and wounds heal while you play PoE2.

signal changed
signal item_arrived(event: Dictionary)
signal run_finished(report: Dictionary)
## Something happened that the player should hear about. Kept in state.news, so nothing is missed.
signal news_added(entry: Dictionary)
## A short message for the player right now, like why a button did nothing. Not kept.
signal notice(text: String)

const SAVE_PATH := "user://stronghold.json"
const BACKUP_PATH := "user://stronghold.bak.json"
const SAVE_VERSION := 11
const AUTOSAVE_SECONDS := 20.0
const BACKUP_SECONDS := 3600.0
const MAX_RECENT := 30
const MAX_REPORTS := 20
const MAX_NEWS := 40
## Recently sold items can be bought back for what they sold for.
const MAX_SOLD := 5
## Win chance bands for the map. Below the last one a place is "Deadly".
const DIFFICULTY := [[0.85, "Easy"], [0.55, "Fair"], [0.2, "Risky"]]
## The same copied text within this many seconds counts as a double press.
const DOUBLE_PRESS_SECONDS := 15.0
const STARTING_GOLD := 100.0
const STARTING_RESOURCES := {"provisions": 60, "timber": 50, "stone": 0, "iron": 0}
const STARTING_COMPANY := ["farmhand", "poacher", "witch"]
## A new game as the story tells it (new_game): one castaway, a burned tavern and barracks, a little food,
## no timber. The wreck on the shore gives the timber to rebuild, and a second survivor.
const OPENING := {"gold": 100.0, "resources": {"provisions": 20, "timber": 0, "stone": 0, "iron": 0}, "company": ["castaway"]}
## A warband that keeps going goes back without its wounded only while it still wins this often.
const REPEAT_SAFE := 0.75
const REPEAT_SAMPLES := 12
## For a player with no PoE2 item at hand yet: a plain club from the wreck (take_club), read like a Ctrl+B copy.
const CLUB_TEXT := "Item Class: One Hand Maces\nRarity: Normal\nWooden Club\n--------\nPhysical Damage: 6-10\n" \
	+ "Critical Hit Chance: 5.00%\nAttacks per Second: 1.45\n--------\nRequires: Level 1\n--------\nItem Level: 1"
const PROVISION_PRICE := StrongholdRules.KITCHEN_PRICE
## Fighters at home eat from the stores. Fighters on a raid eat what they packed.
const FOOD_PER_FIGHTER_HOUR := 1.5
## Hungry fighters count as fed again at this many provisions. One news line per two hours at most.
const FED_AGAIN := 5
const HUNGER_NEWS_GAP := 2.0 * 3600.0
## Unpaid wages lower morale; after this many hours of unpaid wages someone deserts.
const DESERT_AFTER_UNPAID_HOURS := 8.0
const LOW_MORALE := {"inc_damage": -15, "inc_attack_speed": -5, "inc_cast_speed": -5}
const OFFLINE_CAP_SECONDS := 8 * 3600
const CATCH_UP_STEP := 30.0
## Keys we keep on an armory item when it gets re-read with a newer item reader.
const ITEM_META := ["id", "by", "arrived_at", "version", "fresh", "upgrade_for", "craft", "trophy", "stack_size"]

var state: Dictionary = {}
## This PC's player: who found an item, who did something (news "by").
var local_player := "Exile"
## "solo", "host" or "client" (see Net).
var net_role := "solo"
## On the client: sends an action to the host, (request id, action). Empty while the host is gone.
var forward_action := Callable()
## Speeds up game time for testing (F8 in the game). Not saved.
var time_scale := 1.0

## True while time the game was closed is replayed. Sounds stay quiet then.
var catching_up := false
## What happened while the game was closed: {"seconds", "capped", "gold", "first_news"}. Empty if nothing.
var away_report := {}

var _save_timer := 0.0
## Tests and screenshot scripts (run with -s) never read or write the player's real save.
var _test_run := "-s" in OS.get_cmdline_args() or "--script" in OS.get_cmdline_args()
## Test runs: what has_save() answers.
var pretend_saved := false
## On a first start the title screen holds saves back: a stronghold nobody chose yet is never written down.
var hold_saves := false
var _last_texts := {}
var _rng := RandomNumberGenerator.new()
var _difficulty_cache := {}
const GLANCE_SECONDS := 60.0
var _glance_left := 0.0
var _glance_last := ""
## Who the action being applied is for (news "by"): this player, or the friend whose action the host applies.
var _actor := ""
var _next_request := 0
## On the client: request id -> Callable waiting for the host's answer.
var _pending := {}


func _ready() -> void:
	_rng.randomize()
	local_player = own_name()
	_load_or_start()


## This PC's own stronghold: the save, or a new game from the shore when there is none. Test runs start plain.
func _load_or_start() -> void:
	if _test_run:
		state = new_state()
	elif not load_game():
		state = new_game()


## True when this PC has a stronghold saved (the title screen offers Continue). Test runs never look at the
## real file: they set pretend_saved.
func has_save() -> bool:
	if _test_run:
		return pretend_saved
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_PATH + ".tmp")


func _process(delta: float) -> void:
	if net_role == "client":
		return
	advance(delta * time_scale)
	_save_timer += delta
	if _save_timer >= AUTOSAVE_SECONDS:
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


# --- Public actions -------------------------------------------------------

func add_item(item: Dictionary, by: String) -> Dictionary:
	return apply({"type": "add_item", "item": item, "by": by})


func equip(fighter_id: String, item_id: String, slot: String = "") -> Dictionary:
	return apply({"type": "equip", "fighter": fighter_id, "item": item_id, "slot": slot})


func unequip(fighter_id: String, slot: String) -> Dictionary:
	return apply({"type": "unequip", "fighter": fighter_id, "slot": slot})


func sell(item_id: String) -> Dictionary:
	return apply({"type": "sell", "item_id": item_id})


## Starts a new building on an empty plot.
func build(plot: int, kind: String) -> Dictionary:
	return apply({"type": "build", "plot": plot, "kind": kind})


## Starts the next level of a building.
func upgrade_building(building_id: String) -> Dictionary:
	return apply({"type": "upgrade_building", "building": building_id})


## Plans the next upgrade of a building: it starts by itself as soon as a builder is free and the stores have
## enough. One plan at a time; "" clears it.
func plan(building_id: String) -> Dictionary:
	return apply({"type": "plan", "building": building_id})


## Stops a construction and gives back everything it cost.
func cancel_build(building_id: String) -> Dictionary:
	return apply({"type": "cancel_build", "building": building_id})


## Tears down a plot building. Its workers come back and half of what it first cost is refunded.
func demolish(building_id: String) -> Dictionary:
	return apply({"type": "demolish", "building": building_id})


## Moves workers into (delta > 0) or out of (delta < 0) a production building.
func assign_workers(building_id: String, delta: int) -> Dictionary:
	return apply({"type": "assign", "building": building_id, "delta": delta})


## Uses a spare flask from the armory as medicine. Needs an infirmary.
func treat(fighter_id: String, item_id: String) -> Dictionary:
	return apply({"type": "treat", "fighter": fighter_id, "item": item_id})


## Turns a captive at the tavern into a worker for the stronghold.
func put_to_work(index: int) -> Dictionary:
	return apply({"type": "put_to_work", "index": index})


## Breaks an item down into iron at the forge.
func salvage(item_id: String) -> Dictionary:
	return apply({"type": "salvage", "item": item_id})


## Salvages all normal and magic gear that nobody wears and that makes nobody stronger.
func salvage_junk() -> Dictionary:
	return apply({"type": "salvage_junk"})


## Uses an orb from the stash on a piece of gear at the forge.
func craft(item_id: String, orb_id: String) -> Dictionary:
	return apply({"type": "craft", "item": item_id, "orb": orb_id})


## Buys (lots > 0) or sells (lots < 0) lots of 10 of a resource at the market.
func trade(resource: String, lots: int) -> Dictionary:
	return apply({"type": "trade", "resource": resource, "lots": lots})


## Puts a unique on display in the trophy hall, or takes it down again.
func display_trophy(item_id: String, on: bool) -> Dictionary:
	return apply({"type": "trophy", "item": item_id, "on": on})


## Sends a warband on a one-time expedition through a waystone from the stash.
func send_expedition(waystone_id: String, members: Array) -> Dictionary:
	return apply({"type": "expedition", "item": waystone_id, "members": members})


## Barracks: a drill master makes fighters at home drill faster for an hour. A gold sink with a use.
func hire_drill_master() -> Dictionary:
	return apply({"type": "drill_master"})


## Pays the raiders on their way so they turn back.
func pay_tribute() -> Dictionary:
	return apply({"type": "tribute"})


## Library: a cut skill gem from the stash becomes the fighter's skill.
func learn_skill(fighter_id: String, gem_id: String) -> Dictionary:
	return apply({"type": "learn", "fighter": fighter_id, "item": gem_id})


## Library: an uncut skill or spirit gem is cut into a skill from SkillRules.SKILL_BOOK.
func cut_gem(fighter_id: String, gem_id: String, skill_name: String) -> Dictionary:
	return apply({"type": "cut", "fighter": fighter_id, "item": gem_id, "skill": skill_name})


## Library: an uncut gem levels the fighter's skill.
func level_skill(fighter_id: String, gem_id: String) -> Dictionary:
	return apply({"type": "level_skill", "fighter": fighter_id, "item": gem_id})


## Library: a support gem goes on the fighter's skill. Uncut support gems need an effect from SkillRules.ENGRAVE.
func add_support(fighter_id: String, gem_id: String, effect: String = "") -> Dictionary:
	return apply({"type": "support", "fighter": fighter_id, "item": gem_id, "effect": effect})


func remove_support(fighter_id: String, index: int) -> Dictionary:
	return apply({"type": "remove_support", "fighter": fighter_id, "index": index})


func hire(index: int) -> Dictionary:
	return apply({"type": "hire", "index": index})


func dismiss(fighter_id: String) -> Dictionary:
	return apply({"type": "dismiss", "fighter": fighter_id})


func set_focus(fighter_id: String, attribute: String) -> Dictionary:
	return apply({"type": "set_focus", "fighter": fighter_id, "attribute": attribute})


func pick_perk(fighter_id: String, perk: String) -> Dictionary:
	return apply({"type": "pick_perk", "fighter": fighter_id, "perk": perk})


func scout(location: String) -> Dictionary:
	return apply({"type": "scout", "location": location})


## members: [{"id": fighter id, "row": "front" or "back"}]
## keep_going: the warband goes back by itself after each win until something needs you (see _repeat_problem).
func send_run(location: String, members: Array, keep_going: bool = false) -> Dictionary:
	return apply({"type": "send_run", "location": location, "members": members, "repeat": keep_going})


## Turns keep going on or off for a warband that is out. Off: it comes home after this trip.
## to: a map place to go to from the next trip on (and keep going there).
func keep_going(run_id: String, on: bool, to: String = "") -> Dictionary:
	return apply({"type": "keep_going", "run": run_id, "on": on, "to": to})


func buy_provisions(amount: int) -> Dictionary:
	return apply({"type": "buy_provisions", "amount": amount})


## Buys a recently sold item back for what it sold for.
func buy_back(item_id: String) -> Dictionary:
	return apply({"type": "buy_back", "item": item_id})


## Puts on every armory item that makes this fighter stronger, best first.
## No PoE2 item at hand yet: the club from the wreck goes to the armory, once.
func take_club() -> Dictionary:
	return apply({"type": "take_club"})


func equip_best(fighter_id: String) -> Dictionary:
	return apply({"type": "equip_best", "fighter": fighter_id})


func mark_reports_read() -> void:
	var any := false
	for report in state.reports:
		if not report.read:
			report.read = true
			any = true
	if any:
		state.stats.reports_read += 1
		if net_role != "client":
			_reveal_tick()
		changed.emit()


## The only place where the game state changes. Returns what happened, or {"ok": false}.
func apply(action: Dictionary) -> Dictionary:
	if net_role == "client":
		return _forward(action)
	var outer := _actor
	if _actor == "":
		_actor = local_player
	var result := _apply(action)
	_actor = outer
	return result


## The host applies an action from the friend's PC: the same rules, the friend's name on what it does,
## and no message on the host's screen when it does not work (the answer tells the friend).
func apply_for(action: Dictionary, player: String) -> Dictionary:
	var outer := _actor
	_actor = player
	var result := apply(action)
	_actor = outer
	return result


func _apply(action: Dictionary) -> Dictionary:
	var result: Dictionary
	match action.get("type", ""):
		"add_item":
			result = _add_item(action.item, action.get("by", local_player))
		"equip":
			result = _equip(action.fighter, action.item, action.get("slot", ""))
		"unequip":
			result = _unequip(action.fighter, action.slot)
		"sell":
			result = _sell(action.item_id)
		"build":
			result = _build(int(action.plot), str(action.kind))
		"upgrade_building":
			result = _upgrade_building(str(action.building))
		"cancel_build":
			result = _cancel_build(str(action.building))
		"demolish":
			result = _demolish(str(action.building))
		"assign":
			result = _assign(str(action.building), int(action.delta))
		"treat":
			result = _treat(str(action.fighter), str(action.item))
		"put_to_work":
			result = _put_to_work(int(action.index))
		"salvage":
			result = _salvage(str(action.item))
		"salvage_junk":
			result = _salvage_junk()
		"craft":
			result = _craft(str(action.item), str(action.orb))
		"trade":
			result = _trade(str(action.resource), int(action.lots))
		"trophy":
			result = _trophy(str(action.item), bool(action.on))
		"expedition":
			result = _expedition(str(action.item), action.members)
		"tribute":
			result = _tribute(float(action.get("raid", -1.0)))
		"drill_master":
			result = _drill_master()
		"plan":
			result = _plan(str(action.building))
		"learn":
			result = _learn(str(action.fighter), str(action.item))
		"cut":
			result = _cut(str(action.fighter), str(action.item), str(action.skill))
		"level_skill":
			result = _level_skill(str(action.fighter), str(action.item))
		"support":
			result = _support(str(action.fighter), str(action.item), str(action.get("effect", "")))
		"remove_support":
			result = _remove_support(str(action.fighter), int(action.index))
		"hire":
			result = _hire(int(action.index))
		"dismiss":
			result = _dismiss(action.fighter)
		"set_focus":
			result = _set_focus(action.fighter, action.attribute)
		"pick_perk":
			result = _pick_perk(action.fighter, action.perk)
		"scout":
			result = _scout(action.location)
		"send_run":
			result = _send_run(action.location, action.members, bool(action.get("repeat", false)))
		"keep_going":
			result = _keep_going(str(action.run), bool(action.on), str(action.get("to", "")))
		"buy_provisions":
			result = _buy_provisions(int(action.amount))
		"buy_back":
			result = _buy_back(str(action.item))
		"equip_best":
			result = _equip_best(action.fighter)
		"take_club":
			result = _take_club()
		_:
			result = {"ok": false}
	if result.get("ok", false):
		_reveal_tick()
		if not state.raid.incoming.is_empty() and action.type in ["send_run", "expedition", "equip", "unequip", "equip_best",
				"learn", "cut", "level_skill", "support", "remove_support", "hire", "dismiss", "treat"]:
			_update_hold()
		changed.emit()
	elif result.has("reason") and result.reason != "double press" and _actor == local_player:
		notice.emit(result.reason)
	return result


# --- Co-op: the PC that joined ---------------------------------------------------------

## Sends an action to the host. The answer comes back through remote_done().
func _forward(action: Dictionary) -> Dictionary:
	if not forward_action.is_valid():
		var reason := "The host is not connected right now. Try again when it is back."
		notice.emit(reason)
		return {"ok": false, "reason": reason}
	_next_request += 1
	forward_action.call(_next_request, action)
	return {"ok": true, "pending": true, "request": _next_request}


## Runs then(result) with the real result: now, or when the host answers a forwarded action.
func when_done(result: Dictionary, then: Callable) -> void:
	if result.get("pending", false):
		_pending[int(result.request)] = then
	else:
		then.call(result)


## The host's answer to a forwarded action.
func remote_done(request: int, result: Dictionary) -> void:
	if not result.get("ok", false) and result.has("reason") and result.reason != "double press":
		notice.emit(result.reason)
	if result.get("ok", false) and result.get("event", {}) is Dictionary and result.get("event", {}).has("item_id"):
		item_arrived.emit(result.event)
	var then: Variant = _pending.get(request)
	_pending.erase(request)
	if then is Callable and then.is_valid():
		then.call(result)


## The whole state from the host, when this PC joins. player: the name the host knows this PC by.
func mirror_full(data: Dictionary, player: String) -> void:
	net_role = "client"
	local_player = player
	state = data
	_difficulty_cache.clear()
	away_report = {}
	changed.emit()


## What changed on the host. New news and a new report are announced here like on the host; the screens
## rebuild only when the host's did (patch.changed), not for the clock ticking on.
func mirror_patch(patch: Dictionary) -> void:
	var newest := int(state.news[0].id) if not state.get("news", []).is_empty() else -1
	var first_report := _report_key(state.reports[0]) if not state.get("reports", []).is_empty() else ""
	StateSync.apply_patch(state, patch)
	_difficulty_cache.clear()
	var fresh: Array = state.news.filter(func(n: Dictionary) -> bool: return int(n.id) > newest)
	fresh.reverse()
	for entry in fresh:
		news_added.emit(entry)
	if not state.reports.is_empty() and _report_key(state.reports[0]) != first_report:
		run_finished.emit(state.reports[0])
	if patch.get("changed", false):
		changed.emit()


## Back to this PC's own stronghold after playing on someone else's.
func leave_mirror() -> void:
	net_role = "solo"
	forward_action = Callable()
	_pending.clear()
	local_player = own_name()
	_load_or_start()
	_difficulty_cache.clear()
	changed.emit()


## News on the host when a friend joins or leaves.
func note_joined(player: String) -> void:
	_news("%s joined your stronghold." % player, "info", {}, {}, [["icon", "person"], ["text", player], ["word", "joined", "good"]])
	changed.emit()


func note_left(player: String) -> void:
	_news("%s left. The stronghold goes on here." % player, "info", {}, {}, [["icon", "person"], ["text", player], ["word", "left", "info"]])
	changed.emit()


static func _report_key(report: Dictionary) -> String:
	return "%s@%s" % [report.get("run", ""), str(report.get("at", ""))]


# --- Time -------------------------------------------------------------------

## Moves game time forward: income, wages, production, construction, drilling, healing, raids,
## scouting, tavern, plunder recovery, and raids on the stronghold.
func advance(seconds: float) -> void:
	if seconds <= 0.0 or net_role == "client":
		return
	state.clock += seconds
	var dirty := false

	var income := StrongholdRules.gold_per_minute(state) / 60.0 * seconds
	state.gold += income
	state.stats.gold_earned += income
	_pay_wages(wages_per_hour() / 3600.0 * seconds)
	_eat(seconds)

	var made := StrongholdRules.production_per_hour(state)
	for key in made:
		_produce(key, made[key] / 3600.0 * seconds)
	for building_id in state.buildings.keys():
		var b: Dictionary = state.buildings[building_id]
		if not b.build.is_empty() and state.clock >= float(b.build.end):
			_finish_build(building_id)
			dirty = true
	if _plan_tick():
		dirty = true

	# Infirmary beds: the longest wounds get a bed first and heal faster.
	var ward := StrongholdRules.infirmary(state)
	if not ward.is_empty():
		for f in patients():
			f.wound.until = float(f.wound.until) - seconds * (float(ward.speed) - 1.0)

	var drill := Progression.DRILL_XP_PER_HOUR * StrongholdRules.drill_multiplier(state) / 3600.0 * seconds
	if state.clock <= float(state.drill_until):
		drill *= StrongholdRules.DRILL_MASTER.speed
	for f in state.fighters.values():
		if f.status == "idle" and not Progression.is_wounded(f):
			var levels := Progression.add_xp(f, drill, _rng)
			if levels > 0:
				_level_news(f)
				dirty = true
		if Progression.is_wounded(f) and state.clock >= float(f.wound.until):
			# Someone whose warband keeps going rejoins it by themselves: nothing for the player to do.
			var rejoins := in_streak(f.id)
			_news("%s has healed from %s and is ready again.%s" % [_first(f.name), f.wound.name.to_lower(),
				" They rejoin their warband when it is back." if rejoins else ""], "healed",
				{"tab": "Company", "fighter": f.id}, {}, [["face", f.background, _first(f.name)], ["icon", "life"], ["word", "ready", "good"]],
				{"quiet": true} if rejoins else {})
			f.wound = {}
			dirty = true

	for run_id in state.runs.keys():
		if state.clock >= float(state.runs[run_id].end):
			_finish_run(run_id)
			dirty = true
	if _raid_tick(seconds):
		dirty = true

	for location_id in state.world:
		var place: Dictionary = state.world[location_id]
		place.plunder = minf(1.0, place.plunder + WorldRules.PLUNDER_RECOVERY_PER_HOUR / 3600.0 * seconds)
		if place.scouting_until > 0.0 and state.clock >= place.scouting_until:
			place.scouting_until = 0.0
			place.scouted = true
			_news("Scouts are back from %s. Your win chance is on the war table." % WorldRules.LOCATIONS[location_id].name,
				"scouts", {"tab": "War Table", "location": location_id}, {},
				[["icon", "scout"], ["text", WorldRules.LOCATIONS[location_id].name], ["word", "scouted", "info"]])
			dirty = true

	if state.clock >= state.tavern.next_refresh:
		_refresh_tavern()
		dirty = true

	# Gold and production change what can be built and what waits for the player, without any event.
	# Once a game minute, check a cheap summary of that and tell the screens when it moved.
	_glance_left -= seconds
	if _glance_left <= 0.0 and not catching_up:
		_glance_left = GLANCE_SECONDS
		var key := _glance_key()
		if key != _glance_last:
			_glance_last = key
			dirty = true
		if _reveal_tick():
			dirty = true

	if dirty:
		_reveal_tick()
		changed.emit()


## What the screens show that time alone changes: what is affordable, full stores, food and gold warnings.
func _glance_key() -> String:
	var parts: Array = [StrongholdRules.anything_to_build(state), state.hungry, state.unpaid > 0.5, gold_hours_left() < 1.0]
	var cap := StrongholdRules.storage(state)
	for key in StrongholdRules.RESOURCES:
		parts.append(int(state.resources.get(key, 0)) / 25)
		parts.append(int(state.resources.get(key, 0)) >= cap)
	for kind in StrongholdRules.PLOT_KINDS:
		parts.append(StrongholdRules.can_afford(state, StrongholdRules.cost(kind, 1)))
	for building_id in state.buildings:
		var b: Dictionary = state.buildings[building_id]
		if int(b.level) < StrongholdRules.max_level(b.kind):
			parts.append(StrongholdRules.can_afford(state, StrongholdRules.cost(b.kind, int(b.level) + 1)))
	return str(parts)


## Catches up after the game was closed, in small steps so events happen in order.
func catch_up(seconds: float) -> void:
	var left := clampf(seconds, 0.0, OFFLINE_CAP_SECONDS)
	catching_up = true
	while left > 0.0:
		var step := minf(CATCH_UP_STEP, left)
		advance(step)
		left -= step
	catching_up = false
	_glance_left = 0.0
	changed.emit()


func wages_per_hour() -> float:
	var total := 0.0
	for f in state.fighters.values():
		total += f.wage
	return total


func low_morale() -> bool:
	return state.unpaid > 0.5 or state.hungry


## Fighters at home per hour.
func food_per_hour() -> float:
	return FOOD_PER_FIGHTER_HOUR * state.fighters.values().filter(func(f: Dictionary) -> bool: return f.status != "run").size()


## Eats from the provisions. When they run out the company goes hungry: same morale hit as unpaid wages.
func _eat(seconds: float) -> void:
	var due: float = float(state.carry.get("eaten", 0.0)) + food_per_hour() / 3600.0 * seconds
	var whole := floori(due)
	state.carry["eaten"] = due - whole
	var eaten := mini(whole, int(state.resources.provisions))
	state.resources.provisions = int(state.resources.provisions) - eaten
	# Hungry once the stores are empty, fed again once there is a little food in stock. The gap keeps a farm
	# that only just keeps up from switching it on and off.
	var was_hungry: bool = state.hungry
	var provisions := int(state.resources.provisions)
	if eaten < whole or (provisions <= 0 and food_per_hour() > 0.0):
		state.hungry = true
	elif provisions >= FED_AGAIN or food_per_hour() <= 0.0:
		state.hungry = false
	var last_news: float = state.carry.get("hunger_news", -INF)
	if state.hungry and not was_hungry and state.clock - last_news >= HUNGER_NEWS_GAP:
		state.carry["hunger_news"] = state.clock
		_news("The provisions ran out. Hungry fighters fight worse. Build a farm or buy food at the tavern.", "bad",
			{"tab": "Tavern"})


## Company-wide stat changes, currently only low morale from unpaid wages.
func morale_stats() -> Dictionary:
	return LOW_MORALE if low_morale() else {}


func _pay_wages(amount: float) -> void:
	var owed: float = state.unpaid + amount
	var paid := minf(owed, maxf(state.gold, 0.0))
	state.gold -= paid
	state.unpaid = owed - paid
	var hourly := wages_per_hour()
	if hourly > 0.0 and state.unpaid > hourly * DESERT_AFTER_UNPAID_HOURS:
		_desertion()


func _desertion() -> void:
	var candidates: Array = state.fighters.values().filter(func(f: Dictionary) -> bool: return f.status == "idle")
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.level < b.level)
	var gone: Dictionary = candidates[0]
	_news("%s left over unpaid wages. Their gear stays in the armory." % gone.name, "bad", {"tab": "Company"})
	state.fighters.erase(gone.id)
	state.unpaid *= 0.5
	changed.emit()


# --- Queries ------------------------------------------------------------------

func fighter(fighter_id: String) -> Dictionary:
	return state.fighters.get(fighter_id, {})


func stats_of(fighter_id: String) -> Dictionary:
	return FighterStats.compute(state.fighters[fighter_id], state.armory, company_stats())


## Company-wide stat changes: low morale, plus trophies and banners in the trophy hall.
func company_stats() -> Dictionary:
	var out := StrongholdRules.company_bonus(state)
	for key in morale_stats():
		out[key] = out.get(key, 0.0) + float(morale_stats()[key])
	return out


func is_available(fighter_id: String) -> bool:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	return not f.is_empty() and f.status == "idle" and not Progression.is_wounded(f)


func location_open(location_id: String) -> bool:
	if not WorldRules.LOCATIONS.has(location_id) or not region_open(WorldRules.region_of(location_id)):
		return false
	var needs: String = WorldRules.LOCATIONS[location_id].get("requires", "")
	return needs == "" or state.world[needs].beaten > 0


## True when this fighter belongs to a warband that keeps going (out now, or at home healing to rejoin it).
func in_streak(fighter_id: String) -> bool:
	for run in state.runs.values():
		if run.get("repeat", false) and run.get("roster", []).any(func(m: Dictionary) -> bool: return m.id == fighter_id):
			return true
	return false


## Reveals what the stronghold has grown into (RevealRules): parts of the screens, and places on the map.
## Each is announced once. True when something appeared.
func _reveal_tick() -> bool:
	if not RevealRules.gradual(state):
		return false
	var grew := false
	for key in RevealRules.newly_due(state):
		state.revealed.append(key)
		grew = true
		if RevealRules.NEWS.has(key):
			_news(RevealRules.NEWS[key][0], "info", RevealRules.NEWS[key][1], {}, [["icon", "unlocks"], ["text", RevealRules.NEWS[key][0]]])
	var tier := RevealRules.map_tier(state)
	if tier > int(state.get("map_tier", 1)):
		var fresh: Array = WorldRules.LOCATIONS.keys().filter(func(id: String) -> bool:
			var t := int(WorldRules.LOCATIONS[id].tier)
			return t > int(state.map_tier) and t <= tier and region_open(WorldRules.region_of(id)))
		state.map_tier = tier
		grew = true
		if not fresh.is_empty():
			var names := PackedStringArray(fresh.map(func(id: String) -> String: return WorldRules.LOCATIONS[id].name))
			var text := "New on the map: %s." % (names[0] if names.size() == 1 else ", ".join(names.slice(0, names.size() - 1))
				+ " and " + names[names.size() - 1])
			_news(text, "info", {"tab": "War Table", "location": fresh[0]}, {}, [["icon", "unlocks"], ["text", names[0]],
				["word", "+%d" % (names.size() - 1) if names.size() > 1 else "new", "good"]])
	return grew


## A one-fight place (the wreck) after its fight: picked clean, nothing more to send a warband for.
func cleared(location_id: String) -> bool:
	return WorldRules.LOCATIONS.get(location_id, {}).get("once", false) and int(state.world.get(location_id, {}).get("beaten", 0)) > 0


## A warband is on its way to this place or back from it.
func run_to(location_id: String) -> bool:
	return state.runs.values().any(func(run: Dictionary) -> bool: return run.get("location", "") == location_id)


## A region opens when its gate place is taken and the war table reaches far enough.
func region_open(region: String) -> bool:
	var r: Dictionary = WorldRules.REGIONS[region]
	if r.requires != "" and int(state.world[r.requires].beaten) == 0:
		return false
	return StrongholdRules.level(state, "war_table") >= int(r.war_table)


## Why a place or region is closed, in words. "" if it is open.
func locked_reason(location_id: String) -> String:
	var region := WorldRules.region_of(location_id)
	if not region_open(region):
		return region_locked_reason(region)
	var needs: String = WorldRules.LOCATIONS[location_id].get("requires", "")
	if needs != "" and int(state.world[needs].beaten) == 0:
		return "Take %s first." % WorldRules.LOCATIONS[needs].name
	return ""


func region_locked_reason(region: String) -> String:
	var r: Dictionary = WorldRules.REGIONS[region]
	var parts := PackedStringArray()
	if r.requires != "" and int(state.world[r.requires].beaten) == 0:
		parts.append("take %s" % WorldRules.LOCATIONS[r.requires].name)
	if StrongholdRules.level(state, "war_table") < int(r.war_table):
		parts.append("upgrade the war table to level %d" % r.war_table)
	return "To reach %s, %s." % [r.name, " and ".join(parts)] if not parts.is_empty() else ""


## The report of the latest attack on the stronghold, or {}.
func last_defense() -> Dictionary:
	for report in state.reports:
		if report.get("kind", "") == "defense":
			return report
	return {}


## Real seconds until a wound heals. A bed in the infirmary makes it heal faster.
func heal_seconds(f: Dictionary) -> float:
	if not Progression.is_wounded(f):
		return 0.0
	var left := maxf(float(f.wound.until) - state.clock, 0.0)
	var ward := StrongholdRules.infirmary(state)
	if not ward.is_empty() and patients().any(func(p: Dictionary) -> bool: return p.id == f.id):
		left /= float(ward.speed)
	return left


## The fighter wearing an item, or "".
func worn_by(item_id: String) -> String:
	for fighter_id in state.fighters:
		for slot in state.fighters[fighter_id].equipment:
			if state.fighters[fighter_id].equipment[slot] == item_id:
				return fighter_id
	return ""


## The fighter who gains most from an item. Returns {"fighter", "slot", "gain"} or {}.
func best_upgrade(item: Dictionary) -> Dictionary:
	var best := {}
	if item.get("trophy", false):
		return best
	for fighter_id in state.fighters:
		var fit := FighterStats.best_fit(state.fighters[fighter_id], state.armory, item, {}, company_stats())
		if fit.problem != "" or fit.get("worn", false) or fit.power_before <= 0:
			continue
		var gain: float = float(fit.power_after - fit.power_before) / fit.power_before
		if gain > 0.02 and (best.is_empty() or gain > best.gain):
			best = {"fighter": fighter_id, "slot": fit.slot, "gain": gain}
	return best


## A warband ready for Combat.simulate. members: [{"id", "row"}]. With an expedition place, its curses apply.
func warband(members: Array, location: Variant = null) -> Array:
	var out: Array = []
	for m in members:
		var f: Dictionary = state.fighters.get(m.id, {})
		if not f.is_empty():
			out.append({"id": f.id, "name": f.name, "row": m.row, "stats": stats_of(f.id)})
	if location != null:
		out = WorldRules.cursed_warband(out, location)
	return out


## Armory items nobody wears that make this fighter stronger. [{"item", "slot", "gain"}], best first.
func upgrades_for(fighter_id: String, only_fresh: bool = false) -> Array:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	if f.is_empty():
		return []
	var current := stats_of(fighter_id)
	var worn := {}
	for other in state.fighters.values():
		for slot in other.equipment:
			worn[other.equipment[slot]] = true
	var out: Array = []
	for item in state.armory.values():
		if worn.has(item.id) or not CompanyRules.is_wearable(item) or item.get("trophy", false):
			continue
		if only_fresh and not item.get("fresh", false):
			continue
		var fit := FighterStats.best_fit(f, state.armory, item, current, company_stats())
		if fit.problem != "" or fit.get("worn", false) or fit.power_before <= 0:
			continue
		var gain: float = float(fit.power_after - fit.power_before) / fit.power_before
		if gain > 0.01:
			out.append({"item": item.id, "slot": fit.slot, "gain": gain})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.gain > b.gain)
	return out


## Fighters who can go on a raid right now.
func ready_fighters() -> Array:
	return state.fighters.keys().filter(func(id: String) -> bool: return is_available(id))


func beds() -> int:
	return StrongholdRules.beds(state)


func scout_cost(location_id: String) -> int:
	return roundi(WorldRules.scout_cost(location_id) * StrongholdRules.scout_multiplier(state))


## Wounded fighters who have an infirmary bed, longest wounds first. Empty without an infirmary.
func patients() -> Array:
	var ward := StrongholdRules.infirmary(state)
	if ward.is_empty():
		return []
	var wounded: Array = state.fighters.values().filter(func(f: Dictionary) -> bool:
		return Progression.is_wounded(f) and f.status != "run")
	wounded.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.wound.until) > float(b.wound.until))
	return wounded.slice(0, int(ward.beds))


## Whether a wounded fighter lies in an infirmary bed (and heals faster).
func in_bed(f: Dictionary) -> bool:
	return patients().any(func(p: Dictionary) -> bool: return p.id == f.get("id", ""))


## The armory flask that shortens a wound the most, as {"item", "cut"}, or {}.
func best_medicine() -> Dictionary:
	var best := {}
	for item in state.armory.values():
		if ItemStats.category(item) != "flask" or worn_by(item.id) != "":
			continue
		var cut := flask_cut(item)
		if best.is_empty() or cut > best.cut:
			best = {"item": item.id, "cut": cut}
	return best


## How much of a wound's remaining time a flask takes away (0.2 to 0.8). Bigger flasks heal more.
static func flask_cut(item: Dictionary) -> float:
	var flask: Dictionary = FighterStats.item_stats(item).flask
	return clampf(0.2 + float(flask.get("life", 0.0)) / 1500.0 + float(flask.get("mana", 0.0)) / 3000.0, 0.2, 0.8)


## How long the gold lasts at the current wages, in hours. INF when income covers the wages.
func gold_hours_left() -> float:
	var net := StrongholdRules.gold_per_minute(state) * 60.0 - wages_per_hour()
	if net >= 0.0:
		return INF
	return maxf(state.gold, 0.0) / -net


## Everything that waits for the player, for the status strip and the tab badges.
## Each entry: {"id", "text", "tip", "tab", "link", "tone", "count", "icon", "word"}. tone: good, warn, bad, info.
## icon names a Tiles icon (Tiles.named), word is the one word a chip shows until the player has clicked it once.
## Entries with "on": "counter" show on the top bar's counters instead of as a chip.
func attention() -> Array:
	var out: Array = []
	if not state.raid.incoming.is_empty():
		var incoming: Dictionary = state.raid.incoming
		var holds := float(incoming.get("hold", 0.0)) >= RaidRules.HOLD_ENOUGH
		var can_pay: bool = state.gold >= int(incoming.tribute)
		out.append({"id": "raid", "icon": "shield", "word": "raiders", "on": "timer", "text": "Raiders coming: walls hold" if holds else (
			"Raiders coming: defend or pay" if can_pay else "Raiders coming: walls may fall"),
			"tone": "good" if holds else "bad", "count": 0 if holds else 1, "tab": "Stronghold",
			"link": {"tab": "Stronghold", "building": "walls"},
			"tip": "%s are on their way. %s" % [incoming.place.name, "The walls and the fighters at home should hold them."
				if holds else "The walls may fall. Keep fighters home, or pay %d gold and they turn back." % int(incoming.tribute)]})
	var unread: int = state.reports.filter(func(r: Dictionary) -> bool: return not r.read).size()
	if unread > 0:
		out.append({"id": "reports", "icon": "report", "word": "reports", "text": _plural(unread, "report"), "tone": "good", "count": unread,
			"tip": "Warbands are back. Read what happened.", "tab": "War Table",
			"link": {"tab": "War Table", "reports": true}})
	# One entry for every fighter with a perk to pick: the crown and how many. The link opens the first one.
	var leveled: Array = state.fighters.values().filter(func(f: Dictionary) -> bool: return not f.perk_choices.is_empty())
	if not leveled.is_empty():
		var who := PackedStringArray(leveled.map(func(f: Dictionary) -> String: return _first(f.name)))
		out.append({"id": "perks", "icon": "level_up", "word": "perks", "text": "%s: pick a perk" % ", ".join(who),
			"tone": "good", "count": leveled.size(), "tab": "Company", "link": {"tab": "Company", "fighter": leveled[0].id},
			"tip": "Level up: %s can learn a perk." % ", ".join(who)})
	# Count items, not item and fighter pairs: one ring that suits three fighters is one upgrade.
	var upgrade_items := {}
	var upgrade_target := ""
	var upgrade_names := PackedStringArray()
	for f in state.fighters.values():
		var found := upgrades_for(f.id, true)
		if not found.is_empty():
			upgrade_names.append(_first(f.name))
			if upgrade_target == "":
				upgrade_target = f.id
		for entry in found:
			upgrade_items[entry.item] = true
	var upgrade_total := upgrade_items.size()
	if upgrade_total > 0:
		out.append({"id": "upgrades", "icon": "upgrade", "word": "upgrades", "text": _plural(upgrade_total, "upgrade"), "tone": "good", "count": upgrade_total,
			"tip": "New items make %s stronger." % ", ".join(upgrade_names), "tab": "Company",
			"link": {"tab": "Company", "fighter": upgrade_target}})
	var worth_building := StrongholdRules.worth_building(state)
	if worth_building != "":
		var target := {"tab": "Stronghold", "building": "keep"} if worth_building == "keep" else {"tab": "Stronghold", "empty_plot": true}
		out.append({"id": "builder", "icon": "keep" if worth_building == "keep" else "plus", "word": "keep" if worth_building == "keep" else "build", "number": 0,
			"text": "Keep upgrade ready" if worth_building == "keep" else "Builder free",
			"tone": "good", "count": 1, "tab": "Stronghold", "link": target,
			"tip": "A builder is free and you can afford the next keep stage." if worth_building == "keep"
				else "A builder is free and you can afford to build on an empty plot."})
	var captives: int = state.tavern.pool.filter(func(r: Dictionary) -> bool: return r.background == "captive").size()
	if captives > 0:
		out.append({"id": "captives", "icon": "tavern", "word": "captive", "text": "Captive at the tavern" if captives == 1 else "%d captives" % captives,
			"tone": "info", "count": captives, "tip": "Captives are cheap to hire.", "tab": "Tavern",
			"link": {"tab": "Tavern"}})
	if state.unpaid > 0.5:
		out.append({"id": "unpaid", "icon": "coin", "word": "unpaid", "on": "counter", "text": "Wages unpaid", "tone": "bad", "count": 0, "tab": "Company",
			"tip": "Fighters fight worse until they are paid, and may leave. Raid or sell items for gold.",
			"link": {"tab": "Company"}})
	elif gold_hours_left() < 1.0:
		out.append({"id": "gold", "icon": "coin", "word": "gold", "on": "counter", "text": "Gold runs low", "tone": "warn", "count": 0, "tab": "War Table",
			"tip": "Gold pays wages for about %d more minutes. Raid or sell items." % maxi(1, roundi(gold_hours_left() * 60.0)),
			"link": {"tab": "War Table"}})
	if state.hungry:
		out.append({"id": "food", "icon": "provisions", "word": "food", "on": "counter", "text": "No food", "tone": "bad", "count": 0, "tab": "Tavern",
			"tip": "The company is hungry and fights worse. Build a farm or buy provisions at the tavern kitchen.",
			"link": {"tab": "Tavern"}})
	elif int(state.resources.provisions) < maxi(WorldRules.provisions_needed("millbrook", 3), roundi(food_per_hour() * 3.0)):
		out.append({"id": "food", "icon": "provisions", "word": "food", "on": "counter", "text": "Low on provisions", "tone": "warn", "count": 0, "tab": "Tavern",
			"tip": "Fighters at home eat %s an hour and raids pack some. A farm makes more; the tavern kitchen sells them."
				% str(food_per_hour()), "link": {"tab": "Tavern"}})
	var cap := StrongholdRules.storage(state)
	var full := PackedStringArray()
	for key in StrongholdRules.RESOURCES:
		if int(state.resources.get(key, 0)) >= cap:
			full.append(key)
	if not full.is_empty():
		out.append({"id": "full", "icon": full[0], "word": "full", "on": "counter", "text": "%s store full" % full[0].capitalize() if full.size() == 1 else "Stores full",
			"tone": "warn", "count": 0, "tab": "Stronghold", "link": {"tab": "Stronghold", "building": "keep"},
			"tip": "Full: %s. Nothing more fits until you spend some or upgrade the keep." % ", ".join(full)})
	var idle_workers := StrongholdRules.workers_free(state)
	if idle_workers > 0 and StrongholdRules.open_slots(state) > 0:
		out.append({"id": "workers", "icon": "worker", "word": "idle", "number": idle_workers, "text": _plural(idle_workers, "idle worker"), "tone": "info", "count": 0,
			"tab": "Stronghold", "link": {"tab": "Stronghold"},
			"tip": "Put them in a farm, lumber camp or quarry so they make something."})
	var medicine := best_medicine()
	if not medicine.is_empty() and not patients().is_empty():
		var patient: Dictionary = patients()[0]
		out.append({"id": "treat", "icon": "flask", "word": "treat", "text": "Treat %s" % _first(patient.name), "tone": "info", "count": 0, "tab": "Company",
			"tip": "A spare flask in the armory can shorten %s's wound." % _first(patient.name),
			"link": {"tab": "Company", "fighter": patient.id}})
	var ideas := library_suggestions()
	if not ideas.is_empty():
		var idea: Dictionary = ideas[0]
		var gains: int = ideas.filter(func(i: Dictionary) -> bool: return float(i.gain) > 0.0).size()
		out.append({"id": "gems", "icon": "library", "word": "library", "text": "Library: " + str(idea.text).substr(0, 1).to_lower() + str(idea.text).substr(1),
			"tone": "good" if gains > 0 else "info", "count": gains, "tab": "Stronghold",
			"link": {"tab": "Stronghold", "building": StrongholdRules.single(state, "library").id, "library_fighter": idea.fighter},
			"tip": "Gems in the stash can make your fighters stronger at the library." + (
				"\n+%d%% power for %s." % [roundi(float(idea.gain) * 100.0), _first(state.fighters[idea.fighter].name)]
				if float(idea.gain) > 0.0 else "")})
	var waystones: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return WorldRules.is_waystone(i))
	if not waystones.is_empty() and StrongholdRules.level(state, "war_table") >= EXPEDITION_WAR_TABLE \
			and state.runs.size() < StrongholdRules.warbands(state) and not ready_fighters().is_empty():
		out.append({"id": "waystones", "icon": "waystone", "word": "expedition", "text": "Expedition ready", "tone": "info", "count": 0, "tab": "War Table",
			"tip": "%s in the stash. Send a warband through one from the war table." % _plural(waystones.size(), "waystone"),
			"link": {"tab": "War Table", "expeditions": true}})
	var ready := ready_fighters().size()
	if ready > 0:
		out.append({"id": "ready", "icon": "ready", "word": "ready", "number": ready, "text": "%d ready to raid" % ready, "tone": "info", "count": 0, "tab": "War Table",
			"tip": "Fighters at home drill slowly. Raids give more XP and loot.", "link": {"tab": "War Table"}})
	# Only a few chips fit: bad news first, then warnings, then good news, then hints. Same order within a tone.
	var sorted: Array = []
	for tone in ["bad", "warn", "good", "info"]:
		sorted.append_array(out.filter(func(entry: Dictionary) -> bool: return entry.tone == tone))
	return sorted


## A rough win chance and its word, {"chance", "word", "tone"}, cached per warband. With picked members ({id, row}) it guesses for that warband,
## otherwise for the six strongest fighters.
func difficulty(location: Variant, picked: Array = []) -> Dictionary:
	var location_id: String = location.get("id", location.get("name", "")) if location is Dictionary else location
	var members: Array = []
	if picked.is_empty():
		var ids: Array = state.fighters.keys()
		var powers := {}
		for fighter_id in ids:
			powers[fighter_id] = stats_of(fighter_id).power
		ids.sort_custom(func(a: String, b: String) -> bool: return powers[a] > powers[b])
		for fighter_id in ids.slice(0, 6):
			members.append({"id": fighter_id, "row": "front" if stats_of(fighter_id).role == "melee" else "back"})
	else:
		members = picked
	var key := location_id
	for m in members:
		key += "|%s:%s:%d" % [m.id, m.row, roundi(stats_of(m.id).power)]
	if _difficulty_cache.has(key):
		return _difficulty_cache[key]
	var chance := 0.0
	if not members.is_empty():
		chance = Combat.win_chance(warband(members, location), WorldRules.enemy_group(location), 8)
	var result := {"chance": chance, "word": "Deadly", "tone": "bad"}
	for band in DIFFICULTY:
		if chance >= band[0]:
			result.word = band[1]
			result.tone = {"Easy": "good", "Fair": "info", "Risky": "warn"}[band[1]]
			break
	if _difficulty_cache.size() > 200:
		_difficulty_cache.clear()
	_difficulty_cache[key] = result
	return result


## Unread news for a player who last saw news number seen_id.
func unread_news(seen_id: int) -> int:
	return state.news.filter(func(n: Dictionary) -> bool: return int(n.id) > seen_id).size()


# --- Action handlers: armory and company --------------------------------------

## from_poe: false for things the game hands out (the wreck's club), which do not count as items sent.
func _add_item(item: Dictionary, by: String, from_poe: bool = true) -> Dictionary:
	var fingerprint := _fingerprint(item)
	var now := Time.get_unix_time_from_system()
	if state.seen.has(fingerprint):
		return {"ok": false, "reason": "%s is already in the armory." % item.get("name", "That item")}
	if now - _last_texts.get(fingerprint, -INF) < DOUBLE_PRESS_SECONDS:
		return {"ok": false, "reason": "double press"}
	_last_texts[fingerprint] = now
	if item.get("rarity", "") in ["Magic", "Rare", "Unique"]:
		state.seen[fingerprint] = true
	var counted := _currency_count(item)
	if counted == 0:
		return {"ok": false, "reason": "These %d %s are already counted. New ones count when the stack grows." % [
			int(item.stack_size), item.name]}

	var stored := item.duplicate(true)
	if counted > 0:
		stored.stack_size = counted
	stored.erase("building")
	stored.id = str(state.next_item_id)
	state.next_item_id += 1
	stored.by = by
	stored.arrived_at = now
	stored.version = 1
	stored.fresh = true
	stored.value = ItemRules.value_of(stored)
	state.armory[stored.id] = stored
	var stack := _stack_target(stored)
	if stack != "":
		var into: Dictionary = state.armory[stack]
		into.stack_size = int(into.get("stack_size", 1)) + int(stored.get("stack_size", 1))
		into.fresh = true
		into.arrived_at = now
		into.value = ItemRules.value_of(into)
		state.armory.erase(stored.id)
		stored = into

	if from_poe:
		state.stats.items_sent += 1
		state.stats.by_player[by] = state.stats.by_player.get(by, 0) + 1

	var event := {
		"item_id": stored.id, "name": stored.name, "rarity": stored.rarity,
		"category": ItemStats.category(stored), "by": by, "at": now, "upgrade": best_upgrade(stored),
	}
	stored.upgrade_for = event.upgrade.get("fighter", "")
	state.recent.push_front(event)
	if state.recent.size() > MAX_RECENT:
		state.recent.resize(MAX_RECENT)

	var upgrade: Dictionary = event.upgrade
	if not upgrade.is_empty():
		var who := _first(state.fighters[upgrade.fighter].name)
		_news("%s arrived: +%d%% power for %s." % [stored.name, roundi(upgrade.gain * 100.0), who], "upgrade",
			{"tab": "Company", "fighter": upgrade.fighter},
			{"label": "Equip on %s" % who, "type": "equip", "fighter": upgrade.fighter, "item": stored.id, "slot": upgrade.slot},
			[_item_part(stored), ["text", stored.name], ["delta", 100.0, 100.0 * (1.0 + float(upgrade.gain))],
				["face", state.fighters[upgrade.fighter].background, who]], {"category": event.category})
	elif CompanyRules.is_wearable(stored):
		_news("%s arrived in the armory. Nobody gets stronger from it right now." % stored.name, "item", {"tab": "Company"}, {},
			[_item_part(stored), ["text", stored.name], ["delta", 1.0, 1.0]], {"category": event.category})
	else:
		var count := ""
		if counted > 0:
			count = " (+%d, %d now)" % [counted, int(stored.stack_size)]
		elif int(stored.get("stack_size", 1)) > 1:
			count = " (%d now)" % int(stored.stack_size)
		var hint := stash_use(stored)
		var action := {}
		var link := {"tab": "Company"}
		if not SkillRules.gem_info(stored).is_empty():
			for idea in library_suggestions():
				if idea.item == stored.id:
					hint = idea.text + (" (+%d%% power)" % roundi(float(idea.gain) * 100.0) if float(idea.gain) > 0.0 else "")
					action = idea.action
					link = {"tab": "Stronghold", "building": StrongholdRules.single(state, "library").id, "library_fighter": idea.fighter}
					break
		var parts: Array = [_item_part(stored), ["text", stored.name]]
		if counted > 0:
			parts.append(["word", "+%d" % counted, "good"])
		_news("%s went to the stash%s. %s." % [stored.name, count, hint], "item", link, action, parts, {"category": event.category})
	item_arrived.emit(event)
	return {"ok": true, "event": event}


## How many of a currency stack are new. In PoE2 every pickup joins the same stack, so Ctrl+B on it again
## shows the whole stack: only the growth since the last time counts. A smaller stack (some were spent in
## PoE2) counts as one. -1 for anything that is not a stack of currency; 0 when nothing is new.
func _take_club() -> Dictionary:
	if int(state.stats.get("club", 0)) > 0:
		return {"ok": false, "reason": "The club from the wreck is already in the armory."}
	var club := PoeItemParser.parse(CLUB_TEXT)
	var result := _add_item(club, _actor if _actor != "" else local_player, false)
	if result.get("ok", false):
		state.stats.club = 1
	return result


func _currency_count(item: Dictionary) -> int:
	if not ItemRules.is_currency(item) or int(item.get("max_stack", 1)) <= 1:
		return -1
	# Keyed by name and stack limit: the inventory, a stash tab and the currency tab each have their own stack.
	var key := "%s/%d" % [item.name, int(item.max_stack)]
	var size := int(item.get("stack_size", 1))
	var last := int(state.currency_seen.get(key, 0))
	state.currency_seen[key] = size
	if last <= 0:
		return size
	if size > last:
		return size - last
	return 0 if size == last else 1


## Currency of the same name joins the stack already in the stash. Returns that item's id, or "".
func _stack_target(item: Dictionary) -> String:
	var uncut := str(item.get("item_class", "")).begins_with("Uncut")
	if not uncut and (not ItemRules.is_currency(item) or int(item.get("max_stack", 1)) <= 1):
		return ""
	for other in state.armory.values():
		if other.id != item.id and other.name == item.name and (ItemRules.is_currency(other) or uncut):
			return other.id
	return ""


## What a stash item is good for, in a few words.
func stash_use(item: Dictionary) -> String:
	if not ItemCraft.orb_of(item).is_empty():
		return "Use it at the forge" if not StrongholdRules.single(state, "forge").is_empty() else "An orb: build a forge to use it"
	match ItemStats.category(item):
		"waystone":
			if not WorldRules.is_waystone(item):
				return "Kept for later"
			if StrongholdRules.level(state, "war_table") < EXPEDITION_WAR_TABLE:
				return "An expedition, with war table level %d" % EXPEDITION_WAR_TABLE
			return "An expedition at the war table"
		"gem":
			if StrongholdRules.single(state, "library").is_empty():
				return "A gem: build a library to use it"
			return "Teach it at the library"
		"currency":
			return "Sell it, or keep it"
		"flask":
			return "Medicine for the wounded"
	return "Kept for later"


func _equip(fighter_id: String, item_id: String, slot: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or not state.armory.has(item_id):
		return {"ok": false}
	var skill_before := skill_problem(state.fighters[fighter_id])
	var result := _equip_now(fighter_id, item_id, slot)
	if result.get("ok", false):
		_skill_news(state.fighters[fighter_id], skill_before)
	return result


## Says so when a weapon change makes a fighter's skill stop or start working.
func _skill_news(f: Dictionary, before: String) -> void:
	var now := skill_problem(f)
	if now == before:
		return
	if now != "":
		_news("%s's %s stopped working: %s" % [_first(f.name), f.skill.name, now.to_lower()], "bad", {"tab": "Company", "fighter": f.id})
	elif before != "":
		_news("%s's %s works again." % [_first(f.name), f.skill.name], "info", {"tab": "Company", "fighter": f.id})


func _equip_now(fighter_id: String, item_id: String, slot: String) -> Dictionary:
	# Fighters out on a raid can be geared too: their fight is already decided, so a change counts from the next
	# one. Warbands that keep going are rarely home, and Ctrl+B upgrades should never wait for them.
	var f: Dictionary = state.fighters[fighter_id]
	var item: Dictionary = state.armory[item_id]
	if item.get("trophy", false):
		return {"ok": false, "reason": "%s is on display in the trophy hall. Take it down first." % item.name}
	var owner := worn_by(item_id)
	if slot == "":
		var fit := FighterStats.best_fit(f, state.armory, item, {}, company_stats())
		if fit.problem != "":
			return {"ok": false, "reason": "%s: %s" % [item.name, fit.problem]}
		slot = fit.slot
	var current := stats_of(fighter_id)
	var problem := CompanyRules.equip_problem(item, current.attributes, f.equipment, state.armory, slot)
	if problem != "":
		return {"ok": false, "reason": "%s: %s" % [item.name, problem]}

	if owner != "":
		var holder: Dictionary = state.fighters[owner]
		for other_slot in holder.equipment:
			if holder.equipment[other_slot] == item_id:
				holder.equipment[other_slot] = ""
	for displaced in CompanyRules.displaced_slots(item, slot, f.equipment, state.armory):
		f.equipment[displaced] = ""
	f.equipment[slot] = item_id
	item.fresh = false
	item.upgrade_for = ""
	state.stats.equips += 1
	return {"ok": true, "slot": slot}


func _equip_best(fighter_id: String) -> Dictionary:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	if f.is_empty():
		return {"ok": false}
	var names := PackedStringArray()
	for i in CompanyRules.SLOTS.size():
		var best := upgrades_for(fighter_id)
		if best.is_empty():
			break
		var item_name: String = state.armory[best[0].item].name
		if not _equip(fighter_id, best[0].item, best[0].slot).get("ok", false):
			break
		names.append(item_name)
	if names.is_empty():
		return {"ok": false, "reason": "Nothing in the armory makes %s stronger." % _first(f.name)}
	_news("%s put on %s." % [_first(f.name), ", ".join(names)], "info", {"tab": "Company", "fighter": fighter_id})
	return {"ok": true, "count": names.size()}


func _unequip(fighter_id: String, slot: String) -> Dictionary:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	var skill_before := skill_problem(f) if not f.is_empty() else ""
	var result := _unequip_now(fighter_id, slot)
	if result.get("ok", false):
		_skill_news(f, skill_before)
	return result


func _unequip_now(fighter_id: String, slot: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or state.fighters[fighter_id].equipment.get(slot, "") == "":
		return {"ok": false}
	state.fighters[fighter_id].equipment[slot] = ""
	return {"ok": true}


func _sell(item_id: String) -> Dictionary:
	if not state.armory.has(item_id):
		return {"ok": false}
	if worn_by(item_id) != "" or state.armory[item_id].get("trophy", false):
		return {"ok": false, "reason": "Take it off first."}
	var item: Dictionary = state.armory[item_id]
	var price := StrongholdRules.sell_price(state, item)
	state.armory.erase(item_id)
	state.gold += price
	state.stats.gold_earned += price
	state.sold.push_front({"item": item, "gold": price})
	if state.sold.size() > MAX_SOLD:
		state.sold.resize(MAX_SOLD)
	_news("Sold %s for %d gold." % [item.name, price], "info", {"tab": "Company"},
		{"label": "Undo", "type": "buy_back", "item": item_id})
	return {"ok": true, "gold": price}


func _buy_back(item_id: String) -> Dictionary:
	for i in state.sold.size():
		var entry: Dictionary = state.sold[i]
		if str(entry.item.id) != item_id:
			continue
		var price := int(entry.gold)
		if state.gold < price:
			return {"ok": false, "reason": "Buying %s back costs %d gold." % [entry.item.name, price]}
		state.gold -= price
		state.stats.gold_earned -= price
		state.armory[item_id] = entry.item
		state.sold.remove_at(i)
		return {"ok": true}
	return {"ok": false, "reason": "That item is gone for good."}


# --- Action handlers: the stronghold -------------------------------------------

func _build(plot: int, kind: String) -> Dictionary:
	var problem := StrongholdRules.build_problem(state, plot, kind)
	if problem != "":
		return {"ok": false, "reason": problem}
	var building_id := "p%d" % plot
	state.buildings[building_id] = {"kind": kind, "level": 0, "plot": plot, "workers": 0, "build": {}}
	_start_build(building_id, 1)
	state.stats.built += 1
	state.stats.plots_built += 1
	return {"ok": true, "building": building_id}


func _upgrade_building(building_id: String) -> Dictionary:
	var problem := StrongholdRules.upgrade_problem(state, building_id)
	if problem != "":
		return {"ok": false, "reason": problem}
	_start_build(building_id, int(state.buildings[building_id].level) + 1)
	state.stats.built += 1
	return {"ok": true}


func _plan(building_id: String) -> Dictionary:
	if building_id == "":
		state.plan = {}
		return {"ok": true}
	var problem := StrongholdRules.plan_problem(state, building_id)
	if problem != "":
		return {"ok": false, "reason": problem}
	state.plan = {"building": building_id, "to": int(state.buildings[building_id].level) + 1}
	_plan_tick()
	return {"ok": true}


## Starts the planned upgrade when it can, or drops the plan when it no longer makes sense.
func _plan_tick() -> bool:
	var planned: Dictionary = state.get("plan", {})
	if planned.is_empty():
		return false
	var building_id: String = planned.building
	var b: Dictionary = state.buildings.get(building_id, {})
	if b.is_empty() or int(b.level) + 1 != int(planned.to) or StrongholdRules.plan_problem(state, building_id) != "":
		state.plan = {}
		return true
	if StrongholdRules.upgrade_problem(state, building_id) != "":
		return false
	state.plan = {}
	_start_build(building_id, int(b.level) + 1)
	state.stats.built += 1
	var what := StrongholdRules.building_name(b.kind).to_lower()
	var text := ("Rebuilding the %s started, as planned." % what) if StrongholdRules.is_ruin(state, building_id) \
		else ("Upgrading the %s to level %d started, as planned." % [what, int(b.level) + 1])
	var cell := StrongholdRules.icon(b.kind, int(b.level) + 1)
	_news(text, "info", {"tab": "Stronghold", "building": building_id}, {},
		[["cell", cell.x, cell.y], ["text", StrongholdRules.building_name(b.kind)], ["word", "started", "good"]], {"quiet": true})
	return true


func _start_build(building_id: String, to_level: int) -> void:
	var b: Dictionary = state.buildings[building_id]
	var price := StrongholdRules.cost(b.kind, to_level)
	_pay(price)
	b.build = {"to": to_level, "start": state.clock,
		"end": state.clock + StrongholdRules.build_minutes(b.kind, to_level) * 60.0, "cost": price.duplicate()}


func _cancel_build(building_id: String) -> Dictionary:
	var b: Dictionary = state.buildings.get(building_id, {})
	if b.is_empty() or b.build.is_empty():
		return {"ok": false}
	var price: Dictionary = b.build.cost
	for key in price:
		if key == "gold":
			state.gold += price[key]
		else:
			# A refund may go past the storage cap: you get back exactly what you paid.
			state.resources[key] = int(state.resources[key]) + int(price[key])
	if int(b.level) == 0 and int(b.plot) >= 0:
		state.buildings.erase(building_id)
	else:
		# A core building stays: a ruin whose rebuild was called off is still a ruin.
		b.build = {}
	return {"ok": true}


func _demolish(building_id: String) -> Dictionary:
	var b: Dictionary = state.buildings.get(building_id, {})
	if b.is_empty() or int(b.plot) < 0:
		return {"ok": false, "reason": "The core buildings stay."}
	if not b.build.is_empty():
		return {"ok": false, "reason": "Cancel the construction first."}
	var first_cost := StrongholdRules.cost(b.kind, 1)
	for key in first_cost:
		var half := int(first_cost[key] / 2)
		if key == "gold":
			state.gold += half
		else:
			state.resources[key] = int(state.resources[key]) + half
	if b.kind == "trophy_hall":
		# The uniques on display go back to the armory, so they can be worn or sold again.
		for item in state.armory.values():
			item.trophy = false
	state.buildings.erase(building_id)
	_news("The %s was torn down. Its workers are free again." % StrongholdRules.building_name(b.kind).to_lower(), "info",
		{"tab": "Stronghold"})
	return {"ok": true}


func _assign(building_id: String, delta: int) -> Dictionary:
	var b: Dictionary = state.buildings.get(building_id, {})
	var room := StrongholdRules.slots(state, building_id)
	if b.is_empty() or room <= 0 or delta == 0:
		return {"ok": false}
	var wanted := clampi(int(b.workers) + delta, 0, room)
	wanted = mini(wanted, int(b.workers) + StrongholdRules.workers_free(state))
	if wanted == int(b.workers):
		if delta > 0:
			return {"ok": false, "reason": "No idle workers. Captives can be put to work at the tavern."
				if StrongholdRules.workers_free(state) <= 0 else "Every slot here is taken. Upgrade it for more."}
		return {"ok": false}
	b.workers = wanted
	return {"ok": true}


## Takes a cost from gold and resources. Check with StrongholdRules.can_afford first.
func _pay(price: Dictionary) -> void:
	for key in price:
		if key == "gold":
			state.gold -= price[key]
		else:
			state.resources[key] = int(state.resources[key]) - int(price[key])


## Adds whole units to a resource up to the keep's storage. Returns how many fit.
func _store(key: String, amount: int) -> int:
	var room := maxi(0, StrongholdRules.storage(state) - int(state.resources.get(key, 0)))
	var added := mini(amount, room)
	state.resources[key] = int(state.resources.get(key, 0)) + added
	return added


## Production in fractions: whole units go to the stores, the rest waits for the next tick.
func _produce(key: String, amount: float) -> void:
	var carry: float = float(state.carry.get(key, 0.0)) + amount
	var whole := floori(carry)
	state.carry[key] = carry - whole
	if whole > 0 and _store(key, whole) < whole:
		state.carry[key] = 0.0


func _finish_build(building_id: String) -> void:
	var b: Dictionary = state.buildings[building_id]
	b.level = int(b.build.to)
	b.build = {}
	var title := StrongholdRules.building_name(b.kind)
	if b.kind == "keep":
		var settlers: int = StrongholdRules.info("keep", b.level).settlers
		state.workers = int(state.workers) + settlers
		_news("The stronghold is now %s %s: %d plots, more storage, %s arrived." % [
			"an" if StrongholdRules.stage(state)[0] in "AEIOU" else "a", StrongholdRules.stage(state),
			StrongholdRules.plots(state), _plural(settlers, "new worker")], "keep", {"tab": "Stronghold", "building": building_id}, {},
			[["icon", "keep"], ["text", StrongholdRules.stage(state)], ["icon", "worker"], ["word", "+%d" % settlers, "good"]])
		return
	if b.level == 1 and int(b.plot) < 0:
		_rebuilt(building_id)
		return
	var moved := 0
	if StrongholdRules.BUILDINGS[b.kind].has("makes"):
		moved = mini(StrongholdRules.workers_free(state), StrongholdRules.slots(state, building_id) - int(b.workers))
		b.workers = int(b.workers) + maxi(0, moved)
	var text := "The %s is built." % title.to_lower() if b.level == 1 else "The %s reached level %d: %s" % [
		title.to_lower(), b.level, StrongholdRules.effect_text(b.kind, b.level).substr(0, 1).to_lower() + StrongholdRules.effect_text(b.kind, b.level).substr(1)]
	if moved > 0:
		text += " %s started work." % _plural(moved, "worker")
	var built_icon := StrongholdRules.icon(b.kind, int(b.level))
	_news(text, "built", {"tab": "Stronghold", "building": building_id}, {},
		[["cell", built_icon.x, built_icon.y], ["text", title], ["word", "built" if b.level == 1 else "level %d" % b.level, "good"]])


## A ruined core building stands again. The tavern opens its doors at once.
func _rebuilt(building_id: String) -> void:
	var b: Dictionary = state.buildings[building_id]
	var title := StrongholdRules.building_name(b.kind)
	var text := "The %s stands again." % title.to_lower()
	match b.kind:
		"tavern":
			_refresh_tavern(true)
			text += " New faces already came looking for work."
		"barracks":
			text += " %d beds now, and fighters at home drill again." % StrongholdRules.beds(state)
	var built_icon := StrongholdRules.icon(b.kind, 1)
	var link := {"tab": "Tavern"} if b.kind == "tavern" else {"tab": "Stronghold", "building": building_id}
	_news(text, "built", link, {}, [["cell", built_icon.x, built_icon.y], ["text", title], ["word", "rebuilt", "good"]])


func _treat(fighter_id: String, item_id: String) -> Dictionary:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	var item: Dictionary = state.armory.get(item_id, {})
	if f.is_empty() or item.is_empty():
		return {"ok": false}
	if StrongholdRules.infirmary(state).is_empty():
		return {"ok": false, "reason": "Build an infirmary first. Its healers know what to do with flasks."}
	if not Progression.is_wounded(f):
		return {"ok": false, "reason": "%s is not wounded." % _first(f.name)}
	if ItemStats.category(item) != "flask" or worn_by(item_id) != "":
		return {"ok": false, "reason": "Only a spare flask works as medicine."}
	var cut := flask_cut(item)
	var left: float = float(f.wound.until) - state.clock
	f.wound.until = state.clock + left * (1.0 - cut)
	state.armory.erase(item_id)
	_news("%s drank the %s. The %s heals %d%% sooner." % [_first(f.name), item.name, f.wound.name.to_lower(), roundi(cut * 100.0)],
		"healed", {"tab": "Company", "fighter": fighter_id})
	return {"ok": true, "cut": cut}


# --- Action handlers: the library ----------------------------------------------------

## The weapon a fighter holds: [item class, role]. ["", "melee"] when unarmed.
func weapon_of(fighter_id: String) -> Array:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	var item_id: String = f.get("equipment", {}).get("weapon", "")
	if item_id == "" or not state.armory.has(item_id):
		return ["", "melee"]
	var weapon: Dictionary = FighterStats.item_stats(state.armory[item_id]).weapon
	return [state.armory[item_id].get("item_class", ""), weapon.get("role", "melee") if not weapon.is_empty() else "melee"]


## Checks shared by every library action. Returns {"fighter", "item", "gem"} or {"ok": false, "reason"}.
func _library_check(fighter_id: String, item_id: String, kinds: Array) -> Dictionary:
	if StrongholdRules.single(state, "library").is_empty():
		return {"ok": false, "reason": "Build a library first."}
	var f: Dictionary = state.fighters.get(fighter_id, {})
	if f.is_empty():
		return {"ok": false}
	if item_id == "":
		return {"fighter": f, "item": {}, "gem": {}}
	var item: Dictionary = state.armory.get(item_id, {})
	var gem := SkillRules.gem_info(item)
	if gem.is_empty() or not gem.kind in kinds:
		return {"ok": false, "reason": "The library cannot use that here."}
	return {"fighter": f, "item": item, "gem": gem}


func _learn(fighter_id: String, item_id: String) -> Dictionary:
	var c := _library_check(fighter_id, item_id, ["skill"])
	if c.has("ok"):
		return c
	var f: Dictionary = c.fighter
	var skill := {"name": c.gem.name, "tags": c.gem.tags.duplicate(), "level": _kept_level(f, c.gem.name, int(c.gem.level)),
		"supports": f.get("skill", {}).get("supports", [])}
	var weapon := weapon_of(fighter_id)
	var problem := SkillRules.problem(skill, weapon[0], weapon[1])
	if problem != "":
		return {"ok": false, "reason": "%s cannot use %s: %s" % [_first(f.name), skill.name, problem.to_lower()]}
	f.skill = skill
	_use_one(item_id)
	_news("%s learned %s (level %d)." % [_first(f.name), skill.name, skill.level], "level", {"tab": "Company", "fighter": f.id})
	return {"ok": true}


func _cut(fighter_id: String, item_id: String, skill_name: String) -> Dictionary:
	var c := _library_check(fighter_id, item_id, ["uncut_skill", "uncut_spirit"])
	if c.has("ok"):
		return c
	var f: Dictionary = c.fighter
	var weapon := weapon_of(fighter_id)
	if not skill_name in SkillRules.cuttable(weapon[0], weapon[1], c.gem.kind):
		return {"ok": false, "reason": "%s cannot use %s with this weapon." % [_first(f.name), skill_name]}
	f.skill = {"name": skill_name, "tags": SkillRules.SKILL_BOOK[skill_name].duplicate(),
		"level": _kept_level(f, skill_name, clampi(int(c.gem.level), 1, SkillRules.MAX_LEVEL)),
		"supports": f.get("skill", {}).get("supports", [])}
	_use_one(item_id)
	_news("%s learned %s (level %d)." % [_first(f.name), skill_name, f.skill.level], "level", {"tab": "Company", "fighter": f.id})
	return {"ok": true}


## Learning the skill a fighter already has never lowers it.
func _kept_level(f: Dictionary, skill_name: String, level: int) -> int:
	var skill: Dictionary = f.get("skill", {})
	if not skill.is_empty() and skill.name == skill_name:
		return maxi(level, int(skill.level))
	return level


## Why a fighter's skill does not work with the weapon they hold now, or "".
func skill_problem(f: Dictionary) -> String:
	var skill: Dictionary = f.get("skill", {})
	if skill.is_empty():
		return ""
	var weapon := weapon_of(f.id)
	return SkillRules.problem(skill, weapon[0], weapon[1])


## What the library could do right now: [{"fighter", "item", "type", "text", "gain", "action"}], best first.
## type: "learn", "level_skill", "support" (one click, with an apply() action), or "cut", "engrave" (a choice).
func library_suggestions() -> Array:
	var library := StrongholdRules.single(state, "library")
	var out: Array = []
	if library.is_empty():
		return out
	var gems: Array = state.armory.values().filter(func(i: Dictionary) -> bool: return not SkillRules.gem_info(i).is_empty())
	if gems.is_empty():
		return out
	var room := SkillRules.support_slots(int(library.level))
	var extra := company_stats()
	for f in state.fighters.values():
		var first := _first(f.name)
		var skill: Dictionary = f.get("skill", {})
		var weapon := weapon_of(f.id)
		var before: int = FighterStats.compute(f, state.armory, extra).power
		var choices_offered := {}
		for item in gems.slice(0, 30):
			var gem := SkillRules.gem_info(item)
			var trial := {}
			var entry := {}
			match gem.kind:
				"skill":
					trial = {"name": gem.name, "tags": gem.tags, "level": _kept_level(f, gem.name, int(gem.level)),
						"supports": skill.get("supports", [])}
					if SkillRules.problem(trial, weapon[0], weapon[1]) != "":
						continue
					entry = {"type": "learn", "text": "Teach %s %s" % [first, gem.name],
						"action": {"type": "learn", "fighter": f.id, "item": item.id, "label": "Teach %s" % first}}
				"uncut_skill", "uncut_spirit":
					if skill.is_empty():
						if gem.kind == "uncut_skill" and not choices_offered.has("cut"):
							choices_offered.cut = true
							out.append({"fighter": f.id, "item": item.id, "type": "cut", "gain": 0.0,
								"text": "Cut a skill for %s" % first, "action": {}})
						continue
					if level_problem(f, gem) != "":
						continue
					trial = skill.duplicate(true)
					trial.level = clampi(maxi(int(skill.level) + 1, int(gem.level)), 1, SkillRules.MAX_LEVEL)
					entry = {"type": "level_skill", "text": "Level %s's %s to %d" % [first, skill.name, trial.level],
						"action": {"type": "level_skill", "fighter": f.id, "item": item.id, "label": "Level %s to %d" % [skill.name, trial.level]}}
				"support":
					if skill.is_empty() or skill.supports.size() >= room:
						continue
					var support := {"name": gem.name, "effect": SkillRules.support_effect(gem), "tier": int(gem.tier)}
					if not support.effect in SkillRules.useful_supports(skill):
						continue
					trial = skill.duplicate(true)
					trial.supports.append(support)
					entry = {"type": "support", "text": "%s on %s's %s" % [gem.name, first, skill.name],
						"action": {"type": "support", "fighter": f.id, "item": item.id, "label": "Add to %s's %s" % [first, skill.name]}}
				"uncut_support":
					if not skill.is_empty() and skill.supports.size() < room and not choices_offered.has("engrave"):
						choices_offered.engrave = true
						out.append({"fighter": f.id, "item": item.id, "type": "engrave", "gain": 0.0,
							"text": "Engrave a support for %s" % first, "action": {}})
					continue
			var trial_fighter: Dictionary = f.duplicate(true)
			trial_fighter.skill = trial
			var after: int = FighterStats.compute(trial_fighter, state.armory, extra).power
			if before > 0 and float(after - before) / before > 0.02:
				entry.merge({"fighter": f.id, "item": item.id, "gain": float(after - before) / before})
				out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.gain) > float(b.gain))
	return out


## An uncut gem raises a skill to its level, or by one if it is the same level.
func _level_skill(fighter_id: String, item_id: String) -> Dictionary:
	var c := _library_check(fighter_id, item_id, ["uncut_skill", "uncut_spirit"])
	if c.has("ok"):
		return c
	var f: Dictionary = c.fighter
	if f.get("skill", {}).is_empty():
		return {"ok": false, "reason": "%s has no skill yet. Cut the gem into one first." % _first(f.name)}
	var now := int(f.skill.level)
	var problem := level_problem(f, c.gem)
	if problem != "":
		return {"ok": false, "reason": problem}
	f.skill.level = clampi(maxi(now + 1, int(c.gem.level)), 1, SkillRules.MAX_LEVEL)
	_use_one(item_id)
	_news("%s's %s is level %d now." % [_first(f.name), f.skill.name, f.skill.level], "level", {"tab": "Company", "fighter": f.id})
	return {"ok": true}


## Why an uncut gem cannot level this fighter's skill, or "".
func level_problem(f: Dictionary, gem: Dictionary) -> String:
	var skill: Dictionary = f.get("skill", {})
	if skill.is_empty():
		return "No skill to level yet."
	if int(skill.level) >= SkillRules.MAX_LEVEL:
		return "%s is at the highest level." % skill.name
	# Like PoE2: lasting buffs level with uncut spirit gems, every other skill with uncut skill gems.
	var buff := SkillRules.kind_of(skill) == "buff"
	if buff and gem.get("kind", "") != "uncut_spirit":
		return "%s is a lasting buff: it levels with uncut spirit gems." % skill.name
	if not buff and gem.get("kind", "") == "uncut_spirit":
		return "Uncut spirit gems level lasting buffs only."
	if int(gem.level) < int(skill.level):
		return "Needs an uncut gem of level %d or more." % int(skill.level)
	return ""


func _support(fighter_id: String, item_id: String, effect: String) -> Dictionary:
	var c := _library_check(fighter_id, item_id, ["support", "uncut_support"])
	if c.has("ok"):
		return c
	var f: Dictionary = c.fighter
	if f.get("skill", {}).is_empty():
		return {"ok": false, "reason": "%s needs a skill before supports can go on it." % _first(f.name)}
	var room := SkillRules.support_slots(StrongholdRules.single(state, "library").level)
	if f.skill.supports.size() >= room:
		return {"ok": false, "reason": "The library fits %d support%s per skill. Upgrade it or remove one." % [room, "" if room == 1 else "s"]}
	var entry := {"name": c.gem.name, "effect": SkillRules.support_effect(c.gem), "tier": int(c.gem.tier)}
	if c.gem.kind == "uncut_support":
		if not effect in SkillRules.ENGRAVE:
			return {"ok": false, "reason": "Pick what to engrave."}
		entry = {"name": "%s Support" % SkillRules.SUPPORTS[effect].name, "effect": effect, "tier": int(c.gem.tier)}
	if not entry.effect in SkillRules.useful_supports(f.skill):
		return {"ok": false, "reason": "%s does nothing for %s." % [entry.name, f.skill.name]}
	f.skill.supports.append(entry)
	_use_one(item_id)
	_news("%s on %s's %s: %s." % [entry.name, _first(f.name), f.skill.name, SkillRules.support_text(entry)], "level",
		{"tab": "Company", "fighter": f.id})
	return {"ok": true}


func _remove_support(fighter_id: String, index: int) -> Dictionary:
	var c := _library_check(fighter_id, "", [])
	if c.has("ok"):
		return c
	var supports: Array = c.fighter.get("skill", {}).get("supports", [])
	if index < 0 or index >= supports.size():
		return {"ok": false}
	supports.remove_at(index)
	return {"ok": true}


# --- Raids on the stronghold -------------------------------------------------------

## Fighters at home who can defend: not out, not wounded.
func defenders() -> Array:
	return state.fighters.values().filter(func(f: Dictionary) -> bool: return is_available(f.id))


## Share of fights the stronghold would hold against the raiders on their way, with who is home now.
## without: fighter ids to leave out (a warband about to leave).
func hold_chance(without: Array = []) -> float:
	var incoming: Dictionary = state.raid.incoming
	if incoming.is_empty():
		return 1.0
	var home := defenders().filter(func(f: Dictionary) -> bool: return not f.id in without)
	var band := RaidRules.defender_members(home, stats_of)
	return RaidRules.hold_chance(band, RaidRules.wall_unit(state), WorldRules.enemy_group(incoming.place))


## Anger cools, boils over into a raid, and a raid on its way arrives. True when something changed.
func _raid_tick(seconds: float) -> bool:
	var raid: Dictionary = state.raid
	var total := RaidRules.total_threat(state)
	if total > 0.0:
		var keep := maxf(0.0, 1.0 - RaidRules.THREAT_DECAY_PER_HOUR / 3600.0 * seconds / total)
		for location_id in raid.threat.keys():
			raid.threat[location_id] = float(raid.threat[location_id]) * keep
			if raid.threat[location_id] < 0.5:
				raid.threat.erase(location_id)
	if not raid.incoming.is_empty():
		if catching_up:
			# Nothing happens to you while the game is closed: raiders on their way wait for you.
			raid.incoming.arrive = float(raid.incoming.arrive) + seconds
			return false
		if state.clock >= float(raid.incoming.arrive):
			_resolve_raid()
			return true
		if _glance_left <= seconds:
			_update_hold()
		return false
	if catching_up or RaidRules.quiet_reason(state) != "" or RaidRules.total_threat(state) < RaidRules.THREAT_LIMIT:
		return false
	_start_raid(RaidRules.angriest(state))
	return true


func _start_raid(source_id: String) -> void:
	var place := RaidRules.raid_place(source_id, RaidRules.strongest_taken(state))
	if place.is_empty():
		state.raid.threat.erase(source_id)
		return
	var minutes := RaidRules.warning_minutes(state)
	var cost := RaidRules.tribute(state, place)
	state.raid.incoming = {"place": place, "source": source_id, "arrive": state.clock + minutes * 60.0, "seen": state.clock,
		"tribute": cost, "hold": 0.0, "warned_fall": false}
	_update_hold()
	var text := "%s are on their way and reach the walls in %s." % [place.name, UiKit.duration(minutes * 60.0)]
	var parts: Array = [["shield", RaidRules.verdict(float(state.raid.incoming.hold))[2]], ["text", place.name], ["time", minutes * 60.0]]
	if float(state.raid.incoming.hold) >= RaidRules.HOLD_ENOUGH:
		_news(text + " The walls and the fighters at home should hold them.", "raid_safe", {"tab": "Stronghold", "building": "walls"}, {}, parts)
	else:
		state.raid.incoming.warned_fall = true
		_news(text + " The walls may fall: keep fighters home, or pay %d gold and they turn back." % cost, "raid",
			{"tab": "Stronghold", "building": "walls"}, {"label": "Pay %d gold" % cost, "type": "tribute", "raid": state.clock}, parts)


## Works out again whether the walls would hold, with who is home now. Says so once if they stop holding.
func _update_hold() -> void:
	var incoming: Dictionary = state.raid.incoming
	if incoming.is_empty():
		return
	var was := float(incoming.get("hold", 1.0))
	incoming.hold = hold_chance()
	if float(incoming.hold) < RaidRules.HOLD_ENOUGH and was >= RaidRules.HOLD_ENOUGH and not incoming.get("warned_fall", false):
		incoming.warned_fall = true
		_news("The walls may not hold against the %s any more. Keep fighters home, or pay %d gold." % [
			str(incoming.place.name).to_lower(), int(incoming.tribute)], "raid", {"tab": "Stronghold", "building": "walls"},
			{"label": "Pay %d gold" % int(incoming.tribute), "type": "tribute", "raid": float(incoming.seen)},
			[["shield", "split"], ["text", incoming.place.name], ["time", float(incoming.arrive) - state.clock]])


func _resolve_raid() -> void:
	var raid: Dictionary = state.raid
	var place: Dictionary = raid.incoming.place
	raid.incoming = {}
	raid.last = state.clock
	raid.threat = {}
	var home := defenders()
	var band := RaidRules.defender_members(home, stats_of)
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng.randi()
	var result := Combat.simulate(band + [RaidRules.wall_unit(state)], WorldRules.enemy_group(place), rng)
	var held := RaidRules.held(result.outcome)
	var loot := {}
	var lost := {}
	if held:
		raid.held = int(raid.held) + 1
		state.renown += int(place.tier)
		for key in place.loot:
			var amount := roundi(float(place.loot[key]) * rng.randf_range(0.75, 1.25))
			if key == "gold":
				state.gold += amount
				state.stats.gold_earned += amount
				loot[key] = amount
			else:
				loot[key] = _store(key, amount)
	else:
		raid.lost = int(raid.lost) + 1
		var gold_taken := floori(maxf(state.gold, 0.0) * RaidRules.LOSS_SHARE)
		if gold_taken > 0:
			state.gold -= gold_taken
			lost.gold = gold_taken
		for key in StrongholdRules.RESOURCES:
			var taken := floori(int(state.resources[key]) * RaidRules.LOSS_SHARE)
			if taken > 0:
				state.resources[key] = int(state.resources[key]) - taken
				lost[key] = taken

	var lines: Array = []
	for summary in result.fighters:
		var f: Dictionary = state.fighters.get(summary.id, {})
		if f.is_empty():
			continue
		var xp := WorldRules.XP_PER_TIER * float(place.tier) * (0.6 if held else 0.3)
		var levels := Progression.add_xp(f, xp, rng)
		if levels > 0:
			_level_news(f)
		var wound := {}
		if summary.down or (summary.lowest < 0.35 and rng.randf() < 0.6):
			wound = Progression.make_wound(summary.down, state.clock, FighterStats.compute(f, state.armory, company_stats()).wound_recovery, rng)
			f.wound = wound
		lines.append({
			"id": f.id, "name": f.name, "dealt": summary.dealt, "taken": summary.taken, "kills": summary.kills,
			"down": summary.down, "xp": roundi(xp), "levels": levels, "level": f.level, "wound": wound.get("name", ""),
			"down_round": int(summary.get("down_round", 0)),
		})

	var notes: Array = result.notes.duplicate()
	notes[0] = "The walls held." if held else "The raiders broke through."
	if result.outcome == "retreat":
		notes[0] = "The raiders gave up before the walls did."
	var walls: Dictionary = result.get("walls", {})
	if not walls.is_empty():
		if walls.down:
			notes.insert(1, "The %s fell in round %d." % [str(walls.name).to_lower(), walls.down_round])
		else:
			notes.insert(1, "The %s stood with %d%% left." % [str(walls.name).to_lower(), roundi(float(walls.life_left) * 100.0)])
	if home.is_empty():
		notes.append("Nobody was home to defend. Only the walls stood in the way.")
	var report := {
		"run": "raid%d" % (int(raid.held) + int(raid.lost)), "kind": "defense", "location": "stronghold",
		"location_name": place.name, "outcome": "victory" if held else "defeat", "notes": notes, "fighters": lines,
		"loot": loot, "lost": lost, "members": [], "at": state.clock, "read": false,
	}
	report.merge(_report_extras(result, place))
	if not walls.is_empty():
		report.walls_left = float(walls.life_left)
		report.wall_track = walls.get("track", [])
		report.rounds = int(result.rounds)
	state.reports.push_front(report)
	if state.reports.size() > MAX_REPORTS:
		state.reports.resize(MAX_REPORTS)

	var wounded := lines.filter(func(l: Dictionary) -> bool: return l.wound != "").size()
	var tail := "." if wounded == 0 else ". %s wounded." % ("1 fighter" if wounded == 1 else "%d fighters" % wounded)
	if held:
		var words := PackedStringArray()
		for key in loot:
			words.append("+%d %s" % [int(loot[key]), key])
		var parts: Array = [["shield", "whole"], ["text", place.name], ["word", "held", "good"]]
		for key in loot:
			parts.append(["res", key, int(loot[key])])
		_news("%s broke on your walls: %s%s" % [place.name, ", ".join(words), tail], "win", {"tab": "War Table", "reports": true}, {}, parts,
			{"about": "defense"})
	else:
		var words := PackedStringArray()
		for key in lost:
			words.append("%d %s" % [int(lost[key]), key])
		var taken := ", ".join(words) if not words.is_empty() else "nothing, the stores were empty"
		var parts: Array = [["shield", "split"], ["text", place.name]]
		for key in lost:
			parts.append(["res", key, -int(lost[key])])
		_news("%s broke in and took %s%s" % [place.name, taken, tail], "loss", {"tab": "War Table", "reports": true}, {}, parts,
			{"about": "defense"})
	run_finished.emit(report)


func _drill_master() -> Dictionary:
	var cost := StrongholdRules.drill_master_cost(state)
	var left := maxf(float(state.drill_until) - state.clock, 0.0)
	if left + 60.0 * StrongholdRules.DRILL_MASTER.minutes > 60.0 * StrongholdRules.DRILL_MASTER.max_minutes:
		return {"ok": false, "reason": "The drill master is booked for the next %s already." % UiKit.duration(left)}
	if state.gold < cost:
		return {"ok": false, "reason": "A drill master costs %d gold." % cost}
	state.gold -= cost
	state.drill_until = state.clock + left + 60.0 * StrongholdRules.DRILL_MASTER.minutes
	_news("A drill master trains the company: fighters at home drill %dx as fast for %s." % [
		roundi(StrongholdRules.DRILL_MASTER.speed), UiKit.duration(float(state.drill_until) - state.clock)], "info",
		{"tab": "Stronghold", "building": "barracks"})
	return {"ok": true, "gold": cost}


func _tribute(raid_id: float = -1.0) -> Dictionary:
	var incoming: Dictionary = state.raid.incoming
	if incoming.is_empty() or (raid_id >= 0.0 and not is_equal_approx(raid_id, float(incoming.seen))):
		return {"ok": false, "reason": "No raiders are on their way."}
	var cost := int(incoming.tribute)
	if state.gold < cost:
		return {"ok": false, "reason": "The raiders want %d gold. You have %d." % [cost, floori(state.gold)]}
	state.gold -= cost
	state.raid.incoming = {}
	state.raid.last = state.clock
	for location_id in state.raid.threat:
		state.raid.threat[location_id] = float(state.raid.threat[location_id]) * 0.5
	_news("%s turned back after you paid %d gold." % [incoming.place.name, cost], "info",
		{"tab": "Stronghold", "building": "walls"}, {}, [["shield", "whole"], ["text", incoming.place.name], ["res", "gold", -cost]])
	return {"ok": true, "gold": cost}


# --- Action handlers: forge, market, trophy hall, expeditions --------------------------

func _salvage(item_id: String, quiet: bool = false) -> Dictionary:
	var forge := StrongholdRules.single(state, "forge")
	var item: Dictionary = state.armory.get(item_id, {})
	if forge.is_empty():
		return {"ok": false, "reason": "Build a forge first."}
	if item.is_empty() or not ItemCraft.can_salvage(item):
		return {"ok": false, "reason": "The forge only breaks down gear and flasks."}
	if worn_by(item_id) != "" or item.get("trophy", false):
		return {"ok": false, "reason": "Take it off first."}
	if int(state.resources.iron) >= StrongholdRules.storage(state):
		return {"ok": false, "reason": "The iron store is full. Spend or sell iron first, or the item would be lost for nothing."}
	var iron := ItemCraft.salvage_iron(item, StrongholdRules.info("forge", forge.level).salvage)
	var kept := _store("iron", iron)
	state.armory.erase(item_id)
	if not quiet:
		_news("Salvaged %s for %d iron." % [item.name, kept], "info", {"tab": "Stronghold", "building": forge.id})
	return {"ok": true, "iron": kept}


## Normal and magic gear nobody wears and nobody gets stronger from. Flasks stay: they are medicine.
func junk() -> Array:
	var out: Array = []
	for item in state.armory.values():
		if not ItemCraft.can_salvage(item) or item.get("rarity", "") in ["Rare", "Unique"] or ItemStats.category(item) == "flask":
			continue
		if worn_by(item.id) != "" or item.get("trophy", false) or not best_upgrade(item).is_empty():
			continue
		out.append(item.id)
	return out


func _salvage_junk() -> Dictionary:
	var items := junk()
	if items.is_empty():
		return {"ok": false, "reason": "Nothing to salvage: every spare item still helps someone."}
	var iron := 0
	for item_id in items:
		iron += int(_salvage(item_id, true).get("iron", 0))
	_news("Salvaged %s nobody needed: +%d iron." % [_plural(items.size(), "item"), iron], "info", {"tab": "Stronghold"})
	return {"ok": true, "iron": iron, "count": items.size()}


func _craft(item_id: String, orb_id: String) -> Dictionary:
	var forge := StrongholdRules.single(state, "forge")
	var item: Dictionary = state.armory.get(item_id, {})
	var orb_item: Dictionary = state.armory.get(orb_id, {})
	if forge.is_empty():
		return {"ok": false, "reason": "Build a forge first."}
	if item.is_empty() or orb_item.is_empty():
		return {"ok": false}
	var orb := ItemCraft.orb_of(orb_item)
	if orb.is_empty():
		return {"ok": false, "reason": "The forge does not know what to do with %s." % orb_item.name}
	if forge.level < int(orb.forge):
		return {"ok": false, "reason": "%s needs the forge at level %d." % [orb_item.name, orb.forge]}
	var owner := worn_by(item_id)
	var problem := ItemCraft.orb_problem(item, orb)
	if problem != "":
		return {"ok": false, "reason": problem}
	var fresh := PoeItemParser.parse(str(item.get("raw", "")))
	if fresh.is_empty():
		return {"ok": false, "reason": "This item cannot be crafted."}
	for key in ITEM_META:
		if item.has(key):
			fresh[key] = item[key]
	var power_before: int = stats_of(owner).power if owner != "" else 0
	var said := ItemCraft.apply(fresh, orb, _rng)
	var power_after := 0
	fresh.version = int(item.get("version", 1)) + 1
	fresh.value = ItemRules.value_of(fresh)
	state.armory[item_id] = fresh
	_use_one(orb_id)
	state.stats.crafted = int(state.stats.get("crafted", 0)) + 1
	# Say what it did for the fighters: the wearer's power, or who it is an upgrade for now.
	var text := "%s on %s: %s." % [orb_item.name, fresh.name, said]
	var link := {"tab": "Company"}
	var action := {}
	if owner != "":
		power_after = stats_of(owner).power
		text += " %s: %s power." % [_first(state.fighters[owner].name), UiKit.percent_change(power_before, power_after)]
		link = {"tab": "Company", "fighter": owner}
	else:
		var upgrade := best_upgrade(fresh)
		if not upgrade.is_empty():
			var who := _first(state.fighters[upgrade.fighter].name)
			fresh.fresh = true
			text += " Now +%d%% power for %s." % [roundi(upgrade.gain * 100.0), who]
			link = {"tab": "Company", "fighter": upgrade.fighter}
			action = {"label": "Equip on %s" % who, "type": "equip", "fighter": upgrade.fighter, "item": item_id, "slot": upgrade.slot}
	_news(text, "built", link, action)
	return {"ok": true, "result": said, "owner": owner, "before": power_before, "after": power_after}


## Takes one from a stack, removing the item when it was the last.
func _use_one(item_id: String) -> void:
	var item: Dictionary = state.armory[item_id]
	var left := int(item.get("stack_size", 1)) - 1
	if left <= 0:
		state.armory.erase(item_id)
	else:
		item.stack_size = left
		item.value = ItemRules.value_of(item)


func _trade(resource: String, lots: int) -> Dictionary:
	var prices := StrongholdRules.market_prices(state, resource) if resource in StrongholdRules.MARKET_BASE else {}
	if prices.is_empty() or lots == 0:
		return {"ok": false, "reason": "Build a market first." if prices.is_empty() else ""}
	var amount := absi(lots) * StrongholdRules.MARKET_LOT
	if lots > 0:
		var cost: int = prices.buy * lots
		if state.gold < cost:
			return {"ok": false, "reason": "%d %s cost %d gold." % [amount, resource, cost]}
		if int(state.resources[resource]) + amount > StrongholdRules.storage(state):
			return {"ok": false, "reason": "The stores have no room for %d more %s." % [amount, resource]}
		state.gold -= cost
		state.resources[resource] = int(state.resources[resource]) + amount
		return {"ok": true}
	if int(state.resources[resource]) < amount:
		return {"ok": false, "reason": "You have only %d %s." % [state.resources[resource], resource]}
	state.resources[resource] = int(state.resources[resource]) - amount
	state.gold += prices.sell * absi(lots)
	state.stats.gold_earned += prices.sell * absi(lots)
	return {"ok": true}


func _trophy(item_id: String, on: bool) -> Dictionary:
	var item: Dictionary = state.armory.get(item_id, {})
	if item.is_empty():
		return {"ok": false}
	if not on:
		item.trophy = false
		return {"ok": true}
	if StrongholdRules.single(state, "trophy_hall").is_empty():
		return {"ok": false, "reason": "Build a trophy hall first."}
	if item.get("rarity", "") != "Unique":
		return {"ok": false, "reason": "Only uniques go on display."}
	if worn_by(item_id) != "":
		return {"ok": false, "reason": "Take it off first."}
	var shown: int = state.armory.values().filter(func(i: Dictionary) -> bool: return i.get("trophy", false)).size()
	if shown >= StrongholdRules.trophy_slots(state):
		return {"ok": false, "reason": "Every place in the trophy hall is taken. Upgrade it or take something down."}
	item.trophy = true
	item.fresh = false
	_news("%s is on display: %s for the whole company." % [item.name, StrongholdRules.bonus_text(StrongholdRules.trophy_bonus(item))],
		"built", {"tab": "Stronghold"})
	return {"ok": true}


## Expeditions open with the war table at level 2.
const EXPEDITION_WAR_TABLE := 2


func _expedition(waystone_id: String, members: Array) -> Dictionary:
	var item: Dictionary = state.armory.get(waystone_id, {})
	if item.is_empty() or not WorldRules.is_waystone(item):
		return {"ok": false, "reason": "Only waystones open expeditions." if not item.is_empty() else ""}
	if StrongholdRules.level(state, "war_table") < EXPEDITION_WAR_TABLE:
		return {"ok": false, "reason": "Expeditions need the war table at level %d." % EXPEDITION_WAR_TABLE}
	var loc := WorldRules.expedition(item)
	var result := _launch(loc.id, loc, members)
	if result.get("ok", false):
		_use_one(waystone_id)
	return result


func _put_to_work(index: int) -> Dictionary:
	var pool: Array = state.tavern.pool
	if index < 0 or index >= pool.size() or pool[index].background != "captive":
		return {"ok": false}
	var captive: Dictionary = pool[index]
	pool.remove_at(index)
	state.workers = int(state.workers) + 1
	var text := "%s works for the stronghold now." % captive.name
	if StrongholdRules.open_slots(state) > 0:
		text += " Give them a place in the stronghold."
	_news(text, "info", {"tab": "Stronghold"})
	return {"ok": true}


func _hire(index: int) -> Dictionary:
	var pool: Array = state.tavern.pool
	if index < 0 or index >= pool.size():
		return {"ok": false}
	if state.fighters.size() >= beds():
		return {"ok": false, "reason": "All %d beds are taken. Upgrade the barracks or dismiss someone." % beds()}
	var recruit: Dictionary = pool[index]
	if state.gold < recruit.fee:
		return {"ok": false, "reason": "Hiring %s costs %d gold." % [_first(recruit.name), recruit.fee]}
	state.gold -= recruit.fee
	pool.remove_at(index)
	recruit.id = "f%d" % state.next_fighter_id
	state.next_fighter_id += 1
	state.fighters[recruit.id] = recruit
	state.stats.hired += 1
	_news("%s joined the company. Give them some gear." % recruit.name, "info", {"tab": "Company", "fighter": recruit.id}, {},
		[["face", recruit.background, recruit.name], ["word", "joined", "good"]])
	return {"ok": true, "fighter": recruit.id}


func _dismiss(fighter_id: String) -> Dictionary:
	if not state.fighters.has(fighter_id):
		return {"ok": false}
	if state.fighters[fighter_id].status == "run":
		return {"ok": false, "reason": "Wait until they are back from the raid."}
	if state.fighters.size() <= 1:
		return {"ok": false, "reason": "They are all the company you have."}
	var gone: String = state.fighters[fighter_id].name
	state.fighters.erase(fighter_id)
	_news("%s left the company. Their gear stays in the armory." % gone, "info", {"tab": "Company"})
	return {"ok": true}


func _set_focus(fighter_id: String, attribute: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or not attribute in ["str", "dex", "int"]:
		return {"ok": false}
	state.fighters[fighter_id].focus = attribute
	return {"ok": true}


func _pick_perk(fighter_id: String, perk: String) -> Dictionary:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	if f.is_empty() or f.perk_choices.is_empty() or not perk in f.perk_choices[0]:
		return {"ok": false}
	f.perks.append(perk)
	f.perk_choices.remove_at(0)
	return {"ok": true}


# --- Action handlers: raids -----------------------------------------------------

func _scout(location_id: String) -> Dictionary:
	if not state.world.has(location_id):
		return {"ok": false}
	var place: Dictionary = state.world[location_id]
	if place.scouted or place.scouting_until > 0.0:
		return {"ok": false}
	var cost := scout_cost(location_id)
	if state.gold < cost:
		return {"ok": false, "reason": "Scouts cost %d gold." % cost}
	state.gold -= cost
	place.scouting_until = state.clock + WorldRules.scout_minutes(location_id) * 60.0
	return {"ok": true}


func _keep_going(run_id: String, on: bool, to: String = "") -> Dictionary:
	var run: Dictionary = state.runs.get(run_id, {})
	if run.is_empty():
		return {"ok": false, "reason": "That warband is already home."}
	var target := to if to != "" else str(run.get("next", run.location))
	if on and not _can_repeat(target):
		return {"ok": false, "reason": "Only map places can be raided again and again."}
	if on and not location_open(target):
		return {"ok": false, "reason": locked_reason(target)}
	run.repeat = on
	if on and not run.has("roster"):
		run.roster = run.members.duplicate(true)
	if to != "":
		if to == run.location:
			run.erase("next")
		else:
			run.next = to
	return {"ok": true}


## Places a warband may keep going to: on the map, more than one fight, not an expedition.
func _can_repeat(location_id: String) -> bool:
	return WorldRules.LOCATIONS.has(location_id) and not WorldRules.LOCATIONS[location_id].get("once", false)


func _send_run(location_id: String, members: Array, repeat: bool = false) -> Dictionary:
	if not WorldRules.LOCATIONS.has(location_id) or members.is_empty():
		return {"ok": false}
	if not location_open(location_id):
		return {"ok": false, "reason": locked_reason(location_id)}
	var loc: Dictionary = WorldRules.LOCATIONS[location_id]
	if cleared(location_id):
		return {"ok": false, "reason": "%s is picked clean. Nothing is left there to fight for." % loc.name}
	if loc.get("once", false) and run_to(location_id):
		return {"ok": false, "reason": "A warband is already on its way to %s." % loc.name}
	var result := _launch(location_id, loc, members)
	if result.get("ok", false) and repeat and _can_repeat(location_id):
		var run: Dictionary = state.runs[result.run]
		run.repeat = true
		run.roster = members.duplicate(true)
	return result


## Sends a warband to a map place or an expedition. The fight is rolled now and shown when they are back.
func _launch(location_id: String, loc: Dictionary, members: Array) -> Dictionary:
	if members.is_empty():
		return {"ok": false}
	if state.runs.size() >= StrongholdRules.warbands(state):
		return {"ok": false, "reason": "The war table runs %d warbands at once. Wait for one, or upgrade the war table." % StrongholdRules.warbands(state)}
	for m in members:
		if not is_available(m.id):
			return {"ok": false, "reason": "%s can't go right now." % _first(fighter(m.id).get("name", "Someone"))}
	var food := WorldRules.provisions_needed(loc, members.size())
	if state.resources.provisions < food:
		return {"ok": false, "reason": "The raid needs %d provisions. You have %d." % [food, state.resources.provisions]}

	var band := warband(members, loc)
	var move := 0.0
	var rarity := 0.0
	for member in band:
		move += member.stats.move_speed
		rarity += member.stats.rarity
	move /= band.size()
	rarity /= band.size()

	var seed_value := _rng.randi()
	var fight_rng := RandomNumberGenerator.new()
	fight_rng.seed = seed_value
	var result := Combat.simulate(band, WorldRules.enemy_group(loc), fight_rng)
	var plunder: float = state.world[location_id].plunder if state.world.has(location_id) else 1.0
	var loot := WorldRules.roll_loot(loc, result.outcome, plunder, rarity, fight_rng)

	state.resources.provisions -= food
	var run_id := "r%d" % state.next_run_id
	state.next_run_id += 1
	var minutes := WorldRules.run_minutes(loc, move)
	state.runs[run_id] = {
		"id": run_id, "location": location_id, "members": members.duplicate(true),
		"start": state.clock, "end": state.clock + minutes * 60.0,
		"result": result, "loot": loot, "provisions": food, "seed": seed_value,
	}
	if loc.get("kind", "") == "expedition":
		state.runs[run_id].place = loc
	for m in members:
		state.fighters[m.id].status = "run"
		state.fighters[m.id].run = run_id
	state.stats.runs_sent += 1
	return {"ok": true, "run": run_id, "minutes": minutes}


func _buy_provisions(amount: int) -> Dictionary:
	var cost := amount * PROVISION_PRICE
	if amount <= 0 or state.gold < cost:
		return {"ok": false, "reason": "%d provisions cost %d gold." % [amount, cost]}
	if int(state.resources.provisions) + amount > StrongholdRules.storage(state):
		return {"ok": false, "reason": "The stores hold %d provisions. Upgrade the keep for more room." % StrongholdRules.storage(state)}
	state.gold -= cost
	state.resources.provisions += amount
	return {"ok": true}


func _finish_run(run_id: String) -> void:
	var run: Dictionary = state.runs[run_id]
	state.runs.erase(run_id)
	var loc := WorldRules.run_place(run)
	var on_map: bool = state.world.has(run.location)
	var place: Dictionary = state.world.get(run.location, {})
	var result: Dictionary = run.result
	var rng := RandomNumberGenerator.new()
	rng.seed = int(run.seed) + 1

	for key in run.loot:
		var amount := int(run.loot[key])
		if key == "gold":
			state.gold += amount
			state.stats.gold_earned += amount
		elif key == "captives":
			for i in amount:
				_add_captive()
		else:
			var kept := _store(key, amount)
			if kept < amount:
				result.notes.append("The stores were full: %d %s left behind." % [amount - kept, key])
	if result.outcome == "victory":
		state.renown += int(loc.tier)
	if on_map:
		if result.outcome == "victory":
			place.plunder = maxf(WorldRules.PLUNDER_FLOOR, place.plunder - WorldRules.PLUNDER_TAKEN)
			place.beaten += 1
			if place.beaten == 1 and run.location in WorldRules.CASTLES:
				_raise_banner(run.location)
			if not loc.get("harmless", false):
				state.raid.threat[run.location] = float(state.raid.threat.get(run.location, 0.0)) + RaidRules.threat_for_win(int(loc.tier))
		place.scouted = true
	# A warband that keeps going: home to the stronghold only when something needs the player.
	var streak: Dictionary = run.get("streak", {"wins": 0, "loot": {}})
	var again_run := {}
	var stopped := ""
	if run.get("repeat", false):
		stopped = _repeat_problem(run, result)
	# The story's first fight: once the drowned are off the shore, a second survivor crawls out of the wreck.
	var survivor := {}
	if on_map and result.outcome == "victory" and run.location == "shore" and int(place.beaten) == 1 \
			and str(state.get("start", "")) == "shore":
		survivor = _survivor()
		result.notes.append("%s crawled out of the wreck%s." % [survivor.name,
			" and joins the company" if survivor.joined else ". No bed is free, so they wait at the tavern"])

	var xp_share: float = {"victory": 1.0, "retreat": 0.5}.get(result.outcome, 0.3)
	var lines: Array = []
	for summary in result.fighters:
		var f: Dictionary = state.fighters.get(summary.id, {})
		if f.is_empty():
			continue
		f.status = "idle"
		f.run = ""
		var xp := WorldRules.XP_PER_TIER * float(loc.tier) * xp_share
		var levels := Progression.add_xp(f, xp, rng)
		if levels > 0:
			_level_news(f)
		var wound := {}
		if summary.down or (summary.lowest < 0.35 and rng.randf() < 0.6):
			var recovery: float = FighterStats.compute(f, state.armory, company_stats()).wound_recovery
			wound = Progression.make_wound(summary.down, state.clock, recovery, rng)
			f.wound = wound
		lines.append({
			"id": f.id, "name": f.name, "dealt": summary.dealt, "taken": summary.taken, "kills": summary.kills,
			"down": summary.down, "xp": roundi(xp), "levels": levels, "level": f.level, "wound": wound.get("name", ""),
		})

	var report := {
		"run": run_id, "location": run.location, "location_name": loc.name, "outcome": result.outcome,
		"notes": result.notes, "fighters": lines, "loot": run.loot, "members": run.members,
		"at": state.clock, "read": false,
	}
	report.merge(_report_extras(result, loc))
	if not survivor.is_empty():
		report.joined = {"name": survivor.name, "background": "castaway", "waits": not survivor.joined}
	# A light wound is routine for a warband that keeps going: the wounded one heals at home and rejoins. Going
	# down in a fight is not.
	var downed := lines.any(func(l: Dictionary) -> bool: return l.down)
	if run.get("repeat", false) and stopped == "":
		var back := _relaunch(run, streak)
		if back.has("run"):
			again_run = back.run
		else:
			stopped = back.reason
	if stopped != "":
		report.notes.append("They came home: %s" % stopped)
		report.stopped = stopped
	# A win on a warband that keeps going, with nothing new: the report files itself and the news line of the
	# streak updates in place without a sound. Anything worth a look (a wound, a captive, a stop) speaks up.
	var routine: bool = not again_run.is_empty() and run.get("auto", false) and not downed \
		and not run.loot.has("captives") and survivor.is_empty()
	if routine:
		report.read = true
	state.reports.push_front(report)
	if state.reports.size() > MAX_REPORTS:
		state.reports.resize(MAX_REPORTS)
	var headline: String = {"victory": "Victory at %s", "retreat": "Your warband pulled back from %s",
		"defeat": "Defeat at %s"}[result.outcome] % loc.name
	if not again_run.is_empty() and int(again_run.streak.wins) > 1:
		headline = "%s: %s in a row" % [loc.name, _plural(int(again_run.streak.wins), "win")]
	var again := {}
	var loot_shown: Dictionary = run.loot
	var moved: bool = not again_run.is_empty() and again_run.location != run.location
	if not again_run.is_empty():
		# The whole streak's loot, and Stop: home after the trip that is under way now.
		if not moved:
			loot_shown = again_run.streak.loot
		again = {"label": "Stop", "type": "keep_going", "run": again_run.id, "on": false}
	elif on_map and not cleared(run.location):
		again = {"label": "Send again", "type": "send_run", "location": run.location, "members": run.members.duplicate(true),
			"repeat": run.get("repeat", false)}
	var loot_words := PackedStringArray()
	for key in loot_shown:
		if key == "captives":
			loot_words.append(_plural(int(loot_shown[key]), "captive"))
		else:
			loot_words.append("+%d %s" % [int(loot_shown[key]), key])
	var wounded := lines.filter(func(l: Dictionary) -> bool: return l.wound != "").size()
	var text := headline + (": " + ", ".join(loot_words) if not loot_words.is_empty() else ", no loot")
	text += "." if wounded == 0 else ". %s wounded." % ("1 fighter" if wounded == 1 else "%d fighters" % wounded)
	if moved:
		text += " They went on to %s." % WorldRules.LOCATIONS[again_run.location].name
	elif not again_run.is_empty():
		text += " They went back for more."
	elif stopped != "":
		text += " They came home: %s" % stopped
	var parts: Array = [["icon", {"victory": "won", "retreat": "warning", "defeat": "lost"}[result.outcome]], ["text", loc.name]]
	if not again_run.is_empty() and int(again_run.streak.wins) > 1:
		parts.append(["word", "x%d" % int(again_run.streak.wins), "good"])
	for key in loot_shown:
		parts.append(["res", "person" if key == "captives" else key, int(loot_shown[key])])
	if wounded > 0:
		parts.append(["icon", "wounded"])
		parts.append(["word", str(wounded), "bad"])
	var extra := {}
	if not again_run.is_empty():
		extra.streak = str(again_run.streak.id)
	if routine:
		extra.quiet = true
	_news(text, {"victory": "win", "retreat": "loss", "defeat": "loss"}[result.outcome],
		{"tab": "War Table", "reports": true}, again, parts, extra)
	if not survivor.is_empty():
		_news("%s crawled out of the wreck. %s" % [survivor.name, "Another pair of hands for the company." if survivor.joined
			else "No bed is free, so they wait at the tavern."], "info",
			{"tab": "Company", "fighter": survivor.id} if survivor.joined else {"tab": "Tavern"}, {},
			[["face", "castaway", _first(survivor.name)], ["word", "joined" if survivor.joined else "waits at the tavern", "good"]])
	run_finished.emit(report)


## Why a warband that keeps going comes home instead, or "" when it goes back: a fight that went wrong, the
## place closed, raiders on their way that the walls may not hold without them.
func _repeat_problem(run: Dictionary, result: Dictionary) -> String:
	if result.outcome != "victory":
		return "the fight went badly." if result.outcome == "defeat" else "they had to pull back."
	var target := str(run.get("next", run.location))
	if not _can_repeat(target) or not location_open(target):
		return "the way there is closed."
	var incoming: Dictionary = state.raid.incoming
	if not incoming.is_empty() and float(incoming.get("hold", 1.0)) < RaidRules.HOLD_ENOUGH:
		return "raiders are on their way, and the walls need them."
	return ""


## Sends a warband that keeps going back out: everyone of its roster who is fit, as long as they still win
## easily without the wounded. {"run": the new run} or {"reason": why they stay home}.
func _relaunch(run: Dictionary, streak: Dictionary) -> Dictionary:
	var roster: Array = run.get("roster", run.members)
	var fit: Array = roster.filter(func(m: Dictionary) -> bool: return is_available(m.id))
	if fit.is_empty():
		return {"reason": "everyone needs to heal."}
	# A warband sent on to another place goes there, and starts a new streak.
	var target := str(run.get("next", run.location))
	var loc: Dictionary = WorldRules.LOCATIONS[target]
	if target != run.location:
		streak = {}
	if fit.size() < roster.size():
		var chance := Combat.win_chance(warband(fit, loc), WorldRules.enemy_group(loc), REPEAT_SAMPLES)
		if chance < REPEAT_SAFE:
			var hurt := roster.filter(func(m: Dictionary) -> bool: return not is_available(m.id))
			return {"reason": "%s %s hurt, and the rest would be too few." % [_first(fighter(hurt[0].id).get("name", "someone")),
				"is" if hurt.size() == 1 else "and others are"]}
	var food := WorldRules.provisions_needed(loc, fit.size())
	if int(state.resources.provisions) < food:
		return {"reason": "out of provisions."}
	var actor := _actor
	var result := _launch(target, loc, fit)
	_actor = actor
	if not result.get("ok", false):
		return {"reason": str(result.get("reason", "the war table is full.")).to_lower()}
	var next: Dictionary = state.runs[result.run]
	next.repeat = true
	next.auto = true
	next.roster = roster.duplicate(true)
	var total: Dictionary = streak.get("loot", {}).duplicate()
	var wins := int(streak.get("wins", 0))
	if target == run.location:
		for key in run.loot:
			total[key] = int(total.get(key, 0)) + int(run.loot[key])
		wins += 1
	next.streak = {"id": str(streak.get("id", run.id if target == run.location else next.id)), "wins": wins, "loot": total}
	# The trip counts as the player's choice, not a new one: the guide and the stats count sends they make.
	state.stats.runs_sent -= 1
	return {"run": next}


## A second castaway from the wreck: joins at once when a bed is free, else waits at the tavern for free.
## {"name", "id", "joined"}.
func _survivor() -> Dictionary:
	var names: Array = []
	for f in state.fighters.values():
		names.append(f.name)
	var recruit := CompanyRules.new_recruit(_rng, "castaway", names)
	if state.fighters.size() < beds():
		recruit.id = "f%d" % state.next_fighter_id
		state.next_fighter_id += 1
		state.fighters[recruit.id] = recruit
		return {"name": recruit.name, "id": recruit.id, "joined": true}
	state.tavern.pool.push_front(recruit)
	return {"name": recruit.name, "id": "", "joined": false}


## A taken castle leaves its banner. It counts in the trophy hall and opens the next region.
func _raise_banner(location_id: String) -> void:
	state.banners.append(location_id)
	var text := "The banner of %s is yours." % WorldRules.LOCATIONS[location_id].name
	text += " It hangs in the trophy hall." if not StrongholdRules.single(state, "trophy_hall").is_empty() \
		else " Build a trophy hall to hang it: every banner makes the company stronger."
	for region in WorldRules.REGION_ORDER:
		if WorldRules.REGIONS[region].requires == location_id:
			text += " The road to %s is open" % WorldRules.REGIONS[region].name
			text += "." if region_open(region) else " once the war table reaches level %d." % WorldRules.REGIONS[region].war_table
	_news(text, "keep", {"tab": "War Table"})


## New faces at the tavern. Captives and castaways stay until hired. opening: the tavern was just rebuilt, so
## the first face is a cheap local everybody can afford.
func _refresh_tavern(opening: bool = false) -> void:
	var keep: Array = state.tavern.pool.filter(func(r: Dictionary) -> bool: return r.background in ["captive", "castaway"])
	var names: Array = []
	for f in state.fighters.values():
		names.append(f.name)
	for r in keep:
		names.append(r.name)
	var pool: Array = keep.duplicate()
	while pool.size() < StrongholdRules.tavern_faces(state) + keep.size():
		var cheap: String = ["farmhand", "poacher", "deserter"][_rng.randi() % 3] if opening and pool.size() == keep.size() else ""
		var recruit := CompanyRules.new_recruit(_rng, cheap, names)
		if _rng.randf() < StrongholdRules.veteran_chance(state):
			_make_veteran(recruit)
		names.append(recruit.name)
		pool.append(recruit)
	state.tavern.pool = pool
	state.tavern.next_refresh = state.clock + StrongholdRules.tavern_refresh_minutes(state) * 60.0


## A veteran starts a few levels up (perks still to pick) and asks for more pay.
func _make_veteran(recruit: Dictionary) -> void:
	var target := _rng.randi_range(3, 4)
	while int(recruit.level) < target:
		Progression.add_xp(recruit, Progression.xp_to_next(int(recruit.level)), _rng)
	recruit.wage = roundi(recruit.wage * 1.5)
	recruit.fee = roundi(recruit.fee * 2.0)


func _add_captive() -> void:
	var names: Array = []
	for f in state.fighters.values():
		names.append(f.name)
	var captive := CompanyRules.new_recruit(_rng, "captive", names)
	state.tavern.pool.push_front(captive)
	_news("%s was brought back as a captive and waits at the tavern. Cheap to hire." % captive.name, "info", {"tab": "Tavern"}, {},
		[["icon", "tavern"], ["face", "captive", captive.name]])


## What a report shows as pictures: the enemies (icons as [x, y], the first `killed` of them beaten), damage
## taken by type, and the advice as numbers. Old reports lack these keys; the report card falls back to words.
static func _report_extras(result: Dictionary, place: Dictionary) -> Dictionary:
	var icons: Array = []
	for pair in place.get("enemies", []):
		var enemy: Dictionary = WorldRules.ENEMIES.get(pair[0], {})
		for n in int(pair[1]):
			if icons.size() < 12 and not enemy.is_empty():
				icons.append([enemy.icon.x, enemy.icon.y])
	var total := int(result.get("enemies_total", icons.size()))
	return {"taken_by_type": result.get("taken_by_type", {}).duplicate(), "advice": result.get("advice", []).duplicate(true),
		"enemies": icons, "killed": clampi(total - int(result.get("enemies_left", 0)), 0, icons.size())}


## An item's icon as a news part: gems by color, everything else by its cell.
static func _item_part(item: Dictionary) -> Array:
	if not SkillRules.gem_info(item).is_empty():
		return ["gem", SkillRules.gem_color(item), int(SkillRules.gem_info(item).level)]
	var cell := Tiles.item_icon(item)
	return ["cell", cell.x, cell.y]


func _level_news(f: Dictionary) -> void:
	_news("%s reached level %d. Pick a perk." % [_first(f.name), f.level], "level", {"tab": "Company", "fighter": f.id}, {},
		[["icon", "level_up"], ["face", f.background, _first(f.name)], ["word", "level %d" % f.level, "good"]])


## Adds an entry to the news. link: where clicking it goes. action: an apply() action with a "label", or {}.
## parts: the same news as icons and numbers for the news bar (NewsBar.parts_row), saved as plain values:
## ["icon", name] (Tiles.named), ["cell", x, y], ["gem", color, level], ["text", words], ["res", key, amount],
## ["delta", before, after], ["shield", state], ["time", seconds], ["face", background, name], ["word", words, tone].
## The sentence stays as the tooltip and in All news.
## extra: "quiet" (no sound: routine news), "streak" (a warband that keeps going: its newest line replaces the
## one before, so the news shows one line per streak).
func _news(text: String, kind: String, link: Dictionary = {}, action: Dictionary = {}, parts: Array = [],
		extra: Dictionary = {}) -> void:
	var entry := {
		"id": state.next_news_id, "text": text, "kind": kind, "at": state.clock,
		"link": link, "action": action,
	}
	entry.merge(extra)
	if extra.has("streak"):
		state.news = state.news.filter(func(n: Dictionary) -> bool: return n.get("streak", "") != extra.streak)
	if _actor != "":
		entry.by = _actor
	if not parts.is_empty():
		entry.parts = parts
	state.next_news_id += 1
	state.news.push_front(entry)
	if state.news.size() > MAX_NEWS:
		state.news.resize(MAX_NEWS)
	news_added.emit(entry)


# --- State, save and load ---------------------------------------------------

## The plain starting state the tests build on: three fighters and every core building standing.
## A real new game starts from the story instead: see new_game().
func new_state(company: Array = STARTING_COMPANY) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var fresh := {
		"version": SAVE_VERSION,
		"name": "Our Stronghold",
		"start": "classic",
		"clock": 0.0,
		"gold": STARTING_GOLD,
		"resources": STARTING_RESOURCES.duplicate(),
		"renown": 0,
		"unpaid": 0.0,
		"hungry": false,
		"fighters": {},
		"armory": {},
		"tavern": {"pool": [], "next_refresh": 0.0},
		"runs": {},
		"reports": [],
		"world": _new_world(),
		"buildings": StrongholdRules.new_buildings(),
		"workers": StrongholdRules.STARTING_WORKERS,
		"carry": {},
		"next_item_id": 1,
		"next_fighter_id": 1,
		"next_run_id": 1,
		"next_news_id": 1,
		"seen": {},
		"recent": [],
		"news": [],
		"sold": [],
		"banners": [],
		"currency_seen": {},
		"drill_until": 0.0,
		"plan": {},
		"revealed": [],
		"map_tier": 1,
		"raid": RaidRules.new_state(),
		"stats": new_stats(),
		"created_at": now,
		"last_tick": now,
	}
	var names: Array = []
	for background in company:
		var recruit := CompanyRules.new_recruit(_rng, background, names)
		names.append(recruit.name)
		recruit.id = "f%d" % fresh.next_fighter_id
		fresh.next_fighter_id += 1
		fresh.fighters[recruit.id] = recruit
	return fresh


## A new game as the story starts it: one castaway on the shore below a burned fort, the tavern and barracks in
## ruins, a little food and no timber. The guide (GuideRules) walks from there.
func new_game(stronghold_name: String = "") -> Dictionary:
	var fresh := new_state(OPENING.company)
	fresh.start = "shore"
	if stronghold_name.strip_edges() != "":
		fresh.name = stronghold_name.strip_edges()
	fresh.gold = float(OPENING.gold)
	fresh.resources = OPENING.resources.duplicate()
	fresh.buildings = StrongholdRules.new_buildings(StrongholdRules.RUINS)
	var first: Dictionary = fresh.fighters.values()[0]
	fresh.news = [{"id": fresh.next_news_id, "text": "You and %s washed up below a burned fort. The drowned walk the beach." % first.name,
		"kind": "info", "at": 0.0, "link": {"tab": "Company", "fighter": first.id}, "action": {},
		"parts": [["face", first.background, first.name.split(" ")[0]], ["text", "washed up"]]}]
	fresh.next_news_id += 1
	return fresh


## Starts over from the shore with a new name. The old save is kept as a copy, never deleted.
func start_new_game(stronghold_name: String = "") -> void:
	if net_role == "client":
		return
	if FileAccess.file_exists(SAVE_PATH) and not _test_run:
		_keep_aside(SAVE_PATH, "before-new")
	# News numbers go on from the old stronghold, so what this PC has seen still lines up.
	var news_from := int(state.get("next_news_id", 1))
	hold_saves = false
	state = new_game(stronghold_name)
	for entry in state.news:
		entry.id = int(entry.id) + news_from - 1
	state.next_news_id = int(state.next_news_id) + news_from - 1
	away_report = {}
	_glance_last = ""
	time_scale = 1.0
	save_game()
	changed.emit()


## Counters. The first-steps guide reads equips, runs_sent, reports_read and hired.
static func new_stats() -> Dictionary:
	return {"items_sent": 0, "gold_earned": 0.0, "by_player": {}, "equips": 0, "runs_sent": 0, "reports_read": 0, "hired": 0,
		"built": 0, "crafted": 0, "plots_built": 0, "club": 0}


func _new_world() -> Dictionary:
	var world := {}
	for location_id in WorldRules.LOCATIONS:
		world[location_id] = {"plunder": 1.0, "scouted": false, "scouting_until": 0.0, "beaten": 0}
	return world


func reset() -> void:
	start_new_game()


## Writes a temp file first and then swaps it in, so a crash mid-save never leaves a broken save.
## Once an hour the old save is kept as stronghold.bak.json before it is replaced.
func save_game(path: String = SAVE_PATH) -> void:
	_save_timer = 0.0
	if (_test_run and path == SAVE_PATH) or net_role == "client" or (hold_saves and path == SAVE_PATH):
		return
	state.last_tick = Time.get_unix_time_from_system()
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(state, "\t"))
	file.close()
	var final_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		if path == SAVE_PATH and _backup_due():
			DirAccess.copy_absolute(final_path, ProjectSettings.globalize_path(BACKUP_PATH))
		DirAccess.remove_absolute(final_path)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), final_path)


## Loads the save, falling back to the temp file if a crash hit between the two steps of a save.
## A save that cannot be read is copied aside first, so starting fresh never deletes it.
func load_game(path: String = SAVE_PATH) -> bool:
	var source := path
	if not FileAccess.file_exists(source):
		if not FileAccess.file_exists(path + ".tmp"):
			return false
		source = path + ".tmp"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not data is Dictionary:
		_keep_aside(source, "broken")
		notice.emit.call_deferred("The save could not be read. It was kept as a copy, and a new company starts.")
		return false
	var version := int(data.get("version", 0))
	if version > SAVE_VERSION:
		_keep_aside(source, "newer")
		notice.emit.call_deferred("This save is from a newer version of the game. It was kept as a copy.")
		return false
	if version < 2:
		_keep_aside(source, "old")
		return false
	state = _normalize(data)
	if version < 3:
		notice.emit.call_deferred("Updated your save: fighters and armory kept, raids and the tavern are new.")
	var away := Time.get_unix_time_from_system() - float(state.last_tick)
	var gold_before: float = state.gold
	var stores_before: Dictionary = state.resources.duplicate()
	var first_news := int(state.next_news_id)
	catch_up(away)
	away_report = {}
	if away > 120.0:
		var stores := {}
		for key in StrongholdRules.RESOURCES:
			stores[key] = int(state.resources.get(key, 0)) - int(stores_before.get(key, 0))
		away_report = {"seconds": away, "capped": away > OFFLINE_CAP_SECONDS, "gold": state.gold - gold_before,
			"stores": stores, "first_news": first_news}
	return true


func _backup_due() -> bool:
	if not FileAccess.file_exists(BACKUP_PATH):
		return true
	return Time.get_unix_time_from_system() - FileAccess.get_modified_time(BACKUP_PATH) > BACKUP_SECONDS


func _keep_aside(path: String, reason: String) -> void:
	var copy := path.get_basename() + ".%s-%d.json" % [reason, int(Time.get_unix_time_from_system())]
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(copy))
	push_warning("Kept the old save as %s" % copy)


## Fills in anything missing from older saves, and puts integers back (JSON makes every number a float).
## Items are re-read so improvements to the item reader apply to items already in the armory.
func _normalize(data: Dictionary) -> Dictionary:
	var fresh := new_state()
	var old_version := int(data.get("version", 0))
	for key in fresh:
		if not data.has(key):
			data[key] = fresh[key]
	data.version = SAVE_VERSION
	data.gold = float(data.gold)
	data.clock = float(data.clock)
	data.unpaid = float(data.unpaid)
	data.renown = int(data.renown)
	for key in ["next_item_id", "next_fighter_id", "next_run_id", "next_news_id"]:
		data[key] = int(data[key])
	var counters := new_stats()
	for key in counters:
		if not data.stats.has(key):
			data.stats[key] = counters[key]
		elif key != "by_player" and key != "gold_earned":
			data.stats[key] = int(data.stats[key])
	if old_version < 4:
		# Saves from before the first-steps guide: count what the player has clearly done already.
		var any_gear := false
		for f in data.fighters.values():
			for slot in f.equipment:
				if str(f.equipment[slot]) != "":
					any_gear = true
		data.stats.equips = 1 if any_gear else 0
		data.stats.runs_sent = 1 if not data.reports.is_empty() or not data.runs.is_empty() else 0
		data.stats.reports_read = 1 if data.reports.any(func(r: Dictionary) -> bool: return r.get("read", false)) else 0
		data.stats.hired = 1 if int(data.next_fighter_id) > STARTING_COMPANY.size() + 1 else 0
	for entry in data.news:
		entry.id = int(entry.id)
		entry.at = float(entry.at)
	for entry in data.sold:
		entry.gold = int(entry.gold)
		entry.item = _reread(entry.item)
	if old_version < 6:
		for castle in WorldRules.CASTLES:
			if data.world.has(castle) and int(data.world[castle].beaten) > 0 and not castle in data.banners:
				data.banners.append(castle)
	for key in STARTING_RESOURCES:
		data.resources[key] = int(data.resources.get(key, STARTING_RESOURCES[key]))
	data.erase("items")
	if old_version < 5:
		# Before phase 3 the buildings were the old prototype economy. Start the new stronghold fresh.
		data.buildings = StrongholdRules.new_buildings()
		data.workers = StrongholdRules.STARTING_WORKERS
	data.workers = int(data.workers)
	if old_version < 7 and not data.buildings.has("walls"):
		# Walls became a building in phase 5. Old saves keep the walls their keep already showed.
		var walls: Dictionary = StrongholdRules.new_buildings().walls
		walls.level = clampi(int(data.buildings.get("keep", {}).get("level", 1)), 1, StrongholdRules.max_level("walls"))
		data.buildings["walls"] = walls
	data.drill_until = float(data.drill_until)
	if old_version < 11 and RevealRules.gradual(data):
		# A game from the shore saved before the screens grew with it: what it has reached shows, without news.
		data.revealed = RevealRules.KEYS.filter(func(key: String) -> bool: return RevealRules.due(data, key))
		data.map_tier = RevealRules.map_tier(data)
	data.map_tier = int(data.map_tier)
	for currency in data.currency_seen:
		data.currency_seen[currency] = int(data.currency_seen[currency])
	var raid: Dictionary = data.raid
	for key in RaidRules.new_state():
		if not raid.has(key):
			raid[key] = RaidRules.new_state()[key]
	raid.last = float(raid.last)
	raid.held = int(raid.held)
	raid.lost = int(raid.lost)
	for location_id in raid.threat.keys():
		if not WorldRules.LOCATIONS.has(location_id):
			raid.threat.erase(location_id)
			continue
		raid.threat[location_id] = float(raid.threat[location_id])
	if not raid.incoming.is_empty() and not WorldRules.LOCATIONS.has(str(raid.incoming.get("source", ""))):
		raid.incoming = {}
	if not raid.incoming.is_empty():
		raid.incoming.tribute = int(raid.incoming.get("tribute", RaidRules.TRIBUTE_FLOOR_PER_TIER * (int(raid.incoming.place.tier) + 1)))
		raid.incoming.hold = float(raid.incoming.get("hold", 0.0))
		raid.incoming.arrive = float(raid.incoming.arrive)
		raid.incoming.seen = float(raid.incoming.seen)
		raid.incoming.place.tier = int(raid.incoming.place.tier)
	for building_id in data.buildings:
		var b: Dictionary = data.buildings[building_id]
		b.level = int(b.level)
		b.plot = int(b.plot)
		b.workers = int(b.workers)
		if not b.build.is_empty():
			b.build.to = int(b.build.to)
			b.build.start = float(b.build.start)
			b.build.end = float(b.build.end)
	for key in data.carry:
		data.carry[key] = float(data.carry[key])
	data.stats.items_sent = int(data.stats.items_sent)
	for player in data.stats.by_player:
		data.stats.by_player[player] = int(data.stats.by_player[player])
	for location_id in WorldRules.LOCATIONS:
		if not data.world.has(location_id):
			data.world[location_id] = fresh.world[location_id]
		var place: Dictionary = data.world[location_id]
		place.beaten = int(place.beaten)
		place.plunder = float(place.plunder)
		place.scouting_until = float(place.scouting_until)
	data.tavern.next_refresh = float(data.tavern.next_refresh)
	for recruit in data.tavern.pool:
		_normalize_fighter(recruit)

	var armory := {}
	for item_id in data.armory:
		armory[item_id] = _reread(data.armory[item_id])
	data.armory = armory
	for fighter_id in data.fighters:
		var f: Dictionary = data.fighters[fighter_id]
		_normalize_fighter(f)
		for slot in CompanyRules.SLOTS:
			var worn := str(f.equipment.get(slot, ""))
			f.equipment[slot] = worn if armory.has(worn) else ""
		if f.status == "run" and not data.runs.has(f.run):
			f.status = "idle"
			f.run = ""
	for run in data.runs.values():
		run.start = float(run.start)
		run.end = float(run.end)
		run.seed = int(run.seed)
	return data


func _normalize_fighter(f: Dictionary) -> void:
	var bg: Dictionary = CompanyRules.BACKGROUNDS.get(f.get("background", "farmhand"), CompanyRules.BACKGROUNDS.farmhand)
	for key in ["level", "base_life", "wage", "fee"]:
		f[key] = int(f.get(key, 0))
	f.xp = float(f.get("xp", 0))
	for key in f.attributes:
		f.attributes[key] = int(f.attributes[key])
	if not f.has("focus"):
		f.focus = CompanyRules.main_attribute(bg)
	if not f.has("perks"):
		f.perks = []
	if not f.has("perk_choices"):
		f.perk_choices = []
	if not f.has("run"):
		f.run = ""
	if not f.has("status"):
		f.status = "idle"
	if not f.get("wound", {}).is_empty():
		f.wound.until = float(f.wound.until)
	else:
		f.wound = {}
	var skill: Dictionary = f.get("skill", {})
	if not skill.is_empty():
		skill.level = int(skill.get("level", 1))
		if not skill.has("supports"):
			skill.supports = []
		for support in skill.supports:
			support.tier = int(support.get("tier", 1))
	f.skill = skill


func _reread(saved: Dictionary) -> Dictionary:
	var item := PoeItemParser.parse(str(saved.get("raw", "")))
	var from_text := not item.is_empty()
	if not from_text:
		item = saved
	for key in ITEM_META:
		if saved.has(key):
			item[key] = saved[key]
	item.id = str(item.id)
	item.version = int(item.get("version", 1))
	if item.has("stack_size"):
		item.stack_size = int(item.stack_size)
	if from_text:
		ItemCraft.rebuild(item)
	item.value = ItemRules.value_of(item)
	return item


## Same item, same fingerprint. Price notes are left out so re-pricing an item does not change it.
func _fingerprint(item: Dictionary) -> String:
	var lines := PackedStringArray()
	for line in str(item.get("raw", item.get("name", ""))).split("\n"):
		if not line.begins_with("Note:"):
			lines.append(line.strip_edges())
	return "\n".join(lines).md5_text()


## This PC's player name from Settings, else the PC's user name. Settings is found through the tree, because
## tests load this script before the autoloads exist.
func own_name() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	var chosen := str(settings.get("player_name")) if settings != null else ""
	return chosen if chosen != "" else _default_player_name()


func _default_player_name() -> String:
	for key in ["USERNAME", "USER"]:
		var value := OS.get_environment(key)
		if not value.is_empty():
			return value.capitalize()
	return "Exile"


func _first(full: String) -> String:
	return full.split(" ")[0]


static func _plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]
