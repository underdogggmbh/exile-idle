extends "res://tests/test_base.gd"
## Pace for a second screen game (docs/DESIGN.md, Pace). PoE2 has the player's attention; this game gets a look
## every so often. The same simple player (tests/sim_player.gd) plays 30 hours from the real start while
## looking every 5, 15, 30 or 60 minutes (give or take), with at most 8 clicks per look, and hears the raid
## bells (a look within 5 minutes). Three runs each, averaged.
## Prints, per player: when the keep stages land, how much of the company's time is spent out raiding, how long
## a free builder waits with something affordable, what waits at each look and the clicks it takes, the
## fighters and their average level, places taken, raids held and lost, and what reaches the player unasked:
## sounds and news bar flashes per hour (their own Ctrl+B answers do not count).
## The first table is the game without its helpers (warbands come home after each trip, no planned build), for
## comparison. The checks hold the game's own pace.
## Run: godot --headless --path . -s res://tests/test_pace.gd
## (add -- --compare for the whole table without the helpers, --verbose for why warbands came home)

const SimPlayer := preload("res://tests/sim_player.gd")
const HOURS := 30
const STEP := 60.0
const LOOKS := [5, 15, 30, 60]
const SEEDS := [11, 23, 37]
const BUDGET := 8
## The same rules as scripts/autoload/sfx.gd: which news kinds sound, and the gap per family.
const SOUNDING := ["level", "win", "loss", "built", "keep", "raid", "bad"]
const FAMILIES := {"win": "fight", "level": "growth", "keep": "growth", "built": "done"}
const GAP := 300.0

var verbose := "--verbose" in OS.get_cmdline_user_args()
## The full table without the helpers too (slow); otherwise only the hourly player is compared.
var compare := "--compare" in OS.get_cmdline_user_args()
var results := {}


func _run() -> bool:
	for helped in [false, true]:
		print("\n%s:" % ("The game now: warbands keep going, the keep's next stage is planned" if helped
			else "Without the helpers: warbands come home after each trip, nothing is planned"))
		print(" look   keep2  keep3  keep4   out%  builder-wait%  waiting/look  clicks/look  fighters  level  taken  raids  sounds/h  flashes/h")
		for every in LOOKS:
			if not helped and not compare and every != 60:
				continue
			var r := _average(every, helped)
			results["%d%s" % [every, "+" if helped else ""]] = r
			print(" %3dm  %6.1f %6.1f %6.1f  %4d%%  %13d%%  %12.1f  %11.1f  %8.1f  %5.1f  %5.1f  %.1f/%.1f  %8.1f  %9.1f" % [every,
				r.keep2, r.keep3, r.keep4, roundi(r.out * 100.0), roundi(r.builder_wait * 100.0), r.waiting, r.clicks,
				r.fighters, r.level, r.beaten, r.held, r.lost, r.sounds, r.flashes])
	_checks()
	return true


## What a second screen game needs: looking less often costs little, looking more often gains little, a look
## stays short, and the game stays quiet while PoE2 has the player.
func _checks() -> void:
	var fast: Dictionary = results["5+"]
	check("looking every 15 minutes is nearly as good as every 5 (keep 4 at most 10% later)",
		results["15+"].keep4 <= fast.keep4 * 1.1, true)
	check("looking every 30 minutes keeps 90% of the pace", fast.keep4 / results["30+"].keep4 >= 0.9, true)
	check("looking once an hour keeps 75% of the pace", fast.keep4 / results["60+"].keep4 >= 0.75, true)
	check("once an hour, the company still spends over half its time raiding", results["60+"].out >= 0.5, true)
	check("keep going helps the hourly player raid far more", results["60+"].out >= results["60"].out + 0.15, true)
	for every in LOOKS:
		var r: Dictionary = results["%d+" % every]
		check("a look every %dm takes at most 5 clicks on average" % every, r.clicks <= 5.0, true)
		check("a look every %dm finds at most 5 things waiting" % every, r.waiting <= 5.0, true)
		check("at most one raid lost in 30 hours (look every %dm)" % every, r.lost <= 1.0, true)
		check("at most 5 sounds an hour that the player did not cause (look every %dm)" % every, r.sounds <= 5.0, true)
		check("the news bar flashes at most 9 times an hour (look every %dm)" % every, r.flashes <= 9.0, true)


func _average(every: int, helped: bool) -> Dictionary:
	var total := {}
	for seed_value in SEEDS:
		var r := _play(every, helped, seed_value)
		for key in r:
			total[key] = float(total.get(key, 0.0)) + float(r[key]) / SEEDS.size()
	return total


func _play(every: int, helped: bool, seed_value: int) -> Dictionary:
	var hold: Node = load("res://scripts/autoload/stronghold.gd").new()
	hold._rng.seed = seed_value
	hold.state = hold.new_game("Pace")
	hold.advance(1.0)
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_advanced.txt")):
		hold.add_item(PoeItemParser.parse(text), "Sim")
	var player: RefCounted = SimPlayer.new(hold)
	player.budget = BUDGET
	player.keep_going = helped
	player.plan_keep = helped
	var noise := {"sounds": 0, "flashes": 0, "bell": false}
	var family_at := {}
	var by_kind := {}
	var stops := {}
	hold.run_finished.connect(func(report: Dictionary) -> void:
		if report.has("stopped"):
			stops[report.stopped] = int(stops.get(report.stopped, 0)) + 1)
	hold.news_added.connect(func(entry: Dictionary) -> void:
		if entry.get("quiet", false):
			return
		noise.flashes += 1
		if entry.kind == "raid":
			noise.bell = true
		if not SOUNDING.has(entry.kind):
			return
		var family: String = FAMILIES.get(entry.kind, "")
		if family != "":
			if float(hold.state.clock) - float(family_at.get(family, -INF)) < GAP:
				return
			family_at[family] = float(hold.state.clock)
		by_kind[entry.kind] = int(by_kind.get(entry.kind, 0)) + 1
		noise.sounds += 1)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7
	var next_look := 0.0
	var minutes := 0.0
	var fighter_minutes := 0.0
	var out := 0.0
	var builder_wait := 0.0
	var waiting := 0.0
	var keep := {}
	for i in int(HOURS * 3600.0 / STEP):
		hold.advance(STEP)
		minutes += STEP / 60.0
		# The raid bells: a player in PoE2 hears them and looks over within a few minutes.
		if noise.bell:
			noise.bell = false
			next_look = minf(next_look, minutes + 5.0)
		if minutes >= next_look:
			waiting += hold.attention().filter(func(a: Dictionary) -> bool: return a.get("on", "") == "").size()
			player.check_in()
			next_look = minutes + every * rng.randf_range(0.6, 1.4)
		var s: Dictionary = hold.state
		for f in s.fighters.values():
			fighter_minutes += 1.0
			if f.status == "run":
				out += 1.0
		if StrongholdRules.worth_building(s) != "":
			builder_wait += 1.0
		for lvl in range(2, StrongholdRules.keep_level(s) + 1):
			if not keep.has(lvl):
				keep[lvl] = minutes / 60.0
	if verbose and helped:
		print("   look %dm, seed %d, why warbands came home: %s\n   sounds by kind: %s" % [every, seed_value, stops, by_kind])
	var levels := 0.0
	for f in hold.state.fighters.values():
		levels += float(f.level)
	var beaten := 0
	for place in hold.state.world.values():
		if int(place.beaten) > 0:
			beaten += 1
	var r := {"keep2": keep.get(2, float(HOURS)), "keep3": keep.get(3, float(HOURS)), "keep4": keep.get(4, float(HOURS)),
		"out": out / maxf(fighter_minutes, 1.0), "builder_wait": builder_wait / minutes,
		"waiting": waiting / maxf(player.check_ins, 1), "clicks": float(player.clicks) / maxf(player.check_ins, 1),
		"fighters": hold.state.fighters.size(), "level": levels / maxf(hold.state.fighters.size(), 1),
		"beaten": beaten, "held": int(hold.state.raid.held), "lost": int(hold.state.raid.lost),
		"sounds": noise.sounds / float(HOURS), "flashes": noise.flashes / float(HOURS)}
	hold.free()
	return r
