class_name CompanyRules
extends RefCounted
## Fighters: backgrounds, traits, names, gear slots, equip rules and recruit generation.
## Fighters are plain Dictionaries inside Stronghold.state so they save as JSON.

const SLOTS := ["weapon", "offhand", "helmet", "body", "gloves", "boots", "amulet", "ring1", "ring2", "belt", "flask1", "flask2"]

const SLOT_NAMES := {
	"weapon": "Weapon", "offhand": "Off hand", "helmet": "Helmet", "body": "Body armour",
	"gloves": "Gloves", "boots": "Boots", "amulet": "Amulet", "ring1": "Ring", "ring2": "Ring",
	"belt": "Belt", "flask1": "Flask", "flask2": "Flask",
}

## Which slots an item class can go into.
const CLASS_SLOTS := {
	"Helmets": ["helmet"], "Body Armours": ["body"], "Gloves": ["gloves"], "Boots": ["boots"],
	"Amulets": ["amulet"], "Rings": ["ring1", "ring2"], "Belts": ["belt"],
	"Shields": ["offhand"], "Bucklers": ["offhand"], "Foci": ["offhand"], "Quivers": ["offhand"],
	"Life Flasks": ["flask1", "flask2"], "Mana Flasks": ["flask1", "flask2"], "Charms": ["flask1", "flask2"],
}

## Requirements are scaled down so fighters can wear what drops while you level in PoE2.
const REQUIREMENT_SCALE := 0.5

## Starting attributes are ranges [min, max]. Wage is gold per hour.
const BACKGROUNDS := {
	"farmhand": {"name": "Farmhand", "str": [18, 28], "dex": [8, 14], "int": [6, 10], "life": [52, 60], "wage": [8, 12], "fee": 40,
		"text": "Strong from years in the fields. Cheap and sturdy."},
	"poacher": {"name": "Poacher", "str": [10, 16], "dex": [20, 30], "int": [8, 12], "life": [45, 52], "wage": [10, 14], "fee": 55,
		"text": "Knows bows and how not to get caught."},
	"hedge_knight": {"name": "Hedge Knight", "str": [26, 36], "dex": [10, 16], "int": [8, 12], "life": [60, 70], "wage": [22, 30], "fee": 140,
		"text": "A landless knight. Hits hard, eats a lot."},
	"witch": {"name": "Witch", "str": [6, 10], "dex": [8, 12], "int": [24, 34], "life": [40, 46], "wage": [16, 22], "fee": 100,
		"text": "Burned out of three villages. Knows why."},
	"deserter": {"name": "Deserter", "str": [14, 20], "dex": [14, 20], "int": [8, 12], "life": [48, 56], "wage": [10, 14], "fee": 50,
		"text": "Has seen a battle. Didn't care for it."},
	"brawler": {"name": "Brawler", "str": [20, 26], "dex": [16, 22], "int": [6, 8], "life": [55, 62], "wage": [12, 16], "fee": 70,
		"text": "Fought for coin in tavern pits."},
	"monk": {"name": "Monk", "str": [8, 12], "dex": [16, 22], "int": [18, 24], "life": [44, 50], "wage": [12, 16], "fee": 75,
		"text": "Quiet, patient, unexpectedly fast."},
	"sellsword": {"name": "Sellsword", "str": [18, 24], "dex": [18, 24], "int": [12, 16], "life": [56, 64], "wage": [24, 32], "fee": 160,
		"text": "A professional. Expects to be paid like one."},
	"castaway": {"name": "Castaway", "str": [14, 20], "dex": [12, 18], "int": [8, 12], "life": [48, 54], "wage": [3, 5], "fee": 0,
		"text": "Washed up from the same wreck as you. Works for food and a roof."},
	"captive": {"name": "Captive", "str": [10, 18], "dex": [10, 18], "int": [6, 14], "life": [40, 50], "wage": [4, 6], "fee": 10,
		"text": "Taken on a raid. Fights for food and a second chance."},
}
## Backgrounds the tavern offers. Captives only come from raids.
const TAVERN_BACKGROUNDS := ["farmhand", "poacher", "hedge_knight", "witch", "deserter", "brawler", "monk", "sellsword"]

## Traits with small, clear effects. "stats" adds to the fighter like gear does.
const TRAITS := {
	"tough": {"name": "Tough", "text": "+15% maximum life", "stats": {"life_inc": 15}},
	"fragile": {"name": "Fragile", "text": "-10% maximum life", "stats": {"life_inc": -10}},
	"quick": {"name": "Quick", "text": "+8% attack and cast speed", "stats": {"inc_attack_speed": 8, "inc_cast_speed": 8}},
	"clumsy": {"name": "Clumsy", "text": "-8% attack speed", "stats": {"inc_attack_speed": -8}},
	"hawkeye": {"name": "Hawkeye", "text": "+30% critical hit chance", "stats": {"inc_crit": 30}},
	"brute": {"name": "Brute", "text": "+15% physical damage", "stats": {"inc_physical": 15}},
	"iron_jaw": {"name": "Iron Jaw", "text": "Wounds heal 30% faster", "stats": {"wound_recovery": 30}},
	"greedy": {"name": "Greedy", "text": "Wants 25% more pay", "stats": {}},
	"thrifty": {"name": "Thrifty", "text": "Wants 15% less pay", "stats": {}},
	"lucky": {"name": "Lucky", "text": "+10% evasion, +10% item rarity", "stats": {"evasion_inc": 10, "rarity": 10}},
	"hardy": {"name": "Hardy", "text": "+10% to all elemental resistances", "stats": {"all_res": 10}},
	"sharp": {"name": "Sharp", "text": "+12% spell damage", "stats": {"inc_spell": 12}},
}

const FIRST_NAMES := [
	"Aldric", "Bram", "Cedric", "Dagny", "Edda", "Falk", "Gunnar", "Hild", "Ivo", "Jorun", "Kael", "Lyra",
	"Merrick", "Nessa", "Osric", "Petra", "Quill", "Rurik", "Sigrun", "Tobin", "Ulla", "Varn", "Wynn", "Yorick",
	"Asta", "Berit", "Corvin", "Derrow", "Elva", "Fenn", "Greta", "Hakon", "Isolde", "Jarl", "Kestrel", "Lorne",
	"Mira", "Nils", "Orla", "Piet", "Runa", "Soren", "Thea", "Ulf", "Vesna", "Wilhelm", "Ysolde", "Zora",
]
const EPITHETS := [
	"the Quiet", "Ironhand", "the Lean", "Two-Coins", "of the Marsh", "Grey", "the Younger", "Crowfoot",
	"Ashborn", "the Bold", "Halfpenny", "Stonejaw", "the Lucky", "Longstride", "Saltbeard", "the Patient",
]


## taken_names: names already in the company, so nobody shares a first name.
static func new_recruit(rng: RandomNumberGenerator, background: String = "", taken_names: Array = []) -> Dictionary:
	if background == "" or not BACKGROUNDS.has(background):
		background = TAVERN_BACKGROUNDS[rng.randi() % TAVERN_BACKGROUNDS.size()]
	var bg: Dictionary = BACKGROUNDS[background]
	var traits: Array = []
	var trait_ids: Array = TRAITS.keys()
	var count := 1 if rng.randf() < 0.7 else 2
	while traits.size() < count:
		var pick: String = trait_ids[rng.randi() % trait_ids.size()]
		if pick in traits or _conflicts(pick, traits):
			continue
		traits.append(pick)
	var wage := float(rng.randi_range(bg.wage[0], bg.wage[1]))
	if "greedy" in traits:
		wage *= 1.25
	if "thrifty" in traits:
		wage *= 0.85
	var equipment := {}
	for slot in SLOTS:
		equipment[slot] = ""
	var taken_first := taken_names.map(func(full: String) -> String: return full.split(" ")[0])
	var first: String = FIRST_NAMES[rng.randi() % FIRST_NAMES.size()]
	for attempt in 30:
		if not first in taken_first:
			break
		first = FIRST_NAMES[rng.randi() % FIRST_NAMES.size()]
	return {
		"id": "",
		"name": "%s %s" % [first, EPITHETS[rng.randi() % EPITHETS.size()]],
		"background": background,
		"level": 1,
		"xp": 0,
		"attributes": {
			"str": rng.randi_range(bg.str[0], bg.str[1]),
			"dex": rng.randi_range(bg.dex[0], bg.dex[1]),
			"int": rng.randi_range(bg.int[0], bg.int[1]),
		},
		"base_life": rng.randi_range(bg.life[0], bg.life[1]),
		"traits": traits,
		"wage": roundi(wage),
		"fee": bg.fee,
		"equipment": equipment,
		"status": "idle",
		"run": "",
		"wound": {},
		"focus": main_attribute(bg),
		"perks": [],
		"perk_choices": [],
	}


## The attribute a background is best at, used as the default training focus.
static func main_attribute(bg: Dictionary) -> String:
	var best := "str"
	for key in ["dex", "int"]:
		if bg[key][1] > bg[best][1]:
			best = key
	return best


static func _conflicts(trait_id: String, traits: Array) -> bool:
	var pairs := [["tough", "fragile"], ["quick", "clumsy"], ["greedy", "thrifty"]]
	for pair in pairs:
		if trait_id in pair:
			for other in pair:
				if other != trait_id and other in traits:
					return true
	return false


## Slots an item could go into, or [] when it is not wearable.
static func slots_for(item: Dictionary) -> Array:
	var item_class: String = item.get("item_class", "")
	if item_class in ItemStats.WEAPON_CLASSES:
		return ["weapon"]
	return CLASS_SLOTS.get(item_class, [])


static func is_wearable(item: Dictionary) -> bool:
	return not slots_for(item).is_empty()


## Scaled requirements the fighter has to meet.
static func requirements(item: Dictionary) -> Dictionary:
	var req: Dictionary = item.get("requirements", {})
	return {
		"str": int(ceil(req.get("str", 0) * REQUIREMENT_SCALE)),
		"dex": int(ceil(req.get("dex", 0) * REQUIREMENT_SCALE)),
		"int": int(ceil(req.get("int", 0) * REQUIREMENT_SCALE)),
	}


## Why a fighter can't wear an item, or "" when they can. attributes are the fighter's totals.
static func equip_problem(item: Dictionary, attributes: Dictionary, equipment: Dictionary, armory: Dictionary, slot: String) -> String:
	if not slot in slots_for(item):
		return "Does not fit there."
	var req := requirements(item)
	var missing := PackedStringArray()
	for key in ["str", "dex", "int"]:
		if attributes.get(key, 0) < req[key]:
			missing.append("%d %s" % [req[key], key.capitalize()])
	if not missing.is_empty():
		return "Needs " + ", ".join(missing)
	if slot == "offhand":
		var weapon := _equipped(equipment, armory, "weapon")
		if item.item_class == "Quivers":
			if weapon.is_empty() or weapon.item_class != "Bows":
				return "Quivers need a bow."
		elif not weapon.is_empty() and weapon.item_class in ItemStats.TWO_HANDED:
			return "The weapon needs both hands."
	return ""


## Items that must come off when this item goes into a slot (for example a shield when a bow goes on).
static func displaced_slots(item: Dictionary, slot: String, equipment: Dictionary, armory: Dictionary) -> Array:
	var out: Array = []
	if equipment.get(slot, "") != "":
		out.append(slot)
	if slot == "weapon":
		var offhand := _equipped(equipment, armory, "offhand")
		if not offhand.is_empty():
			var two_handed: bool = item.item_class in ItemStats.TWO_HANDED
			var quiver_with_bow: bool = offhand.item_class == "Quivers" and item.item_class == "Bows"
			if (two_handed and not quiver_with_bow) or (offhand.item_class == "Quivers" and item.item_class != "Bows"):
				out.append("offhand")
	return out


static func _equipped(equipment: Dictionary, armory: Dictionary, slot: String) -> Dictionary:
	var id: String = equipment.get(slot, "")
	if id == "" or not armory.has(id):
		return {}
	return armory[id]
