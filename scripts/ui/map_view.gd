class_name MapView
extends Control
## Draws the stronghold: 15 x 15 tiles, nine building plots inside walls that grow with the stage.
## Each plot is 3 x 3 tiles: the building icon on top, structures below that grow with its level.

signal building_clicked(id: String)

const GRID := 15
## Pixels per tile. 48 fills a 720 px tall screen, 32 fits under the top bar.
var CELL := Tiles.SIZE * 3
const PLOT := 3
const PLOT_ORIGINS := [Vector2i(2, 2), Vector2i(6, 2), Vector2i(10, 2), Vector2i(2, 6), Vector2i(6, 6), Vector2i(10, 6), Vector2i(2, 10), Vector2i(6, 10), Vector2i(10, 10)]
## Where structures appear inside a plot, in the order they get built.
const SLOTS := [Vector2i(1, 2), Vector2i(0, 2), Vector2i(2, 2), Vector2i(1, 1), Vector2i(0, 1), Vector2i(2, 1)]
const FLASH_SECONDS := 1.2
const FLOAT_SECONDS := 1.6

var selected := ""
var _hovered := ""
var _decorations: Array = []
var _flashes := {}
var _floaters: Array = []
var _time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(GRID * CELL, GRID * CELL)
	mouse_filter = MOUSE_FILTER_STOP
	_build_decorations()
	Stronghold.changed.connect(queue_redraw)
	Stronghold.item_arrived.connect(_on_item_arrived)


func _process(delta: float) -> void:
	_time += delta
	for id in _flashes.keys():
		_flashes[id] -= delta
		if _flashes[id] <= 0.0:
			_flashes.erase(id)
	for floater in _floaters:
		floater.age += delta
	_floaters = _floaters.filter(func(f: Dictionary) -> bool: return f.age < FLOAT_SECONDS)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _building_at(event.position)
		if hovered != _hovered:
			_hovered = hovered
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _building_at(event.position)
		if clicked != "":
			selected = clicked
			building_clicked.emit(clicked)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hovered = ""


func _draw() -> void:
	var state := Stronghold.state
	var stage := StrongholdRules.stage_index(state)
	draw_rect(Rect2(Vector2.ZERO, size), Tiles.BACKGROUND)
	for deco in _decorations:
		_tile(deco.cell, deco.tile)
	_draw_walls(stage)
	for i in StrongholdRules.ORDER.size():
		_draw_plot(StrongholdRules.ORDER[i], PLOT_ORIGINS[i], state)
	_draw_floaters()


func _draw_walls(stage: int) -> void:
	match stage:
		0:
			_tile(Vector2i(5, 5), Tiles.CAMPFIRE)
			_tile(Vector2i(9, 9), Tiles.CAMPFIRE)
		1:
			for i in range(1, 14):
				_tile(Vector2i(i, 1), Tiles.PALISADE)
				if i != 7:
					_tile(Vector2i(i, 13), Tiles.PALISADE)
				_tile(Vector2i(1, i), Tiles.PALISADE)
				_tile(Vector2i(13, i), Tiles.PALISADE)
		_:
			if stage >= 3:
				for i in GRID:
					for cell in [Vector2i(i, 0), Vector2i(i, GRID - 1), Vector2i(0, i), Vector2i(GRID - 1, i)]:
						_tile(cell, Tiles.WATER)
				_tile(Vector2i(7, GRID - 1), Tiles.BRIDGE)
			for i in range(2, 13):
				_tile(Vector2i(i, 1), Tiles.WALL_TOP)
				if i != 7:
					_tile(Vector2i(i, 13), Tiles.WALL_BOTTOM)
				_tile(Vector2i(1, i), Tiles.WALL_LEFT)
				_tile(Vector2i(13, i), Tiles.WALL_RIGHT)
			var corners := [Tiles.WALL_TOP_LEFT, Tiles.WALL_TOP_RIGHT, Tiles.WALL_BOTTOM_LEFT, Tiles.WALL_BOTTOM_RIGHT]
			if stage >= 3:
				corners = [Tiles.KEEP, Tiles.KEEP, Tiles.KEEP, Tiles.KEEP]
			_tile(Vector2i(1, 1), corners[0])
			_tile(Vector2i(13, 1), corners[1])
			_tile(Vector2i(1, 13), corners[2])
			_tile(Vector2i(13, 13), corners[3])


func _draw_plot(id: String, origin: Vector2i, state: Dictionary) -> void:
	var level: int = state.buildings[id].level
	var rect := Rect2(Vector2(origin) * CELL, Vector2(PLOT, PLOT) * CELL)

	if id == selected:
		draw_rect(rect.grow(4), Color(Tiles.TEXT, 0.10))
		draw_rect(rect.grow(4), Color(Tiles.TEXT, 0.55), false, 2.0)
	elif id == _hovered:
		draw_rect(rect.grow(4), Color(Tiles.TEXT, 0.06))

	if level == 0:
		_tile(origin + Vector2i(1, 2), Tiles.UNKNOWN, Color(1, 1, 1, 0.45))
		_tile(origin + Vector2i(1, 0), StrongholdRules.BUILDINGS[id].icon, Color(1, 1, 1, 0.18))
	else:
		for part in _structures(level):
			_tile(origin + part[0], part[1])
		var bob := Vector2(0, roundf(sin(_time * 2.0 + origin.x) * 2.0))
		_tile(origin + Vector2i(1, 0), StrongholdRules.BUILDINGS[id].icon, Color.WHITE, bob)

	if _flashes.has(id):
		var strength: float = _flashes[id] / FLASH_SECONDS
		draw_rect(rect.grow(6), Color(Tiles.GOLD, 0.8 * strength), false, 3.0)

	var label := StrongholdRules.building_name(id)
	if level > 0:
		label += "  Lv %d" % level
	var font := get_theme_default_font()
	var label_pos := Vector2(rect.position.x, rect.end.y + 14)
	var width := rect.size.x
	var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
	var back := Rect2(label_pos.x + (width - text_size.x) / 2.0 - 4, label_pos.y - 13, text_size.x + 8, 17)
	draw_rect(back, Color(Tiles.PANEL, 0.85))
	var color := Tiles.TEXT if level > 0 else Tiles.TEXT_DIM
	draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_CENTER, width, 14, color)


## Which tiles stand on a plot at a given level: tents, then houses, then stone, then a keep.
func _structures(level: int) -> Array:
	var parts: Array = []
	for i in mini(level, SLOTS.size()):
		var tile: Vector2i
		if level <= 3:
			tile = Tiles.TENT
		elif level <= 6:
			tile = Tiles.HOUSE_RED if i % 2 == 0 else Tiles.HOUSE_RED_ROOF
		else:
			tile = Tiles.HOUSE_STONE if i % 2 == 1 else Tiles.HOUSE_STONE_WIDE
		parts.append([SLOTS[i], tile])
	if level >= 8:
		parts[3] = [SLOTS[3], Tiles.KEEP]
	if level >= StrongholdRules.MAX_LEVEL:
		parts[3] = [SLOTS[3], Tiles.CASTLE]
	return parts


func _draw_floaters() -> void:
	var font := get_theme_default_font()
	for floater in _floaters:
		var t: float = floater.age / FLOAT_SECONDS
		var pos: Vector2 = floater.pos + Vector2(0, -40.0 * t)
		var color := Color(Tiles.GOLD, 1.0 - t * t)
		draw_string_outline(font, pos, floater.text, HORIZONTAL_ALIGNMENT_CENTER, CELL * PLOT, 22, 6, Color(Tiles.PANEL, color.a))
		draw_string(font, pos, floater.text, HORIZONTAL_ALIGNMENT_CENTER, CELL * PLOT, 22, color)


func _tile(cell: Vector2i, tile: Vector2i, modulate: Color = Color.WHITE, offset: Vector2 = Vector2.ZERO) -> void:
	draw_texture_rect_region(Tiles.SHEET, Rect2(Vector2(cell) * CELL + offset, Vector2(CELL, CELL)), Tiles.region(tile), modulate)


func _on_item_arrived(event: Dictionary) -> void:
	if not event.has("building"):
		return
	_flashes[event.building] = FLASH_SECONDS
	var index := StrongholdRules.ORDER.find(event.building)
	if index >= 0:
		var origin: Vector2i = PLOT_ORIGINS[index]
		_floaters.append({"pos": Vector2(origin) * CELL + Vector2(0, CELL * 1.6), "text": "+%d" % event.gold, "age": 0.0})


func _building_at(point: Vector2) -> String:
	for i in PLOT_ORIGINS.size():
		var rect := Rect2(Vector2(PLOT_ORIGINS[i]) * CELL, Vector2(PLOT, PLOT) * CELL).grow(4)
		if rect.has_point(point):
			return StrongholdRules.ORDER[i]
	return ""


## Trees on the outer ring and a little grass inside, kept off the plots and the wall ring.
func _build_decorations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var blocked := {}
	for origin: Vector2i in PLOT_ORIGINS:
		for dx in PLOT:
			for dy in PLOT + 1:
				blocked[origin + Vector2i(dx, dy)] = true
	for y in GRID:
		for x in GRID:
			var cell := Vector2i(x, y)
			var edge := x == 0 or y == 0 or x == GRID - 1 or y == GRID - 1
			var wall_ring := (x == 1 or x == 13 or y == 1 or y == 13) and x >= 1 and x <= 13 and y >= 1 and y <= 13
			var roll := rng.randf()
			if edge and roll < 0.6:
				_decorations.append({"cell": cell, "tile": Tiles.TREES[rng.randi() % Tiles.TREES.size()]})
			elif not edge and not wall_ring and not blocked.has(cell) and roll < 0.07:
				_decorations.append({"cell": cell, "tile": Tiles.GRASS[rng.randi() % Tiles.GRASS.size()]})
