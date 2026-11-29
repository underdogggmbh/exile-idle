class_name FighterStats
extends RefCounted
## Works out a fighter's combat numbers from attributes, traits, level and gear.
## Our own rules, loosely shaped like PoE so the item stats mean what you'd expect.

const UNARMED := {
	"damage": {"physical": 4.0}, "attacks_per_second": 1.2, "crit": 5.0,
	"role": "melee", "two_handed": false, "skill_level": 0, "skill_name": "",
}
const RESIST_CAP := 75.0
const BASE_CRIT_BONUS := 100.0 ## percent extra damage on a crit
const SPELL_BASE_CRIT := 7.0
const SPELL_CASTS_PER_SECOND := 1.25
const LIFE_PER_LEVEL := 4.0
## A typical enemy used for the power score. Combat uses the real enemies of each run.
const REFERENCE_HIT := 40.0
const REFERENCE_EVASION_SCALE := 600.0

static var _item_cache := {}


## Stats for one item, cached by item id (items never change after they arrive, crafting bumps "version").
static func item_stats(item: Dictionary) -> Dictionary:
	var key := "%s:%s" % [item.get("id", ""), item.get("version", 0)]
	if key == ":0" or not _item_cache.has(key):
		var stats := ItemStats.of(item)
		if key != ":0":
			_item_cache[key] = stats
		return stats
	return _item_cache[key]


## extra: company-wide modifiers, for example low morale.
static func compute(fighter: Dictionary, armory: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var mods := {}
	var defence := {"armour": 0.0, "evasion": 0.0, "energy_shield": 0.0, "block": 0.0, "spirit": 0.0}
	var weapon: Dictionary = UNARMED
	var weapon_class := ""
	var flasks: Array = []
	var unknown: Array = []

	for trait_id in fighter.get("traits", []):
		_merge(mods, CompanyRules.TRAITS.get(trait_id, {}).get("stats", {}))
	_merge(mods, Progression.bonus_stats(fighter))
	_merge(mods, extra)
	for slot in CompanyRules.SLOTS:
		var id: String = fighter.equipment.get(slot, "")
		if id == "" or not armory.has(id):
			continue
		var stats := item_stats(armory[id])
		_merge(mods, stats.stats)
		for key in defence:
			defence[key] += stats.defence.get(key, 0.0)
		if slot == "weapon" and not stats.weapon.is_empty():
			weapon = stats.weapon
			weapon_class = armory[id].get("item_class", "")
		if not stats.flask.is_empty():
			flasks.append(stats.flask)
		unknown.append_array(stats.unknown)

	# The skill from the library: spells make the fighter a caster, buffs add to every stat line.
	var skill: Dictionary = fighter.get("skill", {})
	var effects := {}
	var skill_problem := ""
	if not skill.is_empty():
		skill_problem = SkillRules.problem(skill, weapon_class, weapon.role)
		if skill_problem == "":
			effects = SkillRules.effects(skill)
			_merge(mods, effects.buff)
			if effects.kind == "spell":
				# A wand, staff or sceptre casts the learned spell at least at its own skill level; without
				# one the spell is weaker, so gems never replace gear.
				var focus: bool = weapon.role == "caster"
				weapon = weapon.duplicate()
				weapon.role = "caster"
				weapon.skill_level = maxi(int(effects.level), int(weapon.get("skill_level", 0))) if focus else int(effects.level)
				weapon.skill_name = skill.name
				weapon.element = effects.element
				if not focus:
					effects.spell_scale = SkillRules.SPELL_WITHOUT_FOCUS

	var m := func(key: String) -> float: return mods.get(key, 0.0)
	var attributes := {
		"str": fighter.attributes.str + m.call("str") + m.call("all_attributes"),
		"dex": fighter.attributes.dex + m.call("dex") + m.call("all_attributes"),
		"int": fighter.attributes.int + m.call("int") + m.call("all_attributes"),
	}

	var out := {"attributes": attributes, "role": weapon.role, "unknown": unknown, "flasks": flasks}
	out.life = (fighter.base_life + (fighter.level - 1) * LIFE_PER_LEVEL + attributes.str * 0.5 + m.call("life_flat")) * (1.0 + m.call("life_inc") / 100.0)
	out.mana = (30.0 + attributes.int * 0.5 + m.call("mana_flat")) * (1.0 + m.call("mana_inc") / 100.0)
	out.energy_shield = (defence.energy_shield + m.call("es_flat")) * (1.0 + (m.call("es_inc") + attributes.int * 0.2 + m.call("defences_inc")) / 100.0)
	out.armour = (defence.armour + m.call("armour_flat")) * (1.0 + (m.call("armour_inc") + m.call("defences_inc")) / 100.0)
	out.evasion = (defence.evasion + m.call("evasion_flat")) * (1.0 + (m.call("evasion_inc") + attributes.dex * 0.2 + m.call("defences_inc")) / 100.0)
	out.block = clampf(defence.block * (1.0 + m.call("block_inc") / 100.0) + m.call("block_flat"), 0.0, 50.0)
	out.spirit = defence.spirit + m.call("spirit")
	out.accuracy = (60.0 + attributes.dex * 2.0 + m.call("accuracy_flat")) * (1.0 + m.call("accuracy_inc") / 100.0)

	var resists := {}
	for kind in ["fire", "cold", "lightning"]:
		resists[kind] = m.call(kind + "_res") + m.call("all_res")
	resists["chaos"] = m.call("chaos_res")
	out.resists_raw = resists
	var capped := {}
	for kind in resists:
		capped[kind] = minf(resists[kind], RESIST_CAP)
	out.resists = capped

	_damage(out, weapon, mods, attributes, effects)

	out.skill_name = str(skill.get("name", ""))
	out.skill_level = int(weapon.skill_level) if effects.get("kind", "") == "spell" else int(skill.get("level", 0))
	out.skill_problem = skill_problem
	out.splash = int(effects.get("splash", 0))
	out.minions = int(effects.get("minions", 0))
	out.minion_name = SkillRules.minion_name(skill) if out.minions > 0 else ""
	out.minion_stats = SkillRules.minion_stats(int(effects.level), float(effects.minion_more)) if out.minions > 0 else {}
	out.life_on_hit = m.call("life_on_hit")
	out.life_on_kill = m.call("life_on_kill")
	out.life_regen = m.call("life_regen") + out.dps_by_type.get("physical", 0.0) * m.call("leech") / 100.0 + out.life_on_hit * out.speed
	out.life_regen += out.dps * float(effects.get("leech", 0.0)) / 100.0
	out.move_speed = m.call("move_speed")
	out.rarity = m.call("rarity")
	out.wither_chance = m.call("wither_chance")
	out.wound_recovery = m.call("wound_recovery")

	out.ehp = _effective_life(out)
	var dps_power: float = out.dps * (1.0 + out.splash * SkillRules.SPLASH_SHARE * 0.5)
	var ehp_power: float = out.ehp
	if out.minions > 0:
		dps_power += out.minions * float(out.minion_stats.dps_by_type.physical)
		ehp_power += out.minions * float(out.minion_stats.life) * 0.5
	out.power = roundi(sqrt(maxf(dps_power, 1.0) * ehp_power))
	return out


static func _damage(out: Dictionary, weapon: Dictionary, mods: Dictionary, attributes: Dictionary, effects: Dictionary = {}) -> void:
	var m := func(key: String) -> float: return mods.get(key, 0.0)
	var base := {}
	var speed: float
	var crit: float
	var inc_common: float = m.call("inc_damage")

	if weapon.role == "caster":
		var level: float = maxf(weapon.skill_level, 1.0) + m.call("spell_levels")
		var element: String = weapon.get("element", skill_element(weapon.skill_name))
		base[element] = 8.0 + 4.0 * level + 0.1 * level * level
		for kind in ItemStats.DAMAGE_TYPES:
			var added: float = (m.call("added_spell_%s_min" % kind) + m.call("added_spell_%s_max" % kind)) / 2.0
			if added > 0.0:
				base[kind] = base.get(kind, 0.0) + added
		speed = SPELL_CASTS_PER_SECOND * (1.0 + m.call("inc_cast_speed") / 100.0)
		crit = SPELL_BASE_CRIT * (1.0 + m.call("inc_crit") / 100.0) + m.call("crit_flat")
		inc_common += m.call("inc_spell") + attributes.int * 0.2
		out.skill = "%s (level %d)" % [weapon.skill_name if weapon.skill_name != "" else "Spell", level]
	else:
		for kind in weapon.damage:
			base[kind] = weapon.damage[kind]
		for kind in ItemStats.DAMAGE_TYPES:
			var added: float = (m.call("added_attack_%s_min" % kind) + m.call("added_attack_%s_max" % kind)) / 2.0
			if added > 0.0:
				base[kind] = base.get(kind, 0.0) + added
		speed = weapon.attacks_per_second * (1.0 + m.call("inc_attack_speed") / 100.0)
		crit = weapon.crit * (1.0 + m.call("inc_crit") / 100.0) + m.call("crit_flat")
		inc_common += m.call("inc_attack")
		inc_common += m.call("inc_projectile") if weapon.role == "ranged" else m.call("inc_melee")
		out.skill = "Attack"

	if not effects.is_empty():
		crit *= 1.0 + float(effects.crit_inc) / 100.0
		speed *= 1.0 + float(effects.more_speed) / 100.0
	crit = clampf(crit, 0.0, 100.0)
	var crit_bonus: float = (BASE_CRIT_BONUS + m.call("crit_bonus_flat")) * (1.0 + m.call("crit_bonus_inc") / 100.0)
	var crit_factor: float = 1.0 + crit / 100.0 * crit_bonus / 100.0

	var hit_by_type := {}
	var dps_by_type := {}
	var total := 0.0
	for kind in base:
		var inc: float = inc_common + m.call("inc_" + kind)
		if kind == "physical":
			inc += attributes.str * 0.2
		elif kind in ["fire", "cold", "lightning"]:
			inc += m.call("inc_elemental")
			if weapon.role != "caster":
				inc += m.call("inc_elemental_attacks")
		hit_by_type[kind] = base[kind] * maxf(1.0 + inc / 100.0, 0.0)
	if not effects.is_empty():
		# Skill: part of the hit added as other damage types, then "more" damage on everything.
		var hit_total := 0.0
		for kind in hit_by_type:
			hit_total += hit_by_type[kind]
		for kind in effects.extra:
			hit_by_type[kind] = hit_by_type.get(kind, 0.0) + hit_total * float(effects.extra[kind])
		var more := (1.0 + float(effects.more_damage) / 100.0) * float(effects.get("spell_scale", 1.0))
		for kind in hit_by_type:
			hit_by_type[kind] *= more
	for kind in hit_by_type:
		dps_by_type[kind] = hit_by_type[kind] * speed * crit_factor
		total += dps_by_type[kind]

	out.hit_by_type = hit_by_type
	out.dps_by_type = dps_by_type
	out.dps = total
	out.speed = speed
	out.crit = crit
	out.crit_bonus = crit_bonus


## Life plus energy shield, stretched by how much damage armour, evasion, block and resists stop.
static func _effective_life(out: Dictionary) -> float:
	var armour_reduction: float = out.armour / (out.armour + 10.0 * REFERENCE_HIT)
	var elemental: float = (out.resists.fire + out.resists.cold + out.resists.lightning) / 300.0
	var chaos: float = out.resists.chaos / 100.0
	var taken: float = 0.5 * (1.0 - armour_reduction) + 0.4 * (1.0 - elemental) + 0.1 * (1.0 - chaos)
	var evade: float = clampf(out.evasion / (out.evasion + REFERENCE_EVASION_SCALE), 0.0, 0.75)
	taken *= (1.0 - evade) * (1.0 - out.block / 100.0)
	return (out.life + out.energy_shield) / maxf(taken, 0.05)


## Damage type of a spell from its name.
static func skill_element(skill_name: String) -> String:
	var lower := skill_name.to_lower()
	for pair in [["chaos", "chaos"], ["wither", "chaos"], ["contagion", "chaos"], ["essence", "chaos"],
			["fire", "fire"], ["flame", "fire"], ["ember", "fire"], ["incinerat", "fire"], ["burn", "fire"],
			["frost", "cold"], ["ice", "cold"], ["cold", "cold"], ["freez", "cold"], ["snow", "cold"],
			["spark", "lightning"], ["lightning", "lightning"], ["shock", "lightning"], ["arc", "lightning"], ["storm", "lightning"],
			["bone", "physical"], ["unearth", "physical"], ["physical", "physical"]]:
		if lower.contains(pair[0]):
			return pair[1]
	return "fire"


## What the fighter would look like with this item in this slot (displaced items come off).
static func with_item(fighter: Dictionary, armory: Dictionary, item: Dictionary, slot: String, extra: Dictionary = {}) -> Dictionary:
	var trial := fighter.duplicate(true)
	for displaced in CompanyRules.displaced_slots(item, slot, fighter.equipment, armory):
		trial.equipment[displaced] = ""
	for other_slot in trial.equipment:
		if trial.equipment[other_slot] == item.id:
			trial.equipment[other_slot] = ""
	trial.equipment[slot] = item.id
	return compute(trial, armory, extra)


## The best slot for an item on this fighter, with the power change.
## Returns {"slot", "power_before", "power_after", "problem"}.
## extra: the company-wide bonus (Stronghold.company_stats()), on both sides so the numbers match the roster.
static func best_fit(fighter: Dictionary, armory: Dictionary, item: Dictionary, current: Dictionary = {}, extra: Dictionary = {}) -> Dictionary:
	if current.is_empty():
		current = compute(fighter, armory, extra)
	var best := {"slot": "", "power_before": current.power, "power_after": -1, "problem": "Can't be worn."}
	for slot in CompanyRules.slots_for(item):
		if fighter.equipment.get(slot, "") == item.id:
			return {"slot": slot, "power_before": current.power, "power_after": current.power, "problem": "", "worn": true}
		var problem := CompanyRules.equip_problem(item, current.attributes, fighter.equipment, armory, slot)
		if problem != "":
			if best.power_after < 0:
				best.problem = problem
			continue
		var after := with_item(fighter, armory, item, slot, extra)
		if after.power > best.power_after:
			best = {"slot": slot, "power_before": current.power, "power_after": after.power, "problem": ""}
	return best


static func _merge(into: Dictionary, add: Dictionary) -> void:
	for key in add:
		into[key] = into.get(key, 0.0) + float(add[key])
