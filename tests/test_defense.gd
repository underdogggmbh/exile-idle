extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_defense.gd
## Raids on the stronghold: anger, warnings, tribute, the walls, and that raids never happen while
## the game is closed and never cost a fighter.

var hold: Node


func _run() -> bool:
	_walls_and_warnings()
	_raid_flow()
	_old_saves()
	return true


func _new_hold() -> Dictionary:
	hold = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 9
	hold.state = hold.new_state()
	return hold.state


func _walls_and_warnings() -> void:
	var s := _new_hold()
	check("the walls start as a palisade", RaidRules.walls(s).name, "Palisade")
	check("raiders are seen 30 minutes ahead", RaidRules.warning_minutes(s), 30.0)
	check("no watchtower yet", RaidRules.has_watchtower(s), false)
	s.buildings.walls.level = 2
	check("stone walls see them 45 minutes ahead", RaidRules.warning_minutes(s), 45.0)
	check("with a watchtower", RaidRules.has_watchtower(s), true)
	s.buildings.walls.level = 4
	check("great walls see them 90 minutes ahead", RaidRules.warning_minutes(s), 90.0)
	check("a win makes a place angry", RaidRules.threat_for_win(4), 18.0)
	var place := RaidRules.raid_place("hideout")
	check("raiders are named after the place", place.name, "Raiders from Bandit Hideout")
	check("they fight like the place", WorldRules.enemy_group(place).size(), 6)
	check("raiders keep pace with the company", int(RaidRules.raid_place("hideout", 8).tier), 7)
	check("and say so", RaidRules.raid_place("hideout", 8).text.contains("in force"), true)
	check("but never come weaker than their place", int(RaidRules.raid_place("hideout", 2).tier), 4)
	check("tribute has a floor by tier", RaidRules.tribute(s, place), 50)
	s.gold = 5000.0
	check("and follows what a loss would cost", RaidRules.tribute(s, place), roundi(0.4 * RaidRules.expected_loss(s)))
	check("which is less than the loss", RaidRules.tribute(s, place) < RaidRules.expected_loss(s), true)
	hold.free()


func _raid_flow() -> void:
	var s := _new_hold()
	s.raid.threat = {"hideout": 150.0}
	s.clock = 3.0 * 3600.0
	hold.advance(60.0)
	check("no raids on a camp", s.raid.incoming.is_empty(), true)
	check("and the player is told why", RaidRules.quiet_reason(s).contains("Outpost"), true)

	s.buildings.keep.level = 2
	s.raid.threat = {"hideout": 150.0}
	hold.advance(60.0)
	check("anger boils over into a raid", s.raid.incoming.is_empty(), false)
	check("it comes from the angriest place", s.raid.incoming.source, "hideout")
	check("the news warns about it", s.news[0].kind, "raid")
	check("the palisade would fall, so the news offers to pay", s.news[0].action.type, "tribute")
	check("and the chip says what to do", hold.attention()[0].text, "Raiders coming: defend or pay")
	var old_pay: Dictionary = s.news[0].action
	check("the attention row shows it first", hold.attention()[0].id, "raid")
	var left: float = float(s.raid.incoming.arrive) - s.clock
	check("arriving after the warning time", is_equal_approx(left, 30.0 * 60.0), true)

	hold.catch_up(20.0 * 60.0)
	check("while the game is closed the raiders wait", is_equal_approx(float(s.raid.incoming.arrive) - s.clock, left), true)

	var chance: float = hold.hold_chance()
	check("the hold chance is a share", chance >= 0.0 and chance <= 1.0, true)

	s.gold = 20.0
	check("tribute needs the gold", hold.pay_tribute().ok, false)
	s.gold = 500.0
	var anger: float = s.raid.threat.hideout
	var price := int(s.raid.incoming.tribute)
	check("the price was set when they set out", price, 50)
	check("pay the tribute", hold.pay_tribute().ok, true)
	check("they turn back", s.raid.incoming.is_empty(), true)
	check("it cost the tribute", is_equal_approx(s.gold, 500.0 - price), true)
	check("the anger halves", is_equal_approx(float(s.raid.threat.hideout), anger * 0.5), true)
	s.raid.threat.hideout = 200.0
	hold.advance(60.0)
	check("then a break before the next raid", s.raid.incoming.is_empty(), true)

	# A weak raid against great walls and the company at home: held.
	s.clock += RaidRules.MIN_GAP
	s.buildings.walls.level = 4
	s.raid.threat = {"millbrook": 120.0}
	hold.advance(60.0)
	check("millbrook strikes back", s.raid.incoming.source, "millbrook")
	check("great walls hold, so no pay button", s.news[0].action.is_empty(), true)
	check("and the chip says the walls hold", hold.attention()[0].text, "Raiders coming: walls hold")
	check("an old pay button stays dead", hold.apply(old_pay).ok, false)
	var gold_before: float = s.gold
	hold.advance(91.0 * 60.0)
	check("the raid is over", s.raid.incoming.is_empty(), true)
	check("a report is written", s.reports[0].kind, "defense")
	check("the walls held", s.reports[0].outcome, "victory")
	check("the report keeps the gate's life per round", s.reports[0].get("wall_track", []).size(), int(s.reports[0].get("rounds", -1)))
	check("the walls card finds the attack", hold.last_defense().get("kind", ""), "defense")
	check("held raids leave loot", s.gold > gold_before, true)
	check("counted as held", int(s.raid.held), 1)
	check("anger is gone after a raid", RaidRules.total_threat(s), 0.0)

	# A strong raid with nobody home and a palisade: lost, but nobody dies.
	s.clock += RaidRules.MIN_GAP
	s.buildings.walls.level = 1
	for f in s.fighters.values():
		f.wound = {"name": "Twisted ankle", "until": s.clock + 99999.0, "stats": {}, "serious": false}
	s.gold = 1000.0
	s.resources.timber = 100
	var fighters: int = s.fighters.size()
	s.raid.threat = {"crypt": 150.0}
	hold.advance(60.0)
	check("nobody can defend", hold.defenders().size(), 0)
	hold.advance(31.0 * 60.0)
	check("the raid was lost", s.reports[0].outcome, "defeat")
	check("they took a fifth of the gold", s.reports[0].lost.get("gold", 0), 200)
	check("and a fifth of the timber", int(s.resources.timber), 80)
	check("nobody died", s.fighters.size(), fighters)
	check("the report says nobody was home", s.reports[0].notes.any(func(n: String) -> bool: return n.contains("Nobody was home")), true)
	check("counted as lost", int(s.raid.lost), 1)

	# The raid on its way survives a save.
	s.clock += RaidRules.MIN_GAP
	s.raid.threat = {"hideout": 150.0}
	hold.advance(60.0)
	var loaded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	check("a raid on its way survives a save", loaded.raid.incoming.source, "hideout")
	check("with its arrival time", is_equal_approx(float(loaded.raid.incoming.arrive), float(s.raid.incoming.arrive)), true)
	hold.free()


func _old_saves() -> void:
	var s := _new_hold()
	s.buildings.keep.level = 3
	s.buildings.erase("walls")
	s.erase("raid")
	s.version = 6
	var loaded: Dictionary = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	check("old saves keep the walls their keep showed", int(loaded.buildings.walls.level), 3)
	check("and get calm rivals", RaidRules.total_threat(loaded), 0.0)
	check("and no raid on its way", loaded.raid.incoming.is_empty(), true)
	s.raid = RaidRules.new_state()
	s.raid.threat = {"a_place_that_was_renamed": 80.0, "hideout": 10.0}
	loaded = hold._normalize(JSON.parse_string(JSON.stringify(s)))
	check("anger for a place that no longer exists is dropped", loaded.raid.threat.keys(), ["hideout"])
	hold.free()
