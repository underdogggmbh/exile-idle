class_name WorldMap
extends Control
## The war table map of one region: every place you can raid, roads from where you enter,
## how hard each place looks for your company, and your warbands walking out and back.
## Drawn on a 48 px grid and scaled to fit the space it gets.
##
## Pictures instead of words (docs/SHOW_DONT_TELL.md): 0 to 3 skulls over a place for how dangerous it looks
## (none = easy), the place's icon fills with color from the bottom as its loot grows back (the plundered
## part is ash grey), a padlock on locked places, "?" on places not scouted and an hourglass while scouts are
## out, your flag on places you took, and the tier in the corner. Warbands are one figure per fighter on the
## road, the walked part solid; after the fight winners carry a sack home, beaten ones walk back red.

signal location_clicked(id: String)

const COLS := 14
const ROWS := 13
const CELL := Tiles.SIZE * 3
const ROAD_COLOR := Color8(120, 82, 70)
## Trees and grass stay in the background, so the places you can click stand out.
const DECOR_TINT := Color(0.55, 0.55, 0.6, 0.7)
## Each region looks different: green fields, burnt land, cold mountains.
## ground: the land's color; glyph: the region's icon on its tab.
const REGION_LOOK := {
	"borderlands": {"tint": Color(0.55, 0.55, 0.6, 0.7), "trees": [], "forest": "wolfwood", "ground": Color8(66, 52, 56),
		"glyph": Vector2i(4, 1)},
	"marches": {"tint": Color(0.85, 0.5, 0.35, 0.6), "trees": [Vector2i(6, 2), Vector2i(5, 2)], "forest": "smokewood",
		"ground": Color8(78, 44, 46), "glyph": Vector2i(6, 2)},
	"peaks": {"tint": Color(0.7, 0.8, 0.95, 0.65), "trees": [Vector2i(1, 1), Vector2i(5, 2), Vector2i(0, 1)], "forest": "ice_caves",
		"ground": Color8(56, 52, 72), "glyph": Vector2i(1, 1)},
}
## The gate drawn over a closed region.
const GATE := Vector2i(3, 3)
const HOME_WORDS := {"borderlands": "Home", "marches": "Road from Redcliff", "peaks": "Road from Blackfort"}
## The Borderlands' coast: the sea down the west edge, where the ship broke (the wreck is there).
const COAST_FROM := 5
const SEA_COLOR := Color8(44, 66, 112)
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
	draw_rect(Rect2(Vector2.ZERO, size), REGION_LOOK[region].ground)
	var full := Vector2(COLS, ROWS) * CELL
	_scale = minf(size.x / full.x, size.y / full.y)
	_offset = ((size - full * _scale) / 2.0).floor()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	if region == "borderlands":
		_draw_coast()
	for deco in _decorations:
		_tile(deco.cell, deco.tile, REGION_LOOK[region].tint)

	var home_cell: Vector2i = WorldRules.REGIONS[region].home
	var home := _center(home_cell)
	# The map grows with the company (RevealRules.map_tier): places further out are a faint "?" until then.
	var places := _seen_places()
	for location_id in WorldRules.region_locations(region):
		if not location_id in places:
			_tile(WorldRules.LOCATIONS[location_id].cell, Tiles.UNKNOWN, Color(1, 1, 1, 0.16), Vector2(CELL * 0.25, CELL * 0.25), 0.5)
	for location_id in places:
		_dashed(home, _center(WorldRules.LOCATIONS[location_id].cell), ROAD_COLOR)

	_tile(home_cell, Tiles.KEEP if region == "borderlands" else Tiles.SIGNPOST)
	_label(home_cell, HOME_WORDS[region], Tiles.GOLD)
	# A sack at home while a report waits to be read.
	if region == "borderlands" and Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
		_tile(home_cell, Tiles.LOOT, Color.WHITE, Vector2(CELL * 0.7, -CELL * 0.1), 0.42)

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
		var icon: Vector2i = WorldRules.KIND_ICONS[loc.kind]
		if not open:
			_tile(cell, icon, Color(1, 1, 1, 0.3))
			_tile(cell, Tiles.LOCKED, Color.WHITE, Vector2(CELL * 0.3, CELL * 0.3), 0.42)
			_label(cell, loc.name, Tiles.TEXT_DIM)
			continue
		if Stronghold.cleared(location_id):
			# A one-fight place after its fight: dim, with your flag, nothing more to take.
			_tile(cell, icon, Color(0.6, 0.58, 0.6, 0.6))
			_tile(cell, Tiles.WON, Color.WHITE, Vector2(-CELL * 0.18, -CELL * 0.2), 0.5)
			_label(cell, loc.name, Tiles.TEXT_DIM)
			continue
		_draw_loot_fill(cell, icon, float(place.plunder))
		var corner := Vector2(CELL * 0.72, CELL * 0.62)
		if place.beaten > 0:
			_tile(cell, Tiles.WON, Color.WHITE, Vector2(-CELL * 0.18, -CELL * 0.2), 0.5)
		if float(place.scouting_until) > 0.0:
			_tile(cell, Tiles.TIME, Tiles.GOLD, corner, 0.38)
		elif not place.scouted:
			_tile(cell, Tiles.UNKNOWN, Tiles.TEXT_DIM, corner, 0.38)
		_tier(cell, int(loc.tier))
		_skulls(cell, Stronghold.difficulty(location_id).word)
		_label(cell, loc.name, Tiles.TEXT)

	for run in Stronghold.state.runs.values():
		if WorldRules.LOCATIONS.has(run.location) and WorldRules.region_of(run.location) == region:
			_draw_warband(run, home)
	if not Stronghold.region_open(region):
		_draw_fog()


## A closed region: fog over the land, and a gate in the middle with what opens it: the castle before it (your
## flag once taken, a padlock before) and the war table with the level it needs (pips).
func _draw_fog() -> void:
	var full := Vector2(COLS, ROWS) * CELL
	draw_rect(Rect2(Vector2.ZERO, full), Color(REGION_LOOK[region].ground.darkened(0.3), 0.8))
	var r: Dictionary = WorldRules.REGIONS[region]
	var center := full / 2.0
	draw_texture_rect_region(Tiles.SHEET, Rect2(center - Vector2(CELL, CELL * 1.6), Vector2(CELL, CELL) * 2.0), Tiles.region(GATE),
		Tiles.TEXT)
	Glyph.draw_tile(self, Tiles.LOCKED, Rect2(center + Vector2(-CELL * 0.3, -CELL * 0.75), Vector2(CELL, CELL) * 0.6))
	var y := center.y + CELL * 0.7
	var x := center.x - CELL * 2.1
	if r.requires != "":
		var taken := int(Stronghold.state.world[r.requires].beaten) > 0
		Glyph.draw_tile(self, WorldRules.KIND_ICONS.castle, Rect2(Vector2(x, y), Vector2(CELL, CELL)), Color.WHITE if not taken else Tiles.GOLD)
		Glyph.draw_tile(self, Tiles.WON if taken else Tiles.LOCKED, Rect2(Vector2(x + CELL * 0.7, y + CELL * 0.55), Vector2(CELL, CELL) * 0.5))
	var x2 := center.x + CELL * 0.6
	var level := StrongholdRules.level(Stronghold.state, "war_table")
	var need := int(r.war_table)
	Glyph.draw_tile(self, Tiles.WAR_TABLE, Rect2(Vector2(x2, y), Vector2(CELL, CELL)), Tiles.GOLD if level >= need else Color.WHITE)
	Glyph.draw_pips(self, Rect2(Vector2(x2 + CELL * 1.1, y + CELL * 0.3), Vector2(CELL * 1.6, CELL * 0.4)), mini(level, need), need,
		Tiles.GOLD, -1, CELL * 0.22)


## A warband on the road: one small figure per fighter (up to three, then "+n"), facing where they walk.
## The road already walked is solid gold. At the place the fight is marked; on the way home winners
## carry a sack, beaten ones walk back red with a broken heart.
func _draw_warband(run: Dictionary, home: Vector2) -> void:
	var target := _center(WorldRules.LOCATIONS[run.location].cell)
	var span: float = maxf(float(run.end) - float(run.start), 1.0)
	var t := clampf((Stronghold.state.clock - float(run.start)) / span, 0.0, 1.0)
	var going := t < 0.5
	var along := t * 2.0 if going else (1.0 - t) * 2.0
	var pos := home.lerp(target, along)
	draw_line(home, pos, Color(Tiles.GOLD, 0.75), 3.0)
	var outcome: String = run.get("result", {}).get("outcome", "victory")
	var beaten := not going and outcome != "victory"
	if t > 0.42 and t < 0.58:
		_tile(WorldRules.LOCATIONS[run.location].cell, Tiles.FIGHT, Color.WHITE, Vector2(CELL * 0.62, -CELL * 0.18), 0.45)
	var tint := Tiles.BAD if beaten else Tiles.GOLD
	var count: int = run.members.size()
	var shown := mini(count, 3)
	var w := 22.0
	var dir := (target - home).normalized() * (1.0 if going else -1.0)
	for i in shown:
		var at := pos + Vector2((i - (shown - 1) / 2.0) * w * 0.8, 0) - dir * i * 4.0
		draw_circle(at + Vector2(0, 10), 7.0, Color(0, 0, 0, 0.3))
		var rect := Rect2(at - Vector2(w / 2.0, w * 0.7), Vector2(w, w))
		if dir.x < 0.0:
			rect = Rect2(rect.position + Vector2(w, 0), Vector2(-w, w))
		draw_texture_rect_region(Tiles.SHEET, rect, Tiles.region(Tiles.PERSON), tint)
	var badge := pos + Vector2(shown * w * 0.45 + 4.0, -w * 0.6)
	if not going and outcome == "victory":
		draw_texture_rect_region(Tiles.SHEET, Rect2(badge, Vector2(18, 18)), Tiles.region(Tiles.LOOT), Color.WHITE)
	elif beaten:
		draw_texture_rect_region(Tiles.SHEET, Rect2(badge, Vector2(18, 18)), Tiles.region(Tiles.WOUNDED), Color.WHITE)
	if count > shown:
		var font := get_theme_default_font()
		var more := "+%d" % (count - shown)
		var at := pos + Vector2(-shown * w * 0.45 - 22.0, -w * 0.3)
		draw_string_outline(font, at, more, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Tiles.PANEL)
		draw_string(font, at, more, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Tiles.GOLD)


## A place's icon filling with color from the bottom as its loot grows back; the plundered part is ash grey.
func _draw_loot_fill(cell: Vector2i, icon: Vector2i, plunder: float) -> void:
	var dest := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL))
	var src := Tiles.region(icon)
	draw_texture_rect_region(Tiles.SHEET, dest, src, Color(0.45, 0.42, 0.44, 0.9))
	var fill := clampf(plunder, 0.0, 1.0)
	if fill <= 0.0:
		return
	var src_part := Rect2(src.position + Vector2(0, src.size.y * (1.0 - fill)), Vector2(src.size.x, src.size.y * fill))
	var dest_part := Rect2(dest.position + Vector2(0, dest.size.y * (1.0 - fill)), Vector2(dest.size.x, dest.size.y * fill))
	draw_texture_rect_region(Tiles.SHEET, dest_part, src_part, Color.WHITE)


## 0 to 3 skulls over a place, toned: how dangerous it looks for your strongest warband. Easy shows none.
func _skulls(cell: Vector2i, word: String) -> void:
	var n := int(UiKit.DANGER_SKULLS.get(word, 0))
	if n == 0:
		return
	var tones := {"Fair": Tiles.TEXT, "Risky": Tiles.WARN, "Deadly": Tiles.BAD}
	var s := CELL * 0.34
	var total := n * s
	var left := Vector2(cell) * CELL + Vector2(CELL / 2.0 - total / 2.0, -s - 4.0)
	draw_rect(Rect2(left - Vector2(3, 2), Vector2(total + 6, s + 4)), Color(Tiles.PANEL, 0.85))
	for i in n:
		draw_texture_rect_region(Tiles.SHEET, Rect2(left + Vector2(i * s, 0), Vector2(s, s)), Tiles.region(Tiles.DANGER),
			tones.get(word, Tiles.TEXT))


## The place's tier as a small number in the corner.
func _tier(cell: Vector2i, tier: int) -> void:
	var font := get_theme_default_font()
	var fs := maxi(14, ceili(14.5 / maxf(_scale, 0.01)))
	var at := Vector2(cell) * CELL + Vector2(-4, CELL * 0.98)
	draw_string_outline(font, at, str(tier), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Tiles.PANEL)
	draw_string(font, at, str(tier), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Tiles.TEXT_DIM)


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


## The sea down the west edge: deep water, a few still wave lines, and a pale line of surf along the sand.
func _draw_coast() -> void:
	var top := COAST_FROM * CELL + CELL * 0.3
	var bottom := ROWS * CELL
	var shore := PackedVector2Array()
	var y := top
	while y < bottom + 12.0:
		var reach := clampf((y - top) / CELL, 0.0, 1.0)
		shore.append(Vector2(CELL * reach * (0.62 + 0.22 * sin(y * 0.021) + 0.08 * sin(y * 0.09)), minf(y, bottom)))
		y += 12.0
	var sea := PackedVector2Array([Vector2(0, top)])
	sea.append_array(shore)
	sea.append(Vector2(0, bottom))
	draw_colored_polygon(sea, SEA_COLOR)
	for i in 9:
		var wave_y := top + CELL * (1.0 + i * 0.8)
		var x := 4.0 + float((i * 7) % 14)
		draw_line(Vector2(x, wave_y), Vector2(x + 12, wave_y), Color(SEA_COLOR.lightened(0.35), 0.6), 2.0)
	draw_polyline(shore, Color(Tiles.TEXT, 0.4), 3.0)


## Where a place is on screen, for the guide's beacon. Empty when it is in another region.
func place_rect(location_id: String) -> Rect2:
	if not WorldRules.LOCATIONS.has(location_id) or WorldRules.region_of(location_id) != region or not is_visible_in_tree():
		return Rect2()
	var cell: Vector2i = WorldRules.LOCATIONS[location_id].cell
	return Rect2(global_position + _offset + Vector2(cell) * CELL * _scale, Vector2(CELL, CELL) * _scale)


func _center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL + Vector2(CELL, CELL) / 2.0


## The places of this region that are on the map yet.
func _seen_places() -> Array:
	return WorldRules.region_locations(region).filter(func(id: String) -> bool: return RevealRules.place_seen(Stronghold.state, id))


func _location_at(point: Vector2) -> String:
	for location_id in _seen_places():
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
	if Stronghold.cleared(location_id):
		return "%s\nPicked clean. Nothing is left here to fight for." % loc.name
	var diff := Stronghold.difficulty(location_id)
	var place: Dictionary = Stronghold.state.world[location_id]
	var lines := "%s, tier %d: looks %s\n%s" % [loc.name, loc.tier, diff.word.to_lower(), loc.text]
	lines += "\nLoot left: %d%%." % roundi(float(place.plunder) * 100.0)
	if int(place.beaten) > 0:
		lines += " Taken %s." % UiKit.plural(int(place.beaten), "time")
	if not place.scouted:
		lines += "\nNot scouted yet."
	return lines + "\n\n" + UiKit.TIPS.difficulty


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
	if region == "borderlands":
		for y in range(COAST_FROM, ROWS):
			blocked[Vector2i(0, y)] = true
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
