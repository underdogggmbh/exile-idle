class_name Progression
extends RefCounted
## Fighter growth and setbacks: XP, levels, perks, training focus and wounds.
## All times are in game seconds (Stronghold.state.clock).

const MAX_LEVEL := 20
## XP from drilling in the barracks, per game hour, for idle fighters.
const DRILL_XP_PER_HOUR := 12.0
const LIFE_PER_LEVEL_BONUS := 0 ## life per level lives in FighterStats.LIFE_PER_LEVEL
const ATTRIBUTE_PER_LEVEL := 3 ## goes to the training focus
const PERK_CHOICES := 3

## Perks use the same stat keys as gear and traits.
const PERKS := {
	"colossus": {"name": "Colossus", "text": "+12% maximum life", "stats": {"life_inc": 12}},
	"duelist": {"name": "Duelist", "text": "+10% attack speed", "stats": {"inc_attack_speed": 10}},
	"arcanist": {"name": "Arcanist", "text": "+18% spell damage", "stats": {"inc_spell": 18}},
	"brute_force": {"name": "Brute Force", "text": "+15% physical damage", "stats": {"inc_physical": 15}},
	"sharpshooter": {"name": "Sharpshooter", "text": "+18% projectile damage", "stats": {"inc_projectile": 18}},
	"bulwark": {"name": "Bulwark", "text": "+25% armour, +5% block", "stats": {"armour_inc": 25, "block_flat": 5}},
	"dodger": {"name": "Dodger", "text": "+25% evasion", "stats": {"evasion_inc": 25}},
	"warded": {"name": "Warded", "text": "+8% to all elemental resistances", "stats": {"all_res": 8}},
	"hardened": {"name": "Hardened", "text": "+12% chaos resistance", "stats": {"chaos_res": 12}},
	"killer": {"name": "Killer Instinct", "text": "+40% critical hit chance", "stats": {"inc_crit": 40}},
	"pathfinder": {"name": "Pathfinder", "text": "+12% travel speed", "stats": {"move_speed": 12}},
	"scavenger": {"name": "Scavenger", "text": "+15% loot", "stats": {"rarity": 15}},
	"quick_healer": {"name": "Quick Healer", "text": "Wounds heal 30% faster", "stats": {"wound_recovery": 30}},
	"bloodthirst": {"name": "Bloodthirst", "text": "+10 life per kill", "stats": {"life_on_kill": 10}},
}

## [name, stats while wounded, base minutes]. Serious wounds come from going down in a fight.
const LIGHT_WOUNDS := [
	["Bruised ribs", {"life_inc": -10}, 25],
	["Sprained wrist", {"inc_attack_speed": -10, "inc_cast_speed": -10}, 25],
	["Black eye", {"accuracy_inc": -20}, 20],
	["Twisted ankle", {"move_speed": -15}, 30],
]
const SERIOUS_WOUNDS := [
	["Broken arm", {"inc_attack_speed": -25, "inc_cast_speed": -25}, 90],
	["Deep cut", {"life_inc": -20}, 75],
	["Concussion", {"inc_spell": -25, "accuracy_inc": -25}, 70],
	["Cracked ribs", {"life_inc": -15, "armour_inc": -20}, 80],
	["Burns", {"fire_res": -20, "life_inc": -10}, 60],
	["Poisoned", {"chaos_res": -20, "life_inc": -10}, 60],
]


static func xp_to_next(level: int) -> int:
	return 100 * level + 25 * level * level


## Adds XP and returns how many levels were gained. Level ups raise the training focus
## and queue a perk choice.
static func add_xp(fighter: Dictionary, amount: float, rng: RandomNumberGenerator) -> int:
	if fighter.level >= MAX_LEVEL:
		return 0
	fighter.xp += amount
	var gained := 0
	while fighter.level < MAX_LEVEL and fighter.xp >= xp_to_next(fighter.level):
		fighter.xp -= xp_to_next(fighter.level)
		fighter.level += 1
		gained += 1
		var focus: String = fighter.get("focus", "str")
		fighter.attributes[focus] += ATTRIBUTE_PER_LEVEL
		fighter.perk_choices.append(roll_perks(fighter, rng))
	return gained


static func roll_perks(fighter: Dictionary, rng: RandomNumberGenerator) -> Array:
	var pool: Array = PERKS.keys().filter(func(p: String) -> bool: return not p in fighter.perks)
	var picks: Array = []
	while picks.size() < PERK_CHOICES and not pool.is_empty():
		var pick: String = pool[rng.randi() % pool.size()]
		pool.erase(pick)
		picks.append(pick)
	return picks


## Stats from perks and an active wound, merged like gear.
static func bonus_stats(fighter: Dictionary) -> Dictionary:
	var out := {}
	for perk_id in fighter.get("perks", []):
		_merge(out, PERKS.get(perk_id, {}).get("stats", {}))
	if is_wounded(fighter):
		_merge(out, fighter.wound.get("stats", {}))
	return out


static func is_wounded(fighter: Dictionary) -> bool:
	return not fighter.get("wound", {}).is_empty()


## A wound for a fighter who went down (serious) or got badly hurt but stayed up (light).
static func make_wound(serious: bool, clock: float, recovery: float, rng: RandomNumberGenerator) -> Dictionary:
	var table: Array = SERIOUS_WOUNDS if serious else LIGHT_WOUNDS
	var pick: Array = table[rng.randi() % table.size()]
	var minutes: float = pick[2] * rng.randf_range(0.8, 1.3)
	minutes /= 1.0 + recovery / 100.0
	return {"name": pick[0], "stats": pick[1], "start": clock, "until": clock + minutes * 60.0, "serious": serious}


static func _merge(into: Dictionary, add: Dictionary) -> void:
	for key in add:
		into[key] = into.get(key, 0.0) + float(add[key])
