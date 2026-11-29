class_name ItemRules
extends RefCounted
## Decides which stronghold building an item goes to and how much it is worth.
## Values are first guesses and get balanced later.

const BUILDINGS := {
	"armory": "Armory",
	"barracks": "Barracks",
	"treasury": "Treasury",
	"alchemist": "Alchemist",
	"war_room": "War Room",
	"bank": "Bank",
	"war_table": "War Table",
	"trophy_hall": "Trophy Hall",
	"market": "Market",
}

const WEAPON_CLASSES := [
	"Wands", "Staves", "Sceptres", "Bows", "Crossbows", "Quarterstaves", "Spears", "Flails",
	"Claws", "Daggers", "One Hand Maces", "Two Hand Maces", "One Hand Swords", "Two Hand Swords",
	"One Hand Axes", "Two Hand Axes", "Quivers", "Traps", "Talismans",
]
const ARMOUR_CLASSES := ["Body Armours", "Helmets", "Gloves", "Boots", "Shields", "Bucklers", "Foci"]
const JEWELLERY_CLASSES := ["Rings", "Amulets", "Belts", "Jewels"]
const FLASK_CLASSES := ["Life Flasks", "Mana Flasks", "Charms"]
const CURRENCY_WORDS := ["Currency", "Omen", "Essence", "Socketable", "Rune", "Soul Core", "Catalyst", "Splinter", "Emotion", "Idol"]

const RARITY_VALUE := {"Normal": 1.0, "Magic": 2.0, "Rare": 5.0, "Unique": 20.0, "Gem": 3.0, "Currency": 2.0}

## Rough worth per orb. Unknown currency counts as 2.
const CURRENCY_VALUE := {
	"Orb of Transmutation": 1.0,
	"Orb of Augmentation": 1.0,
	"Regal Orb": 2.0,
	"Orb of Alchemy": 2.0,
	"Artificer's Orb": 2.0,
	"Chaos Orb": 4.0,
	"Vaal Orb": 3.0,
	"Exalted Orb": 5.0,
	"Gemcutter's Prism": 4.0,
	"Glassblower's Bauble": 2.0,
	"Lesser Jeweller's Orb": 2.0,
	"Greater Jeweller's Orb": 6.0,
	"Perfect Jeweller's Orb": 20.0,
	"Orb of Annulment": 15.0,
	"Fracturing Orb": 25.0,
	"Divine Orb": 60.0,
	"Mirror of Kalandra": 5000.0,
}


static func building_for(item: Dictionary) -> String:
	var item_class: String = item.get("item_class", "")
	var rarity: String = item.get("rarity", "")
	if rarity == "Unique":
		return "trophy_hall"
	if item_class.contains("Gem"):
		return "war_room"
	if item_class.contains("Waystone") or item_class.contains("Tablet"):
		return "war_table"
	if item_class in WEAPON_CLASSES:
		return "armory"
	if item_class in ARMOUR_CLASSES:
		return "barracks"
	if item_class in JEWELLERY_CLASSES:
		return "treasury"
	if item_class in FLASK_CLASSES or item_class.contains("Flask"):
		return "alchemist"
	if rarity == "Currency":
		return "bank"
	for word in CURRENCY_WORDS:
		if item_class.contains(word):
			return "bank"
	return "market"


static func value_of(item: Dictionary) -> int:
	var rarity: String = item.get("rarity", "Normal")
	if building_for(item) == "bank":
		return maxi(1, roundi(_currency_value(item.get("name", "")) * item.get("stack_size", 1)))

	var value: float = RARITY_VALUE.get(rarity, 1.0)
	value *= 1.0 + item.get("item_level", 0) / 25.0
	var explicit_mods := 0
	for mod in item.get("mods", []):
		if mod.kind in ["prefix", "suffix", "explicit", "unique"]:
			explicit_mods += 1
	value += explicit_mods
	var quality: float = item.get("roll_quality", -1.0)
	if quality >= 0.0:
		value *= 1.0 + quality
	if item.get("tier", 0) > 0:
		value += item.tier * 2
	return maxi(1, roundi(value))


static func _currency_value(currency_name: String) -> float:
	if CURRENCY_VALUE.has(currency_name):
		return CURRENCY_VALUE[currency_name]
	if currency_name.begins_with("Perfect "):
		return 8.0
	if currency_name.begins_with("Greater "):
		return 4.0
	if currency_name.begins_with("Lesser "):
		return 1.0
	return 2.0
