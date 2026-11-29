class_name GuideRules
extends RefCounted
## First steps for a new player, one at a time, then goals that mix raids and the stronghold.
## Read from the game state, so it can never get out of step with what the player did.

## Each step: the sentence (tooltip), a short line of 2 to 4 words for the strip, and its icon. The guide's
## beacon brackets the exact control to click (screens answer guide_rect(step id)).
const STEPS := [
	{"id": "item", "text": "Hover an item in PoE2 and press %s", "short": "%s an item in PoE2", "cell": Vector2i(45, 6),
		"link": {"tab": "Company"}},
	{"id": "equip", "text": "Equip an item on a fighter", "short": "Equip it", "cell": Tiles.UPGRADE, "link": {"tab": "Company"}},
	{"id": "raid", "text": "Send a warband to Millbrook Farm", "short": "Raid Millbrook", "cell": Tiles.WARBAND,
		"link": {"tab": "War Table", "location": "millbrook"}},
	{"id": "build", "text": "Build a lumber camp on an empty plot", "short": "Build a lumber camp", "cell": Tiles.BUILDER,
		"link": {"tab": "Stronghold", "empty_plot": true}},
	{"id": "report", "text": "Read the report when the warband is back", "short": "Read the report", "cell": Tiles.REPORT,
		"link": {"tab": "War Table", "reports": true}},
	{"id": "hire", "text": "Hire one more fighter at the tavern", "short": "Hire a fighter", "cell": Tiles.TAVERN,
		"link": {"tab": "Tavern"}},
]

const BUILD_GOALS := {
	"forge": "Build a forge: salvage spare gear for iron, craft with your orbs",
	"library": "Build a library: your fighters learn skills from PoE2 gems",
	"market": "Build a market: trade spare stores and get more for sold items",
	"trophy_hall": "Build a trophy hall: hang Redcliff's banner for the whole company",
}

## After the first steps, in order. Done goals are skipped, whatever order they were reached in.
const GOALS := [
	["take", "wolfwood"], ["keep", 2], ["walls", 2], ["build", "forge"], ["craft"], ["take", "ashford"], ["take", "hideout"],
	["build", "library"], ["build", "market"], ["keep", 3],
	["take", "crypt"], ["take", "stonewatch"], ["take", "redcliff"], ["build", "trophy_hall"], ["war_table", 2], ["take", "ember_village"],
	["keep", 4], ["take", "blackfort"], ["war_table", 3], ["take", "stormhold"], ["take", "frostspire"],
]


static func step_done(state: Dictionary, step_id: String) -> bool:
	var stats: Dictionary = state.stats
	match step_id:
		"item":
			return int(stats.items_sent) > 0
		"equip":
			return int(stats.get("equips", 0)) > 0
		"raid":
			return int(stats.get("runs_sent", 0)) > 0
		"build":
			return int(stats.get("built", 0)) > 0
		"report":
			return int(stats.get("reports_read", 0)) > 0
		"hire":
			return int(stats.get("hired", 0)) > 0
	return true


## What to show now: {"kind": "step" | "goal" | "done", "id", "text", "short", "cell", "link", "number", "count"}.
## text is the full sentence (tooltip), short the 2 to 4 words the strip shows next to cell.
## hotkey_works: false when the Ctrl+B helper is off, so step one points at the paste button instead.
static func current(state: Dictionary, hotkey: String = "Ctrl+B", hotkey_works: bool = true) -> Dictionary:
	for i in STEPS.size():
		var step: Dictionary = STEPS[i]
		if step_done(state, step.id):
			continue
		var text: String = step.text
		var short: String = step.short
		if step.id == "item":
			text = text % hotkey if hotkey_works else "Copy an item in PoE2 with Ctrl+C, then click Paste item"
			short = short % hotkey if hotkey_works else "Ctrl+C an item, then Paste"
		return {"kind": "step", "id": step.id, "text": text, "short": short, "cell": step.cell, "link": step.link,
			"number": i + 1, "count": STEPS.size()}
	for goal in GOALS:
		if goal[0] == "take" and int(state.world[goal[1]].beaten) == 0:
			var loc: Dictionary = WorldRules.LOCATIONS[goal[1]]
			return {"kind": "goal", "id": goal[1], "text": "Take %s (tier %d)" % [loc.name, loc.tier], "short": "Take %s" % loc.name,
				"cell": WorldRules.KIND_ICONS[loc.kind], "place": goal[1], "link": {"tab": "War Table", "location": goal[1]}}
		if goal[0] == "keep" and StrongholdRules.keep_level(state) < int(goal[1]):
			return {"kind": "goal", "id": "keep_%d" % goal[1],
				"text": "Upgrade the keep to %s" % StrongholdRules.STAGES[int(goal[1]) - 1],
				"short": "Keep to %s" % StrongholdRules.STAGES[int(goal[1]) - 1], "cell": Tiles.KEEP,
				"link": {"tab": "Stronghold", "building": "keep"}}
		if goal[0] == "war_table" and StrongholdRules.level(state, "war_table") < int(goal[1]):
			var region: String = WorldRules.REGION_ORDER[int(goal[1]) - 1]
			return {"kind": "goal", "id": "war_table_%d" % goal[1],
				"text": "Upgrade the war table to reach %s" % WorldRules.REGIONS[region].name,
				"short": "War table to level %d" % goal[1], "cell": Tiles.WAR_TABLE,
				"link": {"tab": "Stronghold", "building": "war_table"}}
		if goal[0] == "craft" and int(state.stats.get("crafted", 0)) == 0 and _has_orb(state) \
				and not StrongholdRules.single(state, "forge").is_empty():
			return {"kind": "goal", "id": "craft", "text": "Use a PoE2 orb from the stash at the forge",
				"short": "Use an orb at the forge", "cell": Tiles.ORB_ICONS.transmute,
				"link": {"tab": "Stronghold", "building": StrongholdRules.single(state, "forge").id}}
		if goal[0] == "walls" and StrongholdRules.level(state, "walls") < int(goal[1]):
			return {"kind": "goal", "id": "walls_%d" % goal[1],
				"text": "Build %s: raiders strike back" % StrongholdRules.info("walls", int(goal[1])).name.to_lower(),
				"short": "Build %s" % StrongholdRules.info("walls", int(goal[1])).name.to_lower(), "cell": Tiles.SHIELD,
				"link": {"tab": "Stronghold", "building": "walls"}}
		if goal[0] == "build" and not state.buildings.values().any(func(b: Dictionary) -> bool: return b.kind == goal[1]):
			var need := StrongholdRules.keep_needed(goal[1], 1)
			if StrongholdRules.keep_level(state) < need:
				return {"kind": "goal", "id": "keep_for_" + goal[1],
					"text": "Upgrade the keep to %s: a %s needs it" % [StrongholdRules.STAGES[need - 1],
						StrongholdRules.building_name(goal[1]).to_lower()],
					"short": "Keep to %s" % StrongholdRules.STAGES[need - 1], "cell": Tiles.KEEP,
					"link": {"tab": "Stronghold", "building": "keep"}}
			if _free_plots(state) == 0:
				return {"kind": "goal", "id": "plot_for_" + goal[1],
					"text": "Free a plot for a %s: upgrade the keep, or tear a building down" % StrongholdRules.building_name(goal[1]).to_lower(),
					"short": "Free a plot", "cell": Tiles.PLUS,
					"link": {"tab": "Stronghold", "building": "keep"}}
			return {"kind": "goal", "id": "build_" + goal[1], "text": BUILD_GOALS[goal[1]],
				"short": "Build a %s" % StrongholdRules.building_name(goal[1]).to_lower(), "cell": StrongholdRules.icon(goal[1], 1),
				"link": {"tab": "Stronghold", "empty_plot": true}}
	return {"kind": "done", "id": "done", "text": "The Frost King is beaten. The stronghold is yours.", "short": "The stronghold is yours",
		"cell": Tiles.WON, "link": {"tab": "War Table"}}


static func _free_plots(state: Dictionary) -> int:
	var free := 0
	for plot in StrongholdRules.plots(state):
		if not state.buildings.has("p%d" % plot):
			free += 1
	return free


## An orb the forge can use now is in the stash. Without one the orb goal is skipped, so it never blocks.
static func _has_orb(state: Dictionary) -> bool:
	var forge := StrongholdRules.single(state, "forge")
	for item in state.armory.values():
		var orb := ItemCraft.orb_of(item)
		if not orb.is_empty() and not forge.is_empty() and int(orb.forge) <= int(forge.level):
			return true
	return false
