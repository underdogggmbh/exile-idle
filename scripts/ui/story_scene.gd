class_name StoryScene
extends Control
## A small pixel picture for the story and the title screen, painted from the 1-Bit Pack tiles and a few
## shapes on a small canvas (240 x 120, the title 320 x 180) that is scaled up, so the pixels stay crisp.
## Scenes: "ship" (exiled, at sea by night), "wreck" (the storm, the beach, the drowned), "fort" (the burned
## fort above the beach), "worlds" (PoE2 on one side, Ctrl+B, the armory here), "road" (the Borderlands to
## the Frost King, the camp growing into a fortress), "title" (your stronghold by night, at its stage).
## Waves, stars, rain, smoke and fire move a little; it redraws ten times a second only while it is on screen.

const FPS := 10.0

const NIGHT_TOP := Color8(18, 20, 44)
const NIGHT_LOW := Color8(52, 40, 78)
const STORM_TOP := Color8(30, 30, 40)
const STORM_LOW := Color8(64, 62, 78)
const DUSK_TOP := Color8(56, 38, 82)
const DUSK_LOW := Color8(190, 108, 84)
const SEA_NIGHT := Color8(40, 62, 120)
const SEA_DUSK := Color8(60, 88, 150)
const SAND := Color8(128, 104, 80)
const HILL := Color8(54, 46, 50)
const HILL_TOP := Color8(70, 60, 62)
const ROCK := Color8(84, 82, 92)
const HULL := Color8(96, 62, 46)
const HULL_DARK := Color8(66, 42, 34)
const SAIL := Color8(214, 200, 176)
const DROWNED := Color8(126, 178, 160)
const ICE := Color8(170, 210, 245)
const CHARRED := Color(0.5, 0.46, 0.48)
const FIRE := Color8(255, 140, 60)

## Which scene to paint.
@export var scene := "ship"
## true: fill the whole control (cropping the edges), as a backdrop. false: fit inside it.
@export var cover := false
## For the title: the keep's stage (1 to 4), whether the tavern and barracks are still ruins, and who sits by
## the fire (their backgrounds, for their faces).
var stage := 1
var ruins := false
var people: Array = []
## The hotkey shown on the keycap in "worlds".
var hotkey := "Ctrl+B"

var _t := 0.0
var _since := 0.0
var _scale := 1.0
var _origin := Vector2.ZERO
var _w := 240
var _h := 120


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true


func _process(delta: float) -> void:
	_t += delta
	_since += delta
	if _since >= 1.0 / FPS and is_visible_in_tree():
		_since = 0.0
		queue_redraw()


## The canvas size of a scene in its own pixels.
static func canvas(scene_id: String) -> Vector2i:
	return Vector2i(320, 180) if scene_id == "title" else Vector2i(240, 120)


func _draw() -> void:
	var c := canvas(scene)
	_w = c.x
	_h = c.y
	var fit := Vector2(size.x / _w, size.y / _h)
	if cover:
		_scale = maxf(fit.x, fit.y)
	else:
		_scale = minf(fit.x, fit.y)
		if _scale >= 1.0:
			_scale = floorf(_scale)
	_origin = ((size - Vector2(_w, _h) * _scale) / 2.0).floor()
	draw_set_transform(_origin, 0.0, Vector2(_scale, _scale))
	match scene:
		"ship":
			_ship_scene()
		"wreck":
			_wreck_scene()
		"fort":
			_fort_scene()
		"worlds":
			_worlds_scene()
		"road":
			_road_scene()
		_:
			_title_scene()
	draw_set_transform(Vector2.ZERO)


# --- Scenes ---------------------------------------------------------------------

func _ship_scene() -> void:
	_sky(NIGHT_TOP, NIGHT_LOW, 82)
	_stars(40, 70)
	_moon(Vector2(196, 24), 11.0)
	_sea(80, SEA_NIGHT)
	var bob := roundf(sin(_t * 1.2) * 1.0)
	_ship(Vector2(70, 58 + bob), false)
	# A lantern at the stern, and light from the hold where the prisoners sit.
	_glow(Vector2(74, 62 + bob), 5.0, Tiles.GOLD)
	_rect(104, 72 + bob, 3, 2, Color(Tiles.GOLD, 0.8))
	_rect(112, 72 + bob, 3, 2, Color(Tiles.GOLD, 0.5))
	_rect(120, 72 + bob, 3, 2, Color(Tiles.GOLD, 0.65))


func _wreck_scene() -> void:
	_sky(STORM_TOP, STORM_LOW, 80)
	_sea(76, SEA_NIGHT, 140)
	# The beach on the right, rising out of the water, with a few pebbles.
	draw_colored_polygon(PackedVector2Array([Vector2(116, _h), Vector2(126, 88), Vector2(150, 82), Vector2(_w, 80),
		Vector2(_w, _h)]), SAND.darkened(0.2))
	_rect(128, 86, 112, 2, SAND)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 24:
		_rect(rng.randi_range(132, _w - 2), rng.randi_range(92, _h - 2), 2, 1, SAND.lightened(0.15))
	# The broken ship on the rocks.
	_rock(Vector2(30, 92), 16.0)
	_rock(Vector2(62, 96), 12.0)
	_ship(Vector2(22, 66), true)
	_rock(Vector2(46, 100), 14.0)
	# The drowned wading out of the sea, and the two of you on the sand.
	var sway := roundf(sin(_t * 2.0))
	_tile(Vector2i(27, 6), Vector2(94, 78 + sway), DROWNED)
	_tile(Vector2i(27, 6), Vector2(110, 82 - sway), DROWNED.darkened(0.15))
	_tile(Tiles.portrait_cell("castaway"), Vector2(168, 74), Tiles.portrait_tint("castaway"))
	_tile(Vector2i(25, 0), Vector2(186, 72), Tiles.TEXT)
	_rain()


func _fort_scene() -> void:
	_sky(DUSK_TOP, DUSK_LOW, 74)
	_stars(14, 30)
	_sea(94, SEA_DUSK, 90)
	# The wreck far below, and the hill with the fort on top.
	_ship(Vector2(6, 86), true, 0.45)
	draw_colored_polygon(PackedVector2Array([Vector2(44, _h), Vector2(70, 72), Vector2(96, 64), Vector2(_w, 62),
		Vector2(_w, _h)]), HILL)
	draw_colored_polygon(PackedVector2Array([Vector2(70, 72), Vector2(96, 64), Vector2(_w, 62), Vector2(_w, 66),
		Vector2(98, 68)]), HILL_TOP)
	for x in range(92, 236, 14):
		_tile(StrongholdMap.FENCE, Vector2(x, 50), Color(1, 1, 1, 0.5))
	# The fallen barracks and the burned tavern, still smoking; the tent between them.
	_ruin(StrongholdRules.icon("barracks"), Vector2(100, 64))
	_ruin(StrongholdRules.icon("tavern"), Vector2(200, 62))
	_tile(Tiles.TENT, Vector2(146, 60))
	# The cold fire, and the two of you beside it.
	_cold_fire(Vector2(156, 86))
	_tile(Tiles.portrait_cell("castaway"), Vector2(136, 78), Tiles.portrait_tint("castaway"))
	_tile(Vector2i(25, 0), Vector2(170, 78), Tiles.TEXT)


func _worlds_scene() -> void:
	_rect(0, 0, _w, _h, Color8(34, 24, 34))
	# Left: PoE2 on a screen, an item glowing on the ground.
	_frame(Rect2(10, 10, 92, 66), Color8(22, 18, 24), Tiles.TEXT_DIM)
	_rect(13, 13, 86, 60, Color8(40, 28, 30))
	_tile(Vector2i(4, 2), Vector2(18, 18), Color(0.5, 0.4, 0.35, 0.8))
	_tile(Vector2i(3, 1), Vector2(74, 16), Color(0.5, 0.4, 0.35, 0.8))
	_tile(Vector2i(24, 2), Vector2(24, 48), Color8(200, 120, 110))
	_glow(Vector2(64, 56), 9.0 + sin(_t * 3.0), Tiles.RARITY_COLORS.Rare)
	_tile(Tiles.SWORD, Vector2(56, 48), Tiles.RARITY_COLORS.Rare)
	_text(Vector2(12, 90), "PoE2", Tiles.TEXT_DIM, 8)
	# The key, pressed now and then.
	var pressed := fmod(_t, 2.0) < 0.3
	_keycap(Rect2(30, 96 + (1 if pressed else 0), 56, 15), hotkey, pressed)
	# The item travelling home, step by step, to an arrow head.
	for i in 6:
		var on := int(_t * 6.0) % 7 == i
		_rect(112 + i * 10, 42, 4, 4, Tiles.GOLD if on else Color(Tiles.GOLD, 0.3))
	draw_colored_polygon(PackedVector2Array([Vector2(170, 38), Vector2(178, 44), Vector2(170, 50)]), Color(Tiles.GOLD, 0.8))
	# Right: the armory here, and the castaway holding the new sword.
	_frame(Rect2(182, 10, 50, 66), Color8(46, 30, 42), Tiles.GOLD.darkened(0.3))
	_tile(StrongholdRules.ARMORY.icon, Vector2(188, 20))
	_tile(Tiles.portrait_cell("castaway"), Vector2(204, 48), Tiles.portrait_tint("castaway"))
	_tile(Tiles.SWORD, Vector2(214, 44), Tiles.RARITY_COLORS.Rare, 0.75)
	_text(Vector2(186, 90), "Here", Tiles.GOLD, 8)


func _road_scene() -> void:
	_sky(NIGHT_TOP, Color8(60, 52, 84), 66)
	_stars(24, 40)
	# The mountains far away on the right, the Frost King on the highest peak.
	draw_colored_polygon(PackedVector2Array([Vector2(146, 70), Vector2(184, 28), Vector2(222, 70)]), Color8(70, 76, 104))
	draw_colored_polygon(PackedVector2Array([Vector2(174, 40), Vector2(184, 28), Vector2(194, 40)]), ICE)
	draw_colored_polygon(PackedVector2Array([Vector2(196, 70), Vector2(226, 40), Vector2(_w, 54), Vector2(_w, 70)]),
		Color8(60, 64, 92))
	_glow(Vector2(184, 20), 9.0, ICE)
	_tile(Vector2i(27, 3), Vector2(176, 10), ICE)
	_tile(Vector2i(44, 2), Vector2(180, 3), ICE, 0.5)
	_rect(0, 70, _w, _h - 70, HILL)
	_rect(0, 70, _w, 2, HILL_TOP)
	# The road from your camp past a farm, a village and a castle.
	for x in range(30, 172, 8):
		_rect(x, 88 + roundi(sin(x * 0.05) * 3.0), 4, 2, Color8(120, 82, 70))
	_tile(Tiles.TENT, Vector2(12, 78))
	_tile(Vector2i(1, 20), Vector2(54, 70))
	_tile(Vector2i(0, 19), Vector2(92, 74))
	_tile(Tiles.CASTLE, Vector2(130, 66))
	_tile(Tiles.BANNER, Vector2(144, 58), Color.WHITE, 0.6)
	_tile(Tiles.DANGER, Vector2(132, 56), Tiles.WARN, 0.5)
	# The keep's four stages along the bottom: your camp grows into a fortress.
	var cells := [Tiles.TENT, Tiles.HOUSE_STONE, Tiles.KEEP, Tiles.CASTLE]
	for i in 4:
		var x := 16.0 + i * 26.0
		_tile(cells[i], Vector2(x, 100), Color(1, 1, 1, 0.6 + i * 0.13))
		if i < 3:
			draw_colored_polygon(PackedVector2Array([Vector2(x + 18, 105), Vector2(x + 22, 108), Vector2(x + 18, 111)]),
				Tiles.GOLD)


func _title_scene() -> void:
	_sky(NIGHT_TOP, NIGHT_LOW, 120)
	_stars(70, 100)
	_moon(Vector2(276, 34), 12.0)
	_sea(146, SEA_NIGHT)
	# The wreck off the point, where it all began.
	_rock(Vector2(306, 158), 9.0)
	_ship(Vector2(274, 136), true, 0.5)
	# The hill, the walls along its top, and the stronghold as it stands now.
	draw_colored_polygon(PackedVector2Array([Vector2(100, _h), Vector2(130, 120), Vector2(168, 104), Vector2(262, 102),
		Vector2(284, 114), Vector2(294, 146), Vector2(290, _h)]), HILL)
	draw_colored_polygon(PackedVector2Array([Vector2(130, 120), Vector2(168, 104), Vector2(262, 102), Vector2(270, 106),
		Vector2(168, 108)]), HILL_TOP)
	var wall: Vector2i = StrongholdMap.FENCE if stage < 2 else Vector2i(19, 2)
	for x in range(150, 276, 14):
		_tile(wall, Vector2(x, 90), Color(1, 1, 1, 0.55))
	if ruins:
		_ruin(StrongholdRules.icon("barracks"), Vector2(166, 104))
		_ruin(StrongholdRules.icon("tavern"), Vector2(248, 100))
	else:
		_tile(StrongholdRules.icon("barracks"), Vector2(166, 104), Color(1, 1, 1, 0.85))
		_tile(StrongholdRules.icon("tavern"), Vector2(248, 100), Color(1, 1, 1, 0.85))
	_tile(StrongholdRules.icon("keep", stage), Vector2(198, 84), Color.WHITE, 1.5)
	# The fire burns: someone is home. Your company sits around it.
	var fire := Vector2(214, 134)
	_glow(fire + Vector2(0, -2), 12.0 + sin(_t * 5.0), FIRE)
	_tile(Tiles.CAMPFIRE, fire - Vector2(8, 12))
	var spots := [Vector2(-26, -14), Vector2(12, -14), Vector2(-40, -10), Vector2(26, -10)]
	for i in mini(people.size(), spots.size()):
		var bg: String = people[i]
		_tile(Tiles.portrait_cell(bg), fire + spots[i], Tiles.portrait_tint(bg))


# --- Pieces ---------------------------------------------------------------------

## Sky in pixel bands from top to bottom color, down to y.
func _sky(top: Color, low: Color, to_y: int) -> void:
	_rect(0, 0, _w, _h, low)
	var bands := 8
	for i in bands:
		var y0 := floori(float(to_y) * i / bands)
		var y1 := floori(float(to_y) * (i + 1) / bands)
		_rect(0, y0, _w, y1 - y0, top.lerp(low, float(i) / (bands - 1)))


## Stars that twinkle slowly, always in the same places.
func _stars(count: int, below: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var p := Vector2(rng.randi_range(0, _w - 1), rng.randi_range(0, below))
		var phase := rng.randf() * TAU
		var a := 0.35 + 0.45 * (0.5 + 0.5 * sin(_t * 0.8 + phase))
		_rect(p.x, p.y, 1, 1, Color(1, 1, 0.9, a))


func _moon(center: Vector2, r: float) -> void:
	draw_circle(center, r + 4.0, Color(1, 1, 0.85, 0.06))
	draw_circle(center, r, Color8(236, 230, 200))
	draw_circle(center + Vector2(3, -2), r * 0.3, Color8(214, 206, 178))
	draw_circle(center + Vector2(-4, 4), r * 0.18, Color8(220, 212, 186))


## The sea from y down to the bottom, width wide: deep water with short wave lines drifting both ways.
func _sea(y: int, color: Color, width: int = -1) -> void:
	var w := _w if width < 0 else width
	_rect(0, y, w, _h - y, color.darkened(0.3))
	_rect(0, y, w, 2, color.lightened(0.15))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var row := y + 4
	while row < _h:
		var depth := float(row - y) / maxf(1.0, float(_h - y))
		var way := 1.0 if (row / 4) % 2 == 0 else -1.0
		for i in int(w / 18) + 2:
			var x := fposmod(rng.randf() * (w + 24) + _t * (3.0 + 3.0 * depth) * way, float(w + 24)) - 12.0
			var length := rng.randi_range(4, 9)
			_rect(floorf(x), row, minf(length, w - floorf(x)) if x < w else 0.0, 1, Color(color.lightened(0.35), 0.55 - depth * 0.3))
		row += 4


## A ship: the hull, masts and sails. broken: tilted, one mast snapped, a torn sail.
func _ship(at: Vector2, broken: bool, size_factor: float = 1.0) -> void:
	var k := size_factor
	var tilt := 0.18 if broken else 0.0
	var hull := PackedVector2Array()
	for p in [Vector2(0, 10), Vector2(80, 10), Vector2(70, 24), Vector2(8, 24)]:
		hull.append(at + (p * k).rotated(tilt))
	draw_colored_polygon(hull, HULL)
	var stripe := PackedVector2Array()
	for p in [Vector2(2, 10), Vector2(78, 10), Vector2(76, 14), Vector2(4, 14)]:
		stripe.append(at + (p * k).rotated(tilt))
	draw_colored_polygon(stripe, HULL_DARK)
	var masts := [[Vector2(28, 10), Vector2(28, -26)], [Vector2(54, 10), Vector2(54, -20)]]
	for i in masts.size():
		var top: Vector2 = masts[i][1]
		if broken and i == 1:
			top = Vector2(54, -2)
		draw_line(at + (masts[i][0] * k).rotated(tilt), at + (top * k).rotated(tilt), HULL_DARK, maxf(1.0, 2.0 * k))
		if not broken:
			var sail := PackedVector2Array()
			for p in [Vector2(top.x - 12, top.y + 4), Vector2(top.x + 12, top.y + 4), Vector2(top.x + 10, top.y + 26),
					Vector2(top.x - 10, top.y + 26)]:
				sail.append(at + p * k)
			draw_colored_polygon(sail, SAIL)
		elif i == 0:
			var rag := PackedVector2Array()
			for p in [Vector2(18, -20), Vector2(36, -18), Vector2(30, -4), Vector2(22, -8)]:
				rag.append(at + (p * k).rotated(tilt))
			draw_colored_polygon(rag, SAIL.darkened(0.35))


## A grey rock, lit from above.
func _rock(center: Vector2, r: float) -> void:
	var pts := PackedVector2Array([center + Vector2(-r, r * 0.4), center + Vector2(-r * 0.6, -r * 0.5),
		center + Vector2(r * 0.2, -r * 0.7), center + Vector2(r, -r * 0.1), center + Vector2(r * 0.9, r * 0.4)])
	draw_colored_polygon(pts, ROCK)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-r * 0.6, -r * 0.5), center + Vector2(r * 0.2, -r * 0.7),
		center + Vector2(r * 0.5, -r * 0.45), center + Vector2(-r * 0.3, -r * 0.3)]), ROCK.lightened(0.25))


## A burned building: charred, with stones at its foot and smoke rising.
func _ruin(cell: Vector2i, at: Vector2) -> void:
	_tile(cell, at, CHARRED)
	_rect(at.x + 2, at.y + 13, 5, 3, ROCK)
	_rect(at.x + 9, at.y + 14, 6, 2, ROCK.lightened(0.15))
	_smoke(at + Vector2(9, 2))


## Three puffs of smoke rising and fading, over and over.
func _smoke(base: Vector2) -> void:
	for i in 3:
		var phase := fposmod(_t * 0.25 + i / 3.0, 1.0)
		var p := base + Vector2(sin(phase * 5.0 + i) * 3.0, -phase * 26.0)
		draw_circle(p, 1.5 + phase * 3.5, Color(0.62, 0.6, 0.64, (1.0 - phase) * 0.35))


## A fire that went out: crossed logs on grey ash.
func _cold_fire(center: Vector2) -> void:
	draw_circle(center + Vector2(0, 2), 6.0, Color8(90, 88, 94))
	draw_line(center + Vector2(-6, 3), center + Vector2(5, -2), HULL_DARK, 2.0)
	draw_line(center + Vector2(-5, -2), center + Vector2(6, 3), HULL, 2.0)


## Rain falling at a slant, faint.
func _rain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 70:
		var x := fposmod(rng.randf() * _w + _t * 30.0, float(_w))
		var y := fposmod(rng.randf() * _h + _t * 90.0, float(_h))
		draw_line(Vector2(x, y), Vector2(x - 3, y + 7), Color(0.75, 0.8, 0.95, 0.25), 1.0)


func _glow(center: Vector2, r: float, color: Color) -> void:
	for i in 3:
		draw_circle(center, r * (1.0 - i * 0.28), Color(color, 0.1 + i * 0.07))


func _frame(rect: Rect2, fill: Color, border: Color) -> void:
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 1.0)


func _keycap(rect: Rect2, text: String, pressed: bool) -> void:
	draw_rect(Rect2(rect.position + Vector2(0, 2), rect.size), Color8(20, 16, 22))
	draw_rect(rect, Tiles.GOLD if pressed else Tiles.TEXT)
	_text(rect.position + Vector2(5, 11), text, Tiles.PANEL, 9)


## Words in the picture, drawn at screen size so they stay sharp. at and font_px are in canvas pixels.
func _text(at: Vector2, text: String, color: Color, font_px: int) -> void:
	draw_set_transform(Vector2.ZERO)
	draw_string(get_theme_default_font(), _origin + at * _scale, text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(font_px * _scale), color)
	draw_set_transform(_origin, 0.0, Vector2(_scale, _scale))


func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	if w > 0.0 and h > 0.0:
		draw_rect(Rect2(x, y, w, h), color)


func _tile(cell: Vector2i, at: Vector2, tint: Color = Color.WHITE, scale_factor: float = 1.0) -> void:
	draw_texture_rect_region(Tiles.SHEET, Rect2(at, Vector2(16, 16) * scale_factor), Tiles.region(cell), tint)
