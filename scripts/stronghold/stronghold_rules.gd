class_name StrongholdRules
extends RefCounted
## All numbers and formulas of the stronghold in one place. First guesses, balanced later.
## Everything here is a pure function of the state, so host and client always agree.

## Map order, left to right, top to bottom.
const ORDER := ["armory", "barracks", "war_table", "treasury", "trophy_hall", "bank", "alchemist", "war_room", "market"]

const BUILDINGS := {
	"armory": {"name": "Armory", "icon": Vector2i(34, 7), "takes": "Weapons and quivers", "effect": "attack"},
	"barracks": {"name": "Barracks", "icon": Vector2i(35, 0), "takes": "Armour and shields", "effect": "defense"},
	"war_table": {"name": "War Table", "icon": Vector2i(17, 7), "takes": "Waystones and tablets", "effect": "scouting"},
	"treasury": {"name": "Treasury", "icon": Vector2i(45, 6), "takes": "Rings, amulets, belts, jewels", "effect": "income"},
	"trophy_hall": {"name": "Trophy Hall", "icon": Vector2i(40, 16), "takes": "Uniques", "effect": "trophies"},
	"bank": {"name": "Bank", "icon": Vector2i(41, 4), "takes": "Currency", "effect": "interest"},
	"alchemist": {"name": "Alchemist", "icon": Vector2i(40, 11), "takes": "Flasks and charms", "effect": "speed"},
	"war_room": {"name": "War Room", "icon": Vector2i(33, 10), "takes": "Gems", "effect": "discount"},
	"market": {"name": "Market", "icon": Vector2i(45, 4), "takes": "Everything else, sold on arrival", "effect": "trade"},
}

const MAX_LEVEL := 10
const STAGES := [
	{"name": "Camp", "levels": 0},
	{"name": "Outpost", "levels": 8},
	{"name": "Keep", "levels": 20},
	{"name": "Fortress", "levels": 36},
]

const BASE_INCOME := 0.5 ## gold per minute, always. Low on purpose: raids pay the wages.
const SELL_MULTIPLIER := 4 ## selling a stored item pays value x this
const OFFLINE_CAP_SECONDS := 8 * 3600


static func building_name(id: String) -> String:
	return BUILDINGS.get(id, {}).get("name", id)


static func power(state: Dictionary, id: String) -> int:
	var total := 0
	for item_id in state.buildings[id].items:
		total += state.items[str(item_id)].value
	return total


static func level(state: Dictionary, id: String) -> int:
	return state.buildings[id].level


static func total_levels(state: Dictionary) -> int:
	var total := 0
	for id in ORDER:
		total += state.buildings[id].level
	return total


static func stage_index(state: Dictionary) -> int:
	var levels := total_levels(state)
	var index := 0
	for i in STAGES.size():
		if levels >= STAGES[i].levels:
			index = i
	return index


## Gold per minute that one building produces before multipliers.
static func building_income(state: Dictionary, id: String) -> float:
	var lvl := level(state, id)
	if lvl == 0:
		return 0.0
	match id:
		"treasury":
			return power(state, id) * 0.10 * lvl
		"bank":
			return power(state, id) * 0.05 * lvl
		"war_table":
			return power(state, id) * 0.03 * lvl
	return 0.0


static func speed_multiplier(state: Dictionary) -> float:
	var lvl := level(state, "alchemist")
	return 1.0 + minf(power(state, "alchemist") * 0.002 * lvl, 2.0)


static func trophy_multiplier(state: Dictionary) -> float:
	var lvl := level(state, "trophy_hall")
	if lvl == 0:
		return 1.0
	var uniques: int = state.buildings.trophy_hall.items.size()
	return 1.0 + uniques * 0.05 * (1.0 + 0.2 * (lvl - 1))


static func upgrade_discount(state: Dictionary) -> float:
	var lvl := level(state, "war_room")
	return minf(power(state, "war_room") * 0.003 * lvl, 0.5)


static func gold_per_minute(state: Dictionary) -> float:
	var raw := BASE_INCOME
	for id in ["treasury", "bank", "war_table"]:
		raw += building_income(state, id)
	return raw * speed_multiplier(state) * trophy_multiplier(state)


static func attack(state: Dictionary) -> int:
	return power(state, "armory") * level(state, "armory")


static func defense(state: Dictionary) -> int:
	return power(state, "barracks") * level(state, "barracks")


static func upgrade_cost(state: Dictionary, id: String) -> int:
	var lvl := level(state, id)
	return roundi(40.0 * pow(1.75, lvl - 1) * (1.0 - upgrade_discount(state)))


static func can_upgrade(state: Dictionary, id: String) -> bool:
	var lvl := level(state, id)
	return lvl > 0 and lvl < MAX_LEVEL and state.gold >= upgrade_cost(state, id)


## Gold paid out the moment an item arrives.
static func arrival_gold(state: Dictionary, id: String, value: int) -> int:
	match id:
		"bank":
			return value * 3
		"market":
			return value * (3 + level(state, id))
	return value


static func sell_price(item: Dictionary) -> int:
	return item.value * SELL_MULTIPLIER


## One line that explains what a building currently does, for the side panel.
static func effect_text(state: Dictionary, id: String) -> String:
	var lvl := level(state, id)
	if lvl == 0:
		return "Send a matching item to build it."
	match id:
		"treasury", "bank", "war_table":
			return "Makes %.1f gold per minute." % (building_income(state, id) * speed_multiplier(state) * trophy_multiplier(state))
		"armory":
			return "Army attack %d." % attack(state)
		"barracks":
			return "Army defense %d." % defense(state)
		"alchemist":
			return "All income %d%% faster." % roundi((speed_multiplier(state) - 1.0) * 100.0)
		"trophy_hall":
			return "All income +%d%% from %d trophies." % [roundi((trophy_multiplier(state) - 1.0) * 100.0), state.buildings.trophy_hall.items.size()]
		"war_room":
			return "Upgrades %d%% cheaper." % roundi(upgrade_discount(state) * 100.0)
		"market":
			return "Pays %dx value for everything it sells." % (3 + lvl)
	return ""
