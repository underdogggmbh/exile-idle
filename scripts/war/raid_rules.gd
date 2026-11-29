class_name RaidRules
extends RefCounted
## Raids on the stronghold: places you beat build up anger, and when it boils over they strike back.
## Fair to a second screen player: never while the game is closed (a raid on its way waits), always
## announced ahead (the walls decide how far), and never deadly. A lost raid costs a share of the
## stores and some wounds. Fighters at home and the walls defend; paying a tribute turns raiders back.
##
## state.raid = {"threat": {location_id: anger}, "incoming": {} or {"place", "source", "arrive", "seen"},
##   "last": clock when the last raid ended, "held": count, "lost": count}

const THREAT_LIMIT := 100.0
const THREAT_DECAY_PER_HOUR := 8.0
## No raids in the first hours, and a break after each one.
const FIRST_RAID_AFTER := 2.0 * 3600.0
const MIN_GAP := 3.0 * 3600.0
const KEEP_NEEDED := 2
## What raiders take when they break in: this share of gold and of every resource.
const LOSS_SHARE := 0.2
## Tribute: this share of what a lost attack would take (gold, and stores at half a gold each), at least
## the floor per tier. Fixed when the raiders set out.
const TRIBUTE_SHARE := 0.4
const TRIBUTE_FLOOR_PER_TIER := 10
## The walls "hold" when they win at least this share of simulated fights.
const HOLD_ENOUGH := 0.5
## At or above this the walls look safe.
const SAFE_HOLD := 0.85
const WALL_RESISTS := {"fire": 30, "cold": 50, "lightning": 50, "chaos": 75}
const DEFENSE_SAMPLES := 10


static func new_state() -> Dictionary:
	return {"threat": {}, "incoming": {}, "last": 0.0, "held": 0, "lost": 0}


## Anger a place gains when you beat it.
static func threat_for_win(tier: int) -> float:
	return 6.0 + 3.0 * tier


static func total_threat(state: Dictionary) -> float:
	var total := 0.0
	for location_id in state.raid.threat:
		total += float(state.raid.threat[location_id])
	return total


## The angriest place, or "".
static func angriest(state: Dictionary) -> String:
	var best := ""
	for location_id in state.raid.threat:
		if best == "" or float(state.raid.threat[location_id]) > float(state.raid.threat[best]):
			best = location_id
	return best


## Words for how angry the rivals are: [word, tone].
static func mood(state: Dictionary) -> Array:
	var share := total_threat(state) / THREAT_LIMIT
	if share >= 0.75:
		return ["Angry", "bad"]
	if share >= 0.4:
		return ["Restless", "warn"]
	return ["Calm", "good"]


## What the walls look like against raiders with this hold chance: [word, tone, shield].
## shield: "whole" (they hold), "cracked" (close), "split" (they may fall).
static func verdict(hold: float) -> Array:
	if hold >= SAFE_HOLD:
		return ["Holds", "good", "whole"]
	if hold >= HOLD_ENOUGH:
		return ["Close", "warn", "cracked"]
	return ["Falls", "bad", "split"]


static func walls(state: Dictionary) -> Dictionary:
	return StrongholdRules.info("walls", maxi(1, StrongholdRules.level(state, "walls")))


static func warning_minutes(state: Dictionary) -> float:
	return float(walls(state).warning)


static func has_watchtower(state: Dictionary) -> bool:
	return walls(state).watchtower


## Why no raid can start now, or "" when one can (if the anger is high enough).
static func quiet_reason(state: Dictionary) -> String:
	if StrongholdRules.keep_level(state) < KEEP_NEEDED:
		return "Raiders leave a camp alone. Attacks start once the keep is an Outpost."
	if float(state.clock) < FIRST_RAID_AFTER:
		return "No attacks in the first two hours."
	if float(state.raid.last) > 0.0 and float(state.clock) - float(state.raid.last) < MIN_GAP:
		return "The last attack was less than three hours ago. Rivals need time to regroup."
	return ""


## The raiders as a place Dictionary, so enemy_group, scout_report and difficulty work on it.
## strongest: the highest tier you have taken. Raiders come at least one tier under it, so attacks from a
## place you farm keep pace with the company instead of becoming free loot.
static func raid_place(source_id: String, strongest: int = 0) -> Dictionary:
	if not WorldRules.LOCATIONS.has(source_id):
		return {}
	var loc: Dictionary = WorldRules.LOCATIONS[source_id]
	var tier := maxi(int(loc.tier), strongest - 1)
	var text := "They want back what you took from %s." % loc.name
	if tier > int(loc.tier):
		text += " Word of your strength spread, so they came in force."
	return {
		"id": "raid_" + source_id, "name": "Raiders from %s" % loc.name, "kind": "raid", "tier": tier,
		"enemies": loc.enemies.duplicate(true), "loot": {"gold": 12 * tier, "iron": 3 * tier}, "captive": 0.0,
		"travel": 0, "region": loc.get("region", "borderlands"), "source": source_id,
		"text": text,
	}


## The highest tier of any place on the map you have taken.
static func strongest_taken(state: Dictionary) -> int:
	var best := 0
	for location_id in state.world:
		if int(state.world[location_id].beaten) > 0 and WorldRules.LOCATIONS.has(location_id):
			best = maxi(best, int(WorldRules.LOCATIONS[location_id].tier))
	return best


## What a lost attack would take right now, in gold (stores count half a gold each).
static func expected_loss(state: Dictionary) -> float:
	var stores := 0.0
	for key in StrongholdRules.RESOURCES:
		stores += float(state.resources.get(key, 0))
	return LOSS_SHARE * (maxf(float(state.gold), 0.0) + 0.5 * stores)


## The price to turn raiders back: less than losing, so paying is a real choice early and late.
static func tribute(state: Dictionary, place: Dictionary) -> int:
	return maxi(TRIBUTE_FLOOR_PER_TIER * (int(place.tier) + 1), roundi(TRIBUTE_SHARE * expected_loss(state)))


## The walls as a unit in the fight: the gate takes the melee hits, archers on top shoot back.
static func wall_unit(state: Dictionary) -> Dictionary:
	var w := walls(state)
	return {
		"id": "walls", "name": w.name, "row": "front", "kind": "wall",
		"stats": SkillRules.unit_stats(float(w.gate), float(w.armour), 0.0, float(w.archers), 300.0, WALL_RESISTS, "ranged"),
	}


## The defenders as a warband: melee in front, bows and spells behind.
static func defender_members(fighters: Array, stats_of: Callable) -> Array:
	var out: Array = []
	for f in fighters:
		var stats: Dictionary = stats_of.call(f.id)
		out.append({"id": f.id, "name": f.name, "row": "front" if stats.role == "melee" else "back", "stats": stats})
	return out


## Held means the raiders did not get through: they fell, or gave up before the walls did.
static func held(outcome: String) -> bool:
	return outcome != "defeat"


## Share of simulated fights the stronghold holds, with this warband and the walls.
static func hold_chance(band: Array, wall: Dictionary, enemies: Array) -> float:
	var rng := RandomNumberGenerator.new()
	var wins := 0
	for i in DEFENSE_SAMPLES:
		rng.seed = 4241 + i
		if held(Combat.simulate(band + [wall], enemies, rng).outcome):
			wins += 1
	return float(wins) / DEFENSE_SAMPLES
