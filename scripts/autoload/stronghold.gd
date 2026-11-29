extends Node
## The shared stronghold: buildings, stored items, gold. Available everywhere as "Stronghold".
## Every change goes through apply(). For LAN co-op the host will own this state and the
## other PC will send its actions over the network instead of applying them itself.

signal changed
signal item_arrived(event: Dictionary)
signal notice(text: String)

const SAVE_PATH := "user://stronghold.json"
const SAVE_VERSION := 1
const AUTOSAVE_SECONDS := 20.0
const MAX_RECENT := 30
const MAX_MODS_STORED := 8
## The same copied text within this many seconds counts as a double press.
const DOUBLE_PRESS_SECONDS := 15.0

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


func upgrade(building: String) -> Dictionary:
	return apply({"type": "upgrade", "building": building})


func sell(item_id: String) -> Dictionary:
	return apply({"type": "sell", "item_id": item_id})


## The only place where the stronghold changes. Returns what happened, or {"ok": false}.
func apply(action: Dictionary) -> Dictionary:
	var stage_before := StrongholdRules.stage_index(state)
	var result: Dictionary
	match action.get("type", ""):
		"add_item":
			result = _add_item(action.item, action.get("by", local_player))
		"upgrade":
			result = _upgrade(action.building)
		"sell":
			result = _sell(action.item_id)
		_:
			result = {"ok": false}
	if result.get("ok", false):
		var stage_after := StrongholdRules.stage_index(state)
		if stage_after > stage_before:
			notice.emit("Your camp grew into a %s!" % StrongholdRules.STAGES[stage_after].name)
		changed.emit()
	return result


# --- Action handlers --------------------------------------------------------

func _add_item(item: Dictionary, by: String) -> Dictionary:
	var building: String = item.get("building", "market")
	if not state.buildings.has(building):
		building = "market"

	var fingerprint := _fingerprint(item)
	var now := Time.get_unix_time_from_system()
	if state.seen.has(fingerprint):
		notice.emit("%s is already in the stronghold." % item.name)
		return {"ok": false, "reason": "duplicate"}
	if now - _last_texts.get(fingerprint, -INF) < DOUBLE_PRESS_SECONDS:
		return {"ok": false, "reason": "double press"}
	_last_texts[fingerprint] = now
	if item.get("rarity", "") in ["Magic", "Rare", "Unique"]:
		state.seen[fingerprint] = true

	var slot: Dictionary = state.buildings[building]
	var unlocked := false
	if slot.level == 0:
		slot.level = 1
		unlocked = true

	var gold := StrongholdRules.arrival_gold(state, building, item.get("value", 1))
	state.gold += gold
	state.stats.gold_earned += gold
	state.stats.items_sent += 1
	state.stats.by_player[by] = state.stats.by_player.get(by, 0) + 1

	var entry := _store_entry(item, building, by, now)
	if building != "market":
		state.items[entry.id] = entry
		slot.items.append(entry.id)

	var event := {
		"name": entry.name, "rarity": entry.rarity, "building": building,
		"gold": gold, "by": by, "at": now, "unlocked": unlocked,
	}
	state.recent.push_front(event)
	if state.recent.size() > MAX_RECENT:
		state.recent.resize(MAX_RECENT)
	if unlocked:
		notice.emit("New building: %s!" % StrongholdRules.building_name(building))
	item_arrived.emit(event)
	return {"ok": true, "event": event}


func _upgrade(building: String) -> Dictionary:
	if not state.buildings.has(building) or not StrongholdRules.can_upgrade(state, building):
		return {"ok": false}
	var cost := StrongholdRules.upgrade_cost(state, building)
	state.gold -= cost
	state.buildings[building].level += 1
	return {"ok": true, "cost": cost, "level": state.buildings[building].level}


func _sell(item_id: String) -> Dictionary:
	if not state.items.has(item_id):
		return {"ok": false}
	var item: Dictionary = state.items[item_id]
	var price := StrongholdRules.sell_price(item)
	state.buildings[item.building].items.erase(item_id)
	state.items.erase(item_id)
	state.gold += price
	state.stats.gold_earned += price
	return {"ok": true, "gold": price}


# --- State, save and load ---------------------------------------------------

func new_state() -> Dictionary:
	var buildings := {}
	for id in StrongholdRules.ORDER:
		buildings[id] = {"level": 0, "items": []}
	var now := Time.get_unix_time_from_system()
	return {
		"version": SAVE_VERSION,
		"name": "Our Stronghold",
		"gold": 20.0,
		"buildings": buildings,
		"items": {},
		"next_item_id": 1,
		"seen": {},
		"recent": [],
		"stats": {"items_sent": 0, "gold_earned": 0.0, "by_player": {}},
		"created_at": now,
		"last_tick": now,
	}


func reset() -> void:
	state = new_state()
	save_game()
	changed.emit()


func save_game() -> void:
	_save_timer = 0.0
	state.last_tick = Time.get_unix_time_from_system()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the stronghold: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(state, "\t"))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION:
		push_warning("Stronghold save is unreadable, starting fresh.")
		return false
	state = _normalize(data)
	_catch_up()
	return true


## JSON turns every number into a float. Put the integers back.
func _normalize(data: Dictionary) -> Dictionary:
	var fresh := new_state()
	for key in fresh:
		if not data.has(key):
			data[key] = fresh[key]
	data.gold = float(data.gold)
	data.next_item_id = int(data.next_item_id)
	for id in StrongholdRules.ORDER:
		if not data.buildings.has(id):
			data.buildings[id] = {"level": 0, "items": []}
		var slot: Dictionary = data.buildings[id]
		slot.level = int(slot.level)
		var ids: Array = []
		for item_id in slot.items:
			ids.append(str(item_id))
		slot.items = ids
	for item_id in data.items:
		var item: Dictionary = data.items[item_id]
		item.value = int(item.value)
		item.item_level = int(item.item_level)
	data.stats.items_sent = int(data.stats.items_sent)
	for player in data.stats.by_player:
		data.stats.by_player[player] = int(data.stats.by_player[player])
	return data


## Income for the time the game was closed, capped so nobody comes back to a broken economy.
func _catch_up() -> void:
	var away := clampf(Time.get_unix_time_from_system() - float(state.last_tick), 0.0, StrongholdRules.OFFLINE_CAP_SECONDS)
	var gain := StrongholdRules.gold_per_minute(state) * away / 60.0
	if gain >= 1.0:
		state.gold += gain
		state.stats.gold_earned += gain
		notice.emit.call_deferred("While you were away the stronghold made %d gold." % int(gain))


func _store_entry(item: Dictionary, building: String, by: String, now: float) -> Dictionary:
	var mods: Array = []
	for mod in item.get("mods", []):
		if mods.size() >= MAX_MODS_STORED:
			break
		mods.append(mod.text.replace("\n", " "))
	var entry := {
		"id": str(state.next_item_id),
		"name": item.get("name", "?"),
		"base": item.get("base_type", ""),
		"rarity": item.get("rarity", "Normal"),
		"item_class": item.get("item_class", ""),
		"item_level": item.get("item_level", 0),
		"value": item.get("value", 1),
		"building": building,
		"by": by,
		"at": now,
		"mods": mods,
	}
	state.next_item_id += 1
	return entry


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
