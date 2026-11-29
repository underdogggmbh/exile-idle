class_name SkillRules
extends RefCounted
## The library's rules: PoE2 skill gems become a fighter's skill, support gems change it, uncut gems level it.
##
## fighter.skill = {} or {"name", "tags": [PoE2 gem tags], "level", "supports": [{"name", "effect", "tier"}]}
## A skill works only with the right weapon: bow skills need a bow, melee skills a melee weapon.
## Spells and minion skills work with anything. FighterStats.compute reads effects() for the active skill.

const MAX_LEVEL := 20
## Tags that make a skill hit more than one enemy.
const AREA_TAGS := ["AoE", "Chain", "Fork", "Nova", "Pierce"]
const ELEMENT_TAGS := {"Fire": "fire", "Cold": "cold", "Lightning": "lightning", "Chaos": "chaos", "Physical": "physical"}
## Weapon tags on attack gems -> weapon classes that can use them.
const WEAPON_TAGS := {
	"Bow": ["Bows"], "Crossbow": ["Crossbows"], "Mace": ["One Hand Maces", "Two Hand Maces"],
	"Quarterstaff": ["Quarterstaves"], "Spear": ["Spears"], "Sword": ["One Hand Swords", "Two Hand Swords"],
	"Axe": ["One Hand Axes", "Two Hand Axes"], "Dagger": ["Daggers"], "Claw": ["Claws"], "Flail": ["Flails"],
	"Shield": [],
}
## Tags that mark a spirit gem: a lasting buff instead of a skill that hits.
const BUFF_TAGS := ["Persistent", "Buff", "Herald", "Aura", "Meta"]

## What an uncut skill gem can be cut into, like in PoE2. Real PoE2 skills and their gem tags.
const SKILL_BOOK := {
	"Fireball": ["Spell", "Projectile", "AoE", "Fire"],
	"Ice Nova": ["Spell", "AoE", "Cold", "Nova"],
	"Spark": ["Spell", "Projectile", "Lightning"],
	"Essence Drain": ["Spell", "Projectile", "Chaos"],
	"Unearth": ["Spell", "Minion", "AoE", "Physical"],
	"Raise Zombie": ["Spell", "Minion", "Physical"],
	"Lightning Arrow": ["Attack", "Projectile", "Lightning", "Chain", "Bow"],
	"Ice Shot": ["Attack", "Projectile", "AoE", "Cold", "Bow"],
	"Fragmentation Rounds": ["Attack", "Projectile", "AoE", "Physical", "Crossbow"],
	"Galvanic Shards": ["Attack", "Projectile", "Lightning", "Crossbow"],
	"Boneshatter": ["Attack", "Melee", "Strike", "AoE", "Physical", "Mace"],
	"Rolling Slam": ["Attack", "Melee", "Slam", "AoE", "Physical", "Mace"],
	"Falling Thunder": ["Attack", "Melee", "AoE", "Lightning", "Quarterstaff"],
	"Ice Strike": ["Attack", "Melee", "Strike", "Cold", "Quarterstaff"],
	"Whirling Slash": ["Attack", "Melee", "AoE", "Physical", "Spear"],
	"Lightning Spear": ["Attack", "Projectile", "Lightning", "Spear"],
	"Cleave": ["Attack", "Melee", "AoE", "Physical"],
	"Herald of Ash": ["Buff", "Persistent", "Fire", "Herald"],
}

## Support effects. Cut support gems are matched by words in their name and tags, uncut ones are engraved
## with the effect the player picks. "words" are matched case-insensitively.
const SUPPORTS := {
	"damage": {"name": "Damage", "text": "%d%% more damage", "value": 15, "words": []},
	"speed": {"name": "Speed", "text": "%d%% more attack and cast speed", "value": 12,
		"words": ["tempo", "speed", "rapid", "faster", "haste", "momentum", "alacrity"]},
	"physical": {"name": "Brutality", "text": "%d%% more physical damage", "value": 25,
		"words": ["brutal", "heft", "physical", "bludgeon", "crush", "impact"]},
	"fire": {"name": "Fire", "text": "adds %d%% of damage as fire", "value": 20,
		"words": ["fire", "ignit", "burn", "flame", "searing", "inferno", "scorch"]},
	"cold": {"name": "Cold", "text": "adds %d%% of damage as cold", "value": 20,
		"words": ["cold", "ice", "chill", "frost", "freez", "glacial"]},
	"lightning": {"name": "Lightning", "text": "adds %d%% of damage as lightning", "value": 20,
		"words": ["lightning", "shock", "electro", "spark", "storm"]},
	"chaos": {"name": "Chaos", "text": "adds %d%% of damage as chaos", "value": 15,
		"words": ["chaos", "wither", "despair", "poison", "corrupt"]},
	"crit": {"name": "Precision", "text": "%d%% more critical hit chance", "value": 60,
		"words": ["crit", "deadly", "precision", "execute", "pinpoint"]},
	"area": {"name": "Area", "text": "hits %d more enemy nearby", "value": 1,
		"words": ["area", "splash", "chain", "fork", "pierce", "scatter", "concentrat", "nova"]},
	"life": {"name": "Life", "text": "leeches %d%% of damage as life", "value": 3,
		"words": ["life", "leech", "mending", "blood", "vital", "regen"]},
	"minion": {"name": "Minions", "text": "minions are %d%% stronger", "value": 30,
		"words": ["minion", "frenzy", "meat shield", "command", "sacrifice"]},
}
## What an uncut support gem can be engraved as, in this order on the screen.
const ENGRAVE := ["damage", "speed", "area", "crit", "life", "fire", "cold", "lightning", "minion"]
const SPLASH_SHARE := 0.4
## A spell cast without a wand, staff or sceptre does this share of its damage.
const SPELL_WITHOUT_FOCUS := 0.6
const MAX_SPLASH := 3
const MINION_NAMES := [["zombie", "Zombie"], ["skelet", "Skeleton"], ["unearth", "Bone Construct"], ["bone", "Bone Construct"],
	["spectre", "Spectre"], ["golem", "Golem"]]


# --- Reading gems -------------------------------------------------------------

## What a gem item is for the library: {"kind", "name", "level", "tags", "tier"} or {} if it is not a gem.
## kind: "skill", "support", "uncut_skill", "uncut_support", "uncut_spirit".
static func gem_info(item: Dictionary) -> Dictionary:
	var item_class: String = item.get("item_class", "")
	if not item_class.contains("Gem"):
		return {}
	var item_name: String = item.get("name", "")
	var level := int(item.get("gem_level", 0))
	var m := RegEx.create_from_string("\\(Level (\\d+)\\)").search(item_name)
	if m:
		level = int(m.get_string(1))
	var tier := _tier_of(item_name)
	if item_class.begins_with("Uncut"):
		var kind := "uncut_skill"
		if item_class.contains("Support"):
			kind = "uncut_support"
		elif item_class.contains("Spirit"):
			kind = "uncut_spirit"
		return {"kind": kind, "name": item_name, "level": maxi(level, 1), "tags": [], "tier": maxi(tier, clampi(level, 1, 3))}
	var tags := gem_tags(item)
	if item_class.contains("Support") or has_tag(tags, "Support"):
		return {"kind": "support", "name": item_name, "level": maxi(level, 1), "tags": tags, "tier": maxi(tier, 1)}
	return {"kind": "skill", "name": item_name, "level": clampi(maxi(level, 1), 1, MAX_LEVEL), "tags": tags, "tier": 1}


## A gem's color, like PoE2: "str" red, "dex" green, "int" blue, "uncut" pale, "spirit" gold.
## Takes a gem item, or a learned skill ({name, tags}). Items use their attribute requirement when they have one.
static func gem_color(gem: Dictionary) -> String:
	var info := gem_info(gem) if gem.has("item_class") else gem
	match str(info.get("kind", "")):
		"uncut_skill", "uncut_support":
			return "uncut"
		"uncut_spirit":
			return "spirit"
	if gem.has("item_class"):
		var req := CompanyRules.requirements(gem)
		var best := ""
		for key in ["str", "dex", "int"]:
			if int(req[key]) > 0 and (best == "" or int(req[key]) > int(req[best])):
				best = key
		if best != "":
			return best
	var tags: Array = info.get("tags", [])
	if has_tag(tags, "Spell") or has_tag(tags, "Minion"):
		return "int"
	for tag in ["Bow", "Crossbow", "Spear", "Projectile"]:
		if has_tag(tags, tag):
			return "dex"
	return "str"


## The tag line of a gem ("Spell, Minion, AoE, Physical"), as a list.
static func gem_tags(item: Dictionary) -> Array:
	var sections: PackedStringArray = str(item.get("raw", "")).split("--------")
	if sections.size() < 2:
		return []
	for line in sections[1].strip_edges().split("\n"):
		var clean := line.strip_edges()
		if clean == "" or clean.contains(":"):
			continue
		var out: Array = []
		for word in clean.split(","):
			if word.strip_edges() != "":
				out.append(word.strip_edges())
		return out
	return []


## "Brutality III" -> 3. Roman numerals I to V at the end of a support's name.
static func _tier_of(item_name: String) -> int:
	var parts := item_name.split(" ")
	var last := parts[parts.size() - 1]
	return {"I": 1, "II": 2, "III": 3, "IV": 4, "V": 5}.get(last, 0)


## The support effect a cut support gem gives, from its name and tags.
static func support_effect(gem: Dictionary) -> String:
	# Words are matched at the start of a word, so "ice" finds "Ice Bite" but not "Practiced".
	var words := " %s " % RegEx.create_from_string("[^a-z]+").sub(
		(str(gem.name) + " " + " ".join(PackedStringArray(gem.get("tags", [])))).to_lower(), " ", true)
	for effect in SUPPORTS:
		for word in SUPPORTS[effect].words:
			if words.contains(" " + word):
				return effect
	return "damage"


## A gem tag check that also accepts longer forms ("Chain" matches "Chaining", "Bow" matches "Bows").
static func has_tag(tags: Array, tag: String) -> bool:
	for t in tags:
		if str(t).begins_with(tag):
			return true
	return false


# --- What a skill does ------------------------------------------------------------

static func kind_of(skill: Dictionary) -> String:
	var tags: Array = skill.get("tags", [])
	if has_tag(tags, "Spell"):
		return "spell"
	if has_tag(tags, "Attack"):
		return "attack"
	if has_tag(tags, "Minion"):
		return "minion"
	for tag in BUFF_TAGS:
		if has_tag(tags, tag):
			return "buff"
	return "attack"


static func element_of(skill: Dictionary) -> String:
	for tag in skill.get("tags", []):
		for element in ELEMENT_TAGS:
			if str(tag).begins_with(element):
				return ELEMENT_TAGS[element]
	return FighterStats.skill_element(str(skill.get("name", "")))


## Why a fighter with this weapon cannot use the skill, or "".
## weapon_class is "" when unarmed. role is the weapon's role ("melee", "ranged", "caster").
static func problem(skill: Dictionary, weapon_class: String, role: String) -> String:
	var tags: Array = skill.get("tags", [])
	if not has_tag(tags, "Attack"):
		return ""
	for tag in WEAPON_TAGS:
		if has_tag(tags, tag) and tag != "Shield":
			if weapon_class in WEAPON_TAGS[tag]:
				return ""
			return "Needs a %s." % tag.to_lower()
	if has_tag(tags, "Melee") and role != "melee":
		return "Needs a melee weapon."
	if has_tag(tags, "Projectile") and role == "melee" and not has_tag(tags, "Melee"):
		return "Needs a ranged weapon."
	return ""


## Everything the skill and its supports change, for FighterStats: more damage and speed in percent,
## extra damage as other types (share of the damage), area hits, life leech, crit and minions.
static func effects(skill: Dictionary) -> Dictionary:
	var level := clampi(int(skill.get("level", 1)), 1, MAX_LEVEL)
	var kind := kind_of(skill)
	var tags: Array = skill.get("tags", [])
	var out := {"kind": kind, "level": level, "more_damage": 0.0, "more_speed": 0.0, "extra": {}, "splash": 0,
		"leech": 0.0, "crit_inc": 0.0, "minions": 0, "minion_more": 0.0, "buff": {}, "element": element_of(skill)}
	match kind:
		"attack":
			out.more_damage = 10.0 + 2.5 * level
			var element: String = out.element
			if element != "physical" and element != "":
				out.extra[element] = 0.25 + 0.01 * level
		"buff":
			out.buff = {"inc_damage": 5.0 + level, "defences_inc": 5.0 + level}
			if out.element in ["fire", "cold", "lightning"]:
				out.buff["inc_" + str(out.element)] = 5.0 + level
	for tag in AREA_TAGS:
		if has_tag(tags, tag):
			out.splash = 1
			break
	if has_tag(tags, "Minion"):
		out.minions = clampi(1 + level / 8, 1, 3)
	for support in skill.get("supports", []):
		var effect: String = support.get("effect", "damage")
		var value := support_value(support)
		match effect:
			"damage":
				out.more_damage += value
			"speed":
				out.more_speed += value
			"physical":
				if out.element == "physical" or kind == "attack":
					out.more_damage += value * 0.8
				else:
					out.more_damage += value * 0.3
			"fire", "cold", "lightning", "chaos":
				out.extra[effect] = float(out.extra.get(effect, 0.0)) + value / 100.0
			"crit":
				out.crit_inc += value
			"area":
				out.splash += int(value)
			"life":
				out.leech += value
			"minion":
				out.minion_more += value
	out.splash = mini(out.splash, MAX_SPLASH)
	return out


## Support effects that do something for this skill, so the library never offers a wasted one.
static func useful_supports(skill: Dictionary) -> Array:
	var out: Array = []
	for effect in SUPPORTS:
		if effect == "minion" and not has_tag(skill.get("tags", []), "Minion"):
			continue
		out.append(effect)
	return out


## A support's strength: its base value, a quarter more per tier above the first.
static func support_value(support: Dictionary) -> float:
	var base: float = SUPPORTS.get(support.get("effect", "damage"), SUPPORTS.damage).value
	if support.get("effect", "") == "area":
		return base
	return base * (1.0 + 0.25 * (clampi(int(support.get("tier", 1)), 1, 5) - 1))


static func support_text(support: Dictionary) -> String:
	var entry: Dictionary = SUPPORTS.get(support.get("effect", "damage"), SUPPORTS.damage)
	var words: String = entry.text % roundi(support_value(support))
	if support.get("effect", "") == "area" and roundi(support_value(support)) != 1:
		words = words.replace("enemy", "enemies")
	return words


## Plain words for what a skill does, for the library and tooltips.
static func describe(skill: Dictionary) -> String:
	var e := effects(skill)
	var parts := PackedStringArray()
	match e.kind:
		"spell":
			parts.append("casts %s (%s damage)" % [skill.name, e.element])
		"attack":
			parts.append("%d%% more attack damage" % roundi(e.more_damage))
		"buff":
			parts.append("%d%% increased damage and defences" % roundi(5.0 + e.level))
	for element in e.extra:
		parts.append("adds %d%% as %s" % [roundi(float(e.extra[element]) * 100.0), element])
	if e.splash > 0:
		parts.append("hits %d more %s nearby" % [e.splash, "enemy" if e.splash == 1 else "enemies"])
	if e.minions > 0:
		parts.append("%d %s%s in front" % [e.minions, minion_name(skill), " fights" if e.minions == 1 else "s fight"])
	if e.kind == "spell" and e.more_damage > 0.0:
		parts.append("%d%% more damage" % roundi(e.more_damage))
	if e.more_speed > 0.0:
		parts.append("%d%% faster" % roundi(e.more_speed))
	if e.crit_inc > 0.0:
		parts.append("%d%% more crit chance" % roundi(e.crit_inc))
	if e.leech > 0.0:
		parts.append("leeches %d%% as life" % roundi(e.leech))
	var text := ", ".join(parts)
	return text.substr(0, 1).to_upper() + text.substr(1) + "." if text != "" else "No effect yet."


static func minion_name(skill: Dictionary) -> String:
	var lower := str(skill.get("name", "")).to_lower()
	for pair in MINION_NAMES:
		if lower.contains(pair[0]):
			return pair[1]
	return "Minion"


## Skills an uncut gem can become for a fighter with this weapon: names that have no problem.
## Uncut spirit gems become lasting buffs, uncut skill gems everything else.
static func cuttable(weapon_class: String, role: String, gem_kind: String = "uncut_skill") -> Array:
	var out: Array = []
	for skill_name in SKILL_BOOK:
		var skill := {"name": skill_name, "tags": SKILL_BOOK[skill_name]}
		if (kind_of(skill) == "buff") != (gem_kind == "uncut_spirit"):
			continue
		if problem(skill, weapon_class, role) == "":
			out.append(skill_name)
	return out


## How many supports a skill can hold with the library at this level.
static func support_slots(library_level: int) -> int:
	return [0, 1, 2, 3][clampi(library_level, 0, 3)]


# --- Minions --------------------------------------------------------------------

## Combat stats for one minion of a skill at a level, in the shape Combat expects.
static func minion_stats(level: int, more: float) -> Dictionary:
	var mult := 1.0 + more / 100.0
	return unit_stats((40.0 + 14.0 * level) * mult, 15.0 * level, 10.0 * level, (5.0 + 2.6 * level) * mult,
		100.0 + 15.0 * level, {}, "melee")


## A unit that is not a fighter (minion, the walls) in the shape Combat and FighterStats use.
static func unit_stats(life: float, armour: float, evasion: float, dps: float, accuracy: float, resists: Dictionary,
		role: String) -> Dictionary:
	var res := {"fire": 0.0, "cold": 0.0, "lightning": 0.0, "chaos": 0.0}
	for key in resists:
		res[key] = float(resists[key])
	var damage := {"physical": dps} if dps > 0.0 else {}
	return {
		"life": life, "energy_shield": 0.0, "flasks": [], "role": role, "accuracy": accuracy,
		"dps_by_type": damage, "hit_by_type": damage.duplicate(), "speed": 1.0, "wither_chance": 0.0,
		"life_on_kill": 0.0, "life_regen": 0.0, "block": 0.0, "armour": armour, "evasion": evasion,
		"resists": res, "splash": 0, "leech": 0.0, "minions": 0,
	}
