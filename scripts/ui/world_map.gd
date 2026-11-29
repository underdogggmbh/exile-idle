class_name WorldMap
extends Control
## The war table map: the Borderlands with every place you can raid, roads from home,
## and your warbands walking out and back while a raid runs.

signal location_clicked(id: String)

const COLS := 14
const ROWS := 13
const CELL := Tiles.SIZE * 3
const ROAD_COLOR := Color8(120, 82, 70)

var selected := ""
var _hovered := ""
var _decorations: Array = []
var _time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL)
	mouse_filter = MOUSE_FILTER_STOP
	_build_decorations()
	Stronghold.changed.connect(queue_redraw)


func _process(delta: float) -> void:
	_time += delta
	if not Stronghold.state.runs.is_empty() or _hovered != "" or selected != "":
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _location_at(event.position)
		if hovered != _hovered:
			_hovered = hovered
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
			tooltip_text = _tooltip(hovered)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _location_at(event.position)
		if clicked != "":
			selected = clicked
			location_clicked.emit(clicked)
			queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Tiles.BACKGROUND)
	for deco in _decorations:
		_tile(deco.cell, deco.tile, deco.get("tint", Color.WHITE))

	var home := _center(WorldRules.HOME_CELL)
	for location_id in WorldRules.LOCATIONS:
		_dashed(home, _center(WorldRules.LOCATIONS[location_id].cell), ROAD_COLOR)

	_tile(WorldRules.HOME_CELL, Tiles.KEEP)
	_label(WorldRules.HOME_CELL, "Home", Tiles.GOLD)

	var world: Dictionary = Stronghold.state.world
	for location_id in WorldRules.LOCATIONS:
		var loc: Dictionary = WorldRules.LOCATIONS[location_id]
		var place: Dictionary = world[location_id]
		var cell: Vector2i = loc.cell
		var rect := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL))
		if location_id == selected:
			draw_rect(rect.grow(6), Color(Tiles.TEXT, 0.12))
			draw_rect(rect.grow(6), Color(Tiles.TEXT, 0.7), false, 2.0)
		elif location_id == _hovered:
			draw_rect(rect.grow(6), Color(Tiles.TEXT, 0.08))
		var open := Stronghold.location_open(location_id)
		var tint := Color.WHITE if open else Color(1, 1, 1, 0.35)
		_tile(cell, WorldRules.KIND_ICONS[loc.kind], tint)
		if place.beaten > 0:
			_tile(cell + Vector2i(0, -1), Tiles.BANNER, Color(1, 1, 1, 0.9), Vector2(CELL * 0.35, CELL * 0.45), 0.5)
		# Loot left: a thin bar under the icon.
		var bar := Rect2(rect.position + Vector2(6, CELL - 4), Vector2(CELL - 12, 4))
		draw_rect(bar, Color(Tiles.PANEL, 0.9))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * place.plunder, bar.size.y)), Tiles.GOLD.darkened(0.2))
		_label(cell, "%s  T%d" % [loc.name, loc.tier], Tiles.TEXT if open else Tiles.TEXT_DIM)

	for run in Stronghold.state.runs.values():
		_draw_warband(run, home)


## A small group marker moving along the road: out to the place, then back home.
func _draw_warband(run: Dictionary, home: Vector2) -> void:
	var target := _center(WorldRules.LOCATIONS[run.location].cell)
	var span: float = maxf(float(run.end) - float(run.start), 1.0)
	var t := clampf((Stronghold.state.clock - float(run.start)) / span, 0.0, 1.0)
	var along := t * 2.0 if t < 0.5 else (1.0 - t) * 2.0
	var pos := home.lerp(target, along)
	var bob := Vector2(0, sin(_time * 6.0) * 2.0)
	draw_circle(pos + Vector2(0, 14), 10.0, Color(0, 0, 0, 0.35))
	draw_texture_rect_region(Tiles.SHEET, Rect2(pos - Vector2(16, 20) + bob, Vector2(32, 32)), Tiles.region(Tiles.PERSON), Tiles.GOLD)
	var font := get_theme_default_font()
	var count := "%d" % run.members.size()
	draw_string_outline(font, pos + Vector2(10, -10), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Tiles.PANEL)
	draw_string(font, pos + Vector2(10, -10), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Tiles.GOLD)


func _label(cell: Vector2i, text: String, color: Color) -> void:
	var font := get_theme_default_font()
	var width := CELL * 4.0
	var pos := Vector2(cell.x * CELL + CELL / 2.0 - width / 2.0, (cell.y + 1) * CELL + 14)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
	draw_rect(Rect2(pos.x + (width - text_size.x) / 2.0 - 4, pos.y - 12, text_size.x + 8, 16), Color(Tiles.PANEL, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, 13, color)


func _dashed(from: Vector2, to: Vector2, color: Color) -> void:
	var length := from.distance_to(to)
	var dir := (to - from) / maxf(length, 1.0)
	var d := 0.0
	while d < length:
		draw_line(from + dir * d, from + dir * minf(d + 8.0, length), color, 3.0)
		d += 16.0


func _tile(cell: Vector2i, tile: Vector2i, tint: Color = Color.WHITE, offset: Vector2 = Vector2.ZERO, scale_factor: float = 1.0) -> void:
	var s := CELL * scale_factor
	draw_texture_rect_region(Tiles.SHEET, Rect2(Vector2(cell) * CELL + offset, Vector2(s, s)), Tiles.region(tile), tint)


func _center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL + Vector2(CELL, CELL) / 2.0


func _location_at(point: Vector2) -> String:
	for location_id in WorldRules.LOCATIONS:
		var rect := Rect2(Vector2(WorldRules.LOCATIONS[location_id].cell) * CELL, Vector2(CELL, CELL)).grow(8)
		if rect.has_point(point):
			return location_id
	return ""


func _tooltip(location_id: String) -> String:
	if location_id == "":
		return ""
	var loc: Dictionary = WorldRules.LOCATIONS[location_id]
	return "%s, tier %d\n%s" % [loc.name, loc.tier, loc.text]


## Trees and grass, thicker around the forest, kept clear of places and their labels.
func _build_decorations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blocked := {WorldRules.HOME_CELL: true, WorldRules.HOME_CELL + Vector2i(0, 1): true}
	for loc in WorldRules.LOCATIONS.values():
		for dx in range(-1, 2):
			blocked[loc.cell + Vector2i(dx, 1)] = true
		blocked[loc.cell] = true
		blocked[loc.cell + Vector2i(0, -1)] = true
	var forest: Vector2i = WorldRules.LOCATIONS.wolfwood.cell
	for y in ROWS:
		for x in COLS:
			var cell := Vector2i(x, y)
			if blocked.has(cell):
				continue
			var near_forest := cell.distance_to(forest) < 2.6
			var roll := rng.randf()
			if (near_forest and roll < 0.75) or roll < 0.08:
				_decorations.append({"cell": cell, "tile": Tiles.TREES[rng.randi() % Tiles.TREES.size()]})
			elif roll < 0.18:
				_decorations.append({"cell": cell, "tile": Tiles.GRASS[rng.randi() % Tiles.GRASS.size()]})
