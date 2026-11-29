class_name StrongholdMap
extends Control
## The stronghold seen from above: the keep and the core buildings in the middle, plots around them,
## and walls that grow with their level (palisade, stone walls with a watchtower, towers, great walls).
## Drawn on a 48 px grid and scaled to fit, like the world map. Click a building, a plot or the gate.
##
## The map shows state instead of words (docs/SHOW_DONT_TELL.md): level pips under each name, a gold "+" on
## a plot when something you can afford fits, a padlock on locked plots, scaffolding and a filling ring while
## something is built, workers as small figures by their building (gold busy, dim an open place), idle people
## at the campfire, a gold "!" over a building that waits for you, a green arrow on the upgrade worth doing,
## and raiders on the road outside the gate with the walls' verdict shield.

signal selection_changed(target: String)

const COLS := 15
## Inside the walls are rows 0 to WALL_ROW; below the gate the road runs out, where raiders show up.
const WALL_ROW := 10
const ROWS := 13
const CELL := Tiles.SIZE * 3
const LABEL_SIZE := 15
## Selection targets: a building id, "armory", or "plot:N".
const CORE_CELLS := {
	"barracks": Vector2i(4, 2), "keep": Vector2i(7, 2), "tavern": Vector2i(10, 2),
	"war_table": Vector2i(5, 4), "armory": Vector2i(9, 4), "walls": Vector2i(7, WALL_ROW),
}
## Plot positions in the order they open with the keep (4, 6, 8, then 10 plots).
const PLOT_CELLS := [
	Vector2i(4, 6), Vector2i(7, 6), Vector2i(10, 6), Vector2i(7, 8),
	Vector2i(1, 5), Vector2i(13, 5), Vector2i(4, 8), Vector2i(10, 8), Vector2i(1, 8), Vector2i(13, 8),
]
const FENCE := Vector2i(1, 3)
const GATE := Vector2i(3, 3)
const TOWER := Vector2i(4, 19)
const DIRT := Vector2i(2, 0)
const PLUS := Vector2i(36, 20)
const SHOVEL := Vector2i(42, 5)
const WARNING := Vector2i(35, 21)
const DECOR_TINT := Color(0.55, 0.55, 0.6, 0.6)
## The town square between the war table and the armory: idle people and free builders wait at the fire.
const FIRE_CELL := Vector2i(7, 4)
## Which waiting things show as a "!" over which building (attention ids).
const WAITING_AT := {"captives": "tavern", "gems": "library", "treat": "infirmary"}

var selected := ""
var _hovered := ""
var _scale := 1.0
var _offset := Vector2.ZERO
var _decorations: Array = []
var _since_redraw := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(COLS, ROWS) * CELL * 0.6
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	_build_decorations()
	Stronghold.changed.connect(queue_redraw)


## Construction rings and marching raiders move slowly, so a redraw once a second is plenty.
func _process(delta: float) -> void:
	_since_redraw += delta
	if _since_redraw >= 1.0 and is_visible_in_tree() and (StrongholdRules.builders_busy(Stronghold.state) > 0
			or not Stronghold.state.raid.incoming.is_empty()):
		_since_redraw = 0.0
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _target_at(_to_map(event.position))
		if hovered != _hovered:
			_hovered = hovered
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
			tooltip_text = _tooltip(hovered)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _target_at(_to_map(event.position))
		selected = clicked
		selection_changed.emit(clicked)
		queue_redraw()


func _draw() -> void:
	_since_redraw = 0.0
	var state: Dictionary = Stronghold.state
	draw_rect(Rect2(Vector2.ZERO, size), Tiles.BACKGROUND)
	var full := Vector2(COLS, ROWS) * CELL
	_scale = minf(size.x / full.x, size.y / full.y)
	_offset = ((size - full * _scale) / 2.0).floor()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	draw_rect(Rect2(Vector2(CELL, CELL) * 0.5, Vector2(COLS, WALL_ROW + 1) * CELL - Vector2(CELL, CELL)), Color(Tiles.PANEL_LIGHT, 0.35))
	_draw_road()
	for deco in _decorations:
		_tile(deco.cell, deco.tile, DECOR_TINT)
	_draw_walls(maxi(1, StrongholdRules.level(state, "walls")))
	_draw_fire()

	var waiting := {}
	for entry in Stronghold.attention():
		if WAITING_AT.has(entry.id):
			var kind: String = WAITING_AT[entry.id]
			waiting[kind if CORE_CELLS.has(kind) else StrongholdRules.single(state, kind).get("id", "")] = entry.tip
	var worth := StrongholdRules.worth_building(state)

	for target in CORE_CELLS:
		var cell: Vector2i = CORE_CELLS[target]
		_highlight(target, cell)
		if target == "armory":
			_tile(cell, StrongholdRules.ARMORY.icon)
			_label(cell, "Armory", Tiles.TEXT)
			continue
		if target == "walls":
			var walls: Dictionary = state.buildings.walls
			_label(cell + Vector2i(0, 0), "Walls", Tiles.TEXT, int(walls.level), StrongholdRules.max_level("walls"), 4.0)
			_draw_build(walls, cell)
			_draw_raid(cell)
			_draw_aftermath(cell)
			continue
		var b: Dictionary = state.buildings[target]
		_draw_building(b, target, cell)
		if target == "keep" and worth == "keep":
			_tile(cell, Tiles.UPGRADE, Color.WHITE, Vector2(CELL * 0.72, -CELL * 0.1), 0.42)
		if waiting.has(target):
			_tile(cell, Tiles.WAITING, Tiles.GOLD, Vector2(CELL * 0.7, -CELL * 0.12), 0.42)

	var open := StrongholdRules.plots(state)
	var something_fits := worth == "plot"
	for plot in PLOT_CELLS.size():
		var cell: Vector2i = PLOT_CELLS[plot]
		var target := "plot:%d" % plot
		var building_id := "p%d" % plot
		if state.buildings.has(building_id):
			target = building_id
		_highlight(target, cell)
		if state.buildings.has(building_id):
			var b: Dictionary = state.buildings[building_id]
			_draw_building(b, building_id, cell)
			_draw_workers(building_id, cell)
			if waiting.has(building_id):
				_tile(cell, Tiles.WAITING, Tiles.GOLD, Vector2(CELL * 0.7, -CELL * 0.12), 0.42)
		elif plot < open:
			# An empty plot: bright gold "+" when something you can afford fits, dim otherwise.
			_tile(cell, DIRT, Color(1, 1, 1, 0.8))
			_tile(cell, PLUS, Color(Tiles.GOLD, 1.0 if something_fits else 0.4), Vector2(CELL * 0.25, CELL * 0.25), 0.5)
		else:
			_tile(cell, DIRT, Color(1, 1, 1, 0.22))
			_tile(cell, Tiles.LOCKED, Color(1, 1, 1, 0.55), Vector2(CELL * 0.3, CELL * 0.3), 0.4)


## A building: its icon, its name with level pips, and while it is built, scaffolding and a ring.
## A ruin (a core building at level 0) is charred and broken, with its name saying so, until it is rebuilt.
func _draw_building(b: Dictionary, _target: String, cell: Vector2i) -> void:
	var building_new := int(b.level) == 0
	if building_new and int(b.plot) < 0 and b.build.is_empty():
		_tile(cell, StrongholdRules.icon(b.kind, 1), RUIN_TINT)
		_tile(cell, RUBBLE, Color.WHITE, Vector2(-CELL * 0.15, CELL * 0.35), 0.6)
		_tile(cell, RUBBLE, Color(1, 1, 1, 0.85), Vector2(CELL * 0.55, CELL * 0.4), 0.5)
		_label(cell, RUIN_NAMES.get(b.kind, "Ruin"), Tiles.TEXT_DIM)
		return
	_tile(cell, StrongholdRules.icon(b.kind, maxi(1, int(b.level))), Color(1, 1, 1, 0.35) if building_new else Color.WHITE)
	if building_new:
		_tile(cell, Tiles.SCAFFOLD, Color(1, 1, 1, 0.85))
	_label(cell, StrongholdRules.building_name(b.kind), Tiles.TEXT, int(b.level), StrongholdRules.max_level(b.kind))
	_draw_build(b, cell)


## The road out of the gate, where raiders come from.
func _draw_road() -> void:
	for y in range(WALL_ROW + 1, ROWS):
		_tile(Vector2i(7, y), Tiles.ROAD, Color(1, 1, 1, 0.5))


## Idle workers and free builders wait at the campfire in the middle of the stronghold.
func _draw_fire() -> void:
	var state: Dictionary = Stronghold.state
	var idle := StrongholdRules.workers_free(state)
	var free_builders := StrongholdRules.builders(state) - StrongholdRules.builders_busy(state)
	if idle <= 0 and free_builders <= 0:
		return
	_tile(FIRE_CELL, Tiles.CAMPFIRE_ICON, Color(1, 1, 1, 0.9), Vector2(CELL * 0.25, CELL * 0.3), 0.5)
	var spots := [Vector2(-0.12, 0.3), Vector2(0.62, 0.3), Vector2(0.25, -0.05)]
	for i in mini(idle, 3):
		_tile(FIRE_CELL, Tiles.WORKER, Color(Tiles.TEXT, 0.75), Vector2(spots[i].x, spots[i].y) * CELL, 0.42)
	if idle > 3:
		_small_text(Vector2(FIRE_CELL) * CELL + Vector2(CELL * 0.85, CELL * 0.05), "+%d" % (idle - 3), Tiles.TEXT_DIM)
	if free_builders > 0:
		_tile(FIRE_CELL, Tiles.BUILDER, Tiles.GOLD, Vector2(CELL * 0.62, CELL * 0.62), 0.38)


## For an hour after an attack, the road outside the gate shows how it went: bones and a sack after the walls held,
## rubble and a dark gate after the raiders broke in.
const AFTERMATH_SECONDS := 3600.0
## Ruins from a new game (StrongholdRules.RUINS): charred, and named for what happened to them.
const RUIN_TINT := Color(0.42, 0.36, 0.38, 0.9)
const RUIN_NAMES := {"tavern": "Burned Tavern", "barracks": "Fallen Barracks"}
const BONES := Vector2i(0, 15)
const RUBBLE := Vector2i(2, 0)


func _draw_aftermath(gate: Vector2i) -> void:
	var report := Stronghold.last_defense()
	if report.is_empty() or Stronghold.state.clock - float(report.at) > AFTERMATH_SECONDS or not Stronghold.state.raid.incoming.is_empty():
		return
	var road := Vector2i(gate.x, WALL_ROW + 1)
	if report.outcome == "victory":
		_tile(road, BONES, Color(Tiles.TEXT, 0.85), Vector2(-CELL * 0.55, CELL * 0.1), 0.55)
		_tile(road, BONES, Color(Tiles.TEXT, 0.7), Vector2(CELL * 0.95, CELL * 0.35), 0.45)
		_tile(road, Tiles.LOOT, Color.WHITE, Vector2(CELL * 0.55, -CELL * 0.05), 0.5)
	else:
		_tile(Vector2i(gate.x, WALL_ROW), GATE, Color(0.25, 0.12, 0.12, 0.85))
		_tile(Vector2i(gate.x, WALL_ROW), RUBBLE, Color.WHITE, Vector2(-CELL * 0.6, CELL * 0.3), 0.7)
		_tile(Vector2i(gate.x, WALL_ROW), RUBBLE, Color.WHITE, Vector2(CELL * 0.8, CELL * 0.35), 0.6)
		_tile(road, RUBBLE, Color.WHITE, Vector2(0, -CELL * 0.1), 0.6)


## Raiders on the road outside the gate, closer as their time runs out, the walls' verdict shield by the gate,
## and the defenders on the wall: gold for those at home, open rings for those away.
func _draw_raid(gate: Vector2i) -> void:
	var state: Dictionary = Stronghold.state
	var incoming: Dictionary = state.raid.incoming
	if incoming.is_empty():
		return
	var verdict := RaidRules.verdict(float(incoming.get("hold", 0.0)))
	Glyph.draw_shield(self, Rect2(Vector2(gate) * CELL + Vector2(CELL * 1.05, CELL * 0.2), Vector2(CELL, CELL) * 0.6), verdict[2])
	# Defenders on the wall, either side of the gate.
	var home := Stronghold.defenders()
	var away: int = state.fighters.size() - home.size()
	var posts: Array = []
	for f in home:
		posts.append(Tiles.ROLE_ICONS.get(Stronghold.stats_of(f.id).role, Tiles.SWORD))
	for i in away:
		posts.append(Vector2i(-1, -1))
	var sides := [-2, 2, -3, 3, -4, 4, -5, 5]
	for i in mini(posts.size(), sides.size()):
		var at := Vector2(gate.x + sides[i], gate.y) * CELL + Vector2(CELL * 0.25, -CELL * 0.1)
		if posts[i] == Vector2i(-1, -1):
			draw_arc(at + Vector2(CELL * 0.25, CELL * 0.3), CELL * 0.16, 0.0, TAU, 16, Tiles.TEXT_DIM, 2.0)
		else:
			draw_texture_rect_region(Tiles.SHEET, Rect2(at, Vector2(CELL, CELL) * 0.5), Tiles.region(posts[i]), Tiles.GOLD)
	# The raiders march up the road: from the bottom edge to just below the gate.
	var span := maxf(float(incoming.arrive) - float(incoming.seen), 1.0)
	var t := clampf((state.clock - float(incoming.seen)) / span, 0.0, 1.0)
	var lead := Vector2(gate.x, ROWS - 0.6) * CELL + Vector2(0, -t * CELL * 1.4)
	var report := WorldRules.scout_report(incoming.place)
	var known := RaidRules.has_watchtower(state)
	var icons: Array = []
	for enemy_name in report.counts:
		for e in WorldRules.ENEMIES.values():
			if e.name == enemy_name:
				for n in int(report.counts[enemy_name]):
					icons.append(e.icon)
	var row_offsets := [Vector2(0, 0), Vector2(-0.55, 0.15), Vector2(0.55, 0.15), Vector2(-1.1, 0.3), Vector2(1.1, 0.3),
		Vector2(-0.3, 0.55), Vector2(0.3, 0.55), Vector2(-0.85, 0.7), Vector2(0.85, 0.7)]
	for i in mini(icons.size(), row_offsets.size()):
		var offset: Vector2 = row_offsets[i]
		var pos := lead + offset * CELL * 0.8
		draw_circle(pos + Vector2(CELL * 0.25, CELL * 0.48), CELL * 0.18, Color(0.55, 0.12, 0.1, 0.55))
		var rect := Rect2(pos, Vector2(CELL, CELL) * 0.5)
		if known:
			draw_texture_rect_region(Tiles.SHEET, rect, Tiles.region(icons[i]), Tiles.BAD)
		else:
			draw_texture_rect_region(Tiles.SHEET, rect, Tiles.region(Tiles.PERSON), Color(0.6, 0.55, 0.58))
	if not known:
		_tile(Vector2i(gate.x, 0), Tiles.UNKNOWN, Tiles.TEXT, lead + Vector2(CELL * 0.6, -CELL * 0.25) - Vector2(gate.x, 0) * CELL, 0.4)
	# Time left, with the leader.
	_small_text(lead + Vector2(-CELL * 1.35, CELL * 0.1), UiKit.duration(float(incoming.arrive) - state.clock), Tiles.WARN, Tiles.TIME)


## A few characters of text on the map with a dark plate, at least 14 px on screen.
func _small_text(at: Vector2, text: String, color: Color, icon: Vector2i = Vector2i(-1, -1)) -> void:
	var font := get_theme_default_font()
	var fs := maxi(LABEL_SIZE, ceili(14.5 / maxf(_scale, 0.01)))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var icon_w := fs + 2.0 if icon.x >= 0 else 0.0
	draw_rect(Rect2(at + Vector2(-4, -fs + 1), Vector2(w + icon_w + 8, fs + 4)), Color(Tiles.PANEL, 0.88))
	if icon.x >= 0:
		draw_texture_rect_region(Tiles.SHEET, Rect2(at + Vector2(0, -fs + 2), Vector2(fs, fs)), Tiles.region(icon), color)
	draw_string(font, at + Vector2(icon_w, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## A palisade with a gate, then stone walls with a watchtower, towers on every corner, and great walls.
func _draw_walls(walls_level: int) -> void:
	# Quiet, so the buildings stand out. Stone a little stronger than the fence.
	var stone := walls_level >= 2
	var tint := Color(1, 1, 1, 0.6 if stone else 0.42)
	var gate := Vector2i(7, WALL_ROW)
	for x in COLS:
		for y in [0, WALL_ROW]:
			var cell := Vector2i(x, y)
			if cell == gate:
				_tile(cell, GATE, Color(1, 1, 1, 0.85))
			elif stone:
				_tile(cell, _stone_tile(cell), tint)
			else:
				_tile(cell, FENCE, tint)
	for y in range(1, WALL_ROW):
		for x in [0, COLS - 1]:
			_tile(Vector2i(x, y), _stone_tile(Vector2i(x, y)) if stone else FENCE, tint)
	var towers: Array = []
	if walls_level >= 2:
		towers.append(Vector2i(0, 0))
	if walls_level >= 3:
		towers.append_array([Vector2i(COLS - 1, 0), Vector2i(0, WALL_ROW), Vector2i(COLS - 1, WALL_ROW)])
	if walls_level >= 4:
		towers.append_array([Vector2i(7, 0), Vector2i(0, 5), Vector2i(COLS - 1, 5)])
	for tower in towers:
		_tile(tower, TOWER)


func _stone_tile(cell: Vector2i) -> Vector2i:
	var left := cell.x == 0
	var right := cell.x == COLS - 1
	var top := cell.y == 0
	var bottom := cell.y == WALL_ROW
	if top:
		return Tiles.WALL_TOP_LEFT if left else (Tiles.WALL_TOP_RIGHT if right else Tiles.WALL_TOP)
	if bottom:
		return Tiles.WALL_BOTTOM_LEFT if left else (Tiles.WALL_BOTTOM_RIGHT if right else Tiles.WALL_BOTTOM)
	return Tiles.WALL_LEFT if left else Tiles.WALL_RIGHT


## While something is built: a gold ring that fills clockwise and the builder with a shovel at the site.
func _draw_build(b: Dictionary, cell: Vector2i) -> void:
	if b.build.is_empty():
		return
	var span: float = maxf(float(b.build.end) - float(b.build.start), 1.0)
	var t := clampf((Stronghold.state.clock - float(b.build.start)) / span, 0.0, 1.0)
	var center := Vector2(cell) * CELL + Vector2(CELL * 0.92, CELL * 0.12)
	draw_circle(center, CELL * 0.2, Color(Tiles.PANEL, 0.9))
	Glyph.draw_ring(self, center, CELL * 0.15, t, Tiles.GOLD, 3.0)
	_tile(cell, Tiles.WORKER, Tiles.GOLD, Vector2(-CELL * 0.28, CELL * 0.45), 0.42)
	_tile(cell, SHOVEL, Tiles.GOLD, Vector2(-CELL * 0.1, CELL * 0.5), 0.32)


## Workers as small figures above a production building: gold for each worker, dim for an open place.
## A working building also shows the resource it makes.
func _draw_workers(building_id: String, cell: Vector2i) -> void:
	var b: Dictionary = Stronghold.state.buildings[building_id]
	var room := StrongholdRules.slots(Stronghold.state, building_id)
	if room <= 0:
		return
	var busy := int(b.workers)
	var w := CELL * 0.3
	var start := Vector2(cell) * CELL + Vector2(CELL / 2.0 - room * w / 2.0, -w * 0.95)
	for i in room:
		var rect := Rect2(start + Vector2(i * w, 0), Vector2(w, w))
		draw_texture_rect_region(Tiles.SHEET, rect, Tiles.region(Tiles.WORKER), Tiles.GOLD if i < busy else Color(Tiles.TEXT_DIM, 0.45))
	var makes: String = StrongholdRules.BUILDINGS[b.kind].get("makes", "")
	if busy > 0 and makes != "":
		_tile(cell, Tiles.RESOURCE_ICONS.get(makes, Tiles.UNKNOWN), Color.WHITE, Vector2(CELL * 0.72, CELL * 0.62), 0.36)


func _highlight(target: String, cell: Vector2i) -> void:
	var rect := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)).grow(6)
	if target == selected:
		draw_rect(rect, Color(Tiles.TEXT, 0.12))
		draw_rect(rect, Color(Tiles.TEXT, 0.7), false, 2.0)
	elif target == _hovered:
		draw_rect(rect, Color(Tiles.TEXT, 0.08))


## A building's name with its level as pips (gold reached, hollow still to come) on a dark plate.
func _label(cell: Vector2i, text: String, color: Color, level: int = 0, max_level: int = 0, y_shift: float = 0.0) -> void:
	var font := get_theme_default_font()
	# At least 14 px on screen, however small the map is drawn.
	var label_size := maxi(LABEL_SIZE, ceili(14.5 / maxf(_scale, 0.01)))
	var pip := maxf(5.0, label_size * 0.38)
	var main_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var pips_width := Glyph.pips_width(max_level, pip) + 6.0 if max_level > 1 else 0.0
	var total := main_width + pips_width
	# Kept inside the map, so labels of plots by the wall are not cut off.
	var left := clampf(cell.x * CELL + CELL / 2.0 - total / 2.0, 6.0, COLS * CELL - total - 6.0)
	var base_y := (cell.y + 1) * CELL + 16.0 + y_shift
	draw_rect(Rect2(left - 5, base_y - label_size + 1, total + 10, label_size + 4), Color(Tiles.PANEL, 0.88))
	draw_string(font, Vector2(left, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, color)
	if max_level > 1:
		Glyph.draw_pips(self, Rect2(Vector2(left + main_width + 6.0, base_y - label_size + 2), Vector2(pips_width, label_size)),
			level, max_level, Tiles.GOLD, -1, pip)


func _tile(cell: Vector2i, tile: Vector2i, tint: Color = Color.WHITE, offset: Vector2 = Vector2.ZERO, scale_factor: float = 1.0) -> void:
	var s := CELL * scale_factor
	draw_texture_rect_region(Tiles.SHEET, Rect2(Vector2(cell) * CELL + offset, Vector2(s, s)), Tiles.region(tile), tint)


func _to_map(point: Vector2) -> Vector2:
	return (point - _offset) / maxf(_scale, 0.01)


## Where a map target ("keep", "walls", "plot:3", "p3") is on screen, for the guide's beacon.
func target_rect(target: String) -> Rect2:
	var cell := Vector2i(-1, -1)
	if CORE_CELLS.has(target):
		cell = CORE_CELLS[target]
	elif target.begins_with("plot:") or target.begins_with("p"):
		var index := int(target.trim_prefix("plot:").trim_prefix("p"))
		if index >= 0 and index < PLOT_CELLS.size():
			cell = PLOT_CELLS[index]
	if cell.x < 0 or not is_visible_in_tree():
		return Rect2()
	return Rect2(global_position + _offset + Vector2(cell) * CELL * _scale, Vector2(CELL, CELL) * _scale)


func _target_at(point: Vector2) -> String:
	for target in CORE_CELLS:
		if Rect2(Vector2(CORE_CELLS[target]) * CELL, Vector2(CELL, CELL)).grow(8).has_point(point):
			return target
	for plot in PLOT_CELLS.size():
		if Rect2(Vector2(PLOT_CELLS[plot]) * CELL, Vector2(CELL, CELL)).grow(8).has_point(point):
			return "p%d" % plot if Stronghold.state.buildings.has("p%d" % plot) else "plot:%d" % plot
	return ""


func _tooltip(target: String) -> String:
	var state: Dictionary = Stronghold.state
	if target == "":
		return ""
	if target == "armory":
		return "Armory\n%s" % StrongholdRules.ARMORY.text
	if target.begins_with("plot:"):
		var plot := int(target.trim_prefix("plot:"))
		if plot >= StrongholdRules.plots(state):
			var need := 2
			while need <= StrongholdRules.max_level("keep") and StrongholdRules.info("keep", need).plots <= plot:
				need += 1
			return "Locked plot. It opens when the keep reaches %s." % StrongholdRules.STAGES[mini(need, 4) - 1]
		if StrongholdRules.worth_building(state) == "plot":
			return "Empty plot. You can afford to build here now: click to pick a building."
		return "Empty plot. Click to see what you can build here."
	var b: Dictionary = state.buildings[target]
	if StrongholdRules.is_ruin(state, target):
		var ruin := "%s\n%s" % [RUIN_NAMES.get(b.kind, "Ruin"), StrongholdRules.effect_text(b.kind, 0)]
		if b.build.is_empty():
			return ruin + "\nClick to rebuild it."
		return ruin + "\nRebuilt in %s." % UiKit.duration(float(b.build.end) - state.clock)
	var text := "%s, level %d of %d\n%s" % [StrongholdRules.building_name(b.kind), b.level, StrongholdRules.max_level(b.kind),
		StrongholdRules.effect_text(b.kind, maxi(1, int(b.level)))]
	if b.kind == "keep":
		text = "Keep: %s\n%s" % [StrongholdRules.stage(state), text]
	if b.kind in StrongholdRules.BUILDINGS and StrongholdRules.BUILDINGS[b.kind].has("makes") and int(b.level) > 0:
		text += "\nWorkers: %d of %d." % [int(b.workers), StrongholdRules.slots(state, target)]
	if not b.build.is_empty():
		text += "\nBuilding level %d, done in %s." % [b.build.to, UiKit.duration(float(b.build.end) - state.clock)]
	if target == "walls" and not state.raid.incoming.is_empty():
		text += "\n%s reach the walls in %s." % [state.raid.incoming.place.name,
			UiKit.duration(float(state.raid.incoming.arrive) - state.clock)]
	return text


## A few dim tufts of grass on free ground, always the same.
func _build_decorations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var blocked := {}
	for cell in CORE_CELLS.values() + PLOT_CELLS + [FIRE_CELL]:
		for dx in range(-1, 2):
			blocked[cell + Vector2i(dx, 1)] = true
		blocked[cell] = true
	for y in range(1, WALL_ROW):
		for x in range(1, COLS - 1):
			var cell := Vector2i(x, y)
			if not blocked.has(cell) and rng.randf() < 0.14:
				_decorations.append({"cell": cell, "tile": Tiles.GRASS[rng.randi() % Tiles.GRASS.size()]})
