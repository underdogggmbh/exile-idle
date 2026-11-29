extends SceneTree
## Run: godot --headless --path . -s res://tests/test_fighters.gd
## Checks that real PoE2 items turn into the right stats, and that fighters wear them correctly.

var failures := 0


func _init() -> void:
	var items := {}
	var armory := {}
	var n := 0
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		n += 1
		item["id"] = str(n)
		items[item.name] = item
		armory[item.id] = item

	# --- Item stats ---------------------------------------------------------------
	var ring := ItemStats.of(items["Mind Gyre"])
	check("ring life", ring.stats.get("life_flat"), 114.0)
	check("ring lightning", ring.stats.get("inc_lightning"), 24.0)
	check("ring added cold", [ring.stats.get("added_attack_cold_min"), ring.stats.get("added_attack_cold_max")], [9.0, 14.0])
	check("ring implicit physical", ring.stats.get("added_attack_physical_max"), 4.0)
	check("ring dex", ring.stats.get("dex"), 11.0)
	check("ring all understood", ring.unknown, [])

	var amulet := ItemStats.of(items["Vengeance Charm"])
	check("amulet armour is global", amulet.stats.get("armour_inc"), 19.0)
	check("amulet spirit", amulet.stats.get("spirit"), 34.0)
	check("amulet cast speed", amulet.stats.get("inc_cast_speed"), 11.0)
	check("amulet all understood", amulet.unknown, [])

	var crossbow_item: Dictionary = items["Dragon Core"]
	var crossbow := ItemStats.of(crossbow_item)
	check("crossbow requirements", crossbow_item.requirements, {"str": 48, "dex": 48, "int": 0})
	check("crossbow damage from properties", crossbow.weapon.damage, {"physical": 126.5})
	check("crossbow speed", crossbow.weapon.attacks_per_second, 1.99)
	check("crossbow is ranged and two handed", [crossbow.weapon.role, crossbow.weapon.two_handed], ["ranged", true])
	check("crossbow local physical skipped", crossbow.stats.has("inc_physical"), false)
	check("crossbow local speed skipped", crossbow.stats.has("inc_attack_speed"), false)
	check("crossbow elemental with attacks is global", crossbow.stats.get("inc_elemental_attacks"), 115.0)
	check("crossbow life on kill", crossbow.stats.get("life_on_kill"), 79.0)
	check("crossbow all understood", crossbow.unknown, [])

	var quiver := ItemStats.of(items["Gleaming Two-Point Quiver"])
	check("quiver accuracy is global", quiver.stats.get("accuracy_inc"), 21.0)
	check("quiver adds physical to attacks", quiver.stats.get("added_attack_physical_min"), 6.0)

	var quill := ItemStats.of(items["The Wicked Quill"])
	check("quill is a caster", quill.weapon.role, "caster")
	check("quill skill", [quill.weapon.skill_level, quill.weapon.skill_name], [4, "Chaos Bolt"])
	check("quill spell damage", quill.stats.get("inc_spell"), 94.0)
	check("quill wither", quill.stats.get("wither_chance"), 25.0)

	var magic_wand := ItemStats.of(items["Apprentice's Attuned Wand of Agony"])
	check("wand spell levels", magic_wand.stats.get("spell_levels"), 1.0)

	check("flask heals", ItemStats.of(items["Greater Life Flask"]).flask.life, 150.0)
	check("waystone category", ItemStats.category(items["Godless Gambit"]), "waystone")
	check("exalt category", ItemStats.category(items["Exalted Orb"]), "currency")

	# --- Fighters -----------------------------------------------------------------
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var poacher := CompanyRules.new_recruit(rng, "poacher")
	poacher.id = "f1"
	poacher.attributes = {"str": 14, "dex": 26, "int": 10}
	poacher.traits = []
	var naked := FighterStats.compute(poacher, armory)
	check("unarmed is melee", naked.role, "melee")
	check("naked has no resists", naked.resists, {"fire": 0.0, "cold": 0.0, "lightning": 0.0, "chaos": 0.0})

	var problem := CompanyRules.equip_problem(crossbow_item, naked.attributes, poacher.equipment, armory, "weapon")
	check("weak poacher can't use the crossbow", problem, "Needs 24 Str")
	poacher.attributes.str = 30
	naked = FighterStats.compute(poacher, armory)
	check("strong enough now", CompanyRules.equip_problem(crossbow_item, naked.attributes, poacher.equipment, armory, "weapon"), "")

	var bow: Dictionary = items["Honed Rider Bow of Ease"]
	var quiver_item: Dictionary = items["Gleaming Two-Point Quiver"]
	check("quiver needs a bow", CompanyRules.equip_problem(quiver_item, naked.attributes, poacher.equipment, armory, "offhand"), "Quivers need a bow.")
	poacher.equipment.weapon = bow.id
	check("quiver with a bow is fine", CompanyRules.equip_problem(quiver_item, naked.attributes, poacher.equipment, armory, "offhand"), "")
	poacher.equipment.offhand = quiver_item.id
	check("bow keeps the quiver", CompanyRules.displaced_slots(bow, "weapon", poacher.equipment, armory), ["weapon"])
	check("crossbow drops the quiver", CompanyRules.displaced_slots(crossbow_item, "weapon", poacher.equipment, armory), ["weapon", "offhand"])

	var with_bow := FighterStats.compute(poacher, armory)
	check("bow makes a ranged fighter", with_bow.role, "ranged")
	check("bow does more than fists", with_bow.dps > naked.dps * 3.0, true)

	var fit := FighterStats.best_fit(poacher, armory, items["Mind Gyre"])
	check("ring goes into a ring slot", fit.slot in ["ring1", "ring2"], true)
	check("ring is an upgrade", fit.power_after > fit.power_before, true)
	poacher.equipment.ring1 = items["Mind Gyre"].id
	var with_ring := FighterStats.compute(poacher, armory)
	check("ring adds its life", with_ring.life - with_bow.life, 114.0 + 0.0)
	check("ring adds cold damage", with_ring.dps_by_type.has("cold"), true)

	var witch := CompanyRules.new_recruit(rng, "witch")
	witch.id = "f2"
	witch.traits = []
	witch.equipment.weapon = items["The Wicked Quill"].id
	var caster := FighterStats.compute(witch, armory)
	check("quill makes a caster", caster.role, "caster")
	check("chaos bolt is chaos damage", caster.dps_by_type.keys(), ["chaos"])

	print("\nPoacher with bow, quiver, ring: %d dps (%s), %d life, power %d" % [with_ring.dps, _types(with_ring.dps_by_type), with_ring.life, with_ring.power])
	print("Witch with the Wicked Quill: %d dps, skill %s, power %d" % [caster.dps, caster.skill, caster.power])
	poacher.equipment.weapon = crossbow_item.id
	poacher.equipment.offhand = ""
	var xbow := FighterStats.compute(poacher, armory)
	print("Poacher with Dragon Core: %d dps (%s), power %d" % [xbow.dps, _types(xbow.dps_by_type), xbow.power])

	print("\n%s: %d failed checks" % ["FAIL" if failures else "OK", failures])
	quit(failures)


func _types(by_type: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in by_type:
		parts.append("%s %d" % [kind, by_type[kind]])
	return ", ".join(parts)


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool
	if got is float or expected is float:
		same = got != null and expected != null and is_equal_approx(float(got), float(expected))
	else:
		same = got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
