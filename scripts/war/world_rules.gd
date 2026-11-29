class_name WorldRules
extends RefCounted
## Enemy types and the places the company can raid. Region 1 for now; regions 2 and 3 come later.

## Base numbers at tier 1. "damage" is damage per second by type; "spell" hits can't be evaded.
## icon is a 1-Bit Pack cell.
const ENEMIES := {
	"militia": {"name": "Militia", "row": "front", "life": 24, "damage": {"physical": 3.0}, "accuracy": 80, "armour": 10, "evasion": 20, "resists": {}, "icon": Vector2i(25, 0)},
	"bandit": {"name": "Bandit", "row": "front", "life": 30, "damage": {"physical": 4.0}, "accuracy": 100, "armour": 15, "evasion": 60, "resists": {}, "icon": Vector2i(27, 1)},
	"archer": {"name": "Archer", "row": "back", "life": 20, "damage": {"physical": 4.5}, "accuracy": 140, "armour": 0, "evasion": 80, "resists": {}, "icon": Vector2i(30, 1)},
	"wolf": {"name": "Wolf", "row": "front", "life": 22, "damage": {"physical": 4.0}, "accuracy": 120, "armour": 0, "evasion": 120, "resists": {}, "icon": Vector2i(31, 7)},
	"brute": {"name": "Brute", "row": "front", "life": 60, "damage": {"physical": 6.0}, "accuracy": 70, "armour": 80, "evasion": 0, "resists": {"fire": 10}, "icon": Vector2i(30, 6)},
	"hedge_mage": {"name": "Hedge Mage", "row": "back", "life": 22, "damage": {"fire": 5.0}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 30, "resists": {"fire": 30}, "icon": Vector2i(24, 2)},
	"frost_witch": {"name": "Frost Witch", "row": "back", "life": 22, "damage": {"cold": 5.0}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 30, "resists": {"cold": 30}, "icon": Vector2i(26, 2)},
	"storm_caller": {"name": "Storm Caller", "row": "back", "life": 22, "damage": {"lightning": 5.5}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 30, "resists": {"lightning": 30}, "icon": Vector2i(27, 2)},
	"cultist": {"name": "Cultist", "row": "back", "life": 26, "damage": {"chaos": 4.5}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 30, "resists": {"chaos": 30}, "icon": Vector2i(29, 2)},
	"skeleton": {"name": "Skeleton", "row": "front", "life": 28, "damage": {"physical": 3.5, "cold": 1.5}, "accuracy": 90, "armour": 40, "evasion": 10, "resists": {"cold": 40, "chaos": 20}, "icon": Vector2i(29, 6)},
	"knight": {"name": "Knight", "row": "front", "life": 70, "damage": {"physical": 7.0}, "accuracy": 130, "armour": 150, "evasion": 20, "resists": {"fire": 20, "cold": 20, "lightning": 20}, "icon": Vector2i(31, 0)},
	"warlord": {"name": "Warlord", "row": "front", "life": 220, "damage": {"physical": 12.0, "fire": 4.0}, "accuracy": 150, "armour": 200, "evasion": 40, "resists": {"fire": 30, "cold": 30, "lightning": 30, "chaos": 20}, "icon": Vector2i(31, 1)},
}

## How enemies grow per tier.
const LIFE_GROWTH := 1.42
const DAMAGE_GROWTH := 1.36
const DEFENCE_GROWTH := 1.35
const ACCURACY_PER_TIER := 30

## Region 1: The Borderlands. travel = minutes one way. loot = base amounts at full plunder.
## cell = position on the war table map (16 x 13 tiles). requires = a place you must beat first.
const LOCATIONS := {
	"millbrook": {"name": "Millbrook Farm", "kind": "farm", "tier": 1, "travel": 4, "cell": Vector2i(5, 9),
		"enemies": [["militia", 3]], "loot": {"gold": 25, "provisions": 30}, "captive": 0.3,
		"text": "A farm with more pitchforks than sense."},
	"toll_road": {"name": "Old Toll Road", "kind": "caravan", "tier": 2, "travel": 6, "cell": Vector2i(8, 11),
		"enemies": [["bandit", 2], ["archer", 1]], "loot": {"gold": 60, "iron": 5, "provisions": 10}, "captive": 0.2,
		"text": "Merchants pay the toll. Bandits collect it."},
	"wolfwood": {"name": "Wolfwood", "kind": "forest", "tier": 2, "travel": 7, "cell": Vector2i(3, 5),
		"enemies": [["wolf", 4]], "loot": {"provisions": 25, "timber": 25}, "captive": 0.0,
		"text": "Good timber. Hungry wolves."},
	"ashford": {"name": "Ashford Village", "kind": "village", "tier": 3, "travel": 9, "cell": Vector2i(10, 8),
		"enemies": [["militia", 3], ["archer", 2], ["hedge_mage", 1]], "loot": {"gold": 80, "provisions": 30, "timber": 10}, "captive": 0.5,
		"text": "The village hedge mage throws fire. Bring fire resistance."},
	"hideout": {"name": "Bandit Hideout", "kind": "camp", "tier": 4, "travel": 12, "cell": Vector2i(13, 10),
		"enemies": [["bandit", 3], ["archer", 2], ["brute", 1]], "loot": {"gold": 140, "iron": 15, "provisions": 10}, "captive": 0.4,
		"text": "Everything stolen on the toll road ends up here."},
	"crypt": {"name": "Sunken Crypt", "kind": "ruins", "tier": 5, "travel": 15, "cell": Vector2i(6, 3),
		"enemies": [["skeleton", 4], ["cultist", 1]], "loot": {"gold": 100, "iron": 20, "stone": 25}, "captive": 0.0,
		"text": "Skeletons shrug off cold. A cultist deals chaos damage from the back."},
	"stonewatch": {"name": "Stonewatch Tower", "kind": "tower", "tier": 6, "travel": 18, "cell": Vector2i(11, 4),
		"enemies": [["knight", 2], ["archer", 2], ["storm_caller", 1]], "loot": {"gold": 160, "stone": 40, "timber": 20}, "captive": 0.3,
		"text": "Heavily armoured knights. Elemental damage gets through armour."},
	"redcliff": {"name": "Redcliff Keep", "kind": "castle", "tier": 7, "travel": 25, "cell": Vector2i(14, 2), "requires": "stonewatch",
		"enemies": [["knight", 2], ["brute", 2], ["hedge_mage", 1], ["frost_witch", 1], ["warlord", 1]],
		"loot": {"gold": 400, "iron": 40, "stone": 40, "provisions": 40}, "captive": 0.6,
		"text": "The rival lord of the Borderlands. Take it to open the road east."},
}
const HOME_CELL := Vector2i(2, 10)

## Tiles for location markers on the war table map.
const KIND_ICONS := {
	"farm": Vector2i(1, 20), "caravan": Vector2i(14, 13), "forest": Vector2i(2, 1), "village": Vector2i(0, 19),
	"camp": Vector2i(7, 20), "ruins": Vector2i(1, 14), "tower": Vector2i(2, 19), "castle": Vector2i(5, 19),
}

## Plunder: a place gives full loot at 1.0. Each victory takes PLUNDER_TAKEN, and it recovers over time.
const PLUNDER_TAKEN := 0.45
const PLUNDER_FLOOR := 0.2
const PLUNDER_RECOVERY_PER_HOUR := 0.3
const FIGHT_MINUTES := 1.0
const XP_PER_TIER := 30.0
const MAX_ROUNDS := 40


## The enemy group of a location, each enemy scaled to the location's tier.
static func enemy_group(location_id: String) -> Array:
	var loc: Dictionary = LOCATIONS[location_id]
	var out: Array = []
	for entry in loc.enemies:
		for i in int(entry[1]):
			out.append(scaled_enemy(entry[0], loc.tier))
	return out


static func scaled_enemy(enemy_id: String, tier: int) -> Dictionary:
	var base: Dictionary = ENEMIES[enemy_id]
	var steps := tier - 1
	var damage := {}
	for kind in base.damage:
		damage[kind] = base.damage[kind] * pow(DAMAGE_GROWTH, steps)
	return {
		"id": enemy_id,
		"name": base.name,
		"row": base.row,
		"life": base.life * pow(LIFE_GROWTH, steps),
		"damage": damage,
		"spell": base.get("spell", false),
		"accuracy": base.accuracy + ACCURACY_PER_TIER * steps,
		"armour": base.armour * pow(DEFENCE_GROWTH, steps),
		"evasion": base.evasion * pow(DEFENCE_GROWTH, steps),
		"resists": base.resists.duplicate(),
		"icon": base.icon,
	}


## What scouts report: how many of each enemy, and the share of each damage type.
static func scout_report(location_id: String) -> Dictionary:
	var group := enemy_group(location_id)
	var counts := {}
	var damage := {}
	var total := 0.0
	var armour := 0.0
	var evasion := 0.0
	var life := 0.0
	for e in group:
		counts[e.name] = counts.get(e.name, 0) + 1
		for kind in e.damage:
			damage[kind] = damage.get(kind, 0.0) + e.damage[kind]
			total += e.damage[kind]
		armour += e.armour
		evasion += e.evasion
		life += e.life
	var shares := {}
	for kind in damage:
		shares[kind] = damage[kind] / maxf(total, 0.001)
	return {
		"counts": counts, "damage_shares": shares, "damage_per_second": total, "total_life": life,
		"armour": armour / group.size(), "evasion": evasion / group.size(),
	}


## Real minutes for the whole run, there and back, with the warband's travel speed.
static func run_minutes(location_id: String, move_speed: float) -> float:
	var travel: float = LOCATIONS[location_id].travel * 2.0
	travel /= 1.0 + clampf(move_speed, -50.0, 100.0) / 100.0
	return travel + FIGHT_MINUTES


## Provisions a warband needs for a run.
static func provisions_needed(location_id: String, warband_size: int) -> int:
	return warband_size * int(ceil(run_minutes(location_id, 0.0) / 10.0))


static func scout_cost(location_id: String) -> int:
	return 10 * int(LOCATIONS[location_id].tier)


static func scout_minutes(location_id: String) -> float:
	return 2.0 + LOCATIONS[location_id].tier


## Loot for a fight. plunder is how much the place still has, rarity is the warband's loot bonus.
static func roll_loot(location_id: String, outcome: String, plunder: float, rarity: float, rng: RandomNumberGenerator) -> Dictionary:
	var share: float = {"victory": 1.0, "retreat": 0.3}.get(outcome, 0.0)
	var loot := {}
	if share <= 0.0:
		return loot
	for key in LOCATIONS[location_id].loot:
		var amount: float = LOCATIONS[location_id].loot[key] * plunder * share * (1.0 + rarity / 100.0) * rng.randf_range(0.75, 1.25)
		if amount >= 1.0:
			loot[key] = roundi(amount)
	if outcome == "victory" and rng.randf() < LOCATIONS[location_id].captive * plunder:
		loot["captives"] = 1
	return loot
