class_name WorldRules
extends RefCounted
## Enemy types, the three regions and their places, and waystone expeditions.
## Functions that take a "location" accept a place id or a place Dictionary (expeditions are not in LOCATIONS).

## Base numbers at tier 1. "damage" is damage per second by type; "spell" hits can't be evaded.
## icon is a 1-Bit Pack cell.
const ENEMIES := {
	# The drowned: the shore below the stronghold, where the story starts. Weak and slow, they hit nobody hard.
	"drowned": {"name": "Drowned", "row": "front", "life": 16, "damage": {"physical": 2.0}, "accuracy": 50, "armour": 0, "evasion": 0, "resists": {"cold": 30}, "icon": Vector2i(27, 6)},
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
	# The Ashen Marches: fire and chaos.
	"ash_hound": {"name": "Ash Hound", "row": "front", "life": 24, "damage": {"physical": 2.5, "fire": 2.5}, "accuracy": 120, "armour": 0, "evasion": 100, "resists": {"fire": 40}, "icon": Vector2i(27, 7)},
	"cinder_imp": {"name": "Cinder Imp", "row": "back", "life": 18, "damage": {"fire": 5.5}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 60, "resists": {"fire": 60}, "icon": Vector2i(26, 6)},
	"ghoul": {"name": "Ghoul", "row": "front", "life": 32, "damage": {"physical": 3.0, "chaos": 2.0}, "accuracy": 90, "armour": 20, "evasion": 20, "resists": {"chaos": 40}, "icon": Vector2i(24, 6)},
	"golem": {"name": "Stone Golem", "row": "front", "life": 80, "damage": {"physical": 6.0}, "accuracy": 60, "armour": 200, "evasion": 0, "resists": {"fire": 20, "cold": 20, "lightning": 20}, "icon": Vector2i(24, 7)},
	"drake": {"name": "Drake", "row": "front", "life": 90, "damage": {"physical": 5.0, "fire": 5.0}, "accuracy": 130, "armour": 80, "evasion": 40, "resists": {"fire": 50}, "icon": Vector2i(28, 8)},
	"ash_lord": {"name": "Ash Lord", "row": "front", "life": 200, "damage": {"physical": 8.0, "fire": 8.0}, "accuracy": 150, "armour": 150, "evasion": 40, "resists": {"fire": 60, "cold": 20, "lightning": 20, "chaos": 30}, "icon": Vector2i(29, 0)},
	# The Frostspire Peaks: cold and lightning.
	"yeti": {"name": "Yeti", "row": "front", "life": 70, "damage": {"physical": 6.0, "cold": 2.0}, "accuracy": 100, "armour": 40, "evasion": 20, "resists": {"cold": 50}, "icon": Vector2i(28, 6)},
	"frost_bear": {"name": "Frost Bear", "row": "front", "life": 55, "damage": {"physical": 6.0}, "accuracy": 110, "armour": 30, "evasion": 30, "resists": {"cold": 40}, "icon": Vector2i(30, 8)},
	"ice_wraith": {"name": "Ice Wraith", "row": "back", "life": 22, "damage": {"cold": 6.0}, "spell": true, "accuracy": 0, "armour": 0, "evasion": 60, "resists": {"cold": 60, "chaos": 30}, "icon": Vector2i(24, 8)},
	"frost_king": {"name": "The Frost King", "row": "front", "life": 260, "damage": {"physical": 8.0, "cold": 10.0}, "accuracy": 160, "armour": 200, "evasion": 40, "resists": {"cold": 70, "fire": 20, "lightning": 40, "chaos": 30}, "icon": Vector2i(27, 3)},
}

## How enemies grow per tier.
const LIFE_GROWTH := 1.42
const DAMAGE_GROWTH := 1.36
const DEFENCE_GROWTH := 1.35
const ACCURACY_PER_TIER := 30

## The three regions. A region opens when its "requires" place is taken and the war table reaches "war_table".
## home = where the road from the stronghold enters the region's map.
const REGIONS := {
	"borderlands": {"name": "The Borderlands", "home": Vector2i(2, 10), "requires": "", "war_table": 1,
		"text": "Farms, villages and bandits around your stronghold."},
	"marches": {"name": "The Ashen Marches", "home": Vector2i(1, 6), "requires": "redcliff", "war_table": 2,
		"text": "Burnt land east of Redcliff. Fire and chaos, richer loot, longer roads."},
	"peaks": {"name": "The Frostspire Peaks", "home": Vector2i(6, 12), "requires": "blackfort", "war_table": 3,
		"text": "Cold mountains at the end of the road. The Frost King waits at the top."},
}
const REGION_ORDER := ["borderlands", "marches", "peaks"]
## Castles that leave a banner for the trophy hall when taken.
const CASTLES := ["redcliff", "blackfort", "frostspire"]

## travel = minutes one way. loot = base amounts at full plunder. cell = position on the region's map
## (14 x 13 tiles). requires = a place you must take first. region = which map it is on.
## harmless = nobody there strikes back (no anger for raids on the stronghold). once = one fight only: taken,
## the place is picked clean for good (Stronghold.cleared).
const LOCATIONS := {
	"shore": {"name": "The Wreck", "kind": "shore", "tier": 1, "travel": 1, "cell": Vector2i(1, 8), "harmless": true, "once": true,
		"enemies": [["drowned", 2]], "loot": {"timber": 40, "provisions": 12, "gold": 8}, "captive": 0.0,
		"text": "Where your ship broke. The drowned still walk the beach, and the hull is good timber."},
	"millbrook": {"name": "Millbrook Farm", "kind": "farm", "tier": 1, "travel": 4, "cell": Vector2i(5, 9),
		"enemies": [["militia", 3]], "loot": {"gold": 25, "provisions": 30}, "captive": 0.3,
		"text": "A farm with more pitchforks than sense."},
	"toll_road": {"name": "Old Toll Road", "kind": "caravan", "tier": 2, "travel": 6, "cell": Vector2i(8, 11),
		"enemies": [["bandit", 2], ["archer", 1]], "loot": {"gold": 60, "iron": 5, "provisions": 10}, "captive": 0.2,
		"text": "Merchants pay the toll. Bandits collect it."},
	"wolfwood": {"name": "Wolfwood", "kind": "forest", "tier": 2, "travel": 7, "cell": Vector2i(3, 5),
		"enemies": [["wolf", 4]], "loot": {"provisions": 25, "timber": 25}, "captive": 0.0,
		"text": "Good timber. Hungry wolves."},
	"ashford": {"name": "Ashford Village", "kind": "village", "tier": 3, "travel": 9, "cell": Vector2i(9, 8),
		"enemies": [["militia", 3], ["archer", 2], ["hedge_mage", 1]], "loot": {"gold": 80, "provisions": 30, "timber": 10}, "captive": 0.5,
		"text": "The village hedge mage throws fire. Bring fire resistance."},
	"hideout": {"name": "Bandit Hideout", "kind": "camp", "tier": 4, "travel": 12, "cell": Vector2i(12, 10),
		"enemies": [["bandit", 3], ["archer", 2], ["brute", 1]], "loot": {"gold": 140, "iron": 15, "provisions": 10}, "captive": 0.4,
		"text": "Everything stolen on the toll road ends up here."},
	"crypt": {"name": "Sunken Crypt", "kind": "ruins", "tier": 5, "travel": 15, "cell": Vector2i(6, 3),
		"enemies": [["skeleton", 4], ["cultist", 1]], "loot": {"gold": 100, "iron": 20, "stone": 25}, "captive": 0.0,
		"text": "Skeletons shrug off cold. A cultist deals chaos damage from the back."},
	"stonewatch": {"name": "Stonewatch Tower", "kind": "tower", "tier": 6, "travel": 18, "cell": Vector2i(10, 4),
		"enemies": [["knight", 2], ["archer", 2], ["storm_caller", 1]], "loot": {"gold": 160, "stone": 40, "timber": 20}, "captive": 0.3,
		"text": "Heavily armoured knights. Elemental damage gets through armour."},
	"redcliff": {"name": "Redcliff Keep", "kind": "castle", "tier": 7, "travel": 25, "cell": Vector2i(12, 1), "requires": "stonewatch",
		"enemies": [["knight", 2], ["brute", 2], ["hedge_mage", 1], ["frost_witch", 1], ["warlord", 1]],
		"loot": {"gold": 400, "iron": 40, "stone": 40, "provisions": 40}, "captive": 0.6,
		"text": "The rival lord of the Borderlands. Take it to open the road east."},

	# The Ashen Marches
	"cinder_mill": {"name": "Cinder Mill", "kind": "farm", "tier": 7, "travel": 14, "cell": Vector2i(3, 9), "region": "marches",
		"enemies": [["militia", 3], ["ash_hound", 2], ["cultist", 1]], "loot": {"gold": 140, "provisions": 60}, "captive": 0.4,
		"text": "A mill that still grinds, guarded by hounds that never cool down."},
	"ash_road": {"name": "The Ash Road", "kind": "caravan", "tier": 8, "travel": 16, "cell": Vector2i(5, 3), "region": "marches",
		"enemies": [["bandit", 3], ["archer", 2], ["cinder_imp", 1]], "loot": {"gold": 200, "iron": 25}, "captive": 0.2,
		"text": "Caravans still risk the road. So do the bandits."},
	"charnel_pits": {"name": "Charnel Pits", "kind": "ruins", "tier": 8, "travel": 18, "cell": Vector2i(8, 10), "region": "marches",
		"enemies": [["skeleton", 3], ["ghoul", 2], ["cultist", 1]], "loot": {"gold": 80, "stone": 60, "iron": 30}, "captive": 0.0,
		"text": "Ghouls hit with chaos. Chaos resistance helps a lot here."},
	"smokewood": {"name": "Smokewood", "kind": "forest", "tier": 9, "travel": 20, "cell": Vector2i(9, 5), "region": "marches",
		"enemies": [["ash_hound", 4], ["cinder_imp", 2]], "loot": {"timber": 90, "provisions": 40}, "captive": 0.0,
		"text": "A forest that smoulders but never burns down. Lots of fire."},
	"ember_village": {"name": "Ember Village", "kind": "village", "tier": 9, "travel": 22, "cell": Vector2i(11, 9), "region": "marches",
		"enemies": [["militia", 3], ["hedge_mage", 2], ["cinder_imp", 1]], "loot": {"gold": 220, "timber": 30, "provisions": 50},
		"captive": 0.6, "text": "Fire mages teach the villagers. Bring fire resistance."},
	"obsidian_quarry": {"name": "Obsidian Quarry", "kind": "mine", "tier": 10, "travel": 24, "cell": Vector2i(12, 3), "region": "marches",
		"enemies": [["golem", 2], ["ghoul", 2], ["archer", 2]], "loot": {"gold": 100, "stone": 90, "iron": 50}, "captive": 0.3,
		"text": "Stone golems with thick armour. Elemental damage gets through."},
	"blackfort": {"name": "Blackfort", "kind": "castle", "tier": 11, "travel": 24, "cell": Vector2i(8, 1), "region": "marches",
		"requires": "obsidian_quarry",
		"enemies": [["knight", 2], ["golem", 1], ["drake", 1], ["cinder_imp", 2], ["ash_lord", 1]],
		"loot": {"gold": 600, "iron": 80, "stone": 80, "timber": 80}, "captive": 0.6,
		"text": "The Ash Lord's fortress. Take it to open the road into the mountains."},

	# The Frostspire Peaks
	"pass_camp": {"name": "Pass Camp", "kind": "camp", "tier": 10, "travel": 26, "cell": Vector2i(3, 9), "region": "peaks",
		"enemies": [["bandit", 3], ["archer", 2], ["yeti", 1]], "loot": {"gold": 260, "provisions": 60, "iron": 30}, "captive": 0.4,
		"text": "Bandits who charge for the mountain pass."},
	"ice_caves": {"name": "Ice Caves", "kind": "cave", "tier": 11, "travel": 28, "cell": Vector2i(2, 4), "region": "peaks",
		"enemies": [["ice_wraith", 3], ["frost_bear", 2]], "loot": {"gold": 150, "stone": 80, "iron": 40}, "captive": 0.0,
		"text": "Wraiths throw cold that ignores evasion. Cold resistance helps."},
	"stormhold": {"name": "Stormhold", "kind": "village", "tier": 11, "travel": 28, "cell": Vector2i(9, 9), "region": "peaks",
		"enemies": [["militia", 3], ["storm_caller", 2], ["knight", 1]], "loot": {"gold": 320, "timber": 60, "provisions": 60},
		"captive": 0.6, "text": "A village under the storm. Lightning hits hard."},
	"glacier_mine": {"name": "Glacier Mine", "kind": "mine", "tier": 12, "travel": 32, "cell": Vector2i(11, 4), "region": "peaks",
		"enemies": [["yeti", 2], ["golem", 2], ["frost_witch", 1]], "loot": {"gold": 150, "stone": 120, "iron": 100}, "captive": 0.3,
		"text": "Iron under the ice, and things that guard it."},
	"thunder_spire": {"name": "Thunder Spire", "kind": "tower", "tier": 13, "travel": 34, "cell": Vector2i(6, 5), "region": "peaks",
		"enemies": [["knight", 2], ["storm_caller", 2], ["drake", 1]], "loot": {"gold": 400, "stone": 80, "iron": 60}, "captive": 0.3,
		"text": "Storm callers on a tower of knights. The last step before the Frostspire."},
	"frostspire": {"name": "The Frostspire", "kind": "castle", "tier": 14, "travel": 34, "cell": Vector2i(7, 1), "region": "peaks",
		"requires": "thunder_spire",
		"enemies": [["frost_king", 1], ["knight", 2], ["frost_witch", 2], ["yeti", 2]],
		"loot": {"gold": 1200, "iron": 150, "stone": 150, "timber": 100}, "captive": 0.0,
		"text": "The Frost King's castle. The last fight of the weekend."},
}
const HOME_CELL := Vector2i(2, 10)
## Waystone tier 1 to 16 becomes an expedition of this tier and up.
const EXPEDITION_BASE_TIER := 4

## Tiles for location markers on the war table map.
const KIND_ICONS := {
	"farm": Vector2i(1, 20), "caravan": Vector2i(8, 6), "forest": Vector2i(2, 1), "village": Vector2i(0, 19),
	"camp": Vector2i(7, 20), "ruins": Vector2i(1, 14), "tower": Vector2i(2, 19), "castle": Vector2i(5, 19),
	"mine": Vector2i(1, 11), "cave": Vector2i(12, 1), "expedition": Vector2i(46, 5), "shore": Vector2i(9, 19),
}

## Plunder: a place gives full loot at 1.0. Each victory takes PLUNDER_TAKEN, and it recovers over time.
const PLUNDER_TAKEN := 0.45
const PLUNDER_FLOOR := 0.2
const PLUNDER_RECOVERY_PER_HOUR := 0.3
const FIGHT_MINUTES := 1.0
const XP_PER_TIER := 30.0
const MAX_ROUNDS := 40


## A place by id, or the place itself when an expedition Dictionary is passed in.
static func place(location: Variant) -> Dictionary:
	if location is Dictionary:
		return location
	return LOCATIONS.get(location, {})


## The place a run went to: its stored expedition, or the map location.
static func run_place(run: Dictionary) -> Dictionary:
	return run.get("place", LOCATIONS.get(run.get("location", ""), {}))


static func region_of(location_id: String) -> String:
	return LOCATIONS.get(location_id, {}).get("region", "borderlands")


static func region_locations(region: String) -> Array:
	return LOCATIONS.keys().filter(func(id: String) -> bool: return region_of(id) == region)


## The enemy group of a location, each enemy scaled to the location's tier, with expedition effects.
static func enemy_group(location: Variant) -> Array:
	var loc := place(location)
	var effects: Dictionary = loc.get("effects", {})
	var out: Array = []
	for entry in loc.enemies:
		for i in int(entry[1]):
			var e := scaled_enemy(entry[0], loc.tier)
			if not effects.is_empty():
				_apply_effects(e, effects)
			out.append(e)
	return out


static func _apply_effects(e: Dictionary, effects: Dictionary) -> void:
	e.life *= 1.0 + float(effects.get("life", 0.0))
	var hit := 1.0 + float(effects.get("damage", 0.0))
	var base := 0.0
	for kind in e.damage:
		e.damage[kind] *= hit
		base += e.damage[kind]
	for kind in effects.get("extra", {}):
		e.damage[kind] = e.damage.get(kind, 0.0) + base * float(effects.extra[kind])
	e.armour *= 1.0 + float(effects.get("armour", 0.0))
	e.evasion *= 1.0 + float(effects.get("evasion", 0.0))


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
static func scout_report(location: Variant) -> Dictionary:
	var group := enemy_group(location)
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
static func run_minutes(location: Variant, move_speed: float) -> float:
	var travel: float = place(location).travel * 2.0
	travel /= 1.0 + clampf(move_speed, -50.0, 100.0) / 100.0
	return travel + FIGHT_MINUTES


## Provisions a warband needs for a run.
static func provisions_needed(location: Variant, warband_size: int) -> int:
	return warband_size * int(ceil(run_minutes(location, 0.0) / 10.0))


static func scout_cost(location: Variant) -> int:
	return 10 * int(place(location).tier)


static func scout_minutes(location: Variant) -> float:
	return 2.0 + place(location).tier


## Loot for a fight. plunder is how much the place still has, rarity is the warband's loot bonus.
static func roll_loot(location: Variant, outcome: String, plunder: float, rarity: float, rng: RandomNumberGenerator) -> Dictionary:
	var loc := place(location)
	var share: float = {"victory": 1.0, "retreat": 0.3}.get(outcome, 0.0)
	var loot := {}
	if share <= 0.0:
		return loot
	for key in loc.loot:
		var amount: float = loc.loot[key] * plunder * share * (1.0 + rarity / 100.0) * rng.randf_range(0.75, 1.25)
		if amount >= 1.0:
			loot[key] = roundi(amount)
	if outcome == "victory" and rng.randf() < float(loc.get("captive", 0.0)) * plunder:
		loot["captives"] = 1
	return loot


# --- Waystone expeditions -----------------------------------------------------

## What waystone mods do on an expedition: [regex, effect key, how much per point, words for the player].
## Effects: pack (more enemies and loot), life, damage, armour, evasion, extra_<type> (extra damage of a type),
## rarity (more loot), curse_res (your elemental resists), curse_damage (your damage).
const WAYSTONE_MODS := [
	["(\\d+)% increased (?:Magic |Rare )?(?:Monster )?Pack Size", "pack", 0.01, "%d%% more enemies, and more loot"],
	["(\\d+)% increased number of (?:Rare|Magic) Monsters", "pack", 0.005, "a few more enemies, and more loot"],
	["Area contains (\\d+) additional packs", "pack", 0.03, "more enemies, and more loot"],
	["Monsters have (\\d+)% (?:increased|more) (?:maximum )?Life", "life", 0.01, "enemies have %d%% more life"],
	["(\\d+)% (?:increased|more) Monster Damage", "damage", 0.01, "enemies deal %d%% more damage"],
	["Monsters deal (\\d+)% (?:increased|more) Damage", "damage", 0.01, "enemies deal %d%% more damage"],
	["Monsters have (\\d+)% increased (?:Attack|Cast|Attack and Cast) Speed", "damage", 0.005, "enemies attack faster"],
	["Monsters (?:deal|gain) (\\d+)% of (?:their )?(?:Physical )?Damage as Extra Fire", "extra_fire", 0.01, "enemies add fire damage"],
	["Monsters (?:deal|gain) (\\d+)% of (?:their )?(?:Physical )?Damage as Extra Cold", "extra_cold", 0.01, "enemies add cold damage"],
	["Monsters (?:deal|gain) (\\d+)% of (?:their )?(?:Physical )?Damage as Extra Lightning", "extra_lightning", 0.01, "enemies add lightning damage"],
	["Monsters (?:deal|gain) (\\d+)% of (?:their )?(?:Physical )?Damage as Extra Chaos", "extra_chaos", 0.01, "enemies add chaos damage"],
	["Monsters have (\\d+)% increased Armour", "armour", 0.01, "enemies have more armour"],
	["Monsters are Armoured", "armour", 0.5, "enemies have more armour"],
	["Monsters have (\\d+)% increased Evasion", "evasion", 0.01, "enemies dodge more"],
	["(\\d+)% increased (?:Rarity|Quantity) of Items", "rarity", 0.01, "more loot"],
	["^Item Rarity: \\+(\\d+)%", "rarity", 0.01, "more loot"],
	["^Item Quantity: \\+(\\d+)%", "rarity", 0.01, "more loot"],
	["^Monster Pack Size: \\+(\\d+)%", "pack", 0.01, "%d%% more enemies, and more loot"],
	["Cursed with Elemental Weakness", "curse_res", -20.0, "your fighters have 20% less fire, cold and lightning resistance"],
	["Cursed with Enfeeble", "curse_damage", -0.2, "your fighters deal 20% less damage"],
	["Cursed with Temporal Chains", "curse_damage", -0.1, "your fighters act slower"],
]


## A real waystone (Precursor Tablets share the stash category but are not trips).
static func is_waystone(item: Dictionary) -> bool:
	return str(item.get("item_class", "")).contains("Waystone")


## Turns a waystone item into a one-time expedition place. Same waystone, same expedition.
static func expedition(item: Dictionary) -> Dictionary:
	var waystone_tier := clampi(int(item.get("tier", 1)), 1, 16)
	var tier := EXPEDITION_BASE_TIER + ceili(waystone_tier * 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(item.get("raw", item.get("name", ""))))
	var effects := {"pack": 0.0, "life": 0.0, "damage": 0.0, "armour": 0.0, "evasion": 0.0, "rarity": 0.0, "extra": {}}
	var lines: Array = []
	var texts: Array = []
	for mod in item.get("mods", []):
		texts.append_array(str(mod.text).split("\n"))
	var mod_count := texts.size()
	for key in item.get("properties", {}):
		texts.append("%s: %s" % [key, item.properties[key]])
	# Property lines (Monster Pack Size, Item Rarity) are the totals of the mods. They only count when no mod
	# already gave that effect, so nothing counts twice.
	var from_mods := {}
	for i in texts.size():
		var line := str(texts[i]).strip_edges()
		if line == "" or line.begins_with("Waystone Drop Chance") or line.begins_with("Revives Available"):
			continue
		var found := _waystone_match(line)
		if i >= mod_count and not found.is_empty() and from_mods.has(found.key):
			continue
		var effect := _waystone_effect(line, effects)
		if i < mod_count and not found.is_empty():
			from_mods[found.key] = true
		if effect != "" or not line.contains(":"):
			lines.append({"text": line, "effect": effect if effect != "" else "no effect on an expedition"})

	var front: Array = ["bandit", "brute", "skeleton", "ash_hound", "ghoul", "wolf"] if tier < 9 \
		else ["knight", "golem", "drake", "yeti", "frost_bear", "ghoul"]
	var back: Array = ["archer", "hedge_mage", "cultist", "frost_witch"] if tier < 9 \
		else ["cinder_imp", "ice_wraith", "storm_caller", "frost_witch"]
	var size := roundi(5.0 * (1.0 + minf(float(effects.pack), 1.5)))
	var counts := {}
	for i in size:
		var pool := back if i % 3 == 2 else front
		var pick: String = pool[rng.randi() % pool.size()]
		counts[pick] = counts.get(pick, 0) + 1
	var enemies: Array = []
	for enemy_id in counts:
		enemies.append([enemy_id, counts[enemy_id]])

	var bonus := 1.0 + float(effects.pack) + float(effects.rarity)
	var loot := {"gold": roundi(45 * tier * bonus), "iron": roundi(5 * tier * bonus), "stone": roundi(5 * tier * bonus),
		"timber": roundi(4 * tier * bonus)}
	return {
		"id": "x" + str(item.get("id", "0")), "name": "Expedition: %s" % item.get("name", "Waystone"), "kind": "expedition",
		"tier": tier, "travel": 10 + tier, "enemies": enemies, "loot": loot, "captive": 0.0, "region": "far",
		"text": "A tier %d waystone opens the way to far lands. One trip, then the waystone is gone." % waystone_tier,
		"effects": effects, "lines": lines, "waystone": str(item.get("id", "")),
	}


## What an expedition's mods add up to, one entry per effect: [{"key", "amount", "text"}]. Two mods with the
## same effect show once, with their total.
static func expedition_effects(trip: Dictionary) -> Array:
	var effects: Dictionary = trip.get("effects", {})
	var out: Array = []
	var pct := func(v: float) -> int: return roundi(absf(v) * 100.0)
	var more := {"pack": "%d%% more enemies, and more loot", "life": "enemies have %d%% more life",
		"damage": "enemies deal %d%% more damage", "armour": "enemies have %d%% more armour",
		"evasion": "enemies dodge %d%% more", "rarity": "%d%% more loot"}
	for key in more:
		var amount := float(effects.get(key, 0.0))
		if amount > 0.0:
			out.append({"key": key, "amount": amount, "text": more[key] % pct.call(amount)})
	var extra: Dictionary = effects.get("extra", {})
	for kind in extra:
		if float(extra[kind]) > 0.0:
			out.append({"key": "extra_" + kind, "amount": float(extra[kind]),
				"text": "enemies add %d%% %s damage" % [pct.call(float(extra[kind])), kind]})
	if float(effects.get("curse_res", 0.0)) < 0.0:
		var res := float(effects.curse_res)
		out.append({"key": "curse_res", "amount": res,
			"text": "your fighters have %d%% less fire, cold and lightning resistance" % roundi(absf(res))})
	if float(effects.get("curse_damage", 0.0)) < 0.0:
		var dmg := float(effects.curse_damage)
		out.append({"key": "curse_damage", "amount": dmg, "text": "your fighters deal %d%% less damage" % pct.call(dmg)})
	return out


## Which WAYSTONE_MODS entry a line matches: {"key", "value"} or {}.
static func _waystone_match(line: String) -> Dictionary:
	for entry in WAYSTONE_MODS:
		var m := RegEx.create_from_string(entry[0]).search(line)
		if m != null:
			return {"key": entry[1], "value": m.get_string(1) if m.get_group_count() >= 1 else ""}
	return {}


## Adds one waystone line to the effects. Returns what it does, or "" if nothing.
static func _waystone_effect(line: String, effects: Dictionary) -> String:
	for entry in WAYSTONE_MODS:
		var m := RegEx.create_from_string(entry[0]).search(line)
		if m == null:
			continue
		var value := float(m.get_string(1)) if m.get_group_count() >= 1 and m.get_string(1) != "" else 1.0
		var amount := value * float(entry[2])
		var key: String = entry[1]
		if key.begins_with("extra_"):
			var kind := key.trim_prefix("extra_")
			effects.extra[kind] = float(effects.extra.get(kind, 0.0)) + amount
		else:
			effects[key] = float(effects.get(key, 0.0)) + amount
		var words: String = entry[3]
		return words % int(value) if words.contains("%d") else words
	return ""


## Your warband on an expedition with curses: lower resists or damage, on a copy of the stats.
static func cursed_warband(band: Array, location: Variant) -> Array:
	var effects: Dictionary = place(location).get("effects", {})
	var res := float(effects.get("curse_res", 0.0))
	var dmg := float(effects.get("curse_damage", 0.0))
	if res == 0.0 and dmg == 0.0:
		return band
	var out: Array = []
	for member in band:
		var copy: Dictionary = member.duplicate(true)
		for kind in ["fire", "cold", "lightning"]:
			copy.stats.resists[kind] = minf(75.0, float(copy.stats.resists_raw.get(kind, 0.0)) + res)
		if dmg != 0.0:
			for kind in copy.stats.hit_by_type:
				copy.stats.hit_by_type[kind] *= 1.0 + dmg
			copy.stats.dps *= 1.0 + dmg
		out.append(copy)
	return out
