extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_item_parser.gd
## Prints every parsed sample item and exits with the number of failed checks.

func _run() -> bool:
	var advanced := _load("res://tests/fixtures/items_advanced.txt")
	var normal := _load("res://tests/fixtures/items_normal.txt")
	check("advanced sample count", advanced.size(), 13)
	check("normal sample count", normal.size(), 3)

	for item in advanced + normal:
		print("%-12s %-9s %-34s ilvl %-3d mods %-2d value %d" % [
			item.item_class, item.rarity, item.name.left(34), item.item_level, item.mods.size(), ItemRules.value_of(item)])

	var quill: Dictionary = advanced[0]
	check("quill rarity", quill.rarity, "Unique")
	check("quill name", quill.name, "The Wicked Quill")
	check("quill base", quill.base_type, "Withered Wand")
	check("quill ilvl", quill.item_level, 39)
	check("quill mods", quill.mods.size(), 4)
	check("quill mod text", quill.mods[0].text, "94% increased Spell Damage")
	check("quill mod tags", quill.mods[0].tags, ["Damage", "Caster"])

	var wand: Dictionary = advanced[1]
	check("magic wand base", wand.base_type, "Apprentice's Attuned Wand of Agony")
	check("magic wand prefix tier", wand.mods[0].tier, 8)
	check("magic wand suffix kind", wand.mods[1].kind, "suffix")

	var flask: Dictionary = advanced[2]
	check("flask required level", flask.required_level, 10)

	var gem: Dictionary = advanced[3]
	check("gem level", gem.gem_level, 1)

	var exalt: Dictionary = advanced[4]
	check("exalt stack", exalt.stack_size, 1)
	check("exalt max stack", exalt.max_stack, 20)
	check("exalt value", ItemRules.value_of(exalt), 5)
	check("exalt is currency", ItemRules.is_currency(exalt), true)
	check("essence is currency", ItemRules.is_currency(advanced[12]), true)
	check("wand is not currency", ItemRules.is_currency(wand), false)


	var waystone: Dictionary = advanced[6]
	check("waystone tier", waystone.tier, 15)
	check("waystone ilvl", waystone.item_level, 81)
	check("waystone mods", waystone.mods.size(), 3)
	check("waystone dash stripped", waystone.mods[0].text, "Players are periodically Cursed with Elemental Weakness")

	var quiver: Dictionary = advanced[8]
	check("quiver implicit", quiver.mods[0].kind, "implicit")

	var ring: Dictionary = advanced[10]
	check("ring name", ring.name, "Mind Gyre")
	check("ring mods", ring.mods.size(), 5)
	check("ring top tier", ring.mods[2].tier, 1)
	check("ring two ranges", ring.mods[3].text, "Adds 9 to 14 Cold damage to Attacks")
	check("ring note", ring.note, "~price 2 exalted")
	check("ring roll quality set", ring.roll_quality >= 0.0, true)

	var crossbow: Dictionary = advanced[11]
	check("crossbow sockets", crossbow.sockets, "S S")
	check("crossbow required level", crossbow.required_level, 61)
	check("crossbow rune mod", crossbow.mods[0].kind, "rune")
	check("crossbow mods", crossbow.mods.size(), 6)
	check("crossbow property", crossbow.properties.get("Physical Damage", ""), "50-203")


	var ring_normal: Dictionary = normal[0]
	check("normal ring mods", ring_normal.mods.size(), 5)
	check("normal ring implicit", ring_normal.mods[0].kind, "implicit")
	check("normal ring explicit", ring_normal.mods[1].text, "24% increased Lightning Damage")

	var quill_normal: Dictionary = normal[1]
	check("normal unique mods (no flavor text)", quill_normal.mods.size(), 4)
	check("normal unique kind", quill_normal.mods[0].kind, "unique")

	var crossbow_normal: Dictionary = normal[2]
	check("normal crossbow mods", crossbow_normal.mods.size(), 6)
	check("normal crossbow corrupted", crossbow_normal.flags, ["Corrupted"])

	check("not an item", PoeItemParser.parse("hello world"), {})

	return true


func _load(path: String) -> Array:
	var items := []
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string(path)):
		items.append(PoeItemParser.parse(text))
	return items
