extends "res://tests/test_base.gd"
## Run: godot --headless --path . -s res://tests/test_economy.gd
## Plays 30 hours from the real start (Stronghold.new_game: one castaway, the tavern and barracks in ruins)
## with the simple player of tests/sim_player.gd checking in every 10 minutes: raids where it can win, builds
## and upgrades when a builder is free, hires when it can afford to, treats wounds.
## Prints a timeline so pacing can be tuned, and checks the keep upgrades land in sensible windows.

const HOURS := 30
const STEP := 60.0
const CHECK_IN_EVERY := 10 ## steps
const SimPlayer := preload("res://tests/sim_player.gd")

var hold: Node
var player: RefCounted
var milestones := {}
var raid_log: Array = []


func _run() -> bool:
	hold = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = 11
	hold.state = hold.new_game("Sim")
	hold.advance(1.0)
	player = SimPlayer.new(hold)
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		hold.add_item(PoeItemParser.parse(text), "Sim")

	print("\n hour  stage     gold  prov timber stone iron  fighters workers buildings  beaten")
	var steps := int(HOURS * 3600.0 / STEP)
	for i in steps:
		hold.advance(STEP)
		if i % CHECK_IN_EVERY == 0:
			player.check_in()
		_note_milestones(i)
		if i % 120 == 0:
			_print_row(i)
	_print_row(steps)
	print("\n milestones (hours): ", milestones)
	print(" built: ", hold.state.buildings.values().map(func(b: Dictionary) -> String: return "%s %d" % [b.kind, b.level]))
	print(" raids on the stronghold: ", raid_log.size())
	for line in raid_log:
		print("   ", line)

	var keep2: float = milestones.get("keep 2", 99.0)
	var keep3: float = milestones.get("keep 3", 99.0)
	var keep4: float = milestones.get("keep 4", 99.0)
	check("the outpost comes in the first 3 hours", keep2 <= 3.0, true)
	check("but not in the first half hour", keep2 >= 0.5, true)
	check("the castle comes on day one (by hour 12)", keep3 <= 12.0, true)
	check("the fortress waits for day two (after hour 12)", keep4 >= 12.0, true)
	check("the fortress is reachable in the weekend", keep4 <= 28.0, true)
	check("gold never runs dry for long", hold.state.unpaid < 50.0, true)
	check("raids come, a handful in a weekend", raid_log.size() >= 3 and raid_log.size() <= 12, true)
	check("but not in the first two hours", raid_log.is_empty() or float(raid_log[0].split("h")[0]) >= 2.0, true)
	check("a careful player loses few of them", int(hold.state.raid.lost) <= raid_log.size() / 3, true)
	hold.free()
	return true


func _note_milestones(step: int) -> void:
	var hours := snappedf((step + 1) * STEP / 3600.0, 0.1)
	var s: Dictionary = hold.state
	var keep_level: int = StrongholdRules.keep_level(s)
	for lvl in range(2, keep_level + 1):
		if not milestones.has("keep %d" % lvl):
			milestones["keep %d" % lvl] = hours
	for location_id in s.world:
		if int(s.world[location_id].beaten) > 0 and not milestones.has(location_id):
			milestones[location_id] = hours
	var raids := int(s.raid.held) + int(s.raid.lost)
	if raids > raid_log.size():
		raid_log.append("%.1fh %s %s" % [hours, s.reports[0].location_name.trim_prefix("Raiders from "),
			"held" if s.reports[0].outcome == "victory" else "LOST %s" % str(s.reports[0].get("lost", {}))])


func _print_row(step: int) -> void:
	var s: Dictionary = hold.state
	var beaten := 0
	for place in s.world.values():
		if int(place.beaten) > 0:
			beaten += 1
	print(" %4.1f  %-8s %5d %5d %6d %5d %4d  %8d %7d %9d  %6d" % [
		step * STEP / 3600.0, StrongholdRules.stage(s), int(s.gold), int(s.resources.provisions), int(s.resources.timber),
		int(s.resources.stone), int(s.resources.iron), s.fighters.size(), int(s.workers), s.buildings.size(), beaten])
