class_name StrongholdRules
extends RefCounted
## The stronghold: what each building costs, does and makes, plus storage and the keep's stages.
## Pure functions of the state, so host and client always agree. Pacing is checked by tests/test_economy.gd.
##
## state.buildings: id -> {"kind", "level", "plot", "workers", "build"}. Core buildings use their kind as id
## and plot -1; plot buildings use "p<plot>". level 0 means the first construction is still going, or for a
## core building that it is a ruin (a new game starts with the tavern and barracks burned, see RUINS).
## build is {} or {"to": level, "start": clock, "end": clock, "cost": {...}}.

const RESOURCES := ["provisions", "timber", "stone", "iron"]
const STAGES := ["Camp", "Outpost", "Castle", "Fortress"]
const CORE := ["keep", "barracks", "tavern", "war_table", "walls"]
## What can go on an empty plot, in the order the build list shows them.
const PLOT_KINDS := ["lumber_camp", "farm", "quarry", "infirmary", "forge", "library", "market", "trophy_hall"]
## Laborers the company starts with. More come from keep upgrades and captives put to work.
const STARTING_WORKERS := 4
## Core buildings a new game starts as ruins (level 0). costs[0] and minutes[0] rebuild them, and RUIN says
## what the ruin still does: survivors sleep by the fire, nobody comes to a burned tavern.
const RUINS := ["tavern", "barracks"]
const RUIN := {
	"barracks": {"beds": 3, "drill": 0.5, "text": "A fallen ruin. Room by the fire for %d to sleep."},
	"tavern": {"faces": 0, "refresh": 60, "veterans": 0.0, "text": "A burned ruin. Nobody comes looking for work."},
}

## levels[i] is what level i+1 does. costs[i] and minutes[i] reach level i+1 (index 0 builds it).
## keep[i] is the keep level needed for level i+1.
const BUILDINGS := {
	"keep": {
		"name": "Keep", "icon": Vector2i(7, 20),
		"text": "The heart of the stronghold. Its level sets the plots, builders, storage and income.",
		"levels": [
			{"plots": 4, "builders": 1, "storage": 250, "income": 30, "settlers": 0},
			{"plots": 6, "builders": 1, "storage": 500, "income": 45, "settlers": 2},
			{"plots": 8, "builders": 2, "storage": 1000, "income": 60, "settlers": 2},
			{"plots": 10, "builders": 2, "storage": 2000, "income": 90, "settlers": 3},
		],
		"costs": [{}, {"gold": 100, "timber": 60}, {"gold": 300, "timber": 180, "stone": 120, "iron": 50},
			{"gold": 1000, "timber": 400, "stone": 350, "iron": 80}],
		"minutes": [0, 10, 35, 90],
		"keep": [0, 0, 0, 0],
	},
	"barracks": {
		"name": "Barracks", "icon": Vector2i(8, 20),
		"text": "Beds for fighters. Fighters at home drill here for XP.",
		"levels": [{"beds": 6, "drill": 1.0}, {"beds": 8, "drill": 1.25}, {"beds": 10, "drill": 1.5}, {"beds": 12, "drill": 1.75}],
		"costs": [{"gold": 30, "timber": 30}, {"gold": 100, "timber": 60}, {"gold": 250, "timber": 120, "stone": 60},
			{"gold": 500, "timber": 200, "stone": 150, "iron": 40}],
		"minutes": [4, 12, 25, 45],
		"keep": [0, 0, 2, 3],
	},
	"tavern": {
		"name": "Tavern", "icon": Vector2i(1, 20),
		"text": "New faces looking for work. Captives from raids wait here too.",
		"levels": [{"faces": 4, "refresh": 60, "veterans": 0.0}, {"faces": 5, "refresh": 45, "veterans": 0.0},
			{"faces": 6, "refresh": 30, "veterans": 0.4}],
		"costs": [{"gold": 20, "timber": 30}, {"gold": 80, "timber": 40}, {"gold": 220, "timber": 100, "stone": 60}],
		"minutes": [2, 10, 25],
		"keep": [0, 0, 2],
	},
	"war_table": {
		"name": "War Table", "icon": Vector2i(17, 7),
		"text": "Plans the raids. Its level sets how many warbands can be out at once.",
		"levels": [{"warbands": 2, "scout": 1.0}, {"warbands": 3, "scout": 0.75}, {"warbands": 4, "scout": 0.5}],
		"costs": [{}, {"gold": 120, "timber": 50, "stone": 30}, {"gold": 300, "timber": 120, "stone": 80, "iron": 30}],
		"minutes": [0, 15, 30],
		"keep": [0, 2, 3],
	},
	"walls": {
		"name": "Walls", "icon": Vector2i(39, 3),
		"text": "Places you raid strike back. The walls hold raiders off while fighters at home defend.",
		"levels": [
			{"name": "Palisade", "gate": 300, "armour": 60, "archers": 4.0, "warning": 30, "watchtower": false},
			{"name": "Stone walls", "gate": 700, "armour": 300, "archers": 10.0, "warning": 45, "watchtower": true},
			{"name": "Towers", "gate": 1500, "armour": 700, "archers": 25.0, "warning": 60, "watchtower": true},
			{"name": "Great walls", "gate": 3000, "armour": 1500, "archers": 60.0, "warning": 90, "watchtower": true},
		],
		"costs": [{}, {"gold": 120, "timber": 40, "stone": 120}, {"gold": 300, "timber": 80, "stone": 300, "iron": 30},
			{"gold": 700, "timber": 150, "stone": 600, "iron": 80}],
		"minutes": [0, 15, 30, 60],
		"keep": [0, 2, 3, 4],
	},
	"lumber_camp": {
		"name": "Lumber Camp", "icon": Vector2i(18, 6), "makes": "timber", "rate": 15.0,
		"text": "Workers cut timber for building.",
		"levels": [{"slots": 3, "mult": 1.0}, {"slots": 4, "mult": 1.4}, {"slots": 5, "mult": 1.8}],
		"costs": [{"gold": 40}, {"gold": 100, "timber": 60, "stone": 15}, {"gold": 220, "timber": 120, "stone": 60}],
		"minutes": [4, 12, 25],
		"keep": [1, 1, 2],
	},
	"farm": {
		"name": "Farm", "icon": Vector2i(16, 6), "makes": "provisions", "rate": 15.0,
		"text": "Workers grow provisions. Every raid packs some.",
		"levels": [{"slots": 3, "mult": 1.0}, {"slots": 4, "mult": 1.4}, {"slots": 5, "mult": 1.8}],
		"costs": [{"gold": 40, "timber": 20}, {"gold": 90, "timber": 50}, {"gold": 200, "timber": 100, "stone": 50}],
		"minutes": [5, 12, 25],
		"keep": [1, 1, 2],
	},
	"quarry": {
		"name": "Quarry", "icon": Vector2i(1, 11), "makes": "stone", "rate": 10.0,
		"text": "Workers cut stone. Raids rarely bring stone before tier 5.",
		"levels": [{"slots": 3, "mult": 1.0}, {"slots": 4, "mult": 1.4}, {"slots": 5, "mult": 1.8}],
		"costs": [{"gold": 60, "timber": 30}, {"gold": 120, "timber": 60}, {"gold": 250, "timber": 120, "stone": 40}],
		"minutes": [6, 15, 30],
		"keep": [1, 1, 2],
	},
	"infirmary": {
		"name": "Infirmary", "icon": Vector2i(43, 11), "single": true,
		"text": "Wounded fighters in a bed heal faster. Spare PoE2 flasks work as medicine.",
		"levels": [{"beds": 2, "speed": 1.5}, {"beds": 3, "speed": 2.0}, {"beds": 4, "speed": 2.5}],
		"costs": [{"gold": 80, "timber": 40, "stone": 20}, {"gold": 160, "timber": 80, "stone": 40},
			{"gold": 320, "timber": 150, "stone": 100, "iron": 20}],
		"minutes": [10, 20, 35],
		"keep": [1, 2, 3],
	},
	"forge": {
		"name": "Forge", "icon": Vector2i(8, 13), "single": true,
		"text": "Salvages gear into iron, and uses your PoE2 orbs from the stash on gear.",
		"levels": [{"salvage": 1.0, "orbs": 1}, {"salvage": 1.25, "orbs": 2}, {"salvage": 1.5, "orbs": 3}],
		"costs": [{"gold": 150, "timber": 60, "stone": 60}, {"gold": 300, "timber": 120, "stone": 120, "iron": 30},
			{"gold": 600, "timber": 200, "stone": 200, "iron": 80}],
		"minutes": [12, 25, 45],
		"keep": [2, 2, 3],
	},
	"library": {
		"name": "Library", "icon": Vector2i(45, 5), "single": true,
		"text": "PoE2 skill gems become skills your fighters learn. Support gems change them, uncut gems level them up.",
		"levels": [{"supports": 1}, {"supports": 2}, {"supports": 3}],
		"costs": [{"gold": 120, "timber": 80, "stone": 40}, {"gold": 260, "timber": 140, "stone": 100, "iron": 20},
			{"gold": 520, "timber": 240, "stone": 200, "iron": 60}],
		"minutes": [12, 25, 45],
		"keep": [2, 2, 3],
	},
	"market": {
		"name": "Market", "icon": Vector2i(13, 13), "single": true,
		"text": "Buy and sell timber, stone, iron and provisions. Prices change every hour. Items sell for more.",
		"levels": [{"spread": 0.25, "items": 0.2}, {"spread": 0.18, "items": 0.4}, {"spread": 0.12, "items": 0.6}],
		"costs": [{"gold": 120, "timber": 80, "stone": 30}, {"gold": 250, "timber": 150, "stone": 80},
			{"gold": 500, "timber": 250, "stone": 160, "iron": 40}],
		"minutes": [10, 20, 40],
		"keep": [2, 2, 3],
	},
	"trophy_hall": {
		"name": "Trophy Hall", "icon": Vector2i(40, 16), "single": true,
		"text": "Uniques on display and the banners of taken castles make the whole company stronger.",
		"levels": [{"slots": 2}, {"slots": 4}, {"slots": 6}],
		"costs": [{"gold": 200, "timber": 100, "stone": 100, "iron": 20}, {"gold": 400, "timber": 160, "stone": 200, "iron": 50},
			{"gold": 800, "timber": 300, "stone": 300, "iron": 100}],
		"minutes": [15, 30, 50],
		"keep": [3, 3, 4],
	},
}

## Market: gold per unit before the hourly swing and the market's cut.
const MARKET_BASE := {"provisions": 2.0, "timber": 3.0, "stone": 4.0, "iron": 8.0}
const MARKET_LOT := 10
## Gold per provision at the tavern kitchen.
const KITCHEN_PRICE := 2
## What a unique on display gives the whole company, by what kind of item it is.
const TROPHY_BONUS := {
	"weapon": {"inc_damage": 4}, "armour": {"life_inc": 4}, "jewellery": {"rarity": 6, "all_res": 3},
	"quiver": {"inc_damage": 4}, "flask": {"wound_recovery": 10}, "other": {"inc_damage": 2},
}
## Each castle banner, while a trophy hall stands.
const BANNER_BONUS := {"inc_damage": 3, "life_inc": 3}

## The armory is part of the stronghold map but has no levels: it is the Company tab.
const ARMORY := {"name": "Armory", "icon": Vector2i(38, 3), "text": "Every PoE2 item lands here. Gear up your fighters."}
const SELL_MULTIPLIER := 4 ## selling an item pays value x this
## Barracks: an hour of training at this speed, paid per fighter. Up to three hours booked ahead.
const DRILL_MASTER := {"per_fighter": 25, "least": 75, "minutes": 60, "max_minutes": 180, "speed": 3.0}


## The core buildings. ruins: kinds that start burned (level 0), as in a new game from the shore.
static func new_buildings(ruins: Array = []) -> Dictionary:
	var out := {}
	for kind in CORE:
		out[kind] = {"kind": kind, "level": 0 if kind in ruins else 1, "plot": -1, "workers": 0, "build": {}}
	return out


## A core building that is still a ruin (it may be under reconstruction).
static func is_ruin(state: Dictionary, kind: String) -> bool:
	var b: Dictionary = state.buildings.get(kind, {})
	return not b.is_empty() and int(b.plot) < 0 and int(b.level) <= 0


static func building_name(kind: String) -> String:
	return BUILDINGS.get(kind, {}).get("name", kind.capitalize())


static func max_level(kind: String) -> int:
	return BUILDINGS[kind].levels.size()


## What a building kind does at a level (1 based). Level 0 counts as nothing.
static func info(kind: String, level: int) -> Dictionary:
	if level <= 0:
		return {}
	return BUILDINGS[kind].levels[mini(level, max_level(kind)) - 1]


static func icon(kind: String, level: int = 1) -> Vector2i:
	if kind == "keep":
		return [Vector2i(7, 20), Vector2i(4, 20), Vector2i(2, 19), Vector2i(5, 19)][clampi(level, 1, 4) - 1]
	return BUILDINGS[kind].icon


static func cost(kind: String, to_level: int) -> Dictionary:
	return BUILDINGS[kind].costs[to_level - 1]


static func build_minutes(kind: String, to_level: int) -> float:
	return float(BUILDINGS[kind].minutes[to_level - 1])


static func keep_needed(kind: String, to_level: int) -> int:
	return BUILDINGS[kind].keep[to_level - 1]


# --- The keep and what it sets ------------------------------------------------

static func level(state: Dictionary, id: String) -> int:
	return int(state.buildings.get(id, {}).get("level", 0))


static func keep_level(state: Dictionary) -> int:
	return maxi(1, level(state, "keep"))


static func stage(state: Dictionary) -> String:
	return STAGES[keep_level(state) - 1]


static func plots(state: Dictionary) -> int:
	return info("keep", keep_level(state)).plots


static func builders(state: Dictionary) -> int:
	return info("keep", keep_level(state)).builders


static func builders_busy(state: Dictionary) -> int:
	return state.buildings.values().filter(func(b: Dictionary) -> bool: return not b.build.is_empty()).size()


static func storage(state: Dictionary) -> int:
	return info("keep", keep_level(state)).storage


static func gold_per_hour(state: Dictionary) -> float:
	return float(info("keep", keep_level(state)).income)


static func gold_per_minute(state: Dictionary) -> float:
	return gold_per_hour(state) / 60.0


# --- Core buildings -----------------------------------------------------------

## What a core building does now: its level's numbers, or RUIN's while it is a ruin.
static func core_info(state: Dictionary, kind: String) -> Dictionary:
	if is_ruin(state, kind) and RUIN.has(kind):
		return RUIN[kind]
	return info(kind, maxi(1, level(state, kind)))


static func beds(state: Dictionary) -> int:
	return core_info(state, "barracks").beds


static func drill_multiplier(state: Dictionary) -> float:
	return core_info(state, "barracks").drill


static func tavern_faces(state: Dictionary) -> int:
	return core_info(state, "tavern").faces


static func tavern_refresh_minutes(state: Dictionary) -> float:
	return float(core_info(state, "tavern").refresh)


static func veteran_chance(state: Dictionary) -> float:
	return core_info(state, "tavern").veterans


static func warbands(state: Dictionary) -> int:
	return info("war_table", maxi(1, level(state, "war_table"))).warbands


static func drill_master_cost(state: Dictionary) -> int:
	return maxi(DRILL_MASTER.least, DRILL_MASTER.per_fighter * state.fighters.size())


static func scout_multiplier(state: Dictionary) -> float:
	return info("war_table", maxi(1, level(state, "war_table"))).scout


## The built single building of a kind (forge, market, trophy hall) as {"id", "level"}, or {}.
static func single(state: Dictionary, kind: String) -> Dictionary:
	for id in state.buildings:
		var b: Dictionary = state.buildings[id]
		if b.kind == kind and int(b.level) > 0:
			return {"id": id, "level": int(b.level)}
	return {}


## The built infirmary's {"id", "beds", "speed"}, or {} if there is none yet.
static func infirmary(state: Dictionary) -> Dictionary:
	for id in state.buildings:
		var b: Dictionary = state.buildings[id]
		if b.kind == "infirmary" and int(b.level) > 0:
			var data := info("infirmary", int(b.level))
			return {"id": id, "beds": data.beds, "speed": data.speed}
	return {}


# --- Production and workers ---------------------------------------------------

static func slots(state: Dictionary, id: String) -> int:
	var b: Dictionary = state.buildings.get(id, {})
	if b.is_empty() or not BUILDINGS[b.kind].has("makes") or int(b.level) <= 0:
		return 0
	return info(b.kind, int(b.level)).slots


static func workers_assigned(state: Dictionary) -> int:
	var total := 0
	for b in state.buildings.values():
		total += int(b.workers)
	return total


static func workers_free(state: Dictionary) -> int:
	return int(state.workers) - workers_assigned(state)


## Free slots in buildings that are built, so idle workers have somewhere to go.
static func open_slots(state: Dictionary) -> int:
	var total := 0
	for id in state.buildings:
		total += maxi(0, slots(state, id) - int(state.buildings[id].workers))
	return total


## Per hour, for one building at its current level and workers.
static func output_per_hour(state: Dictionary, id: String) -> float:
	var b: Dictionary = state.buildings.get(id, {})
	if b.is_empty() or not BUILDINGS[b.kind].has("makes") or int(b.level) <= 0:
		return 0.0
	return float(BUILDINGS[b.kind].rate) * info(b.kind, int(b.level)).mult * int(b.workers)


## resource -> per hour, for the whole stronghold.
static func production_per_hour(state: Dictionary) -> Dictionary:
	var out := {}
	for id in state.buildings:
		var amount := output_per_hour(state, id)
		if amount > 0.0:
			var key: String = BUILDINGS[state.buildings[id].kind].makes
			out[key] = out.get(key, 0.0) + amount
	return out


# --- Building and upgrading ---------------------------------------------------

static func can_afford(state: Dictionary, price: Dictionary) -> bool:
	return missing(state, price).is_empty()


## resource -> how much is missing.
static func missing(state: Dictionary, price: Dictionary) -> Dictionary:
	var out := {}
	for key in price:
		var have: float = state.gold if key == "gold" else float(state.resources.get(key, 0))
		if have < price[key]:
			out[key] = int(ceil(price[key] - have))
	return out


static func missing_text(state: Dictionary, price: Dictionary) -> String:
	var parts := PackedStringArray()
	var gap := missing(state, price)
	for key in gap:
		parts.append("%d %s" % [gap[key], key])
	return "Needs %s more." % ", ".join(parts)


## Why a building cannot be upgraded right now, or "".
static func upgrade_problem(state: Dictionary, id: String) -> String:
	var b: Dictionary = state.buildings.get(id, {})
	if b.is_empty():
		return "Nothing here."
	var to := int(b.level) + 1
	if int(b.level) >= max_level(b.kind):
		return "Fully upgraded."
	if not b.build.is_empty():
		return "Already under construction."
	if keep_level(state) < keep_needed(b.kind, to):
		return "Needs the keep at level %d (%s)." % [keep_needed(b.kind, to), STAGES[keep_needed(b.kind, to) - 1]]
	if builders_busy(state) >= builders(state):
		return "All builders are busy."
	if not can_afford(state, cost(b.kind, to)):
		return missing_text(state, cost(b.kind, to))
	return ""


## Why a building's next level cannot be planned (to start by itself later), or "". Only what time fixes may
## stand in the way: the stores and the builders. Not the keep stage, and not a construction already going.
static func plan_problem(state: Dictionary, id: String) -> String:
	var b: Dictionary = state.buildings.get(id, {})
	if b.is_empty():
		return "Nothing here."
	var to := int(b.level) + 1
	if int(b.level) >= max_level(b.kind):
		return "Fully upgraded."
	if not b.build.is_empty():
		return "Already under construction."
	if keep_level(state) < keep_needed(b.kind, to):
		return "Needs the keep at level %d (%s)." % [keep_needed(b.kind, to), STAGES[keep_needed(b.kind, to) - 1]]
	return ""


## Why a kind cannot go on a plot right now, or "".
static func build_problem(state: Dictionary, plot: int, kind: String) -> String:
	if plot < 0 or plot >= plots(state):
		return "This plot opens with a bigger keep."
	if state.buildings.has("p%d" % plot):
		return "Something already stands here."
	if not kind in PLOT_KINDS:
		return "That cannot go on a plot."
	if BUILDINGS[kind].get("single", false) and state.buildings.values().any(func(b: Dictionary) -> bool: return b.kind == kind):
		return "You can only have one %s." % building_name(kind).to_lower()
	if keep_level(state) < keep_needed(kind, 1):
		return "Needs the keep at level %d (%s)." % [keep_needed(kind, 1), STAGES[keep_needed(kind, 1) - 1]]
	if builders_busy(state) >= builders(state):
		return "All builders are busy."
	if not can_afford(state, cost(kind, 1)):
		return missing_text(state, cost(kind, 1))
	return ""


## What deserves a "builder free" chip: "keep" when the next keep stage can start, "plot" when an empty
## plot can take something, else "". Smaller upgrades wait without nagging while you save for the keep.
static func worth_building(state: Dictionary) -> String:
	if builders_busy(state) >= builders(state):
		return ""
	if upgrade_problem(state, "keep") == "":
		return "keep"
	for plot in plots(state):
		if state.buildings.has("p%d" % plot):
			continue
		for kind in PLOT_KINDS:
			if build_problem(state, plot, kind) == "":
				return "plot"
	return ""


## True when a free builder could start something the stronghold can afford.
static func anything_to_build(state: Dictionary) -> bool:
	if builders_busy(state) >= builders(state):
		return false
	for id in state.buildings:
		if upgrade_problem(state, id) == "":
			return true
	for plot in plots(state):
		for kind in PLOT_KINDS:
			if build_problem(state, plot, kind) == "":
				return true
	return false


# --- Words for the screen -----------------------------------------------------

## What a building does at a level, in one short line.
static func effect_text(kind: String, lvl: int) -> String:
	if lvl <= 0 and RUIN.has(kind):
		return str(RUIN[kind].text).replace("%d", str(RUIN[kind].get("beds", 0)))
	if lvl <= 0:
		return "Not built yet."
	var d := info(kind, lvl)
	match kind:
		"keep":
			return "%s: %d plots, %d builder%s, stores %d of each resource, %d gold per hour." % [
				STAGES[lvl - 1], d.plots, d.builders, "" if d.builders == 1 else "s", d.storage, d.income]
		"barracks":
			return "%d beds. Fighters at home drill at %d%% speed." % [d.beds, roundi(d.drill * 100.0)]
		"tavern":
			var text := "%d new faces every %d minutes." % [d.faces, d.refresh]
			if d.veterans > 0.0:
				text += " Some are veterans with a few levels."
			return text
		"war_table":
			var text := "Up to %d warbands out at once." % d.warbands
			if d.scout < 1.0:
				text += " Scouting costs %d%% less." % roundi((1.0 - d.scout) * 100.0)
			if lvl == 2:
				text += " Opens waystone expeditions, and the Ashen Marches once Redcliff falls."
			elif lvl == 3:
				text += " Opens the Frostspire Peaks once Blackfort falls."
			return text
		"infirmary":
			return "%d beds. Wounds heal %sx as fast in a bed." % [d.beds, String.num(d.speed, 1).trim_suffix(".0")]
		"forge":
			var orbs: Array = ["Transmutation, Augmentation, Regal, Alchemy", "Exalted, Chaos, Annulment, Essences",
				"Divine and Vaal"]
			return "Salvage gives %d%% iron. Uses %s orbs." % [roundi(d.salvage * 100.0), ", ".join(orbs.slice(0, d.orbs))]
		"market":
			return "Takes a %d%% cut on trades. Items sell for %d%% more." % [roundi(d.spread * 100.0), roundi(d.items * 100.0)]
		"trophy_hall":
			return "%d places for uniques on display, plus every castle banner." % d.slots
		"library":
			return "Fighters learn skills from gems. Each skill holds %d support gem%s." % [d.supports, "" if d.supports == 1 else "s"]
		"walls":
			var text := "%s: the gate has %d life and %d armour. Raiders are seen %d minutes ahead." % [
				d.name, d.gate, d.armour, d.warning]
			if d.watchtower:
				text += " A watchtower shows how strong they are."
			if d.archers > 0.0:
				text += " Archers on the walls deal %d damage per second." % roundi(d.archers)
			return text
	if BUILDINGS[kind].has("makes"):
		return "%d worker slots. Each worker makes %s %s per hour." % [
			d.slots, String.num(float(BUILDINGS[kind].rate) * d.mult, 1).trim_suffix(".0"), BUILDINGS[kind].makes]
	return ""


## What a building does at a level as icons and numbers, for the panel's now and next, the map's hover and
## the build list: [{"key", "icon", "value", "num", "tip"}]. num compares levels; value is what shows.
static func effect_stats(kind: String, lvl: int) -> Array:
	if lvl <= 0 and kind == "barracks":
		return [{"key": "beds", "icon": Tiles.BED, "value": str(RUIN.barracks.beds), "num": float(RUIN.barracks.beds),
			"tip": "Beds: one fighter each. In the ruin they sleep by the fire."}]
	if lvl <= 0 and kind == "tavern":
		return [{"key": "faces", "icon": Tiles.PERSON, "value": "0", "num": 0.0, "tip": "Nobody comes to a burned tavern"}]
	if lvl <= 0:
		return []
	var d := info(kind, lvl)
	var out: Array = []
	var add := func(key: String, cell: Vector2i, value: String, num: float, tip: String) -> void:
		out.append({"key": key, "icon": cell, "value": value, "num": num, "tip": tip})
	match kind:
		"keep":
			add.call("plots", Tiles.PLUS, str(d.plots), float(d.plots), "Plots to build on")
			add.call("builders", Tiles.BUILDER, str(d.builders), float(d.builders), "Builders: each works on one construction at a time")
			add.call("storage", Vector2i(14, 16), str(d.storage), float(d.storage), "Storage for each resource")
			add.call("income", Tiles.COIN, "+%d/h" % int(d.income), float(d.income), "Gold per hour from the keep")
		"barracks":
			add.call("beds", Tiles.BED, str(d.beds), float(d.beds), "Beds: one fighter each")
			add.call("drill", Tiles.LEVEL_UP, "%d%%" % roundi(d.drill * 100.0), float(d.drill), "Fighters at home drill for XP at this speed")
		"tavern":
			add.call("faces", Tiles.PERSON, str(d.faces), float(d.faces), "New faces each time")
			add.call("refresh", Tiles.TIME, "%dm" % int(d.refresh), -float(d.refresh), "New faces every %d minutes" % int(d.refresh))
			if float(d.veterans) > 0.0:
				add.call("veterans", Tiles.LEVEL_UP, "%d%%" % roundi(float(d.veterans) * 100.0), float(d.veterans), "Some recruits are veterans with a few levels")
		"war_table":
			add.call("warbands", Tiles.WARBAND, str(d.warbands), float(d.warbands), "Warbands out at once")
			if float(d.scout) < 1.0:
				add.call("scout", Vector2i(37, 11), "-%d%%" % roundi((1.0 - float(d.scout)) * 100.0), 1.0 - float(d.scout), "Scouting costs less")
			if lvl >= 2:
				add.call("expeditions", Tiles.WAYSTONE, "yes", 1.0, "Waystone expeditions")
				add.call("regions", Tiles.SIGNPOST, str(lvl), float(lvl), "Regions you can reach (each also needs the castle before it)")
		"infirmary":
			add.call("beds", Tiles.BED, str(d.beds), float(d.beds), "Beds for wounded fighters")
			add.call("speed", Tiles.HEALING, "x%s" % String.num(float(d.speed), 1).trim_suffix(".0"), float(d.speed), "Wounds heal this much faster in a bed")
		"forge":
			add.call("salvage", Tiles.IRON, "%d%%" % roundi(d.salvage * 100.0), float(d.salvage), "Iron from salvaging gear")
			var kinds := [4, 8, 10]
			add.call("orbs", Tiles.ORB_ICONS.chaos, str(kinds[clampi(int(d.orbs), 1, 3) - 1]), float(d.orbs), "Kinds of PoE2 orbs the forge can use")
		"market":
			add.call("cut", Tiles.COIN, "-%d%%" % roundi(d.spread * 100.0), -float(d.spread), "The market's cut on trades")
			add.call("items", Tiles.LOOT, "+%d%%" % roundi(d.items * 100.0), float(d.items), "Items sell for more")
		"trophy_hall":
			add.call("slots", Vector2i(40, 16), str(d.slots), float(d.slots), "Places for uniques on display")
		"library":
			add.call("supports", Tiles.PLUS, str(d.supports), float(d.supports), "Support gems each skill holds")
		"walls":
			add.call("gate", Tiles.SHIELD, str(d.gate), float(d.gate), "The gate's life")
			add.call("armour", Vector2i(38, 4), str(d.armour), float(d.armour), "The gate's armour")
			add.call("warning", Tiles.TIME, "%dm" % int(d.warning), float(d.warning), "Raiders are seen this many minutes ahead")
			if d.watchtower:
				add.call("watchtower", Vector2i(37, 11), "yes", 1.0, "A watchtower shows how strong raiders are")
			if float(d.archers) > 0.0:
				add.call("archers", Vector2i(38, 6), "%d/s" % roundi(d.archers), float(d.archers), "Archers on the walls: damage per second")
	if BUILDINGS[kind].has("makes"):
		var makes: String = BUILDINGS[kind].makes
		add.call("slots", Tiles.WORKER, str(d.slots), float(d.slots), "Worker places")
		var rate := float(BUILDINGS[kind].rate) * float(d.mult)
		add.call("rate", Tiles.RESOURCE_ICONS[makes], "+%s/h" % String.num(rate, 1).trim_suffix(".0"), rate,
			"%s per hour from each worker" % makes.capitalize())
	return out


## About how many minutes until the stronghold can pay a price from its income and production alone.
## INF when something it lacks never comes in by itself.
static func minutes_to_afford(state: Dictionary, price: Dictionary) -> float:
	var gap := missing(state, price)
	var made := production_per_hour(state)
	var worst := 0.0
	for key in gap:
		var rate := 0.0
		if key == "gold":
			rate = gold_per_hour(state)
		else:
			rate = float(made.get(key, 0.0))
		if rate <= 0.0:
			return INF
		worst = maxf(worst, float(gap[key]) / rate * 60.0)
	return worst


## What selling an item pays. A market adds its share on top.
static func sell_price(state: Dictionary, item: Dictionary) -> int:
	var bonus := 0.0
	var market := single(state, "market")
	if not market.is_empty():
		bonus = info("market", market.level).items
	return roundi(int(item.get("value", 1)) * SELL_MULTIPLIER * (1.0 + bonus))


# --- Market and trophies ------------------------------------------------------

## How a resource's price stands this hour: 0.88 (cheap) to 1.12 (dear). Same for every player.
## Narrow enough that buying cheap and selling dear never beats the market's cut.
const MARKET_SWING := [0.88, 1.12]


static func market_swing(state: Dictionary, key: String) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [key, floori(float(state.clock) / 3600.0)])
	return snappedf(rng.randf_range(MARKET_SWING[0], MARKET_SWING[1]), 0.01)


## [word, tone] for a price swing, so the screen never shows color alone.
static func market_mood(swing: float) -> Array:
	if swing <= 0.94:
		return ["cheap", "good"]
	if swing >= 1.06:
		return ["dear", "warn"]
	return ["normal", ""]


## Gold for one lot of 10, buying and selling, at the market's level. {} without a market.
static func market_prices(state: Dictionary, key: String) -> Dictionary:
	var market := single(state, "market")
	if market.is_empty():
		return {}
	var spread: float = info("market", market.level).spread
	var each: float = MARKET_BASE[key] * market_swing(state, key)
	var sell := maxi(1, floori(each * (1.0 - spread) * MARKET_LOT))
	if key == "provisions":
		# Never more than the tavern kitchen asks, so buying food there to sell here never pays.
		sell = mini(sell, KITCHEN_PRICE * MARKET_LOT - 1)
	return {"buy": ceili(each * (1.0 + spread) * MARKET_LOT), "sell": sell, "swing": market_swing(state, key)}


static func market_minutes_left(state: Dictionary) -> float:
	return 60.0 - fmod(float(state.clock), 3600.0) / 60.0


static func trophy_slots(state: Dictionary) -> int:
	var hall := single(state, "trophy_hall")
	return 0 if hall.is_empty() else info("trophy_hall", hall.level).slots


static func trophy_bonus(item: Dictionary) -> Dictionary:
	var cat := ItemStats.category(item)
	return TROPHY_BONUS.get(cat, TROPHY_BONUS.other)


## Everything the trophy hall gives the company, as stat bonuses for FighterStats.compute.
static func company_bonus(state: Dictionary) -> Dictionary:
	var out := {}
	if single(state, "trophy_hall").is_empty():
		return out
	for item in state.armory.values():
		if item.get("trophy", false):
			for key in trophy_bonus(item):
				out[key] = out.get(key, 0.0) + float(trophy_bonus(item)[key])
	for _banner in state.get("banners", []):
		for key in BANNER_BONUS:
			out[key] = out.get(key, 0.0) + float(BANNER_BONUS[key])
	return out


static func bonus_text(bonus: Dictionary) -> String:
	var words := {"inc_damage": "%d%% more damage", "life_inc": "%d%% more life", "rarity": "%d%% more loot",
		"all_res": "+%d%% elemental resists", "wound_recovery": "wounds heal %d%% faster"}
	var parts := PackedStringArray()
	for key in bonus:
		parts.append(words.get(key, key + " %d") % roundi(bonus[key]))
	return ", ".join(parts)
