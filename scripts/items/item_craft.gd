class_name ItemCraft
extends RefCounted
## The forge's rules: salvaging gear into iron, and using real PoE2 orbs from the stash on gear.
##
## Items are re-read from their PoE2 text when the game loads, so crafting never edits that text.
## It stores what it did in item.craft = {"rarity", "added": [mod text], "removed": [mod text], "corrupted"}
## and rebuild() replays that on top of the freshly read item, including the local changes to a
## weapon's damage or an armour piece's defences.

## Orb names without Lesser/Greater/Perfect. forge = forge level needed.
const ORBS := {
	"Orb of Transmutation": {"id": "transmute", "forge": 1, "text": "Normal to magic, with one new mod."},
	"Orb of Augmentation": {"id": "augment", "forge": 1, "text": "Adds a mod to a magic item that has room."},
	"Regal Orb": {"id": "regal", "forge": 1, "text": "Magic to rare, with one new mod."},
	"Orb of Alchemy": {"id": "alchemy", "forge": 1, "text": "Normal to rare, with four new mods."},
	"Exalted Orb": {"id": "exalt", "forge": 2, "text": "Adds a mod to a rare item that has room."},
	"Chaos Orb": {"id": "chaos", "forge": 2, "text": "Takes one random mod off a rare item and adds a new one."},
	"Orb of Annulment": {"id": "annul", "forge": 2, "text": "Takes one random mod off."},
	"Essence": {"id": "essence", "forge": 2, "text": "Normal or magic to rare, with a mod of the essence's kind."},
	"Divine Orb": {"id": "divine", "forge": 3, "text": "Rerolls the values of the mods the forge added."},
	"Vaal Orb": {"id": "vaal", "forge": 3, "text": "Corrupts the item: something good, nothing, or something bad. No more crafting after."},
}
const MAX_MODS := {"Normal": 0, "Magic": 2, "Rare": 6}
const CRAFTABLE := ["weapon", "armour", "jewellery", "quiver"]
const SALVAGEABLE := ["weapon", "armour", "jewellery", "quiver", "flask"]
const SALVAGE_BASE := {"Normal": 1.0, "Magic": 1.5, "Rare": 3.0, "Unique": 6.0}

## Mods the forge can add. "on": item categories, plus "caster" for wands and staves, "boots" and "defence"
## (needs that defence on the base). Values grow with item level from lo to hi.
## A "max" entry makes "Adds X to Y" mods.
const MOD_POOL := [
	{"key": "life", "text": "+%d to maximum Life", "lo": 10, "hi": 100, "on": ["armour", "jewellery", "quiver"]},
	{"key": "fire_res", "text": "+%d%% to Fire Resistance", "lo": 8, "hi": 40, "on": ["armour", "jewellery", "quiver"]},
	{"key": "cold_res", "text": "+%d%% to Cold Resistance", "lo": 8, "hi": 40, "on": ["armour", "jewellery", "quiver"]},
	{"key": "lightning_res", "text": "+%d%% to Lightning Resistance", "lo": 8, "hi": 40, "on": ["armour", "jewellery", "quiver"]},
	{"key": "chaos_res", "text": "+%d%% to Chaos Resistance", "lo": 5, "hi": 25, "on": ["armour", "jewellery"]},
	{"key": "all_res", "text": "+%d%% to all Elemental Resistances", "lo": 4, "hi": 16, "on": ["jewellery"]},
	{"key": "str", "text": "+%d to Strength", "lo": 5, "hi": 30, "on": ["armour", "jewellery", "weapon"]},
	{"key": "dex", "text": "+%d to Dexterity", "lo": 5, "hi": 30, "on": ["armour", "jewellery", "weapon", "quiver"]},
	{"key": "int", "text": "+%d to Intelligence", "lo": 5, "hi": 30, "on": ["armour", "jewellery", "caster"]},
	{"key": "rarity", "text": "%d%% increased Rarity of Items found", "lo": 6, "hi": 25, "on": ["jewellery"]},
	{"key": "move_speed", "text": "%d%% increased Movement Speed", "lo": 10, "hi": 30, "on": ["boots"]},
	{"key": "es_flat", "text": "+%d to maximum Energy Shield", "lo": 10, "hi": 60, "on": ["jewellery"]},
	{"key": "inc_elemental_attacks", "text": "%d%% increased Elemental Damage with Attacks", "lo": 10, "hi": 35, "on": ["jewellery", "quiver"]},
	{"key": "inc_cast_speed", "text": "%d%% increased Cast Speed", "lo": 5, "hi": 18, "on": ["jewellery"]},
	{"key": "armour_flat", "text": "+%d to Armour", "lo": 15, "hi": 180, "on": ["defence_armour"]},
	{"key": "armour_inc", "text": "%d%% increased Armour", "lo": 15, "hi": 90, "on": ["defence_armour"]},
	{"key": "evasion_flat", "text": "+%d to Evasion Rating", "lo": 15, "hi": 180, "on": ["defence_evasion"]},
	{"key": "evasion_inc", "text": "%d%% increased Evasion Rating", "lo": 15, "hi": 90, "on": ["defence_evasion"]},
	{"key": "es_flat_local", "text": "+%d to maximum Energy Shield", "lo": 8, "hi": 70, "on": ["defence_es"]},
	{"key": "es_inc", "text": "%d%% increased Energy Shield", "lo": 15, "hi": 90, "on": ["defence_es"]},
	{"key": "inc_physical", "text": "%d%% increased Physical Damage", "lo": 25, "hi": 170, "on": ["attack"]},
	{"key": "added_physical", "text": "Adds %d to %d Physical Damage", "lo": 2, "hi": 22, "max": 2.0, "on": ["attack"]},
	{"key": "added_fire", "text": "Adds %d to %d Fire Damage", "lo": 3, "hi": 30, "max": 1.8, "on": ["attack"]},
	{"key": "added_cold", "text": "Adds %d to %d Cold Damage", "lo": 3, "hi": 28, "max": 1.8, "on": ["attack"]},
	{"key": "added_lightning", "text": "Adds %d to %d Lightning Damage", "lo": 1, "hi": 8, "max": 8.0, "on": ["attack"]},
	{"key": "inc_attack_speed", "text": "%d%% increased Attack Speed", "lo": 5, "hi": 25, "on": ["attack"]},
	{"key": "inc_crit", "text": "%d%% increased Critical Hit Chance", "lo": 10, "hi": 38, "on": ["attack"]},
	{"key": "crit_bonus_flat", "text": "+%d%% to Critical Damage Bonus", "lo": 10, "hi": 35, "on": ["attack", "quiver"]},
	{"key": "added_attack_physical", "text": "Adds %d to %d Physical Damage to Attacks", "lo": 1, "hi": 12, "max": 2.0, "on": ["quiver"]},
	{"key": "inc_projectile", "text": "%d%% increased Projectile Damage", "lo": 10, "hi": 40, "on": ["quiver"]},
	{"key": "inc_spell", "text": "%d%% increased Spell Damage", "lo": 25, "hi": 110, "on": ["caster"]},
	{"key": "inc_fire", "text": "%d%% increased Fire Damage", "lo": 20, "hi": 100, "on": ["caster"]},
	{"key": "inc_cold", "text": "%d%% increased Cold Damage", "lo": 20, "hi": 100, "on": ["caster"]},
	{"key": "inc_lightning", "text": "%d%% increased Lightning Damage", "lo": 20, "hi": 100, "on": ["caster"]},
	{"key": "inc_cast_speed_weapon", "text": "%d%% increased Cast Speed", "lo": 8, "hi": 30, "on": ["caster"]},
	{"key": "spell_levels", "text": "+%d to Level of all Spell Skills", "lo": 1, "hi": 3, "on": ["caster"]},
]
## Essence name word -> mod keys it prefers, first one the item can take wins.
const ESSENCES := {
	"Body": ["life"], "Mind": ["int", "inc_spell"], "Enhancement": ["armour_inc", "evasion_inc", "es_inc"],
	"Flames": ["added_fire", "inc_fire", "fire_res"], "Ice": ["added_cold", "inc_cold", "cold_res"],
	"Electricity": ["added_lightning", "inc_lightning", "lightning_res"], "Ruin": ["chaos_res"],
	"Abrasion": ["added_physical", "added_attack_physical"], "Haste": ["inc_attack_speed", "move_speed", "inc_cast_speed"],
	"Sorcery": ["inc_spell", "spell_levels"], "Alacrity": ["inc_cast_speed_weapon", "inc_cast_speed"],
	"Seeking": ["inc_crit", "crit_bonus_flat"], "Battle": ["inc_physical", "inc_attack_speed"],
	"Opulence": ["rarity"], "Insulation": ["fire_res"], "Thawing": ["cold_res"], "Grounding": ["lightning_res"],
}

static var _re_inc: Dictionary = {}


# --- What an item is --------------------------------------------------------------

## The orb an armory item is, as {"id", "name", "forge", "text", "grade"}, or {} if it is not one we use.
static func orb_of(item: Dictionary) -> Dictionary:
	var item_name: String = item.get("name", "")
	var grade := 0
	for prefix in [["Lesser ", -1], ["Greater ", 1], ["Perfect ", 2]]:
		if item_name.begins_with(prefix[0]):
			item_name = item_name.trim_prefix(prefix[0])
			grade = prefix[1]
	if item_name.contains("Essence of"):
		var out: Dictionary = ORBS.Essence.duplicate()
		out.name = item.get("name", "")
		out.grade = grade
		out.word = item_name.get_slice("Essence of the ", 1) if item_name.contains("Essence of the ") \
			else item_name.get_slice("Essence of ", 1)
		return out
	if not ORBS.has(item_name):
		return {}
	var orb: Dictionary = ORBS[item_name].duplicate()
	orb.name = item.get("name", "")
	orb.grade = grade
	return orb


static func can_craft(item: Dictionary) -> bool:
	return ItemStats.category(item) in CRAFTABLE and item.get("rarity", "") != "Unique" \
		and not item.get("craft", {}).get("corrupted", false) and not "Corrupted" in item.get("flags", [])


static func can_salvage(item: Dictionary) -> bool:
	return ItemStats.category(item) in SALVAGEABLE


## Iron for salvaging an item at a forge with this multiplier.
static func salvage_iron(item: Dictionary, multiplier: float = 1.0) -> int:
	var base: float = SALVAGE_BASE.get(item.get("rarity", "Normal"), 1.0)
	return maxi(1, roundi(base * (1.0 + int(item.get("item_level", 1)) / 25.0) * multiplier))


## Explicit mods that count toward the magic and rare limits.
static func mod_count(item: Dictionary) -> int:
	var count := 0
	for mod in item.get("mods", []):
		if mod.get("kind", "") in ["prefix", "suffix", "explicit", "crafted"]:
			count += 1
	return count


## Why an orb cannot be used on an item, or "".
static func orb_problem(item: Dictionary, orb: Dictionary) -> String:
	if not can_craft(item):
		return "The forge cannot work on this item."
	var rarity: String = item.get("rarity", "Normal")
	var count := mod_count(item)
	match orb.id:
		"transmute":
			return "" if rarity == "Normal" else "Needs a normal item."
		"alchemy":
			return "" if rarity == "Normal" else "Needs a normal item."
		"augment":
			return "" if rarity == "Magic" and count < MAX_MODS.Magic else "Needs a magic item with room for a mod."
		"regal":
			return "" if rarity == "Magic" else "Needs a magic item."
		"exalt":
			return "" if rarity == "Rare" and count < MAX_MODS.Rare else "Needs a rare item with room for a mod."
		"chaos":
			return "" if rarity == "Rare" and count > 0 else "Needs a rare item."
		"annul":
			return "" if rarity in ["Magic", "Rare"] and count > 0 else "Needs a magic or rare item with mods."
		"essence":
			return "" if rarity in ["Normal", "Magic"] else "Needs a normal or magic item."
		"divine":
			return "" if not item.get("craft", {}).get("added", []).is_empty() else "Only rerolls mods the forge added."
		"vaal":
			return ""
	return "The forge does not know this orb."


# --- Using an orb -------------------------------------------------------------------

## Uses an orb on an item: changes item.craft and rebuilds the item. Returns words for what happened.
## item must be freshly read from its PoE2 text (with its craft meta, not rebuilt yet), so the forge's
## earlier mods are not counted twice. orb_problem() takes the rebuilt item as the player sees it.
static func apply(item: Dictionary, orb: Dictionary, rng: RandomNumberGenerator) -> String:
	var craft: Dictionary = item.get("craft", {}).duplicate(true)
	for key in ["added", "removed"]:
		if not craft.has(key):
			craft[key] = []
	craft.rarity = craft.get("rarity", item.get("rarity", "Normal"))
	var said := ""
	match orb.id:
		"transmute":
			craft.rarity = "Magic"
			said = _add_mod(item, craft, rng, orb.grade)
		"augment":
			said = _add_mod(item, craft, rng, orb.grade)
		"regal":
			craft.rarity = "Rare"
			said = _add_mod(item, craft, rng, orb.grade)
		"alchemy":
			craft.rarity = "Rare"
			var parts := PackedStringArray()
			for i in 4:
				parts.append(_add_mod(item, craft, rng, orb.grade))
			said = ", ".join(parts)
		"exalt":
			said = _add_mod(item, craft, rng, orb.grade)
		"chaos":
			var gone := _remove_mod(item, craft, rng)
			said = "took off %s, added %s" % [gone, _add_mod(item, craft, rng, orb.grade)]
		"annul":
			said = "took off " + _remove_mod(item, craft, rng)
		"essence":
			craft.rarity = "Rare"
			said = _add_mod(item, craft, rng, orb.grade + 1, ESSENCES.get(orb.get("word", ""), []))
			if mod_count(item) + craft.added.size() - craft.removed.size() < 3:
				said += ", " + _add_mod(item, craft, rng, orb.grade)
		"divine":
			var rerolled: Array = []
			for text in craft.added:
				rerolled.append(_reroll(item, str(text), rng))
			craft.added = rerolled
			said = "rerolled: " + ", ".join(PackedStringArray(rerolled))
		"vaal":
			craft.corrupted = true
			var roll := rng.randf()
			if roll < 0.3:
				said = "corrupted, and it gained " + _add_mod(item, craft, rng, 2, [], true)
			elif roll < 0.55:
				var boosted: Array = []
				for text in craft.added:
					boosted.append(_scale_text(str(text), 1.2))
				craft.added = boosted
				said = "corrupted, and the forge's mods got 20% stronger" if not boosted.is_empty() else "corrupted, nothing else"
			elif roll < 0.85:
				said = "corrupted, nothing else happened"
			else:
				said = "corrupted, and lost " + _remove_mod(item, craft, rng)
	item.craft = craft
	rebuild(item)
	return said


## Replays item.craft on an item freshly read from its PoE2 text.
static func rebuild(item: Dictionary) -> void:
	var craft: Dictionary = item.get("craft", {})
	if craft.is_empty():
		return
	var cat := ItemStats.category(item)
	var before := _local_totals(item.get("mods", []), cat)
	var mods: Array = []
	var removed: Array = craft.get("removed", []).duplicate()
	for mod in item.get("mods", []):
		if mod.text in removed:
			removed.erase(mod.text)
			continue
		mods.append(mod)
	for text in craft.get("added", []):
		mods.append({"kind": "crafted", "name": "", "tier": 0, "tags": [], "lines": [text], "text": text})
	item.mods = mods
	if craft.has("rarity"):
		item.rarity = craft.rarity
	if craft.get("corrupted", false):
		item.corrupted = true
	_apply_local(item, before, _local_totals(mods, cat), cat)


static func _add_mod(item: Dictionary, craft: Dictionary, rng: RandomNumberGenerator, grade: int,
		prefer: Array = [], over_limit: bool = false) -> String:
	var limit: int = MAX_MODS.get(craft.rarity, 6)
	if not over_limit and mod_count(item) + craft.added.size() - craft.removed.size() >= limit:
		return "nothing (no room)"
	var choices := _choices(item, craft)
	if choices.is_empty():
		return "nothing (no mod fits)"
	var entry: Dictionary = choices[rng.randi() % choices.size()]
	for key in prefer:
		var hit := choices.filter(func(e: Dictionary) -> bool: return e.key == key)
		if not hit.is_empty():
			entry = hit[0]
			break
	var text := _roll_text(entry, int(item.get("item_level", 1)), grade, rng)
	craft.added.append(text)
	return text


static func _remove_mod(item: Dictionary, craft: Dictionary, rng: RandomNumberGenerator) -> String:
	var candidates: Array = []
	for mod in item.get("mods", []):
		if mod.get("kind", "") in ["prefix", "suffix", "explicit"] and not mod.text in craft.removed:
			candidates.append(str(mod.text))
	for text in craft.added:
		candidates.append(str(text))
	if candidates.is_empty():
		return "nothing"
	var pick: String = candidates[rng.randi() % candidates.size()]
	if pick in craft.added:
		craft.added.erase(pick)
	else:
		craft.removed.append(pick)
	return pick


## Mods the item can still take: right kind of item, and not one it already has.
static func _choices(item: Dictionary, craft: Dictionary) -> Array:
	var tags := _tags(item)
	var have := {}
	for text in craft.added:
		for entry in MOD_POOL:
			if _matches(entry, str(text)):
				have[entry.key] = true
	var out: Array = []
	for entry in MOD_POOL:
		if have.has(entry.key):
			continue
		if entry.on.any(func(t: String) -> bool: return t in tags):
			out.append(entry)
	return out


static func _tags(item: Dictionary) -> Array:
	var cat := ItemStats.category(item)
	var tags: Array = [cat]
	var props: Dictionary = item.get("properties", {})
	if cat == "weapon":
		tags.append("caster" if item.item_class in ItemStats.CASTER else "attack")
	if cat == "armour":
		if props.has("Armour"):
			tags.append("defence_armour")
		if props.has("Evasion Rating"):
			tags.append("defence_evasion")
		if props.has("Energy Shield"):
			tags.append("defence_es")
		if item.get("item_class", "") == "Boots":
			tags.append("boots")
	return tags


static func _roll_text(entry: Dictionary, item_level: int, grade: int, rng: RandomNumberGenerator) -> String:
	var t := clampf(item_level / 82.0, 0.1, 1.0)
	var top := lerpf(float(entry.lo), float(entry.hi), t)
	var low := maxf(float(entry.lo), top * clampf(0.7 + grade * 0.1, 0.5, 1.0))
	var value := maxi(1, roundi(rng.randf_range(low, maxf(low, top))))
	if entry.has("max"):
		return entry.text % [value, roundi(value * float(entry.max)) + 1]
	return entry.text % value


static func _matches(entry: Dictionary, text: String) -> bool:
	var pattern := ""
	for c in str(entry.text):
		pattern += ("\\" + c) if c in ".+*?()[]^$|" else c
	pattern = "^" + pattern.replace("%d", "\\d+").replace("%%", "%") + "$"
	return RegEx.create_from_string(pattern).search(text) != null


static func _reroll(item: Dictionary, text: String, rng: RandomNumberGenerator) -> String:
	for entry in MOD_POOL:
		if _matches(entry, text):
			return _roll_text(entry, int(item.get("item_level", 1)), 1, rng)
	return text


static func _scale_text(text: String, factor: float) -> String:
	var re := RegEx.create_from_string("\\d+")
	var out := text
	var shift := 0
	for m in re.search_all(text):
		var value := str(roundi(int(m.get_string()) * factor))
		out = out.substr(0, m.get_start() + shift) + value + out.substr(m.get_end() + shift)
		shift += value.length() - m.get_string().length()
	return out


# --- Local changes to weapon damage and armour defences -----------------------------

## Sums of the mods that change the item's own numbers (PoE2 shows those already applied).
static func _local_totals(mods: Array, cat: String) -> Dictionary:
	var t := {"inc_physical": 0.0, "inc_attack_speed": 0.0, "inc_crit": 0.0, "crit_flat": 0.0, "added": {},
		"armour_flat": 0.0, "armour_inc": 0.0, "evasion_flat": 0.0, "evasion_inc": 0.0, "es_flat": 0.0, "es_inc": 0.0}
	if not cat in ["weapon", "armour"]:
		return t
	for mod in mods:
		for line in str(mod.text).split("\n"):
			_read_local(line.strip_edges(), cat, t)
	return t


static func _read_local(line: String, cat: String, t: Dictionary) -> void:
	var patterns := {
		"weapon": [["^(\\d+)% increased Physical Damage$", "inc_physical"], ["^(\\d+)% increased Attack Speed$", "inc_attack_speed"],
			["^(\\d+)% increased Critical Hit Chance$", "inc_crit"], ["^\\+(\\d+(?:\\.\\d+)?)% to Critical Hit Chance$", "crit_flat"]],
		"armour": [["^\\+(\\d+) to Armour$", "armour_flat"], ["^(\\d+)% increased Armour$", "armour_inc"],
			["^\\+(\\d+) to Evasion Rating$", "evasion_flat"], ["^(\\d+)% increased Evasion Rating$", "evasion_inc"],
			["^\\+(\\d+) to maximum Energy Shield$", "es_flat"], ["^(\\d+)% increased (?:maximum )?Energy Shield$", "es_inc"]],
	}
	for entry in patterns[cat]:
		if not _re_inc.has(entry[0]):
			_re_inc[entry[0]] = RegEx.create_from_string(entry[0])
		var m: RegExMatch = _re_inc[entry[0]].search(line)
		if m:
			t[entry[1]] += float(m.get_string(1))
			return
	if cat == "weapon":
		var added := RegEx.create_from_string("^Adds (\\d+) to (\\d+) (Physical|Fire|Cold|Lightning|Chaos) Damage$").search(line)
		if added:
			var kind := added.get_string(3)
			var have: Array = t.added.get(kind, [0.0, 0.0])
			t.added[kind] = [have[0] + float(added.get_string(1)), have[1] + float(added.get_string(2))]
	else:
		var pair := RegEx.create_from_string("^(\\d+)% increased (Armour|Evasion|Energy Shield)(?:,| and) (Armour|Evasion|Energy Shield)").search(line)
		if pair:
			for i in [2, 3]:
				t[{"Armour": "armour_inc", "Evasion": "evasion_inc", "Energy Shield": "es_inc"}[pair.get_string(i)]] += float(pair.get_string(1))


## Moves the shown numbers from the old local mods to the new ones.
static func _apply_local(item: Dictionary, before: Dictionary, after: Dictionary, cat: String) -> void:
	var props: Dictionary = item.get("properties", {}).duplicate()
	if cat == "weapon":
		var phys: String = props.get("Physical Damage", "")
		var old_added: Array = before.added.get("Physical", [0.0, 0.0])
		var new_added: Array = after.added.get("Physical", [0.0, 0.0])
		if phys != "" or new_added[1] > 0.0:
			var lo_hi := _range(phys)
			var keep: float = (100.0 + before.inc_physical)
			var grow: float = (100.0 + after.inc_physical)
			var lo: float = (lo_hi[0] / keep * 100.0 - old_added[0] + new_added[0]) * grow / 100.0
			var hi: float = (lo_hi[1] / keep * 100.0 - old_added[1] + new_added[1]) * grow / 100.0
			props["Physical Damage"] = "%d-%d" % [maxi(0, roundi(lo)), maxi(0, roundi(hi))]
		for kind in ["Fire", "Cold", "Lightning", "Chaos"]:
			var old_k: Array = before.added.get(kind, [0.0, 0.0])
			var new_k: Array = after.added.get(kind, [0.0, 0.0])
			if old_k == new_k:
				continue
			var shown := _range(props.get(kind + " Damage", ""))
			props[kind + " Damage"] = "%d-%d" % [maxi(0, roundi(shown[0] - old_k[0] + new_k[0])), maxi(0, roundi(shown[1] - old_k[1] + new_k[1]))]
		if props.has("Attacks per Second"):
			var aps := ItemStats._number(props["Attacks per Second"])
			props["Attacks per Second"] = "%.2f" % (aps / (100.0 + before.inc_attack_speed) * (100.0 + after.inc_attack_speed))
		if props.has("Critical Hit Chance"):
			var crit: float = ItemStats._number(props["Critical Hit Chance"]) - before.crit_flat
			props["Critical Hit Chance"] = "%.2f%%" % (crit / (100.0 + before.inc_crit) * (100.0 + after.inc_crit) + after.crit_flat)
	elif cat == "armour":
		for pair in [["Armour", "armour"], ["Evasion Rating", "evasion"], ["Energy Shield", "es"]]:
			if not props.has(pair[0]):
				continue
			var shown := ItemStats._number(props[pair[0]])
			var base: float = shown / (100.0 + before[pair[1] + "_inc"]) * 100.0 - before[pair[1] + "_flat"]
			props[pair[0]] = str(maxi(0, roundi((base + after[pair[1] + "_flat"]) * (100.0 + after[pair[1] + "_inc"]) / 100.0)))
	item.properties = props


static func _range(text: String) -> Array:
	var m := RegEx.create_from_string("(\\d+)-(\\d+)").search(text)
	if m == null:
		return [0.0, 0.0]
	return [float(m.get_string(1)), float(m.get_string(2))]
