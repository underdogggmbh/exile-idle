class_name RevealRules
extends RefCounted
## What the screens show grows with the stronghold (docs/DESIGN.md, What you see). A new game shows only what
## the first steps need; tabs, counters, map places and whole systems appear when they start to matter, each
## announced once, and explained by a card the first time this PC sees it (IntroCard).
## Pure functions of the state, like the guide. The Stronghold keeps what was revealed in state.revealed, so
## nothing disappears again, and announces each reveal once. Games from before the shore start see everything.
## Only what is shown changes: every rule works the same whether its screen is revealed or not.

## Reveals in the order a player usually meets them. war_table, stronghold and tavern are tabs; provisions,
## timber, stone and iron are counters in the top bar; the rest are parts of screens.
const KEYS := ["war_table", "provisions", "timber", "stronghold", "tavern", "keep_going", "workers", "perks",
	"goals", "elements", "stone", "iron", "raids", "stash", "skills", "expeditions", "regions"]
## The tab each revealed tab key stands for.
const TABS := {"war_table": "War Table", "stronghold": "Stronghold", "tavern": "Tavern"}
## What the news says when something appears ("" stays quiet: a counter, or something its own news covers),
## and where clicking the news goes.
const NEWS := {
	"war_table": ["The war table is open: the drowned on the wreck are your first fight.", {"tab": "War Table", "location": "shore"}],
	"stronghold": ["The stronghold is open: rebuild the fort, then put up new buildings.", {"tab": "Stronghold"}],
	"tavern": ["The tavern is going up again. Soon people come looking for work.", {"tab": "Tavern"}],
	"raids": ["You are big enough to be noticed: places you raid may now strike back. Watch the walls.",
		{"tab": "Stronghold", "building": "walls"}],
	"expeditions": ["Expeditions: a PoE2 waystone now opens a one-time trip to far lands.", {"tab": "War Table", "expeditions": true}],
	"regions": ["Beyond the Borderlands: the war table shows the regions that lie further out.", {"tab": "War Table"}],
}


## True when this game started on the shore (the story); older starts see everything from the beginning.
static func gradual(state: Dictionary) -> bool:
	return str(state.get("start", "classic")) == "shore"


## Whether a part of the game is on screen now.
static func shown(state: Dictionary, key: String) -> bool:
	if not gradual(state):
		return true
	return key in state.get("revealed", [])


## Whether a part of the game should appear now (state.revealed then keeps it).
static func due(state: Dictionary, key: String) -> bool:
	var stats: Dictionary = state.stats
	var keep := StrongholdRules.keep_level(state)
	match key:
		"war_table", "provisions":
			return int(stats.get("equips", 0)) > 0 or int(stats.get("runs_sent", 0)) > 0 or not state.runs.is_empty()
		"timber":
			return int(state.resources.get("timber", 0)) > 0 or due(state, "stronghold")
		"stronghold":
			return int(stats.get("reports_read", 0)) > 0 or int(stats.get("plots_built", 0)) > 0 or keep >= 2 \
				or not StrongholdRules.is_ruin(state, "tavern") or not state.buildings.get("tavern", {}).get("build", {}).is_empty()
		"tavern":
			return GuideRules.step_done(state, "tavern")
		"keep_going":
			return GuideRules.step_done(state, "hire")
		"workers":
			return state.buildings.values().any(func(b: Dictionary) -> bool:
				return StrongholdRules.BUILDINGS.get(b.kind, {}).has("makes"))
		"perks":
			return state.fighters.values().any(func(f: Dictionary) -> bool: return int(f.level) >= 2)
		"goals":
			return GuideRules.current(state).kind != "step"
		"elements":
			return RaidRules.strongest_taken(state) >= 2
		"stone":
			return keep >= 2 or int(state.resources.get("stone", 0)) > 0 \
				or state.buildings.values().any(func(b: Dictionary) -> bool: return b.kind == "quarry")
		"iron":
			return keep >= 2 or int(state.resources.get("iron", 0)) > 0
		"raids":
			return keep >= RaidRules.KEEP_NEEDED or not state.raid.incoming.is_empty() or int(state.raid.held) + int(state.raid.lost) > 0
		"stash":
			return state.armory.values().any(func(i: Dictionary) -> bool:
				return ItemStats.category(i) in ["gem", "currency", "waystone", "other"])
		"skills":
			return not StrongholdRules.single(state, "library").is_empty() \
				or state.fighters.values().any(func(f: Dictionary) -> bool: return not f.get("skill", {}).is_empty())
		"expeditions":
			return StrongholdRules.level(state, "war_table") >= 2 or state.armory.values().any(func(i: Dictionary) -> bool:
				return WorldRules.is_waystone(i))
		"regions":
			return StrongholdRules.level(state, "war_table") >= 2 or RaidRules.strongest_taken(state) >= 6
	return true


## The keys that are due but not revealed yet, in order.
static func newly_due(state: Dictionary) -> Array:
	if not gradual(state):
		return []
	var have: Array = state.get("revealed", [])
	return KEYS.filter(func(key: String) -> bool: return not key in have and due(state, key))


## How far the map reaches: places up to this tier are on it. One tier past the strongest place taken, so the
## map grows as the company does. Tier 1 (the wreck, Millbrook) from the start.
static func map_tier(state: Dictionary) -> int:
	if not gradual(state):
		return 99
	return maxi(int(state.get("map_tier", 1)), RaidRules.strongest_taken(state) + 1)


## Whether a place is on the war table's map yet.
static func place_seen(state: Dictionary, location_id: String) -> bool:
	var loc: Dictionary = WorldRules.LOCATIONS.get(location_id, {})
	if loc.is_empty():
		return false
	if int(loc.tier) <= map_tier(state):
		return true
	return int(state.world.get(location_id, {}).get("beaten", 0)) > 0 \
		or state.runs.values().any(func(run: Dictionary) -> bool: return run.get("location", "") == location_id)


## Whether a building kind shows in the build list. During the first steps only what the keep allows now; after
## them also what its next stage adds (shown locked, as something to aim for). Later buildings appear as the
## keep grows.
static func kind_seen(state: Dictionary, kind: String) -> bool:
	if not gradual(state):
		return true
	var reach := StrongholdRules.keep_level(state) + (1 if shown(state, "goals") else 0)
	return StrongholdRules.keep_needed(kind, 1) <= reach


## Whether a tab shows in the top bar.
static func tab_shown(state: Dictionary, tab: String) -> bool:
	for key in TABS:
		if TABS[key] == tab:
			return shown(state, key)
	return true
