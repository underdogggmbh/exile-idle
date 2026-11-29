class_name Combat
extends RefCounted
## Resolves a fight between a warband and an enemy group, one round per second, from the real stats.
## Nobody controls it. The report explains what happened in a few plain sentences.
##
## Rules in short:
## - Front line takes the melee hits. Archers and casters on both sides can hit anyone.
## - Attacks can miss against evasion. Spells always hit.
## - Armour stops part of each physical hit (less against big hits). Resistances cut elemental and chaos damage.
## - Block stops part of every hit. Energy shield takes damage before life.
## - Life on hit, leech and regeneration heal every round, life on kill when an enemy dies.
## - Flasks heal once each when life drops below 45%.
## - Area skills also hit a few enemies nearby for part of the damage. Minions fight in the front line.
## - At home, the walls stand in front: enemy melee has to break them first, archers on them shoot back.

const FLASK_THRESHOLD := 0.45
const WITHER_PER_STACK := 0.06
const WITHER_MAX_STACKS := 5.0
const ARMOUR_CAP := 0.9
const ENEMY_SPREAD := 0.2


## warband: [{"id", "name", "row" ("front"/"back"), "stats" (FighterStats.compute), "kind" (optional: "wall")}]
## enemies: WorldRules.enemy_group()
static func simulate(warband: Array, enemies: Array, rng: RandomNumberGenerator, max_rounds: int = WorldRules.MAX_ROUNDS) -> Dictionary:
	var side_a: Array = []
	for member in warband:
		var s: Dictionary = member.stats
		side_a.append(_unit(member.id, member.name, member.row, s, member.get("kind", "fighter"), ""))
		for i in int(s.get("minions", 0)):
			side_a.append(_unit("%s_m%d" % [member.id, i], s.minion_name, "front", s.minion_stats, "minion", member.id))
	var side_b: Array = []
	for e in enemies:
		var copy: Dictionary = e.duplicate(true)
		# Every fight is a little different: enemies come a bit stronger or weaker, so odds are not just 0 or 100%.
		copy.life = float(copy.life) * rng.randf_range(1.0 - ENEMY_SPREAD, 1.0 + ENEMY_SPREAD)
		var hit := rng.randf_range(1.0 - ENEMY_SPREAD, 1.0 + ENEMY_SPREAD)
		for kind in copy.damage:
			copy.damage[kind] = float(copy.damage[kind]) * hit
		copy["max_life"] = copy.life
		copy["wither"] = 0.0
		side_b.append(copy)

	var rounds := 0
	# The walls' life after each round (0..1), so a defense report can show the gate falling.
	var wall_track: Array = []
	while rounds < max_rounds and _alive(side_a) and _alive(side_b):
		rounds += 1
		for f in side_a:
			if f.life > 0.0:
				_fighter_acts(f, side_b, rng)
		for e in side_b:
			if e.life > 0.0:
				_enemy_acts(e, side_a, rng, rounds)
		for f in side_a:
			if f.life > 0.0:
				f.life = minf(f.max_life, f.life + f.stats.life_regen)
				if f.life < f.max_life * FLASK_THRESHOLD and not f.flasks.is_empty():
					f.life = minf(f.max_life, f.life + f.flasks.pop_front())
		for u in side_a:
			if u.kind == "wall":
				wall_track.append(snappedf(maxf(u.life, 0.0) / maxf(u.max_life, 1.0), 0.01))

	var outcome := "retreat"
	if not _alive(side_b):
		outcome = "victory"
	elif not _alive(side_a):
		outcome = "defeat"
	var report := _report(outcome, rounds, side_a, side_b)
	if not report.walls.is_empty():
		report.walls.track = wall_track
	return report


## Fraction of fights this warband wins, from several simulated fights.
static func win_chance(warband: Array, enemies: Array, samples: int = 12, seed_base: int = 1) -> float:
	var wins := 0
	var rng := RandomNumberGenerator.new()
	for i in samples:
		rng.seed = seed_base * 7919 + i
		if simulate(warband, enemies, rng).outcome == "victory":
			wins += 1
	return float(wins) / samples


static func _unit(id: String, unit_name: String, row: String, s: Dictionary, kind: String, owner: String) -> Dictionary:
	return {
		"id": id, "name": unit_name, "row": row, "stats": s, "kind": kind, "owner": owner,
		"life": s.life, "max_life": s.life, "es": s.energy_shield, "down_round": 0,
		"dealt": 0.0, "taken": 0.0, "taken_by_type": {}, "kills": 0, "lowest": 1.0,
		"flasks": s.flasks.map(func(f: Dictionary) -> float: return f.get("life", 0.0)),
		"attempts": 0.0, "hits": 0.0, "phys_raw": 0.0, "phys_after": 0.0,
	}


static func _fighter_acts(f: Dictionary, enemies: Array, rng: RandomNumberGenerator) -> void:
	var target := _pick_enemy_target(f, enemies, rng)
	if target.is_empty():
		return
	var s: Dictionary = f.stats
	var hit_chance := 1.0
	if s.role != "caster":
		hit_chance = _hit_chance(s.accuracy, target.evasion)
	f.attempts += 1.0
	f.hits += hit_chance
	var total := 0.0
	for kind in s.dps_by_type:
		var dmg: float = s.dps_by_type[kind] * hit_chance * rng.randf_range(0.8, 1.2)
		if kind == "physical":
			f.phys_raw += dmg
			dmg *= 1.0 - _armour_reduction(target.armour, s.hit_by_type.get("physical", dmg))
			f.phys_after += dmg
		else:
			dmg *= 1.0 - minf(target.resists.get(kind, 0.0), 75.0) / 100.0
		if kind == "chaos":
			dmg *= 1.0 + target.wither * WITHER_PER_STACK
		total += dmg
	if s.wither_chance > 0.0 and s.role == "caster":
		target.wither = minf(WITHER_MAX_STACKS, target.wither + s.wither_chance / 100.0 * s.speed)
	target.life -= total
	f.dealt += total
	if target.life <= 0.0:
		f.kills += 1
		f.life = minf(f.max_life, f.life + s.life_on_kill)
	# Area skills: a share of the hit lands on a few other enemies too.
	var splash := int(s.get("splash", 0))
	if splash > 0 and total > 0.0:
		var others := enemies.filter(func(e: Dictionary) -> bool: return e.life > 0.0 and not is_same(e, target))
		for i in mini(splash, others.size()):
			var other: Dictionary = others[i]
			var dmg := total * SkillRules.SPLASH_SHARE
			other.life -= dmg
			f.dealt += dmg
			if other.life <= 0.0:
				f.kills += 1


static func _enemy_acts(e: Dictionary, warband: Array, rng: RandomNumberGenerator, round_number: int) -> void:
	var target := _pick_fighter_target(e, warband, rng)
	if target.is_empty():
		return
	var s: Dictionary = target.stats
	var hit_chance := 1.0 if e.spell else _hit_chance(e.accuracy, s.evasion)
	var total := 0.0
	for kind in e.damage:
		var dmg: float = e.damage[kind] * hit_chance * rng.randf_range(0.8, 1.2)
		dmg *= 1.0 - s.block / 100.0
		if kind == "physical":
			dmg *= 1.0 - _armour_reduction(s.armour, e.damage[kind])
		else:
			dmg *= 1.0 - s.resists.get(kind, 0.0) / 100.0
		target.taken_by_type[kind] = target.taken_by_type.get(kind, 0.0) + dmg
		total += dmg
	target.taken += total
	var to_shield := minf(target.es, total)
	target.es -= to_shield
	target.life -= total - to_shield
	target.lowest = minf(target.lowest, maxf(target.life, 0.0) / target.max_life)
	if target.life <= 0.0:
		target.down_round = round_number


## Melee hits the front line first. Archers and casters pick the weakest target they can see.
static func _pick_enemy_target(f: Dictionary, enemies: Array, rng: RandomNumberGenerator) -> Dictionary:
	var alive := enemies.filter(func(e: Dictionary) -> bool: return e.life > 0.0)
	if alive.is_empty():
		return {}
	if f.stats.role == "melee":
		var front := alive.filter(func(e: Dictionary) -> bool: return e.row == "front")
		if not front.is_empty():
			return front[rng.randi() % front.size()]
		return alive[rng.randi() % alive.size()]
	var weakest: Dictionary = alive[0]
	for e in alive:
		if e.life < weakest.life:
			weakest = e
	return weakest


## Enemy melee hits the front line while it stands. Enemy archers and casters prefer the back line.
static func _pick_fighter_target(e: Dictionary, warband: Array, rng: RandomNumberGenerator) -> Dictionary:
	var alive := warband.filter(func(f: Dictionary) -> bool: return f.life > 0.0)
	if alive.is_empty():
		return {}
	var walls := alive.filter(func(f: Dictionary) -> bool: return f.kind == "wall")
	if e.row == "front" and not walls.is_empty():
		return walls[0]
	var front := alive.filter(func(f: Dictionary) -> bool: return f.row == "front")
	var back := alive.filter(func(f: Dictionary) -> bool: return f.row == "back")
	var pool: Array = alive
	if e.row == "front" and not front.is_empty():
		pool = front
	elif e.row == "back" and not back.is_empty() and rng.randf() < 0.6:
		pool = back
	return pool[rng.randi() % pool.size()]


## PoE-like: accuracy against evasion, never below 10% or above 100%.
static func _hit_chance(accuracy: float, evasion: float) -> float:
	if evasion <= 0.0:
		return 1.0
	return clampf(1.25 * accuracy / (accuracy + pow(evasion * 0.25, 0.9)), 0.1, 1.0)


## PoE-like: armour stops a share of a hit, and big hits get through more easily.
static func _armour_reduction(armour: float, hit: float) -> float:
	if armour <= 0.0 or hit <= 0.0:
		return 0.0
	return minf(armour / (armour + 10.0 * hit), ARMOUR_CAP)


static func _alive(side: Array) -> bool:
	for unit in side:
		if unit.life > 0.0:
			return true
	return false


static func _report(outcome: String, rounds: int, side_a: Array, side_b: Array) -> Dictionary:
	var fighters: Array = []
	var taken_by_type := {}
	var best: Dictionary = {}
	var attempts := 0.0
	var hits := 0.0
	var phys_raw := 0.0
	var phys_after := 0.0
	var fighter_units := side_a.filter(func(f: Dictionary) -> bool: return f.kind == "fighter")
	var others := {}
	for unit in side_a:
		if unit.kind == "minion":
			for f in fighter_units:
				if f.id == unit.owner:
					f.dealt += unit.dealt
					f.kills += unit.kills
		elif unit.kind == "wall":
			others = {"name": unit.name, "down": unit.life <= 0.0, "down_round": unit.down_round,
				"life_left": maxf(unit.life, 0.0) / unit.max_life, "dealt": roundi(unit.dealt)}
			for kind in unit.taken_by_type:
				taken_by_type[kind] = taken_by_type.get(kind, 0.0) + unit.taken_by_type[kind]
	for f in fighter_units:
		fighters.append({
			"id": f.id, "name": f.name, "dealt": roundi(f.dealt), "taken": roundi(f.taken), "kills": f.kills,
			"down": f.life <= 0.0, "down_round": f.down_round, "lowest": f.lowest,
		})
		for kind in f.taken_by_type:
			taken_by_type[kind] = taken_by_type.get(kind, 0.0) + f.taken_by_type[kind]
		if best.is_empty() or f.dealt > best.dealt:
			best = f
		attempts += f.attempts
		hits += f.hits
		phys_raw += f.phys_raw
		phys_after += f.phys_after
	var enemies_left := side_b.filter(func(e: Dictionary) -> bool: return e.life > 0.0).size()

	var notes := PackedStringArray()
	match outcome:
		"victory":
			notes.append("Victory in %d rounds." % rounds)
		"defeat":
			notes.append("Defeat after %d rounds. %d of %d enemies were still standing." % [rounds, enemies_left, side_b.size()])
		_:
			notes.append("Pulled back after %d rounds with %d of %d enemies still standing." % [rounds, enemies_left, side_b.size()])
	if not best.is_empty() and best.dealt > 0.0:
		notes.append("%s did the most damage (%s)." % [_first_name(best.name), UiKit.short(best.dealt)])

	# The same advice as numbers, so the report can show it as icons: [{"kind", "value", "element"}].
	var advice: Array = []
	var worst_kind := ""
	for kind in taken_by_type:
		if worst_kind == "" or taken_by_type[kind] > taken_by_type[worst_kind]:
			worst_kind = kind
	if worst_kind != "":
		var line := "Most damage taken was %s (%s)." % [worst_kind, UiKit.short(taken_by_type[worst_kind])]
		if worst_kind != "physical":
			var avg := 0.0
			for f in fighter_units:
				avg += f.stats.resists.get(worst_kind, 0.0)
			avg /= maxf(fighter_units.size(), 1.0)
			if avg < 40.0 and not fighter_units.is_empty():
				line += " Your %s resistance averages %d%%." % [worst_kind, roundi(avg)]
				advice.append({"kind": "resist", "element": worst_kind, "value": roundi(avg)})
		notes.append(line)
	if attempts > 0.0 and hits / attempts < 0.75:
		notes.append("Your attacks missed %d%% of the time against their evasion." % roundi((1.0 - hits / attempts) * 100.0))
		advice.append({"kind": "miss", "value": roundi((1.0 - hits / attempts) * 100.0)})
	if phys_raw > 0.0 and phys_after / phys_raw < 0.7:
		notes.append("Their armour stopped %d%% of your physical damage. Elemental damage gets through." % roundi((1.0 - phys_after / phys_raw) * 100.0))
		advice.append({"kind": "armour", "value": roundi((1.0 - phys_after / phys_raw) * 100.0)})
	for f in fighter_units:
		if f.life <= 0.0:
			notes.append("%s went down in round %d." % [_first_name(f.name), f.down_round])

	return {
		"outcome": outcome, "rounds": rounds, "fighters": fighters, "notes": notes,
		"taken_by_type": taken_by_type, "enemies_left": enemies_left, "enemies_total": side_b.size(),
		"walls": others, "advice": advice,
	}


static func _first_name(full: String) -> String:
	return full.split(" ")[0]
