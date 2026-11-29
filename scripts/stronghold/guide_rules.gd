class_name GuideRules
extends RefCounted
## First steps for a new player, one at a time, then goals that mix raids and the stronghold.
## Read from the game state, so it can never get out of step with what the player did.
## A game from the shore (state.start "shore", see Stronghold.new_game) walks the story: arm the castaway,
## clear the drowned off the wreck, rebuild the tavern with its timber, hire, raid, build. Older saves
## ("classic") skip the shore steps.

## Each step: the sentence (tooltip), a short line of 2 to 4 words for the strip, and its icon. The guide's
## beacon brackets the exact control to click (screens answer guide_rect(step id)).
const STEPS := [
	{"id": "item", "text": "Hover an item in PoE2 and press %s. It lands here and arms your company", "short": "%s an item in PoE2",
		"cell": Vector2i(45, 6), "link": {"tab": "Company"}},
	{"id": "equip", "text": "Equip it on a fighter", "short": "Equip it", "cell": Tiles.UPGRADE, "link": {"tab": "Company"}},
	{"id": "shore", "text": "Send a warband to clear the drowned off the wreck", "short": "Clear the wreck", "cell": Tiles.WARBAND,
		"link": {"tab": "War Table", "location": "shore"}},
	{"id": "report", "text": "Read the report when the warband is back", "short": "Read the report", "cell": Tiles.REPORT,
		"link": {"tab": "War Table", "reports": true}},
	{"id": "tavern", "text": "Rebuild the tavern with timber from the wreck, so people come looking for work",
		"short": "Rebuild the tavern", "cell": Tiles.TAVERN, "link": {"tab": "Stronghold", "building": "tavern"}},
	{"id": "hire", "text": "Hire one more fighter at the tavern", "short": "Hire a fighter", "cell": Tiles.PERSON,
		"link": {"tab": "Tavern"}},
	{"id": "raid", "text": "Send a warband to Millbrook Farm", "short": "Raid Millbrook", "cell": Vector2i(1, 20),
		"link": {"tab": "War Table", "location": "millbrook"}},
	{"id": "build", "text": "Build a lumber camp on an empty plot", "short": "Build a lumber camp", "cell": Tiles.BUILDER,
		"link": {"tab": "Stronghold", "empty_plot": true}},
]

## Saves from before the shore start keep their old six steps, in their old order.
const CLASSIC_STEPS := ["item", "equip", "raid", "build", "report", "hire"]

const BUILD_GOALS := {
	"forge": "Build a forge: salvage spare gear for iron, craft with your orbs",
	"library": "Build a library: your fighters learn skills from PoE2 gems",
	"market": "Build a market: trade spare stores and get more for sold items",
	"trophy_hall": "Build a trophy hall: hang Redcliff's banner for the whole company",
}

## After the first steps, in order. Done goals are skipped, whatever order they were reached in.
const GOALS := [
	["rebuild", "barracks"], ["take", "wolfwood"], ["keep", 2], ["walls", 2], ["build", "forge"], ["craft"], ["take", "ashford"], ["take", "hideout"],
	["build", "library"], ["build", "market"], ["keep", 3],
	["take", "crypt"], ["take", "stonewatch"], ["take", "redcliff"], ["build", "trophy_hall"], ["war_table", 2], ["take", "ember_village"],
	["keep", 4], ["take", "blackfort"], ["war_table", 3], ["take", "stormhold"], ["take", "frostspire"],
]


static func step_done(state: Dictionary, step_id: String) -> bool:
	var stats: Dictionary = state.stats
	var shore := from_shore(state)
	match step_id:
		"item":
			return int(stats.items_sent) > 0 or int(stats.get("club", 0)) > 0
		"equip":
			return int(stats.get("equips", 0)) > 0
		"shore":
			return not shore or int(state.world.get("shore", {}).get("beaten", 0)) > 0 or state.runs.values().any(
				func(run: Dictionary) -> bool: return run.get("location", "") == "shore")
		"tavern":
			# Done once the rebuild starts: the hire step then waits for it on the tavern screen.
			return not StrongholdRules.is_ruin(state, "tavern") or not state.buildings.tavern.build.is_empty()
		"raid":
			if not shore:
				return int(stats.get("runs_sent", 0)) > 0
			return int(state.world.millbrook.beaten) > 0 or state.runs.values().any(func(run: Dictionary) -> bool:
				return run.get("location", "") == "millbrook")
		"build":
			return int(stats.get("plots_built" if shore else "built", 0)) > 0
		"report":
			return int(stats.get("reports_read", 0)) > 0
		"hire":
			return int(stats.get("hired", 0)) > 0
	return true


## The first steps this game walks: all of them from the shore, the old six for older saves.
static func steps_for(state: Dictionary) -> Array:
	if from_shore(state):
		return STEPS
	var out: Array = []
	for id in CLASSIC_STEPS:
		for step in STEPS:
			if step.id == id:
				out.append(step)
	return out


## A game that started on the shore (the story), not an older save that started with three fighters.
static func from_shore(state: Dictionary) -> bool:
	return str(state.get("start", "classic")) == "shore"


## The step's words with what the state says: who washed up, when the tavern stands.
static func _words(state: Dictionary, step: Dictionary) -> Array:
	var text: String = step.text
	var short: String = step.short
	match step.id:
		"report":
			if not state.reports.any(func(r: Dictionary) -> bool: return not r.read) and not state.runs.is_empty():
				text = "Your warband is out. Their report comes when they are back"
				short = "Wait for the report"
		"hire":
			if StrongholdRules.is_ruin(state, "tavern"):
				text = "Hire a fighter once the tavern stands again"
		"shore":
			if state.fighters.size() == 1:
				var who: String = str(state.fighters.values()[0].name).split(" ")[0]
				text = "Send %s to clear the drowned off the wreck. Its timber rebuilds the fort" % who
	return [text, short]


## What to show now: {"kind": "step" | "goal" | "done", "id", "text", "short", "cell", "link", "number", "count"}.
## text is the full sentence (tooltip), short the 2 to 4 words the strip shows next to cell.
## hotkey_works: false when the Ctrl+B helper is off, so step one points at the paste button instead.
static func current(state: Dictionary, hotkey: String = "Ctrl+B", hotkey_works: bool = true) -> Dictionary:
	var steps := steps_for(state)
	for i in steps.size():
		var step: Dictionary = steps[i]
		if step_done(state, step.id):
			continue
		var words := _words(state, step)
		var text: String = words[0]
		var short: String = words[1]
		if step.id == "item":
			text = text % hotkey if hotkey_works else "Copy an item in PoE2 with Ctrl+C, then click Paste item"
			short = short % hotkey if hotkey_works else "Ctrl+C an item, then Paste"
		return {"kind": "step", "id": step.id, "text": text, "short": short, "cell": step.cell, "link": step.link,
			"number": i + 1, "count": steps.size()}
	var planned: String = state.get("plan", {}).get("building", "")
	for goal in GOALS:
		# A planned upgrade is the player's answer already: it starts by itself, so the guide looks further.
		if goal[0] in ["rebuild", "keep", "walls", "war_table"] and planned == (goal[0] if goal[0] != "rebuild" else goal[1]):
			continue
		if goal[0] == "rebuild" and StrongholdRules.is_ruin(state, goal[1]) and state.buildings[goal[1]].build.is_empty():
			var what := StrongholdRules.building_name(goal[1]).to_lower()
			return {"kind": "goal", "id": "rebuild_" + goal[1],
				"text": "Rebuild the %s: %s" % [what, StrongholdRules.effect_text(goal[1], 1).to_lower()],
				"short": "Rebuild the %s" % what, "cell": StrongholdRules.icon(goal[1], 1),
				"link": {"tab": "Stronghold", "building": goal[1]}}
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
