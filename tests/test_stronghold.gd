extends SceneTree
## Run: godot --headless --path . -s res://tests/test_stronghold.gd
## Feeds the sample items into a fresh stronghold and checks unlocks, gold, upgrades, selling,
## duplicates and the save round trip. Exits with the number of failed checks.

var failures := 0


func _init() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var items := _sample_items()

	check("starts as camp", StrongholdRules.stage_index(hold.state), 0)
	check("starting gold", hold.state.gold, 20.0)

	var ring: Dictionary = items.filter(func(i: Dictionary) -> bool: return i.name == "Mind Gyre")[0]
	var result: Dictionary = hold.add_item(ring, "Dani")
	check("ring accepted", result.ok, true)
	check("ring unlocks treasury", result.event.unlocked, true)
	check("treasury level 1", hold.state.buildings.treasury.level, 1)
	check("ring gold on arrival", result.event.gold, ring.value)
	check("ring stored", hold.state.buildings.treasury.items.size(), 1)
	check("treasury income", StrongholdRules.building_income(hold.state, "treasury"), ring.value * 0.10)

	check("same ring again is a duplicate", hold.add_item(ring, "Tom").get("reason", ""), "duplicate")
	check("still one ring", hold.state.buildings.treasury.items.size(), 1)

	var exalt: Dictionary = items.filter(func(i: Dictionary) -> bool: return i.name == "Exalted Orb")[0]
	result = hold.add_item(exalt, "Tom")
	check("exalt goes to bank", result.event.building, "bank")
	check("bank pays triple", result.event.gold, exalt.value * 3)
	check("double press ignored", hold.add_item(exalt, "Tom").get("reason", ""), "double press")

	for item in items:
		hold.add_item(item, "Dani")
	for id in ["armory", "barracks", "war_table", "treasury", "trophy_hall", "bank", "alchemist", "war_room"]:
		if id == "barracks":
			continue
		check("%s unlocked by samples" % id, hold.state.buildings[id].level, 1)
	check("barracks still locked (no armour in samples)", hold.state.buildings.barracks.level, 0)
	check("trophy multiplier from one unique", StrongholdRules.trophy_multiplier(hold.state), 1.05)
	# 1 ring + 13 samples, minus the duplicate ring and the exalt Tom sent seconds before.
	check("items counted by player", hold.state.stats.by_player.Dani, 12)

	hold.state.gold = 100000.0
	var cost := StrongholdRules.upgrade_cost(hold.state, "treasury")
	result = hold.upgrade("treasury")
	check("upgrade works", result.ok, true)
	check("upgrade costs gold", hold.state.gold, 100000.0 - cost)
	check("upgrade cost grows", StrongholdRules.upgrade_cost(hold.state, "treasury") > cost, true)
	check("locked building cannot upgrade", hold.upgrade("barracks").ok, false)

	for i in 12:
		for id in StrongholdRules.ORDER:
			hold.upgrade(id)
	check("max level respected", hold.state.buildings.treasury.level, StrongholdRules.MAX_LEVEL)
	check("enough levels for fortress", StrongholdRules.stage_index(hold.state), 3)

	var ring_id: String = hold.state.buildings.treasury.items[0]
	var gold_before: float = hold.state.gold
	result = hold.sell(ring_id)
	check("sell works", result.ok, true)
	check("sell pays", hold.state.gold, gold_before + StrongholdRules.sell_price({"value": ring.value}))
	check("sold item removed", hold.state.items.has(ring_id), false)

	var round_trip: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(hold.state)))
	check("save keeps levels as ints", typeof(round_trip.buildings.armory.level), TYPE_INT)
	check("save keeps item ids", round_trip.buildings.bank.items, hold.state.buildings.bank.items)
	check("save keeps income", StrongholdRules.gold_per_minute(round_trip), StrongholdRules.gold_per_minute(hold.state))

	print("Gold per minute with every sample at max level: %.1f" % StrongholdRules.gold_per_minute(hold.state))
	hold.free()
	print("\n%s: %d failed checks" % ["FAIL" if failures else "OK", failures])
	quit(failures)


func _sample_items() -> Array:
	var items := []
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		item["building"] = ItemRules.building_for(item)
		item["value"] = ItemRules.value_of(item)
		items.append(item)
	return items


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool = is_equal_approx(got, expected) if got is float or expected is float else got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
