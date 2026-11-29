extends Node
## The shared game state: the company, the armory, raids, the tavern, resources. Available as "Stronghold".
## Every change goes through apply(). For LAN co-op the host will own this state and the
## other PC will send its actions over the network instead of applying them itself.
##
## Time: state.clock counts game seconds. It runs with real time (times time_scale for testing),
## and catches up for the time the game was closed, so raids finish and wounds heal while you play PoE2.

signal changed
signal item_arrived(event: Dictionary)
signal run_finished(report: Dictionary)
signal notice(text: String)

const SAVE_PATH := "user://stronghold.json"
const SAVE_VERSION := 3
const AUTOSAVE_SECONDS := 20.0
const MAX_RECENT := 30
const MAX_REPORTS := 20
## The same copied text within this many seconds counts as a double press.
const DOUBLE_PRESS_SECONDS := 15.0
const STARTING_GOLD := 100.0
const STARTING_RESOURCES := {"provisions": 60, "timber": 0, "stone": 0, "iron": 0}
const STARTING_COMPANY := ["farmhand", "poacher", "witch"]
const BEDS := 6
const TAVERN_SIZE := 4
const TAVERN_REFRESH_MINUTES := 60.0
const PROVISION_PRICE := 2
## Unpaid wages lower morale; after this many hours of unpaid wages someone deserts.
const DESERT_AFTER_UNPAID_HOURS := 8.0
const LOW_MORALE := {"inc_damage": -15, "inc_attack_speed": -5, "inc_cast_speed": -5}
const OFFLINE_CAP_SECONDS := 8 * 3600
const CATCH_UP_STEP := 30.0
## Keys we keep on an armory item when it gets re-read with a newer item reader.
const ITEM_META := ["id", "by", "arrived_at", "version", "fresh", "upgrade_for"]

var state: Dictionary = {}
var local_player := "Exile"
## Speeds up game time for testing (F8 in the game). Not saved.
var time_scale := 1.0

var _save_timer := 0.0
var _last_texts := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	local_player = _default_player_name()
	if not load_game():
		state = new_state()


func _process(delta: float) -> void:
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


func upgrade(building: String) -> Dictionary:
	return apply({"type": "upgrade", "building": building})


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
func send_run(location: String, members: Array) -> Dictionary:
	return apply({"type": "send_run", "location": location, "members": members})


func buy_provisions(amount: int) -> Dictionary:
	return apply({"type": "buy_provisions", "amount": amount})


func mark_reports_read() -> void:
	var any := false
	for report in state.reports:
		if not report.read:
			report.read = true
			any = true
	if any:
		changed.emit()


## The only place where the game state changes. Returns what happened, or {"ok": false}.
func apply(action: Dictionary) -> Dictionary:
	var stage_before := StrongholdRules.stage_index(state)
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
		"upgrade":
			result = _upgrade(action.building)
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
			result = _send_run(action.location, action.members)
		"buy_provisions":
			result = _buy_provisions(int(action.amount))
		_:
			result = {"ok": false}
	if result.get("ok", false):
		var stage_after := StrongholdRules.stage_index(state)
		if stage_after > stage_before:
			notice.emit("Your camp grew into a %s!" % StrongholdRules.STAGES[stage_after].name)
		changed.emit()
	elif result.has("reason") and result.reason != "double press":
		notice.emit(result.reason)
	return result


# --- Time -------------------------------------------------------------------

## Moves game time forward: income, wages, drilling, healing, raids, scouting, tavern, plunder recovery.
func advance(seconds: float) -> void:
	if seconds <= 0.0:
		return
	state.clock += seconds
	var dirty := false

	var income := StrongholdRules.gold_per_minute(state) / 60.0 * seconds
	state.gold += income
	state.stats.gold_earned += income
	_pay_wages(wages_per_hour() / 3600.0 * seconds)

	for f in state.fighters.values():
		if f.status == "idle" and not Progression.is_wounded(f):
			var levels := Progression.add_xp(f, Progression.DRILL_XP_PER_HOUR / 3600.0 * seconds, _rng)
			if levels > 0:
				notice.emit("%s reached level %d. Pick a perk." % [_first(f.name), f.level])
				dirty = true
		if Progression.is_wounded(f) and state.clock >= float(f.wound.until):
			notice.emit("%s has recovered from %s." % [_first(f.name), f.wound.name.to_lower()])
			f.wound = {}
			dirty = true

	for run_id in state.runs.keys():
		if state.clock >= float(state.runs[run_id].end):
			_finish_run(run_id)
			dirty = true

	for location_id in state.world:
		var place: Dictionary = state.world[location_id]
		place.plunder = minf(1.0, place.plunder + WorldRules.PLUNDER_RECOVERY_PER_HOUR / 3600.0 * seconds)
		if place.scouting_until > 0.0 and state.clock >= place.scouting_until:
			place.scouting_until = 0.0
			place.scouted = true
			notice.emit("Scouts are back from %s." % WorldRules.LOCATIONS[location_id].name)
			dirty = true

	if state.clock >= state.tavern.next_refresh:
		_refresh_tavern()
		dirty = true

	if dirty:
		changed.emit()


## Catches up after the game was closed, in small steps so events happen in order.
func catch_up(seconds: float) -> void:
	var left := clampf(seconds, 0.0, OFFLINE_CAP_SECONDS)
	while left > 0.0:
		var step := minf(CATCH_UP_STEP, left)
		advance(step)
		left -= step


func wages_per_hour() -> float:
	var total := 0.0
	for f in state.fighters.values():
		total += f.wage
	return total


func low_morale() -> bool:
	return state.unpaid > 0.5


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
	notice.emit("%s deserted over unpaid wages. Their gear stays in the armory." % gone.name)
	state.fighters.erase(gone.id)
	state.unpaid *= 0.5
	changed.emit()


# --- Queries ------------------------------------------------------------------

func fighter(fighter_id: String) -> Dictionary:
	return state.fighters.get(fighter_id, {})


func stats_of(fighter_id: String) -> Dictionary:
	return FighterStats.compute(state.fighters[fighter_id], state.armory, morale_stats())


func is_available(fighter_id: String) -> bool:
	var f: Dictionary = state.fighters.get(fighter_id, {})
	return not f.is_empty() and f.status == "idle" and not Progression.is_wounded(f)


func location_open(location_id: String) -> bool:
	var needs: String = WorldRules.LOCATIONS[location_id].get("requires", "")
	return needs == "" or state.world[needs].beaten > 0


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
	for fighter_id in state.fighters:
		var fit := FighterStats.best_fit(state.fighters[fighter_id], state.armory, item)
		if fit.problem != "" or fit.get("worn", false) or fit.power_before <= 0:
			continue
		var gain: float = float(fit.power_after - fit.power_before) / fit.power_before
		if gain > 0.02 and (best.is_empty() or gain > best.gain):
			best = {"fighter": fighter_id, "slot": fit.slot, "gain": gain}
	return best


## A warband ready for Combat.simulate. members: [{"id", "row"}]
func warband(members: Array) -> Array:
	var out: Array = []
	for m in members:
		var f: Dictionary = state.fighters.get(m.id, {})
		if not f.is_empty():
			out.append({"id": f.id, "name": f.name, "row": m.row, "stats": stats_of(f.id)})
	return out


# --- Action handlers: armory and company --------------------------------------

func _add_item(item: Dictionary, by: String) -> Dictionary:
	var fingerprint := _fingerprint(item)
	var now := Time.get_unix_time_from_system()
	if state.seen.has(fingerprint):
		return {"ok": false, "reason": "%s is already in the armory." % item.get("name", "That item")}
	if now - _last_texts.get(fingerprint, -INF) < DOUBLE_PRESS_SECONDS:
		return {"ok": false, "reason": "double press"}
	_last_texts[fingerprint] = now
	if item.get("rarity", "") in ["Magic", "Rare", "Unique"]:
		state.seen[fingerprint] = true

	var stored := item.duplicate(true)
	stored.erase("building")
	stored.id = str(state.next_item_id)
	state.next_item_id += 1
	stored.by = by
	stored.arrived_at = now
	stored.version = 1
	stored.fresh = true
	stored.value = ItemRules.value_of(stored)
	state.armory[stored.id] = stored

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
	item_arrived.emit(event)
	return {"ok": true, "event": event}


func _equip(fighter_id: String, item_id: String, slot: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or not state.armory.has(item_id):
		return {"ok": false}
	var f: Dictionary = state.fighters[fighter_id]
	var item: Dictionary = state.armory[item_id]
	if f.status == "run":
		return {"ok": false, "reason": "%s is out on a raid." % _first(f.name)}
	var owner := worn_by(item_id)
	if owner != "" and state.fighters[owner].status == "run":
		return {"ok": false, "reason": "%s is on a raid with it." % _first(state.fighters[owner].name)}
	if slot == "":
		var fit := FighterStats.best_fit(f, state.armory, item)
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
	return {"ok": true, "slot": slot}


func _unequip(fighter_id: String, slot: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or state.fighters[fighter_id].equipment.get(slot, "") == "":
		return {"ok": false}
	if state.fighters[fighter_id].status == "run":
		return {"ok": false, "reason": "%s is out on a raid." % _first(state.fighters[fighter_id].name)}
	state.fighters[fighter_id].equipment[slot] = ""
	return {"ok": true}


func _sell(item_id: String) -> Dictionary:
	if not state.armory.has(item_id):
		return {"ok": false}
	if worn_by(item_id) != "":
		return {"ok": false, "reason": "Take it off first."}
	var item: Dictionary = state.armory[item_id]
	var price := StrongholdRules.sell_price(item)
	state.armory.erase(item_id)
	state.gold += price
	state.stats.gold_earned += price
	return {"ok": true, "gold": price}


func _upgrade(building: String) -> Dictionary:
	if not state.buildings.has(building) or not StrongholdRules.can_upgrade(state, building):
		return {"ok": false}
	var cost := StrongholdRules.upgrade_cost(state, building)
	state.gold -= cost
	state.buildings[building].level += 1
	return {"ok": true, "cost": cost, "level": state.buildings[building].level}


func _hire(index: int) -> Dictionary:
	var pool: Array = state.tavern.pool
	if index < 0 or index >= pool.size():
		return {"ok": false}
	if state.fighters.size() >= BEDS:
		return {"ok": false, "reason": "All %d beds are taken. Dismiss someone or build more barracks." % BEDS}
	var recruit: Dictionary = pool[index]
	if state.gold < recruit.fee:
		return {"ok": false, "reason": "Hiring %s costs %d gold." % [_first(recruit.name), recruit.fee]}
	state.gold -= recruit.fee
	pool.remove_at(index)
	recruit.id = "f%d" % state.next_fighter_id
	state.next_fighter_id += 1
	state.fighters[recruit.id] = recruit
	return {"ok": true, "fighter": recruit.id}


func _dismiss(fighter_id: String) -> Dictionary:
	if not state.fighters.has(fighter_id):
		return {"ok": false}
	if state.fighters[fighter_id].status == "run":
		return {"ok": false, "reason": "Wait until they are back from the raid."}
	state.fighters.erase(fighter_id)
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
	var cost := WorldRules.scout_cost(location_id)
	if state.gold < cost:
		return {"ok": false, "reason": "Scouts cost %d gold." % cost}
	state.gold -= cost
	place.scouting_until = state.clock + WorldRules.scout_minutes(location_id) * 60.0
	return {"ok": true}


func _send_run(location_id: String, members: Array) -> Dictionary:
	if not WorldRules.LOCATIONS.has(location_id) or members.is_empty():
		return {"ok": false}
	if not location_open(location_id):
		var needs: String = WorldRules.LOCATIONS[location_id].requires
		return {"ok": false, "reason": "Take %s first." % WorldRules.LOCATIONS[needs].name}
	for m in members:
		if not is_available(m.id):
			return {"ok": false, "reason": "%s can't go right now." % _first(fighter(m.id).get("name", "Someone"))}
	var food := WorldRules.provisions_needed(location_id, members.size())
	if state.resources.provisions < food:
		return {"ok": false, "reason": "The raid needs %d provisions. You have %d." % [food, state.resources.provisions]}

	var band := warband(members)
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
	var result := Combat.simulate(band, WorldRules.enemy_group(location_id), fight_rng)
	var loot := WorldRules.roll_loot(location_id, result.outcome, state.world[location_id].plunder, rarity, fight_rng)

	state.resources.provisions -= food
	var run_id := "r%d" % state.next_run_id
	state.next_run_id += 1
	var minutes := WorldRules.run_minutes(location_id, move)
	state.runs[run_id] = {
		"id": run_id, "location": location_id, "members": members.duplicate(true),
		"start": state.clock, "end": state.clock + minutes * 60.0,
		"result": result, "loot": loot, "provisions": food, "seed": seed_value,
	}
	for m in members:
		state.fighters[m.id].status = "run"
		state.fighters[m.id].run = run_id
	return {"ok": true, "run": run_id, "minutes": minutes}


func _buy_provisions(amount: int) -> Dictionary:
	var cost := amount * PROVISION_PRICE
	if amount <= 0 or state.gold < cost:
		return {"ok": false, "reason": "%d provisions cost %d gold." % [amount, cost]}
	state.gold -= cost
	state.resources.provisions += amount
	return {"ok": true}


func _finish_run(run_id: String) -> void:
	var run: Dictionary = state.runs[run_id]
	state.runs.erase(run_id)
	var loc: Dictionary = WorldRules.LOCATIONS[run.location]
	var place: Dictionary = state.world[run.location]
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
			state.resources[key] = int(state.resources.get(key, 0)) + amount
	if result.outcome == "victory":
		place.plunder = maxf(WorldRules.PLUNDER_FLOOR, place.plunder - WorldRules.PLUNDER_TAKEN)
		place.beaten += 1
		state.renown += int(loc.tier)
	place.scouted = true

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
		var wound := {}
		if summary.down or (summary.lowest < 0.35 and rng.randf() < 0.6):
			var recovery: float = FighterStats.compute(f, state.armory).wound_recovery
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
	state.reports.push_front(report)
	if state.reports.size() > MAX_REPORTS:
		state.reports.resize(MAX_REPORTS)
	var headline: String = {"victory": "won at", "retreat": "pulled back from", "defeat": "lost at"}[result.outcome]
	notice.emit("Your warband %s %s." % [headline, loc.name])
	run_finished.emit(report)


func _refresh_tavern() -> void:
	var keep: Array = state.tavern.pool.filter(func(r: Dictionary) -> bool: return r.background == "captive")
	var names: Array = []
	for f in state.fighters.values():
		names.append(f.name)
	for r in keep:
		names.append(r.name)
	var pool: Array = keep.duplicate()
	while pool.size() < TAVERN_SIZE + keep.size():
		var recruit := CompanyRules.new_recruit(_rng, "", names)
		names.append(recruit.name)
		pool.append(recruit)
	state.tavern.pool = pool
	state.tavern.next_refresh = state.clock + TAVERN_REFRESH_MINUTES * 60.0


func _add_captive() -> void:
	var names: Array = []
	for f in state.fighters.values():
		names.append(f.name)
	var captive := CompanyRules.new_recruit(_rng, "captive", names)
	state.tavern.pool.push_front(captive)
	notice.emit("Your warband brought back a captive. They wait at the tavern.")


# --- State, save and load ---------------------------------------------------

func new_state() -> Dictionary:
	var buildings := {}
	for id in StrongholdRules.ORDER:
		buildings[id] = {"level": 0, "items": []}
	var now := Time.get_unix_time_from_system()
	var fresh := {
		"version": SAVE_VERSION,
		"name": "Our Stronghold",
		"clock": 0.0,
		"gold": STARTING_GOLD,
		"resources": STARTING_RESOURCES.duplicate(),
		"renown": 0,
		"unpaid": 0.0,
		"fighters": {},
		"armory": {},
		"tavern": {"pool": [], "next_refresh": 0.0},
		"runs": {},
		"reports": [],
		"world": _new_world(),
		"buildings": buildings,
		"items": {},
		"next_item_id": 1,
		"next_fighter_id": 1,
		"next_run_id": 1,
		"seen": {},
		"recent": [],
		"stats": {"items_sent": 0, "gold_earned": 0.0, "by_player": {}},
		"created_at": now,
		"last_tick": now,
	}
	var names: Array = []
	for background in STARTING_COMPANY:
		var recruit := CompanyRules.new_recruit(_rng, background, names)
		names.append(recruit.name)
		recruit.id = "f%d" % fresh.next_fighter_id
		fresh.next_fighter_id += 1
		fresh.fighters[recruit.id] = recruit
	return fresh


func _new_world() -> Dictionary:
	var world := {}
	for location_id in WorldRules.LOCATIONS:
		world[location_id] = {"plunder": 1.0, "scouted": false, "scouting_until": 0.0, "beaten": 0}
	return world


func reset() -> void:
	state = new_state()
	save_game()
	changed.emit()


func save_game() -> void:
	_save_timer = 0.0
	state.last_tick = Time.get_unix_time_from_system()
	var file := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(state, "\t"))
	file.close()
	# Write to a temp file first so a crash mid-save never leaves a broken save behind.
	var final_path := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(final_path)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"), final_path)


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		push_warning("Save file is unreadable, starting fresh.")
		return false
	var version := int(data.get("version", 0))
	if version < 2 or version > SAVE_VERSION:
		notice.emit.call_deferred("New version: the stronghold starts fresh with a new company.")
		return false
	state = _normalize(data)
	if version < SAVE_VERSION:
		notice.emit.call_deferred("Updated your save: fighters and armory kept, raids and the tavern are new.")
	var away := Time.get_unix_time_from_system() - float(state.last_tick)
	var gold_before: float = state.gold
	catch_up(away)
	if away > 120.0:
		notice.emit.call_deferred("While you were away: %d minutes passed, gold %+d." % [int(minf(away, OFFLINE_CAP_SECONDS) / 60.0), int(state.gold - gold_before)])
	return true


## Fills in anything missing from older saves, and puts integers back (JSON makes every number a float).
## Items are re-read so improvements to the item reader apply to items already in the armory.
func _normalize(data: Dictionary) -> Dictionary:
	var fresh := new_state()
	for key in fresh:
		if not data.has(key):
			data[key] = fresh[key]
	data.version = SAVE_VERSION
	data.gold = float(data.gold)
	data.clock = float(data.clock)
	data.unpaid = float(data.unpaid)
	data.renown = int(data.renown)
	for key in ["next_item_id", "next_fighter_id", "next_run_id"]:
		data[key] = int(data[key])
	for key in STARTING_RESOURCES:
		data.resources[key] = int(data.resources.get(key, STARTING_RESOURCES[key]))
	for id in StrongholdRules.ORDER:
		if not data.buildings.has(id):
			data.buildings[id] = {"level": 0, "items": []}
		data.buildings[id].level = int(data.buildings[id].level)
		data.buildings[id].items = []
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


func _reread(saved: Dictionary) -> Dictionary:
	var item := PoeItemParser.parse(str(saved.get("raw", "")))
	if item.is_empty():
		item = saved
	for key in ITEM_META:
		if saved.has(key):
			item[key] = saved[key]
	item.id = str(item.id)
	item.version = int(item.get("version", 1))
	item.value = ItemRules.value_of(item)
	return item


## Same item, same fingerprint. Price notes are left out so re-pricing an item does not change it.
func _fingerprint(item: Dictionary) -> String:
	var lines := PackedStringArray()
	for line in str(item.get("raw", item.get("name", ""))).split("\n"):
		if not line.begins_with("Note:"):
			lines.append(line.strip_edges())
	return "\n".join(lines).md5_text()


func _default_player_name() -> String:
	for key in ["USERNAME", "USER"]:
		var value := OS.get_environment(key)
		if not value.is_empty():
			return value.capitalize()
	return "Exile"


func _first(full: String) -> String:
	return full.split(" ")[0]
