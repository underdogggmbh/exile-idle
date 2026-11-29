class_name WorldMap
extends Control
## The war table map of one region: every place you can raid, roads from where you enter,
## how hard each place looks for your company, and your warbands walking out and back.
## Drawn on a 48 px grid and scaled to fit the space it gets.

signal location_clicked(id: String)

const COLS := 14
const ROWS := 13
const CELL := Tiles.SIZE * 3
const ROAD_COLOR := Color8(120, 82, 70)
## Trees and grass stay in the background, so the places you can click stand out.
const DECOR_TINT := Color(0.55, 0.55, 0.6, 0.7)
## Each region looks different: green fields, burnt land, cold mountains.
const REGION_LOOK := {
	"borderlands": {"tint": Color(0.55, 0.55, 0.6, 0.7), "trees": [], "forest": "wolfwood"},
	"marches": {"tint": Color(0.85, 0.5, 0.35, 0.6), "trees": [Vector2i(6, 2), Vector2i(5, 2), Vector2i(6, 1)], "forest": "smokewood"},
	"peaks": {"tint": Color(0.7, 0.8, 0.95, 0.65), "trees": [Vector2i(1, 1), Vector2i(5, 2), Vector2i(0, 1)], "forest": "ice_caves"},
}
const HOME_WORDS := {"borderlands": "Home", "marches": "Road from Redcliff", "peaks": "Road from Blackfort"}
const LABEL_SIZE := 15

var selected := ""
var region := "borderlands"
var _hovered := ""
var _decorations: Array = []
var _since_redraw := 0.0
var _scale := 1.0
var _offset := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = Vector2(COLS, ROWS) * CELL * 0.6
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	_build_decorations()
	Stronghold.changed.connect(queue_redraw)


## Warbands walk slowly: twice a second is smooth enough and leaves PoE2 its frames.
## Everything else redraws when it changes.
func _process(delta: float) -> void:
	_since_redraw += delta
	if _since_redraw >= 0.5 and is_visible_in_tree() and Stronghold.state.runs.values().any(func(run: Dictionary) -> bool:
			return WorldRules.LOCATIONS.has(run.location) and WorldRules.region_of(run.location) == region):
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _location_at(_to_map(event.position))
		if hovered != _hovered:
			_hovered = hovered
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
			tooltip_text = _tooltip(hovered)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _location_at(_to_map(event.position))
		if clicked != "":
			selected = clicked
			location_clicked.emit(clicked)
			queue_redraw()


func _draw() -> void:
	_since_redraw = 0.0
	draw_rect(Rect2(Vector2.ZERO, size), Tiles.BACKGROUND)
	var full := Vector2(COLS, ROWS) * CELL
	_scale = minf(size.x / full.x, size.y / full.y)
	_offset = ((size - full * _scale) / 2.0).floor()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	for deco in _decorations:
		_tile(deco.cell, deco.tile, REGION_LOOK[region].tint)

	var home_cell: Vector2i = WorldRules.REGIONS[region].home
	var home := _center(home_cell)
	var places := WorldRules.region_locations(region)
	for location_id in places:
		_dashed(home, _center(WorldRules.LOCATIONS[location_id].cell), ROAD_COLOR)

	_tile(home_cell, Tiles.KEEP if region == "borderlands" else Vector2i(17, 7))
	_label(home_cell, HOME_WORDS[region], Tiles.GOLD)

	var world: Dictionary = Stronghold.state.world
	for location_id in places:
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
		if open:
			var diff := Stronghold.difficulty(location_id)
			_label(cell, loc.name, Tiles.TEXT, diff.word, UiKit.tone_color(diff.tone))
		else:
			_label(cell, loc.name, Tiles.TEXT_DIM, "Locked", Tiles.TEXT_DIM)

	for run in Stronghold.state.runs.values():
		if WorldRules.LOCATIONS.has(run.location) and WorldRules.region_of(run.location) == region:
			_draw_warband(run, home)


## A small group marker moving along the road: out to the place, then back home.
func _draw_warband(run: Dictionary, home: Vector2) -> void:
	var target := _center(WorldRules.LOCATIONS[run.location].cell)
	var span: float = maxf(float(run.end) - float(run.start), 1.0)
	var t := clampf((Stronghold.state.clock - float(run.start)) / span, 0.0, 1.0)
	var along := t * 2.0 if t < 0.5 else (1.0 - t) * 2.0
	var pos := home.lerp(target, along)
	draw_circle(pos + Vector2(0, 14), 10.0, Color(0, 0, 0, 0.35))
	draw_texture_rect_region(Tiles.SHEET, Rect2(pos - Vector2(16, 20), Vector2(32, 32)), Tiles.region(Tiles.PERSON), Tiles.GOLD)
	var font := get_theme_default_font()
	var count := "%d" % run.members.size()
	draw_string_outline(font, pos + Vector2(10, -10), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Tiles.PANEL)
	draw_string(font, pos + Vector2(10, -10), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Tiles.GOLD)


## A place name with an optional second word in its own color (how hard it looks).
func _label(cell: Vector2i, text: String, color: Color, extra: String = "", extra_color: Color = Color.WHITE) -> void:
	var font := get_theme_default_font()
	# At least 14 px on screen, however small the map is drawn.
	var label_size := maxi(LABEL_SIZE, ceili(14.5 / maxf(_scale, 0.01)))
	var gap := "  " if extra != "" else ""
	var main_width := font.get_string_size(text + gap, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var extra_width := font.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	var total := main_width + extra_width
	var center_x := cell.x * CELL + CELL / 2.0
	var base_y := (cell.y + 1) * CELL + 16.0
	var left := center_x - total / 2.0
	draw_rect(Rect2(left - 5, base_y - label_size + 1, total + 10, label_size + 4), Color(Tiles.PANEL, 0.88))
	draw_string(font, Vector2(left, base_y), text + gap, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, color)
	if extra != "":
		draw_string(font, Vector2(left + main_width, base_y), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, extra_color)


func _to_map(point: Vector2) -> Vector2:
	return (point - _offset) / maxf(_scale, 0.01)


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


## Where a place is on screen, for the guide's beacon. Empty when it is in another region.
func place_rect(location_id: String) -> Rect2:
	if not WorldRules.LOCATIONS.has(location_id) or WorldRules.region_of(location_id) != region or not is_visible_in_tree():
		return Rect2()
	var cell: Vector2i = WorldRules.LOCATIONS[location_id].cell
	return Rect2(global_position + _offset + Vector2(cell) * CELL * _scale, Vector2(CELL, CELL) * _scale)


func _center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL + Vector2(CELL, CELL) / 2.0


func _location_at(point: Vector2) -> String:
	for location_id in WorldRules.region_locations(region):
		var rect := Rect2(Vector2(WorldRules.LOCATIONS[location_id].cell) * CELL, Vector2(CELL, CELL)).grow(8)
		if rect.has_point(point):
			return location_id
	return ""


func _tooltip(location_id: String) -> String:
	if location_id == "":
		return ""
	var loc: Dictionary = WorldRules.LOCATIONS[location_id]
	if not Stronghold.location_open(location_id):
		return "%s, tier %d\nLocked. %s" % [loc.name, loc.tier, Stronghold.locked_reason(location_id)]
	var diff := Stronghold.difficulty(location_id)
	return "%s, tier %d: looks %s\n%s\n\n%s" % [loc.name, loc.tier, diff.word.to_lower(), loc.text, UiKit.TIPS.difficulty]


## Shows another region's map.
func show_region(region_id: String) -> void:
	if region_id == region:
		return
	region = region_id
	_build_decorations()
	queue_redraw()


## Trees and grass (or dead trees, or snowy pines), thicker around the region's forest,
## kept clear of places and their labels.
func _build_decorations() -> void:
	_decorations.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + WorldRules.REGION_ORDER.find(region)
	var home_cell: Vector2i = WorldRules.REGIONS[region].home
	var trees: Array = REGION_LOOK[region].trees if not REGION_LOOK[region].trees.is_empty() else Tiles.TREES
	var blocked := {home_cell: true, home_cell + Vector2i(0, 1): true}
	for location_id in WorldRules.region_locations(region):
		var loc: Dictionary = WorldRules.LOCATIONS[location_id]
		for dx in range(-1, 2):
			blocked[loc.cell + Vector2i(dx, 1)] = true
		blocked[loc.cell] = true
		blocked[loc.cell + Vector2i(0, -1)] = true
	var forest: Vector2i = WorldRules.LOCATIONS[REGION_LOOK[region].forest].cell
	for y in ROWS:
		for x in COLS:
			var cell := Vector2i(x, y)
			if blocked.has(cell):
				continue
			var near_forest := cell.distance_to(forest) < 2.6
			var roll := rng.randf()
			if (near_forest and roll < 0.75) or roll < 0.08:
				_decorations.append({"cell": cell, "tile": trees[rng.randi() % trees.size()]})
			elif roll < 0.18:
				_decorations.append({"cell": cell, "tile": Tiles.GRASS[rng.randi() % Tiles.GRASS.size()]})
