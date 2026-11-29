class_name ItemStats
extends RefCounted
## Turns a parsed PoE2 item into numbers a fighter can use.
##
## PoE splits mods into local and global. Local mods on weapons and armour pieces are already
## included in the item's properties ("Physical Damage: 48-82 (augmented)", "Armour: 245"),
## so for those we read the properties and skip the mods. Everything else adds to the fighter.
## Mods we do not understand yet are kept in "unknown" so they can be added later.

const WEAPON_CLASSES := [
	"Wands", "Staves", "Sceptres", "Bows", "Crossbows", "Quarterstaves", "Spears", "Flails", "Claws",
	"Daggers", "One Hand Maces", "Two Hand Maces", "One Hand Swords", "Two Hand Swords",
	"One Hand Axes", "Two Hand Axes", "Talismans",
]
const TWO_HANDED := ["Staves", "Quarterstaves", "Bows", "Crossbows", "Two Hand Maces", "Two Hand Swords", "Two Hand Axes", "Talismans"]
const RANGED := ["Bows", "Crossbows"]
const CASTER := ["Wands", "Staves", "Sceptres"]
const ARMOUR_PIECES := ["Body Armours", "Helmets", "Gloves", "Boots", "Shields", "Bucklers", "Foci"]
const DAMAGE_TYPES := ["physical", "fire", "cold", "lightning", "chaos"]

## [pattern, stat, local_on] where local_on is "weapon", "armour" or "" (always global).
## Patterns run on the cleaned mod text, for example "+114 to maximum Life".
const PATTERNS := [
	["^\\+(\\d+) to maximum Life$", "life_flat", ""],
	["^(\\d+)% increased maximum Life$", "life_inc", ""],
	["^\\+(\\d+) to maximum Mana$", "mana_flat", ""],
	["^(\\d+)% increased maximum Mana$", "mana_inc", ""],
	["^\\+(\\d+) to maximum Energy Shield$", "es_flat", "armour"],
	["^(\\d+)% increased (?:maximum )?Energy Shield$", "es_inc", "armour"],
	["^\\+(\\d+) to Armour$", "armour_flat", "armour"],
	["^(\\d+)% increased Armour$", "armour_inc", "armour"],
	["^\\+(\\d+) to Evasion Rating$", "evasion_flat", "armour"],
	["^(\\d+)% increased Evasion Rating$", "evasion_inc", "armour"],
	["^\\+(\\d+) to Strength$", "str", ""],
	["^\\+(\\d+) to Dexterity$", "dex", ""],
	["^\\+(\\d+) to Intelligence$", "int", ""],
	["^\\+(\\d+) to all Attributes$", "all_attributes", ""],
	["^\\+(\\d+)% to Fire Resistance$", "fire_res", ""],
	["^\\+(\\d+)% to Cold Resistance$", "cold_res", ""],
	["^\\+(\\d+)% to Lightning Resistance$", "lightning_res", ""],
	["^\\+(\\d+)% to Chaos Resistance$", "chaos_res", ""],
	["^\\+(\\d+)% to all Elemental Resistances$", "all_res", ""],
	["^(\\d+)% increased Physical Damage$", "inc_physical", "weapon"],
	["^(\\d+)% increased Fire Damage$", "inc_fire", ""],
	["^(\\d+)% increased Cold Damage$", "inc_cold", ""],
	["^(\\d+)% increased Lightning Damage$", "inc_lightning", ""],
	["^(\\d+)% increased Chaos Damage$", "inc_chaos", ""],
	["^(\\d+)% increased Elemental Damage$", "inc_elemental", ""],
	["^(\\d+)% increased Elemental Damage with Attacks$", "inc_elemental_attacks", ""],
	["^(\\d+)% increased Spell Damage$", "inc_spell", ""],
	["^(\\d+)% increased Attack Damage$", "inc_attack", ""],
	["^(\\d+)% increased Melee Damage$", "inc_melee", ""],
	["^(\\d+)% increased Projectile Damage$", "inc_projectile", ""],
	["^(\\d+)% increased Damage$", "inc_damage", ""],
	["^(\\d+)% increased Attack Speed$", "inc_attack_speed", "weapon"],
	["^(\\d+)% increased Cast Speed$", "inc_cast_speed", ""],
	["^(\\d+)% increased Critical Hit Chance$", "inc_crit", "weapon"],
	["^(\\d+)% increased Critical Hit Chance for (?:Spells|Attacks)$", "inc_crit", ""],
	["^\\+(\\d+(?:\\.\\d+)?)% to Critical Hit Chance$", "crit_flat", "weapon"],
	["^(\\d+)% increased Critical Damage Bonus$", "crit_bonus_inc", ""],
	["^\\+(\\d+)% to Critical Damage Bonus$", "crit_bonus_flat", ""],
	["^\\+(\\d+) to Level of all .*Spell Skills$", "spell_levels", ""],
	["^\\+(\\d+) to Level of all .*Melee Skills$", "melee_levels", ""],
	["^\\+(\\d+) to Level of all .*Projectile Skills$", "projectile_levels", ""],
	["^Grants (\\d+) Life per Enemy Hit$", "life_on_hit", ""],
	["^Gain (\\d+) Life per [Ee]nemy [Kk]illed$", "life_on_kill", ""],
	["^Regenerate (\\d+(?:\\.\\d+)?) Life per second$", "life_regen", ""],
	["^Leeches (\\d+(?:\\.\\d+)?)% of Physical (?:Attack )?Damage as Life$", "leech", ""],
	["^(\\d+)% increased Mana Regeneration Rate$", "mana_regen_inc", ""],
	["^\\+(\\d+) to Spirit$", "spirit", ""],
	["^\\+(\\d+) to Accuracy Rating$", "accuracy_flat", "weapon"],
	["^(\\d+)% increased Accuracy Rating$", "accuracy_inc", ""],
	["^(\\d+)% increased Movement Speed$", "move_speed", ""],
	["^(\\d+)% increased Rarity of Items found$", "rarity", ""],
	["^(\\d+)% increased Block chance$", "block_inc", "armour"],
	["^\\+(\\d+)% to Block chance$", "block_flat", "armour"],
	["^(\\d+)% increased Stun Threshold$", "stun_threshold", ""],
	["^\\+(\\d+) to Stun Threshold$", "stun_threshold_flat", ""],
	["^Spells have a (\\d+)% chance to inflict Withered", "wither_chance", ""],
	["^(\\d+)% increased Global Defences$", "defences_inc", ""],
]

## "Adds 12 to 21 Physical Damage" (local on weapons) and "... Damage to Attacks" (global).
const ADDED_DAMAGE := "^Adds (\\d+) to (\\d+) (Physical|Fire|Cold|Lightning|Chaos) [Dd]amage( to Attacks| to Spells)?$"
## "+12% to Fire and Cold Resistances", "8% increased Armour and Evasion" and similar pairs.
const RES_PAIR := "^\\+(\\d+)% to (Fire|Cold|Lightning|Chaos) and (Fire|Cold|Lightning|Chaos) Resistances$"
const DEFENCE_PAIR := "^(\\d+)% increased (Armour|Evasion|Energy Shield)(?:,| and) (Armour|Evasion|Energy Shield)(?: and (Armour|Evasion|Energy Shield))?$"
const ATTRIBUTE_PAIR := "^\\+(\\d+) to (Strength|Dexterity|Intelligence) and (Strength|Dexterity|Intelligence)$"

static var _compiled: Array = []
static var _re_added: RegEx
static var _re_res_pair: RegEx
static var _re_defence_pair: RegEx
static var _re_attribute_pair: RegEx
static var _re_range: RegEx
static var _re_skill: RegEx


static func _ensure_compiled() -> void:
	if not _compiled.is_empty():
		return
	for entry in PATTERNS:
		_compiled.append([RegEx.create_from_string(entry[0]), entry[1], entry[2]])
	_re_added = RegEx.create_from_string(ADDED_DAMAGE)
	_re_res_pair = RegEx.create_from_string(RES_PAIR)
	_re_defence_pair = RegEx.create_from_string(DEFENCE_PAIR)
	_re_attribute_pair = RegEx.create_from_string(ATTRIBUTE_PAIR)
	_re_range = RegEx.create_from_string("(\\d+(?:\\.\\d+)?)-(\\d+(?:\\.\\d+)?)")
	_re_skill = RegEx.create_from_string("Level (\\d+) (.+?)(?: \\(Max Level \\d+\\))?$")


static func category(item: Dictionary) -> String:
	var item_class: String = item.get("item_class", "")
	if item_class in WEAPON_CLASSES:
		return "weapon"
	if item_class in ARMOUR_PIECES:
		return "armour"
	if item_class == "Quivers":
		return "quiver"
	if item_class in ["Rings", "Amulets", "Belts", "Jewels"]:
		return "jewellery"
	if item_class.contains("Flask") or item_class == "Charms":
		return "flask"
	if item_class.contains("Gem"):
		return "gem"
	if item_class.contains("Waystone") or item_class.contains("Tablet"):
		return "waystone"
	if item.get("rarity", "") == "Currency" or item_class.contains("Currency"):
		return "currency"
	return "other"


## Everything a fighter gets from wearing this item.
## Returns {"stats": {...}, "weapon": {...} or {}, "defence": {...}, "unknown": [mod texts]}.
static func of(item: Dictionary) -> Dictionary:
	_ensure_compiled()
	var cat := category(item)
	var result := {"stats": {}, "weapon": {}, "defence": {}, "flask": {}, "unknown": []}
	var props: Dictionary = item.get("properties", {})

	if cat == "weapon":
		result.weapon = _weapon_properties(item, props)
	if cat in ["armour", "weapon", "quiver"]:
		result.defence = {
			"armour": _number(props.get("Armour", "0")),
			"evasion": _number(props.get("Evasion Rating", "0")),
			"energy_shield": _number(props.get("Energy Shield", "0")),
			"block": _number(props.get("Block chance", props.get("Chance to Block", "0"))),
			"spirit": _number(props.get("Spirit", "0")),
		}
	if cat == "flask":
		result.flask = _flask_properties(item)

	for mod in item.get("mods", []):
		for line in str(mod.text).split("\n"):
			if not _apply_line(line.strip_edges(), cat, result.stats):
				result.unknown.append(line.strip_edges())
	return result


## Adds one mod line to stats. Returns false when the line is not understood.
static func _apply_line(line: String, cat: String, stats: Dictionary) -> bool:
	if line.is_empty():
		return true

	var added := _re_added.search(line)
	if added:
		var where := added.get_string(4).strip_edges()
		if where == "" and cat == "weapon":
			return true # local, already in the weapon's damage
		var kind := added.get_string(3).to_lower()
		var key := "added_spell_" if where == "to Spells" else "added_attack_"
		_add(stats, key + kind + "_min", float(added.get_string(1)))
		_add(stats, key + kind + "_max", float(added.get_string(2)))
		return true

	var pair := _re_res_pair.search(line)
	if pair:
		for i in [2, 3]:
			_add(stats, pair.get_string(i).to_lower() + "_res", float(pair.get_string(1)))
		return true

	var attribute_pair := _re_attribute_pair.search(line)
	if attribute_pair:
		for i in [2, 3]:
			_add(stats, attribute_pair.get_string(i).substr(0, 3).to_lower(), float(attribute_pair.get_string(1)))
		return true

	var defence := _re_defence_pair.search(line)
	if defence:
		if cat == "armour":
			return true
		for i in [2, 3, 4]:
			var name := defence.get_string(i)
			if name != "":
				_add(stats, {"Armour": "armour_inc", "Evasion": "evasion_inc", "Energy Shield": "es_inc"}[name], float(defence.get_string(1)))
		return true

	for entry in _compiled:
		var m: RegExMatch = entry[0].search(line)
		if m == null:
			continue
		var local_on: String = entry[2]
		if (local_on == "weapon" and cat == "weapon") or (local_on == "armour" and cat == "armour"):
			return true # local, already in the properties
		_add(stats, entry[1], float(m.get_string(1)))
		return true
	return false


static func _weapon_properties(item: Dictionary, props: Dictionary) -> Dictionary:
	var weapon := {
		"two_handed": item.item_class in TWO_HANDED,
		"role": "ranged" if item.item_class in RANGED else ("caster" if item.item_class in CASTER else "melee"),
		"damage": {},
		"attacks_per_second": _number(props.get("Attacks per Second", "0")),
		"crit": _number(props.get("Critical Hit Chance", "0")),
		"skill_level": 0,
		"skill_name": "",
	}
	for kind in DAMAGE_TYPES:
		var value: String = props.get(kind.capitalize() + " Damage", "")
		if value != "":
			weapon.damage[kind] = _range_avg(value)
	if props.has("Elemental Damage"):
		# PoE lists several coloured ranges on one line without naming them; count them as fire.
		weapon.damage["fire"] = weapon.damage.get("fire", 0.0) + _range_avg(props["Elemental Damage"], true)
	var skill := _re_skill.search(str(item.get("granted_skill", "")))
	if skill:
		weapon.skill_level = int(skill.get_string(1))
		weapon.skill_name = skill.get_string(2)
	if weapon.damage.is_empty() and weapon.attacks_per_second == 0.0:
		weapon.role = "caster"
	return weapon


static func _flask_properties(item: Dictionary) -> Dictionary:
	var flask := {"life": 0.0, "mana": 0.0}
	for key in item.get("properties", {}):
		var line := str(key) + ": " + str(item.properties[key])
		_read_recovery(line, flask)
	for line in str(item.get("raw", "")).split("\n"):
		_read_recovery(line, flask)
	return flask


static func _read_recovery(line: String, flask: Dictionary) -> void:
	var re := RegEx.create_from_string("Recovers (\\d+) (Life|Mana)")
	var m := re.search(line)
	if m:
		flask[m.get_string(2).to_lower()] = maxf(flask[m.get_string(2).to_lower()], float(m.get_string(1)))


static func _add(stats: Dictionary, key: String, value: float) -> void:
	stats[key] = stats.get(key, 0.0) + value


## "48-82" -> 65. With sum_all, "9-14, 3-46" -> 36 (both ranges added).
static func _range_avg(text: String, sum_all: bool = false) -> float:
	_ensure_compiled()
	var total := 0.0
	for m in _re_range.search_all(text):
		total += (float(m.get_string(1)) + float(m.get_string(2))) / 2.0
		if not sum_all:
			break
	return total


static func _number(text: String) -> float:
	var digits := ""
	for c in str(text):
		if (c >= "0" and c <= "9") or c == ".":
			digits += c
		elif digits != "":
			break
	return float(digits) if digits != "" else 0.0
