class_name StrongholdMap
extends Control
## The stronghold seen from above: the keep and the core buildings in the middle, plots around them,
## and walls that grow with their level (palisade, stone walls with a watchtower, towers, great walls).
## Drawn on a 48 px grid and scaled to fit, like the world map. Click a building, a plot or the gate.

signal selection_changed(target: String)

const COLS := 15
const ROWS := 11
const CELL := Tiles.SIZE * 3
const LABEL_SIZE := 15
## Selection targets: a building id, "armory", or "plot:N".
const CORE_CELLS := {
	"barracks": Vector2i(4, 2), "keep": Vector2i(7, 2), "tavern": Vector2i(10, 2),
	"war_table": Vector2i(5, 4), "armory": Vector2i(9, 4), "walls": Vector2i(7, ROWS - 1),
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


## Construction bars move slowly, so a redraw once a second is plenty.
func _process(delta: float) -> void:
	_since_redraw += delta
	if _since_redraw >= 1.0 and is_visible_in_tree() and StrongholdRules.builders_busy(Stronghold.state) > 0:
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
	draw_rect(Rect2(Vector2(CELL, CELL) * 0.5, full - Vector2(CELL, CELL)), Color(Tiles.PANEL_LIGHT, 0.35))
	for deco in _decorations:
		_tile(deco.cell, deco.tile, DECOR_TINT)
	_draw_walls(maxi(1, StrongholdRules.level(state, "walls")))

	for target in CORE_CELLS:
		var cell: Vector2i = CORE_CELLS[target]
		_highlight(target, cell)
		if target == "armory":
			_tile(cell, StrongholdRules.ARMORY.icon)
			_label(cell, "Armory", Tiles.TEXT)
			continue
		if target == "walls":
			var walls: Dictionary = state.buildings.walls
			_label(cell - Vector2i(0, 1), "Walls", Tiles.TEXT, "Lv %d" % walls.level, Tiles.TEXT_DIM, -20.0)
			_draw_build(walls, cell)
			if not state.raid.incoming.is_empty():
				var verdict := RaidRules.verdict(float(state.raid.incoming.get("hold", 0.0)))
				Glyph.draw_shield(self, Rect2(Vector2(cell) * CELL + Vector2(CELL * 1.05, CELL * 0.2), Vector2(CELL, CELL) * 0.6), verdict[2])
			continue
		var b: Dictionary = state.buildings[target]
		_tile(cell, StrongholdRules.icon(b.kind, int(b.level)))
		var extra := StrongholdRules.stage(state) if b.kind == "keep" else "Lv %d" % b.level
		_label(cell, StrongholdRules.building_name(b.kind), Tiles.TEXT, extra, Tiles.GOLD if b.kind == "keep" else Tiles.TEXT_DIM)
		_draw_build(b, cell)

	var open := StrongholdRules.plots(state)
	for plot in PLOT_CELLS.size():
		var cell: Vector2i = PLOT_CELLS[plot]
		var target := "plot:%d" % plot
		var building_id := "p%d" % plot
		if state.buildings.has(building_id):
			target = building_id
		_highlight(target, cell)
		if state.buildings.has(building_id):
			var b: Dictionary = state.buildings[building_id]
			var built := int(b.level) > 0
			_tile(cell, StrongholdRules.icon(b.kind), Color.WHITE if built else Color(1, 1, 1, 0.45))
			_label(cell, StrongholdRules.building_name(b.kind), Tiles.TEXT, "Lv %d" % b.level if built else "building", Tiles.TEXT_DIM)
			_draw_workers(building_id, cell)
			_draw_build(b, cell)
		elif plot < open:
			_tile(cell, DIRT, Color(1, 1, 1, 0.8))
			_tile(cell, PLUS, Color(Tiles.GOLD, 0.9), Vector2(CELL * 0.25, CELL * 0.25), 0.5)
			_label(cell, "Empty plot", Tiles.GOLD)
		else:
			_tile(cell, DIRT, Color(1, 1, 1, 0.22))
			_label(cell, "Locked", Tiles.TEXT_DIM)


## A palisade with a gate, then stone walls with a watchtower, towers on every corner, and great walls.
func _draw_walls(walls_level: int) -> void:
	# Quiet, so the buildings stand out. Stone a little stronger than the fence.
	var stone := walls_level >= 2
	var tint := Color(1, 1, 1, 0.6 if stone else 0.42)
	var gate := Vector2i(7, ROWS - 1)
	for x in COLS:
		for y in [0, ROWS - 1]:
			var cell := Vector2i(x, y)
			if cell == gate:
				_tile(cell, GATE, Color(1, 1, 1, 0.85))
			elif stone:
				_tile(cell, _stone_tile(cell), tint)
			else:
				_tile(cell, FENCE, tint)
	for y in range(1, ROWS - 1):
		for x in [0, COLS - 1]:
			_tile(Vector2i(x, y), _stone_tile(Vector2i(x, y)) if stone else FENCE, tint)
	var towers: Array = []
	if walls_level >= 2:
		towers.append(Vector2i(0, 0))
	if walls_level >= 3:
		towers.append_array([Vector2i(COLS - 1, 0), Vector2i(0, ROWS - 1), Vector2i(COLS - 1, ROWS - 1)])
	if walls_level >= 4:
		towers.append_array([Vector2i(7, 0), Vector2i(0, 5), Vector2i(COLS - 1, 5)])
	for tower in towers:
		_tile(tower, TOWER)


func _stone_tile(cell: Vector2i) -> Vector2i:
	var left := cell.x == 0
	var right := cell.x == COLS - 1
	var top := cell.y == 0
	var bottom := cell.y == ROWS - 1
	if top:
		return Tiles.WALL_TOP_LEFT if left else (Tiles.WALL_TOP_RIGHT if right else Tiles.WALL_TOP)
	if bottom:
		return Tiles.WALL_BOTTOM_LEFT if left else (Tiles.WALL_BOTTOM_RIGHT if right else Tiles.WALL_BOTTOM)
	return Tiles.WALL_LEFT if left else Tiles.WALL_RIGHT


## A progress bar and a shovel while something is being built.
func _draw_build(b: Dictionary, cell: Vector2i) -> void:
	if b.build.is_empty():
		return
	var span: float = maxf(float(b.build.end) - float(b.build.start), 1.0)
	var t := clampf((Stronghold.state.clock - float(b.build.start)) / span, 0.0, 1.0)
	var rect := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL))
	var bar := Rect2(rect.position + Vector2(4, CELL - 5), Vector2(CELL - 8, 5))
	draw_rect(bar, Color(Tiles.PANEL, 0.95))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * t, bar.size.y)), Tiles.GOLD)
	_tile(cell, SHOVEL, Tiles.GOLD, Vector2(CELL * 0.6, -CELL * 0.15), 0.45)


## Small dots under a production building: filled for workers, hollow for free slots.
func _draw_workers(building_id: String, cell: Vector2i) -> void:
	var room := StrongholdRules.slots(Stronghold.state, building_id)
	if room <= 0:
		return
	var busy := int(Stronghold.state.buildings[building_id].workers)
	var gap := 9.0
	var start := Vector2(cell) * CELL + Vector2(CELL / 2.0 - (room - 1) * gap / 2.0, -5)
	for i in room:
		var pos := start + Vector2(i * gap, 0)
		if i < busy:
			draw_circle(pos, 3.5, Tiles.GOLD)
		else:
			draw_arc(pos, 3.0, 0.0, TAU, 12, Tiles.TEXT_DIM, 1.2)


func _highlight(target: String, cell: Vector2i) -> void:
	var rect := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)).grow(6)
	if target == selected:
		draw_rect(rect, Color(Tiles.TEXT, 0.12))
		draw_rect(rect, Color(Tiles.TEXT, 0.7), false, 2.0)
	elif target == _hovered:
		draw_rect(rect, Color(Tiles.TEXT, 0.08))


func _label(cell: Vector2i, text: String, color: Color, extra: String = "", extra_color: Color = Color.WHITE, y_shift: float = 0.0) -> void:
	var font := get_theme_default_font()
	# At least 14 px on screen, however small the map is drawn.
	var label_size := maxi(LABEL_SIZE, ceili(14.5 / maxf(_scale, 0.01)))
	var gap := "  " if extra != "" else ""
	var main_width := font.get_string_size(text + gap, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var extra_width := font.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var total := main_width + extra_width
	# Kept inside the map, so labels of plots by the wall are not cut off.
	var left := clampf(cell.x * CELL + CELL / 2.0 - total / 2.0, 6.0, COLS * CELL - total - 6.0)
	var base_y := (cell.y + 1) * CELL + 16.0 + y_shift
	draw_rect(Rect2(left - 5, base_y - label_size + 1, total + 10, label_size + 4), Color(Tiles.PANEL, 0.88))
	draw_string(font, Vector2(left, base_y), text + gap, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, color)
	if extra != "":
		draw_string(font, Vector2(left + main_width, base_y), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, extra_color)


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
			return "Locked plot. A bigger keep opens it."
		return "Empty plot. Click to see what you can build here."
	var b: Dictionary = state.buildings[target]
	var text := "%s, level %d\n%s" % [StrongholdRules.building_name(b.kind), b.level, StrongholdRules.effect_text(b.kind, int(b.level))]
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
	for cell in CORE_CELLS.values() + PLOT_CELLS:
		for dx in range(-1, 2):
			blocked[cell + Vector2i(dx, 1)] = true
		blocked[cell] = true
	for y in range(1, ROWS - 1):
		for x in range(1, COLS - 1):
			var cell := Vector2i(x, y)
			if not blocked.has(cell) and rng.randf() < 0.14:
				_decorations.append({"cell": cell, "tile": Tiles.GRASS[rng.randi() % Tiles.GRASS.size()]})
