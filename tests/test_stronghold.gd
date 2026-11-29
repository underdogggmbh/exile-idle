extends SceneTree
## Run: godot --headless --path . -s res://tests/test_stronghold.gd
## Feeds the sample items into a fresh game and checks the armory, equipping, selling,
## duplicates and the save round trip. Exits with the number of failed checks.

var failures := 0


func _init() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var items := _sample_items()
	var by_name := {}
	for item in items:
		by_name[item.name] = item

	check("starts with three fighters", hold.state.fighters.size(), 3)
	check("starting gold", hold.state.gold, Stronghold.STARTING_GOLD)
	check("armory starts empty", hold.state.armory.size(), 0)

	var result: Dictionary = hold.add_item(by_name["Mind Gyre"], "Dani")
	check("ring accepted", result.ok, true)
	check("ring is in the armory", hold.state.armory.size(), 1)
	check("ring is an upgrade for someone", result.event.upgrade.is_empty(), false)
	check("same ring again is a duplicate", hold.add_item(by_name["Mind Gyre"], "Tom").ok, false)

	var exalt_result: Dictionary = hold.add_item(by_name["Exalted Orb"], "Tom")
	check("exalt accepted", exalt_result.ok, true)
	check("exalt is not gear", exalt_result.event.upgrade, {})
	check("double press ignored", hold.add_item(by_name["Exalted Orb"], "Tom").get("reason", ""), "double press")

	for item in items:
		hold.add_item(item, "Dani")
	check("all samples in the armory (ring and exalt once)", hold.state.armory.size(), 13)

	var ring_id: String = result.event.item_id
	var target: String = result.event.upgrade.fighter
	var before: int = hold.stats_of(target).power
	var equipped: Dictionary = hold.equip(target, ring_id)
	check("equip works", equipped.ok, true)
	check("ring went into a ring slot", equipped.slot in ["ring1", "ring2"], true)
	check("ring is worn", hold.worn_by(ring_id), target)
	check("ring made them stronger", hold.stats_of(target).power > before, true)
	check("worn ring can't be sold", hold.sell(ring_id).ok, false)

	var other: String = ""
	for fighter_id in hold.state.fighters:
		if fighter_id != target:
			other = fighter_id
			break
	hold.equip(other, ring_id, "ring1")
	check("ring moves to the other fighter", hold.worn_by(ring_id), other)
	check("first fighter lost it", ring_id in hold.state.fighters[target].equipment.values(), false)

	check("unequip works", hold.unequip(other, "ring1").ok, true)
	check("ring back in the armory", hold.worn_by(ring_id), "")
	var gold_before: float = hold.state.gold
	check("sell works", hold.sell(ring_id).ok, true)
	check("sell pays", hold.state.gold > gold_before, true)
	check("sold ring is gone", hold.state.armory.has(ring_id), false)

	var crossbow_id := _id_of(hold, "Dragon Core")
	var witch := _fighter_with_background(hold, "witch")
	var problem: Dictionary = hold.equip(witch, crossbow_id, "weapon")
	check("witch is too weak for the crossbow", problem.ok, false)

	var bow_id := _id_of(hold, "Honed Rider Bow of Ease")
	var quiver_id := _id_of(hold, "Gleaming Two-Point Quiver")
	var poacher := _fighter_with_background(hold, "poacher")
	hold.state.fighters[poacher].attributes = {"str": 40, "dex": 60, "int": 10}
	check("poacher takes the bow", hold.equip(poacher, bow_id, "weapon").ok, true)
	check("and the quiver", hold.equip(poacher, quiver_id, "offhand").ok, true)
	check("crossbow replaces bow and drops the quiver", hold.equip(poacher, crossbow_id, "weapon").ok, true)
	check("quiver came off", hold.state.fighters[poacher].equipment.offhand, "")

	var round_trip: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(hold.state)))
	check("save keeps the armory", round_trip.armory.size(), hold.state.armory.size())
	check("save keeps worn gear", round_trip.fighters[poacher].equipment.weapon, crossbow_id)
	check("save keeps levels as ints", typeof(round_trip.fighters[poacher].level), TYPE_INT)
	check("re-read item keeps its id", round_trip.armory[crossbow_id].id, crossbow_id)
	check("re-read item keeps its stats", FighterStats.compute(round_trip.fighters[poacher], round_trip.armory).power,
		hold.stats_of(poacher).power)

	hold.free()
	print("\n%s: %d failed checks" % ["FAIL" if failures else "OK", failures])
	quit(failures)


func _id_of(hold: Node, item_name: String) -> String:
	for item in hold.state.armory.values():
		if item.name == item_name:
			return item.id
	return ""


func _fighter_with_background(hold: Node, background: String) -> String:
	for fighter_id in hold.state.fighters:
		if hold.state.fighters[fighter_id].background == background:
			return fighter_id
	return ""


func _sample_items() -> Array:
	var items := []
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		items.append(PoeItemParser.parse(text))
	return items


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool = is_equal_approx(got, expected) if got is float or expected is float else got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
