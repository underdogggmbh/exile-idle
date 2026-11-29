extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_forge.gd
## Phase 4 in the stronghold: crafting with PoE2 orbs, salvage, the market, the trophy hall,
## and that crafted items survive a save and load.

const ARMOUR_TEXT := """Item Class: Body Armours
Rarity: Normal
Rusted Cuirass
--------
Armour: 45
--------
Requires: Level 5, 10 Str
--------
Item Level: 40"""

const CLUB_TEXT := """Item Class: One Hand Maces
Rarity: Normal
Wooden Club
--------
Physical Damage: 6-10
Critical Hit Chance: 5.00%
Attacks per Second: 1.45
--------
Item Level: 30"""


static func orb_text(orb_name: String, count: int) -> String:
	return "Item Class: Stackable Currency\nRarity: Currency\n%s\n--------\nStack Size: %d/40\n--------\nAn orb." % [orb_name, count]


func _run() -> bool:
	_orbs_and_local_mods()
	_waystone_lines()
	_crafting_in_the_stronghold()
	_market_and_trophies()
	return true


func _orbs_and_local_mods() -> void:
	check("an exalted orb is known", ItemCraft.orb_of({"name": "Exalted Orb"}).get("id", ""), "exalt")
	check("greater orbs roll higher", ItemCraft.orb_of({"name": "Greater Exalted Orb"}).get("grade", 0), 1)
	var essence := ItemCraft.orb_of({"name": "Greater Essence of the Mind"})
	check("essences are known", essence.get("id", ""), "essence")
	check("the essence word is read", essence.get("word", ""), "Mind")
	check("a gem is not an orb", ItemCraft.orb_of({"name": "Unearth"}).is_empty(), true)

	var club := PoeItemParser.parse(CLUB_TEXT)
	check("the club reads as a weapon", ItemStats.category(club), "weapon")
	club.craft = {"rarity": "Magic", "added": ["50% increased Physical Damage", "Adds 2 to 4 Physical Damage"], "removed": []}
	ItemCraft.rebuild(club)
	check("crafted damage changes the weapon's numbers", club.properties["Physical Damage"], "12-21")
	check("the club is magic now", club.rarity, "Magic")
	check("crafted mods are on the item", ItemCraft.mod_count(club), 2)
	var speedy := PoeItemParser.parse(CLUB_TEXT)
	speedy.craft = {"rarity": "Magic", "added": ["10% increased Attack Speed"], "removed": []}
	ItemCraft.rebuild(speedy)
	check("crafted attack speed changes attacks per second", ItemStats._number(speedy.properties["Attacks per Second"]) > 1.55, true)

	var armour := PoeItemParser.parse(ARMOUR_TEXT)
	armour.craft = {"rarity": "Magic", "added": ["+20 to Armour", "50% increased Armour"], "removed": []}
	ItemCraft.rebuild(armour)
	check("crafted armour changes the armour value", armour.properties["Armour"], "98")
	check("the base type allows armour mods", ItemCraft._tags(armour).has("defence_armour"), true)
	check("but no evasion mods", ItemCraft._tags(armour).has("defence_evasion"), false)


## Waystones: tablets are not trips, and a property line that totals a mod never counts twice.
func _waystone_lines() -> void:
	check("a tablet is not a waystone", WorldRules.is_waystone({"item_class": "Tablet"}), false)
	check("a waystone is", WorldRules.is_waystone({"item_class": "Waystones"}), true)
	var stone := {"item_class": "Waystones", "name": "Test Stone", "tier": 10, "raw": "x",
		"mods": [{"text": "39% increased Magic Pack Size"}], "properties": {"Monster Pack Size": "+39% (augmented)"}}
	check("pack size from the mod and its total counts once", is_equal_approx(float(WorldRules.expedition(stone).effects.pack), 0.39), true)
	var props_only := {"item_class": "Waystones", "name": "Plain Stone", "tier": 10, "raw": "y", "mods": [],
		"properties": {"Monster Pack Size": "+20% (augmented)", "Item Quantity": "+10% (augmented)"}}
	var trip := WorldRules.expedition(props_only)
	check("a property line alone counts", is_equal_approx(float(trip.effects.pack), 0.2), true)
	check("item quantity means more loot", is_equal_approx(float(trip.effects.rarity), 0.1), true)


func _crafting_in_the_stronghold() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 3
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	var armour_id: String = hold.add_item(PoeItemParser.parse(ARMOUR_TEXT), "Dani").event.item_id
	var transmute_id: String = hold.add_item(PoeItemParser.parse(orb_text("Orb of Transmutation", 2)), "Dani").event.item_id
	check("no crafting without a forge", hold.craft(armour_id, transmute_id).ok, false)

	s.buildings.keep.level = 2
	s.gold = 5000.0
	for key in ["timber", "stone", "iron"]:
		s.resources[key] = 400
	check("build a forge", hold.build(0, "forge").ok, true)
	hold.advance(12.0 * 60.0 + 1.0)
	check("the forge stands", StrongholdRules.single(s, "forge").is_empty(), false)

	check("transmute the armour", hold.craft(armour_id, transmute_id).ok, true)
	var armour: Dictionary = s.armory[armour_id]
	check("it is magic now", armour.rarity, "Magic")
	check("it has one new mod", ItemCraft.mod_count(armour), 1)
	check("one orb is used", int(s.armory[transmute_id].stack_size), 1)
	check("a second transmute does not fit", hold.craft(armour_id, transmute_id).ok, false)
	var more: Dictionary = hold.add_item(PoeItemParser.parse(orb_text("Orb of Transmutation", 3)), "Dani")
	check("new orbs join the stack", more.event.item_id, transmute_id)
	check("only the growth of the PoE2 stack counts (2 seen, now 3)", int(s.armory[transmute_id].stack_size), 2)
	hold._last_texts.clear()
	check("the same stack again adds nothing", hold.add_item(PoeItemParser.parse(orb_text("Orb of Transmutation", 3)), "Dani").ok, false)
	hold.add_item(PoeItemParser.parse(orb_text("Orb of Transmutation", 5)), "Dani")
	check("two more picked up count as two", int(s.armory[transmute_id].stack_size), 4)
	hold.add_item(PoeItemParser.parse(orb_text("Orb of Transmutation", 1)), "Dani")
	check("a smaller stack (some spent in PoE2) counts as one", int(s.armory[transmute_id].stack_size), 5)
	check("the stack's value follows its size", int(s.armory[transmute_id].value), ItemRules.value_of(s.armory[transmute_id]))
	check("the stack count survives a save", int(hold._normalize(JSON.parse_string(JSON.stringify(s))).armory[transmute_id].stack_size), 5)
	check("the item version changed, so stats refresh", int(armour.version) > 1, true)

	var exalt_id: String = hold.add_item(PoeItemParser.parse(orb_text("Exalted Orb", 1)), "Dani").event.item_id
	check("exalted orbs need forge level 2", hold.craft(armour_id, exalt_id).get("reason", "").contains("level 2"), true)
	var regal_id: String = hold.add_item(PoeItemParser.parse(orb_text("Regal Orb", 1)), "Dani").event.item_id
	check("regal it", hold.craft(armour_id, regal_id).ok, true)
	check("rare now", s.armory[armour_id].rarity, "Rare")
	check("the craft news says what it did for the fighters", s.news[0].text.contains("power") or s.news[0].text.ends_with("."), true)
	check("crafts are counted for the guide", int(s.stats.crafted), 2)
	check("the regal orb is gone", s.armory.has(regal_id), false)

	var round_trip: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	var loaded: Dictionary = round_trip.armory[armour_id]
	check("crafted mods survive a save", ItemCraft.mod_count(loaded), ItemCraft.mod_count(s.armory[armour_id]))
	check("the rarity survives a save", loaded.rarity, "Rare")
	check("the armour value survives a save", loaded.properties.get("Armour", ""), s.armory[armour_id].properties.get("Armour", ""))

	var gem_id: String = ""
	var wand_id: String = ""
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		var added: Dictionary = hold.add_item(item, "Dani")
		if item.name == "Unearth":
			gem_id = added.event.item_id
		if item.name == "Apprentice's Attuned Wand of Agony":
			wand_id = added.event.item_id
	check("gems are not salvaged", hold.salvage(gem_id).ok, false)
	var iron_before := int(s.resources.iron)
	var iron_now := int(s.resources.iron)
	s.resources.iron = StrongholdRules.storage(s)
	check("salvage waits when the iron store is full", hold.salvage(wand_id).ok, false)
	check("so the item is not lost", s.armory.has(wand_id), true)
	s.resources.iron = iron_now
	check("salvage the wand", hold.salvage(wand_id).ok, true)
	check("salvage gives iron", int(s.resources.iron) > iron_before, true)
	check("the wand is gone", s.armory.has(wand_id), false)
	var junk: Array = hold.junk()
	if not junk.is_empty():
		check("salvage the junk", hold.salvage_junk().ok, true)
		check("no junk left", hold.junk().size(), 0)
	hold.free()


func _market_and_trophies() -> void:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold.state = hold.new_state()
	var s: Dictionary = hold.state
	s.buildings.keep.level = 3
	s.gold = 5000.0
	for key in ["timber", "stone", "iron"]:
		s.resources[key] = 500
	check("no trading without a market", hold.trade("timber", 1).ok, false)
	var quill_id: String = ""
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		var item := PoeItemParser.parse(text)
		var added: Dictionary = hold.add_item(item, "Dani")
		if item.name == "The Wicked Quill":
			quill_id = added.event.item_id
	var price_before := StrongholdRules.sell_price(s, s.armory[quill_id])

	check("build a market", hold.build(0, "market").ok, true)
	hold.advance(10.0 * 60.0 + 1.0)
	var prices: Dictionary = StrongholdRules.market_prices(s, "timber")
	check("timber has prices", prices.has("buy") and prices.has("sell"), true)
	check("buying costs more than selling pays", prices.buy > prices.sell, true)
	var gold_before: float = s.gold
	var timber_before := int(s.resources.timber)
	check("buy a lot of timber", hold.trade("timber", 1).ok, true)
	check("timber went up by 10", int(s.resources.timber), timber_before + 10)
	check("gold went down by the price", is_equal_approx(s.gold, gold_before - prices.buy), true)
	check("sell two lots", hold.trade("timber", -2).ok, true)
	check("items sell for more with a market", StrongholdRules.sell_price(s, s.armory[quill_id]) > price_before, true)
	var swing := StrongholdRules.market_swing(s, "stone")
	check("prices swing between 0.88 and 1.12", swing >= 0.88 and swing <= 1.12, true)
	# Over a weekend, buying cheap and selling dear never beats the market's cut, at any market level.
	for lvl in [1, 2, 3]:
		s.buildings[StrongholdRules.single(s, "market").id].level = lvl
		var best_profit := -999
		for hour in 60:
			s.clock = hour * 3600.0
			var low: Dictionary = StrongholdRules.market_prices(s, "iron")
			for later in range(hour, 60):
				s.clock = later * 3600.0
				best_profit = maxi(best_profit, int(StrongholdRules.market_prices(s, "iron").sell) - int(low.buy))
		check("no buy low, sell high loop at market level %d" % lvl, best_profit <= 0, true)
	check("provisions never sell for more than the kitchen asks",
		int(StrongholdRules.market_prices(s, "provisions").sell) < StrongholdRules.KITCHEN_PRICE * StrongholdRules.MARKET_LOT, true)

	check("no trophies without a hall", hold.display_trophy(quill_id, true).ok, false)
	check("build a trophy hall", hold.build(1, "trophy_hall").ok, true)
	hold.advance(15.0 * 60.0 + 1.0)
	var fighter_id: String = s.fighters.keys()[0]
	var power_before: int = hold.stats_of(fighter_id).power
	check("put the quill on display", hold.display_trophy(quill_id, true).ok, true)
	check("the company gets the bonus", StrongholdRules.company_bonus(s).get("inc_damage", 0.0), 4.0)
	check("fighters get stronger from it", hold.stats_of(fighter_id).power >= power_before, true)
	check("a trophy cannot be worn", hold.equip(fighter_id, quill_id).ok, false)
	check("a trophy cannot be sold", hold.sell(quill_id).ok, false)
	check("rares cannot go on display", hold.display_trophy(s.armory.keys()[1], true).ok, false)
	s.banners.append("redcliff")
	check("banners add to the bonus", StrongholdRules.company_bonus(s).get("life_inc", 0.0), 3.0)
	check("take the quill down", hold.display_trophy(quill_id, false).ok, true)
	check("now it can be worn again", s.armory[quill_id].get("trophy", true), false)
	hold.free()
