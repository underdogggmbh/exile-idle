extends Node
## The shared game state: the company, the armory, the stronghold, gold. Available as "Stronghold".
## Every change goes through apply(). For LAN co-op the host will own this state and the
## other PC will send its actions over the network instead of applying them itself.

signal changed
signal item_arrived(event: Dictionary)
signal notice(text: String)

const SAVE_PATH := "user://stronghold.json"
const SAVE_VERSION := 2
const AUTOSAVE_SECONDS := 20.0
const MAX_RECENT := 30
## The same copied text within this many seconds counts as a double press.
const DOUBLE_PRESS_SECONDS := 15.0
const STARTING_GOLD := 100.0
const STARTING_COMPANY := ["farmhand", "poacher", "witch"]
## Keys we keep on an armory item when it gets re-read with a newer item reader.
const ITEM_META := ["id", "by", "arrived_at", "version", "fresh", "upgrade_for"]

var state: Dictionary = {}
var local_player := "Exile"

var _save_timer := 0.0
var _last_texts := {}


func _ready() -> void:
	local_player = _default_player_name()
	if not load_game():
		state = new_state()


func _process(delta: float) -> void:
	var gain := StrongholdRules.gold_per_minute(state) / 60.0 * delta
	state.gold += gain
	state.stats.gold_earned += gain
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


# --- Queries ------------------------------------------------------------------

func fighter(fighter_id: String) -> Dictionary:
	return state.fighters.get(fighter_id, {})


func stats_of(fighter_id: String) -> Dictionary:
	return FighterStats.compute(state.fighters[fighter_id], state.armory)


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


# --- Action handlers --------------------------------------------------------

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
	if slot == "":
		var fit := FighterStats.best_fit(f, state.armory, item)
		if fit.problem != "":
			return {"ok": false, "reason": "%s: %s" % [item.name, fit.problem]}
		slot = fit.slot
	var current := FighterStats.compute(f, state.armory)
	var problem := CompanyRules.equip_problem(item, current.attributes, f.equipment, state.armory, slot)
	if problem != "":
		return {"ok": false, "reason": "%s: %s" % [item.name, problem]}

	var previous_owner := worn_by(item_id)
	if previous_owner != "":
		var owner: Dictionary = state.fighters[previous_owner]
		for other_slot in owner.equipment:
			if owner.equipment[other_slot] == item_id:
				owner.equipment[other_slot] = ""
	for displaced in CompanyRules.displaced_slots(item, slot, f.equipment, state.armory):
		f.equipment[displaced] = ""
	f.equipment[slot] = item_id
	item.fresh = false
	item.upgrade_for = ""
	return {"ok": true, "slot": slot}


func _unequip(fighter_id: String, slot: String) -> Dictionary:
	if not state.fighters.has(fighter_id) or state.fighters[fighter_id].equipment.get(slot, "") == "":
		return {"ok": false}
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


# --- State, save and load ---------------------------------------------------

func new_state() -> Dictionary:
	var buildings := {}
	for id in StrongholdRules.ORDER:
		buildings[id] = {"level": 0, "items": []}
	var now := Time.get_unix_time_from_system()
	var fresh := {
		"version": SAVE_VERSION,
		"name": "Our Stronghold",
		"gold": STARTING_GOLD,
		"fighters": {},
		"armory": {},
		"buildings": buildings,
		"items": {},
		"next_item_id": 1,
		"next_fighter_id": 1,
		"seen": {},
		"recent": [],
		"stats": {"items_sent": 0, "gold_earned": 0.0, "by_player": {}},
		"created_at": now,
		"last_tick": now,
	}
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names: Array = []
	for background in STARTING_COMPANY:
		var recruit := CompanyRules.new_recruit(rng, background, names)
		names.append(recruit.name)
		recruit.id = "f%d" % fresh.next_fighter_id
		fresh.next_fighter_id += 1
		fresh.fighters[recruit.id] = recruit
	return fresh


func reset() -> void:
	state = new_state()
	save_game()
	changed.emit()


func save_game() -> void:
	_save_timer = 0.0
	state.last_tick = Time.get_unix_time_from_system()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(state, "\t"))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		push_warning("Save file is unreadable, starting fresh.")
		return false
	if int(data.get("version", 0)) != SAVE_VERSION:
		notice.emit.call_deferred("New version: the stronghold starts fresh with a new company.")
		return false
	state = _normalize(data)
	_catch_up()
	return true


## JSON turns every number into a float. Put the integers back, and re-read items
## so improvements to the item reader apply to items already in the armory.
func _normalize(data: Dictionary) -> Dictionary:
	var fresh := new_state()
	for key in fresh:
		if not data.has(key):
			data[key] = fresh[key]
	data.gold = float(data.gold)
	data.next_item_id = int(data.next_item_id)
	data.next_fighter_id = int(data.next_fighter_id)
	for id in StrongholdRules.ORDER:
		if not data.buildings.has(id):
			data.buildings[id] = {"level": 0, "items": []}
		data.buildings[id].level = int(data.buildings[id].level)
		data.buildings[id].items = []
	data.stats.items_sent = int(data.stats.items_sent)
	for player in data.stats.by_player:
		data.stats.by_player[player] = int(data.stats.by_player[player])

	var armory := {}
	for item_id in data.armory:
		armory[item_id] = _reread(data.armory[item_id])
	data.armory = armory
	for fighter_id in data.fighters:
		var f: Dictionary = data.fighters[fighter_id]
		f.level = int(f.level)
		f.xp = int(f.xp)
		f.base_life = int(f.base_life)
		f.wage = int(f.wage)
		f.fee = int(f.get("fee", 0))
		for key in f.attributes:
			f.attributes[key] = int(f.attributes[key])
		for slot in CompanyRules.SLOTS:
			var worn := str(f.equipment.get(slot, ""))
			f.equipment[slot] = worn if armory.has(worn) else ""
	return data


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


## Income for the time the game was closed, capped so nobody comes back to a broken economy.
func _catch_up() -> void:
	var away := clampf(Time.get_unix_time_from_system() - float(state.last_tick), 0.0, StrongholdRules.OFFLINE_CAP_SECONDS)
	var gain := StrongholdRules.gold_per_minute(state) * away / 60.0
	if gain >= 1.0:
		state.gold += gain
		state.stats.gold_earned += gain
		notice.emit.call_deferred("While you were away the stronghold made %d gold." % int(gain))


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
