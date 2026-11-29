extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_library.gd
## The library: PoE2 gems become skills, supports change them, uncut gems level them,
## and skills change the fight (spells, area hits, minions).
## gems_guess.txt holds gem copies written from memory of the PoE2 format; swap in real copies on Dec 11.

var hold: Node


func _run() -> bool:
	_reading_gems()
	_skills_change_stats()
	_library_actions()
	return true


func _gems(file: String) -> Dictionary:
	var out := {}
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/" + file)):
		var item := PoeItemParser.parse(text)
		out[item.name] = item
	return out


func _reading_gems() -> void:
	var real := _gems("items_advanced.txt")
	var guess := _gems("gems_guess.txt")
	var unearth := SkillRules.gem_info(real["Unearth"])
	check("Unearth is a skill gem", unearth.kind, "skill")
	check("its tags are read", unearth.tags.has("Minion") and unearth.tags.has("Spell"), true)
	check("its level is read", unearth.level, 1)
	check("an uncut support gem is known", SkillRules.gem_info(real["Uncut Support Gem (Level 1)"]).kind, "uncut_support")
	check("an uncut skill gem has its level", SkillRules.gem_info(guess["Uncut Skill Gem (Level 8)"]).level, 8)
	check("an uncut spirit gem is known", SkillRules.gem_info(guess["Uncut Spirit Gem (Level 10)"]).kind, "uncut_spirit")
	check("a cut support is a support", SkillRules.gem_info(guess["Martial Tempo"]).kind, "support")
	check("Martial Tempo makes skills faster", SkillRules.support_effect(SkillRules.gem_info(guess["Martial Tempo"])), "speed")
	var brutality := SkillRules.gem_info(guess["Brutality II"])
	check("Brutality adds physical damage", SkillRules.support_effect(brutality), "physical")
	check("roman numerals are the tier", brutality.tier, 2)
	check("a sword is not a gem", SkillRules.gem_info({"item_class": "One Hand Swords"}).is_empty(), true)
	check("\"ice\" does not match inside a word", SkillRules.support_effect({"name": "Practiced Combo", "tags": ["Support"]}), "damage")
	check("but matches at a word start", SkillRules.support_effect({"name": "Ice Bite", "tags": ["Support"]}), "cold")
	check("tags match longer forms", SkillRules.effects({"name": "X", "tags": ["Attack", "Chaining"], "level": 1}).splash, 1)

	var arrow := SkillRules.gem_info(guess["Lightning Arrow"])
	check("bow skills need a bow", SkillRules.problem(arrow, "One Hand Maces", "melee"), "Needs a bow.")
	check("and work with one", SkillRules.problem(arrow, "Bows", "ranged"), "")
	check("spells work with anything", SkillRules.problem(unearth, "One Hand Maces", "melee"), "")
	check("melee skills need a melee weapon", SkillRules.problem({"tags": SkillRules.SKILL_BOOK.Cleave}, "Bows", "ranged"),
		"Needs a melee weapon.")
	check("a bow fighter can cut Lightning Arrow", SkillRules.cuttable("Bows", "ranged").has("Lightning Arrow"), true)
	check("but not Boneshatter", SkillRules.cuttable("Bows", "ranged").has("Boneshatter"), false)
	check("spirit gems become buffs", SkillRules.cuttable("", "melee", "uncut_spirit"), ["Herald of Ash"])
	check("words for a skill", SkillRules.describe({"name": "Unearth", "tags": unearth.tags, "level": 3, "supports": []}).begins_with("Casts Unearth"), true)


func _skills_change_stats() -> void:
	var f := CompanyRules.new_recruit(RandomNumberGenerator.new(), "witch", [])
	f.id = "w"
	var plain := FighterStats.compute(f, {})
	check("unarmed fighters attack in melee", plain.role, "melee")
	f.skill = {"name": "Fireball", "tags": SkillRules.SKILL_BOOK.Fireball, "level": 10, "supports": []}
	var fire := FighterStats.compute(f, {})
	check("a spell makes a caster", fire.role, "caster")
	check("Fireball deals fire", fire.dps_by_type.has("fire"), true)
	check("and hits a second enemy", fire.splash, 1)
	check("a level 10 spell is stronger than fists", fire.power > plain.power, true)

	f.skill = {"name": "Unearth", "tags": SkillRules.SKILL_BOOK.Unearth, "level": 9, "supports": []}
	var bones := FighterStats.compute(f, {})
	check("minion skills bring minions", bones.minions, 2)
	check("named after the skill", bones.minion_name, "Bone Construct")
	var band := [{"id": "w", "name": "Wren", "row": "back", "stats": bones}]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var result := Combat.simulate(band, WorldRules.enemy_group("millbrook"), rng)
	check("minions are not listed as fighters", result.fighters.size(), 1)
	check("their damage counts for their owner", result.fighters[0].dealt > 0, true)

	f.skill.supports = [{"name": "Speed", "effect": "speed", "tier": 1}, {"name": "Area", "effect": "area", "tier": 1}]
	var supported := FighterStats.compute(f, {})
	check("a speed support casts faster", supported.speed > bones.speed, true)
	check("an area support hits one more", supported.splash, 2)

	# Spells need a wand, staff or sceptre for full damage, and never lower a wand's own spell level.
	var wand_item: Dictionary = _gems("items_advanced.txt")["The Wicked Quill"]
	wand_item.id = "quill"
	var wand_level: int = FighterStats.item_stats(wand_item).weapon.skill_level
	var with_wand: Dictionary = f.duplicate(true)
	with_wand.equipment.weapon = "quill"
	with_wand.skill = {"name": "Fireball", "tags": SkillRules.SKILL_BOOK.Fireball, "level": 1, "supports": []}
	var wand_fire := FighterStats.compute(with_wand, {"quill": wand_item})
	check("the wand has a spell level of its own", wand_level > 1, true)
	check("a low gem casts at the wand's level", wand_fire.skill_level, wand_level)
	f.skill = {"name": "Fireball", "tags": SkillRules.SKILL_BOOK.Fireball, "level": 10, "supports": []}
	var bare := FighterStats.compute(f, {})
	with_wand.skill = f.skill
	check("a spell is weaker without a wand", bare.dps < FighterStats.compute(with_wand, {"quill": wand_item}).dps, true)

	f.skill = {"name": "Lightning Arrow", "tags": SkillRules.SKILL_BOOK["Lightning Arrow"], "level": 5, "supports": []}
	var no_bow := FighterStats.compute(f, {})
	check("a bow skill without a bow does nothing", no_bow.skill_problem, "Needs a bow.")
	check("and leaves the stats alone", no_bow.power, plain.power)

	# Area hits land on more enemies than single hits.
	var cleave := CompanyRules.new_recruit(RandomNumberGenerator.new(), "farmhand", [])
	cleave.id = "c"
	var single := FighterStats.compute(cleave, {})
	cleave.skill = {"name": "Cleave", "tags": SkillRules.SKILL_BOOK.Cleave, "level": 1, "supports": []}
	var wide := FighterStats.compute(cleave, {})
	check("Cleave hits nearby enemies", wide.splash, 1)
	var a := Combat.simulate([{"id": "c", "name": "C", "row": "front", "stats": single}], WorldRules.enemy_group("wolfwood"), rng)
	rng.seed = 3
	var b := Combat.simulate([{"id": "c", "name": "C", "row": "front", "stats": wide}], WorldRules.enemy_group("wolfwood"), rng)
	check("so it deals more in a fight", b.fighters[0].dealt >= a.fighters[0].dealt, true)


func _library_actions() -> void:
	hold = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 4
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	var ids := {}
	for file in ["items_advanced.txt", "gems_guess.txt"]:
		for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/" + file)):
			var item := PoeItemParser.parse(text)
			var added: Dictionary = hold.add_item(item, "Dani")
			if added.get("ok", false):
				ids[item.name] = added.event.item_id
	var witch := _fighter("witch")
	var poacher := _fighter("poacher")
	check("no library, no learning", hold.learn_skill(witch, ids.Unearth).ok, false)

	s.buildings.keep.level = 2
	s.gold = 5000.0
	for key in ["timber", "stone", "iron"]:
		s.resources[key] = 400
	check("build a library", hold.build(0, "library").ok, true)
	hold.advance(12.0 * 60.0 + 1.0)
	var power_before: int = hold.stats_of(witch).power
	check("the witch learns Unearth", hold.learn_skill(witch, ids.Unearth).ok, true)
	check("the gem is used up", s.armory.has(ids.Unearth), false)
	check("she has the skill", s.fighters[witch].skill.name, "Unearth")
	check("and minions", hold.stats_of(witch).minions, 1)
	check("and more power", hold.stats_of(witch).power > power_before, true)

	check("level 8 uncut gem levels it", hold.level_skill(witch, ids["Uncut Skill Gem (Level 8)"]).ok, true)
	check("Unearth is level 8", int(s.fighters[witch].skill.level), 8)
	check("a level 3 uncut gem is too low now", hold.level_skill(witch, ids["Uncut Skill Gem (Level 3)"]).ok, false)

	check("no bow, no Lightning Arrow", hold.learn_skill(poacher, ids["Lightning Arrow"]).ok, false)
	var bow := ""
	for item_id in s.armory:
		if s.armory[item_id].item_class == "Bows":
			bow = item_id
	s.fighters[poacher].attributes.dex = 80
	check("give the poacher a bow", hold.equip(poacher, bow, "weapon").ok, true)
	check("now Lightning Arrow works", hold.learn_skill(poacher, ids["Lightning Arrow"]).ok, true)
	check("its level comes from the gem", int(s.fighters[poacher].skill.level), 6)
	check("cutting needs a skill the weapon fits", hold.cut_gem(poacher, ids["Uncut Skill Gem (Level 3)"], "Boneshatter").ok, false)
	check("cutting the same skill again", hold.cut_gem(poacher, ids["Uncut Skill Gem (Level 3)"], "Lightning Arrow").ok, true)
	check("never lowers it", int(s.fighters[poacher].skill.level), 6)

	check("a support goes on the skill", hold.add_support(poacher, ids["Martial Tempo"]).ok, true)
	check("level 1 library fits one", hold.add_support(poacher, ids["Brutality II"]).ok, false)
	check("an uncut support needs a pick", hold.add_support(witch, ids["Uncut Support Gem (Level 1)"]).ok, false)
	check("the library suggests what helps", hold.library_suggestions().is_empty(), false)
	check("engrave it as Area", hold.add_support(witch, ids["Uncut Support Gem (Level 1)"], "area").ok, true)
	check("Unearth hits two more now", hold.stats_of(witch).splash, 2)
	check("take the support off", hold.remove_support(poacher, 0).ok, true)
	check("minion supports are not offered for a bow skill", SkillRules.useful_supports(s.fighters[poacher].skill).has("minion"), false)
	check("then Brutality fits", hold.add_support(poacher, ids["Brutality II"]).ok, true)
	check("Brutality is tier 2", int(s.fighters[poacher].skill.supports[0].tier), 2)

	check("spirit gems cut into buffs", hold.cut_gem(_fighter("farmhand"), ids["Uncut Spirit Gem (Level 10)"], "Herald of Ash").ok, true)
	check("a buff adds damage", hold.stats_of(_fighter("farmhand")).dps > 0, true)
	check("spirit gems do not level a skill that hits", hold.level_problem(s.fighters[poacher], {"kind": "uncut_spirit", "level": 20}) != "", true)
	check("skill gems do not level a buff", hold.level_problem(s.fighters[_fighter("farmhand")], {"kind": "uncut_skill", "level": 20}) != "", true)
	check("spirit gems level a buff", hold.level_problem(s.fighters[_fighter("farmhand")], {"kind": "uncut_spirit", "level": 20}), "")

	# A weapon change that breaks a skill is in the news.
	check("take the bow off", hold.unequip(poacher, "weapon").ok, true)
	check("the news says the skill stopped", s.news[0].text.contains("stopped working"), true)
	check("put it back", hold.equip(poacher, bow, "weapon").ok, true)
	check("the news says it works again", s.news[0].text.contains("works again"), true)

	var loaded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	check("skills survive a save", loaded.fighters[witch].skill.name, "Unearth")
	check("their level is a whole number", typeof(loaded.fighters[witch].skill.level), TYPE_INT)
	check("supports survive a save", loaded.fighters[poacher].skill.supports.size(), 1)
	hold.free()


func _fighter(background: String) -> String:
	for fighter_id in hold.state.fighters:
		if hold.state.fighters[fighter_id].background == background:
			return fighter_id
	return ""
