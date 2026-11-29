class_name Glyph
extends Control
## Small shapes drawn in code, for meanings the tile sheet has no single cell for: the walls' verdict shield,
## gems by attribute color, the lightning bolt, pips, rings, fill bars, the guide's brackets and ghost slots,
## an item's mods as dots and the market's price gauge.
## The static draw_* functions also work inside any _draw() (the maps use them), so a shape looks the same
## on a map and in a panel. See docs/SHOW_DONT_TELL.md for what each shape means.
##
## Use the UiKit helpers (UiKit.shield, UiKit.gem, UiKit.pips, UiKit.bar, UiKit.ghost) rather than new().

## Gem colors by attribute, like PoE2: red Str, green Dex, blue Int. Uncut skill gems are pale, spirit gold.
const GEM_COLORS := {
	"str": Color8(220, 80, 70), "dex": Color8(90, 190, 90), "int": Color8(90, 130, 235),
	"uncut": Color8(220, 220, 230), "spirit": Color8(240, 200, 90),
}
const DARK := Color8(30, 20, 28)

var kind := ""
var params := {}


static func make(glyph_kind: String, min_size: Vector2, glyph_params: Dictionary = {}) -> Glyph:
	var g := Glyph.new()
	g.kind = glyph_kind
	g.params = glyph_params
	g.custom_minimum_size = min_size
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## Changes the shape's numbers (a filling bar, a ring) and redraws once.
func set_param(key: String, value: Variant) -> void:
	if params.get(key) == value:
		return
	params[key] = value
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	match kind:
		"shield":
			draw_shield(self, _square(rect), params.get("state", "whole"))
		"bolt":
			draw_bolt(self, _square(rect), params.get("color", Tiles.DAMAGE_COLORS.lightning))
		"loop":
			draw_loop(self, _square(rect), params.get("color", Tiles.GOLD))
		"gem":
			draw_gem(self, _square(rect), params.get("color", "int"), int(params.get("level", 0)), params.get("small", false),
				params.get("broken", false))
		"pips":
			draw_pips(self, rect, int(params.get("filled", 0)), int(params.get("total", 1)), params.get("color", Tiles.GOLD),
				int(params.get("half", -1)), float(params.get("pip", 10.0)))
		"bar":
			draw_bar(self, rect, float(params.get("fill", 0.0)), params.get("color", Tiles.GOLD), params.get("back", Color(0, 0, 0, 0.3)),
				params.get("tick", false))
		"ring":
			var r := minf(rect.size.x, rect.size.y) / 2.0 - 3.0
			draw_ring(self, rect.get_center(), r, float(params.get("fill", 0.0)), params.get("color", Tiles.GOLD), 4.0)
		"ghost":
			draw_dashed_rect(self, rect.grow(-1), params.get("color", Tiles.GOLD), 6.0, 2.0)
		"brackets":
			draw_brackets(self, rect.grow(-2), params.get("color", Tiles.GOLD), 10.0, 3.0)
		"mods":
			draw_mods(self, rect, int(params.get("normal", 0)), int(params.get("forge", 0)), int(params.get("room", 0)),
				int(params.get("add", 0)), str(params.get("change", "")), params.get("color", Tiles.TEXT), float(params.get("pip", 9.0)))
		"socket":
			draw_socket(self, _square(rect), params.get("color", Tiles.GOLD))
		"gauge":
			draw_gauge(self, rect, float(params.get("value", 0.5)), float(params.get("low", 0.25)), float(params.get("high", 0.75)))


static func _square(rect: Rect2) -> Rect2:
	var side := minf(rect.size.x, rect.size.y)
	return Rect2(rect.position + (rect.size - Vector2(side, side)) / 2.0, Vector2(side, side))


## One tile of the sheet into a rect, tinted.
static func draw_tile(ci: CanvasItem, cell: Vector2i, rect: Rect2, tint: Color = Color.WHITE) -> void:
	ci.draw_texture_rect_region(Tiles.SHEET, rect, Tiles.region(cell), tint)


## The walls against raiders. state: "whole" (they hold, green), "cracked" (close, orange), "split" (they may fall, red).
## Never color alone: the crack and the split carry the meaning too.
static func draw_shield(ci: CanvasItem, rect: Rect2, state: String) -> void:
	var s := rect.size.x
	match state:
		"whole":
			draw_tile(ci, Tiles.SHIELD, rect, Tiles.GOOD)
		"cracked":
			draw_tile(ci, Tiles.SHIELD, rect, Tiles.WARN)
			var p := rect.position
			ci.draw_polyline(PackedVector2Array([p + Vector2(s * 0.52, s * 0.1), p + Vector2(s * 0.42, s * 0.38),
				p + Vector2(s * 0.58, s * 0.55), p + Vector2(s * 0.46, s * 0.88)]), DARK, maxf(2.0, s * 0.07))
		_:
			# Two halves pulled apart: broken.
			var half := Tiles.region(Tiles.SHIELD)
			half.size.x /= 2.0
			var left := Rect2(rect.position + Vector2(-s * 0.08, s * 0.06), Vector2(s / 2.0, s))
			ci.draw_texture_rect_region(Tiles.SHEET, left, half, Tiles.BAD)
			half.position.x += half.size.x
			var right := Rect2(rect.position + Vector2(s * 0.58, -s * 0.04), Vector2(s / 2.0, s))
			ci.draw_texture_rect_region(Tiles.SHEET, right, half, Tiles.BAD)


## Lightning: the sheet's spark is too busy at 16 px, so a plain bolt.
static func draw_bolt(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	var p := rect.position
	var s := rect.size.x
	var pts := PackedVector2Array([p + Vector2(0.62, 0.05) * s, p + Vector2(0.22, 0.56) * s, p + Vector2(0.46, 0.56) * s,
		p + Vector2(0.34, 0.95) * s, p + Vector2(0.80, 0.40) * s, p + Vector2(0.55, 0.40) * s])
	ci.draw_colored_polygon(pts, color)


## A gem: a faceted hexagon in its attribute color, its level in a corner. small = a support gem.
## broken = a skill that does not work right now (dark, with the no-entry sign).
static func draw_gem(ci: CanvasItem, rect: Rect2, color_key: String, level: int = 0, small: bool = false, broken: bool = false) -> void:
	var base: Color = GEM_COLORS.get(color_key, GEM_COLORS.int)
	if broken:
		base = base.darkened(0.55)
	var c := rect.get_center()
	var r := rect.size.x * (0.32 if small else 0.44)
	var pts := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(-90.0 + 60.0 * i)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, base)
	ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[1], c]), base.lightened(0.35))
	ci.draw_colored_polygon(PackedVector2Array([pts[5], pts[0], c]), base.lightened(0.15))
	ci.draw_colored_polygon(PackedVector2Array([pts[3], pts[4], c]), base.darkened(0.35))
	pts.append(pts[0])
	ci.draw_polyline(pts, base.darkened(0.5), maxf(1.0, rect.size.x * 0.04))
	if broken:
		draw_tile(ci, Tiles.NO_FIT, Rect2(rect.position + rect.size * 0.45, rect.size * 0.55))
	elif level > 0:
		var font := ThemeDB.fallback_font
		var fs := maxi(UiKit.SMALL, int(rect.size.x * 0.36))
		var text := str(level)
		var at := rect.position + Vector2(rect.size.x * 0.62, rect.size.y * 0.98)
		ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, DARK)
		ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Tiles.TEXT)


## Pips: filled squares for what is done or reached, hollow for what is left, half filled for in progress.
static func draw_pips(ci: CanvasItem, rect: Rect2, filled: int, total: int, color: Color, half: int = -1, pip: float = 10.0) -> void:
	var gap := maxf(3.0, pip * 0.35)
	var y := rect.position.y + (rect.size.y - pip) / 2.0
	var x := rect.position.x
	for i in total:
		var box := Rect2(x, y, pip, pip)
		if i < filled:
			ci.draw_rect(box, color)
		else:
			# Hollow: a thin, dimmer outline, so small pips still read as open.
			var line := clampf(pip * 0.15, 1.0, 2.0)
			ci.draw_rect(box.grow(-line / 2.0), Color(color, color.a * 0.6), false, line)
			if i == half:
				ci.draw_rect(Rect2(box.position + Vector2(0, pip / 2.0), Vector2(pip, pip / 2.0)), color)
		x += pip + gap


## How wide pips are, for laying them out.
static func pips_width(total: int, pip: float = 10.0) -> float:
	return total * pip + maxi(total - 1, 0) * maxf(3.0, pip * 0.35)


## A thin bar: how full, or how far along. tick marks the cap (a full store).
static func draw_bar(ci: CanvasItem, rect: Rect2, fill: float, color: Color, back: Color = Color(0, 0, 0, 0.3), tick: bool = false) -> void:
	ci.draw_rect(rect, back)
	ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(fill, 0.0, 1.0), rect.size.y)), color)
	if tick:
		ci.draw_rect(Rect2(Vector2(rect.end.x - 2.0, rect.position.y - 3.0), Vector2(2.0, rect.size.y + 6.0)), color)


## Time on a map: a ring that fills clockwise from twelve o'clock.
static func draw_ring(ci: CanvasItem, center: Vector2, radius: float, fill: float, color: Color, width: float = 4.0) -> void:
	ci.draw_arc(center, radius, 0.0, TAU, 32, Color(0, 0, 0, 0.45), width + 2.0)
	if fill > 0.0:
		ci.draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * clampf(fill, 0.0, 1.0), 32, color, width)


## A circle that runs back into itself with an arrowhead: a warband that keeps going.
static func draw_loop(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.34
	var width := maxf(2.0, r * 0.32)
	var start := deg_to_rad(10.0)
	var end_angle := start + TAU * 0.8
	ci.draw_arc(c, r, start, end_angle, 24, color, width)
	var tip := c + Vector2(cos(end_angle), sin(end_angle)) * r
	var along := Vector2(-sin(end_angle), cos(end_angle))
	var out := Vector2(cos(end_angle), sin(end_angle))
	var head := r * 0.62
	ci.draw_colored_polygon(PackedVector2Array([tip + along * head * 0.9, tip + out * head * 0.7 - along * head * 0.3,
		tip - out * head * 0.7 - along * head * 0.3]), color)


## Corner brackets around a rect: the guide's "do this next".
static func draw_brackets(ci: CanvasItem, rect: Rect2, color: Color, arm: float = 10.0, width: float = 3.0) -> void:
	for corner in [[rect.position, 1, 1], [Vector2(rect.end.x, rect.position.y), -1, 1],
			[Vector2(rect.position.x, rect.end.y), 1, -1], [rect.end, -1, -1]]:
		var p: Vector2 = corner[0]
		ci.draw_line(p, p + Vector2(arm * corner[1], 0), color, width)
		ci.draw_line(p, p + Vector2(0, arm * corner[2]), color, width)


## An item's mods as dots: filled in the rarity color, gold for the forge's, open rings for room left. An orb's
## effect shows on top: `add` open rings in bright gold (what it adds), or a ring around the mods it changes
## (change: "remove" and "corrupt" ring every mod in orange, "reroll" rings the forge's in gold).
static func draw_mods(ci: CanvasItem, rect: Rect2, normal: int, forge: int, room: int, add: int, change: String, color: Color,
		pip: float = 9.0) -> void:
	var gap := mods_gap(pip)
	var r := pip / 2.0
	var x := rect.position.x + r + 2.0
	var y := rect.position.y + rect.size.y / 2.0
	for i in maxi(room, normal + forge):
		var c := Vector2(x, y)
		var is_mod := i < normal + forge
		if i < normal:
			ci.draw_circle(c, r, color)
		elif is_mod:
			ci.draw_circle(c, r, Tiles.GOLD)
		else:
			var adding := i < normal + forge + add
			ci.draw_arc(c, r - 0.75, 0.0, TAU, 20, Tiles.GOLD.lightened(0.35) if adding else Color(Tiles.TEXT_DIM, 0.7),
				2.0 if adding else 1.25)
		var ringed := is_mod and (change in ["remove", "corrupt"] or (change == "reroll" and i >= normal))
		if ringed:
			ci.draw_arc(c, r + 2.0, 0.0, TAU, 20, Tiles.GOLD.lightened(0.35) if change == "reroll" else Tiles.WARN, 1.5)
		x += pip + gap


static func mods_gap(pip: float) -> float:
	return maxf(3.0, pip * 0.45)


static func mods_width(count: int, pip: float = 9.0) -> float:
	return count * pip + maxi(count - 1, 0) * mods_gap(pip) + 4.0


## An open gem socket: a gold ring with a dark middle.
static func draw_socket(ci: CanvasItem, rect: Rect2, color: Color) -> void:
	var r := rect.size.x * 0.36
	ci.draw_circle(rect.get_center(), r, Color(0, 0, 0, 0.35))
	ci.draw_arc(rect.get_center(), r, 0.0, TAU, 24, color, maxf(2.0, rect.size.x * 0.07))


## A price gauge: a bar with a cheap zone (green, left), a fair middle and a dear zone (orange, right), and a
## marker where the price is now. value, low and high are 0..1 along the bar.
static func draw_gauge(ci: CanvasItem, rect: Rect2, value: float, low: float, high: float) -> void:
	var h := 4.0
	var y := rect.end.y - h - 1.0
	var w := rect.size.x
	var x0 := rect.position.x
	ci.draw_rect(Rect2(x0, y, w * low, h), Color(Tiles.GOOD, 0.85))
	ci.draw_rect(Rect2(x0 + w * low, y, w * (high - low), h), Color(Tiles.TEXT_DIM, 0.45))
	ci.draw_rect(Rect2(x0 + w * high, y, w * (1.0 - high), h), Color(Tiles.WARN, 0.85))
	var mx := x0 + clampf(value, 0.0, 1.0) * w
	ci.draw_colored_polygon(PackedVector2Array([Vector2(mx - 5.0, y - 8.0), Vector2(mx + 5.0, y - 8.0), Vector2(mx, y - 1.0)]),
		Tiles.TEXT)


## A dashed outline: where something will appear (an empty slot).
static func draw_dashed_rect(ci: CanvasItem, rect: Rect2, color: Color, dash: float = 6.0, width: float = 2.0) -> void:
	for edge in [[rect.position, Vector2(rect.end.x, rect.position.y)], [Vector2(rect.position.x, rect.end.y), rect.end],
			[rect.position, Vector2(rect.position.x, rect.end.y)], [Vector2(rect.end.x, rect.position.y), rect.end]]:
		ci.draw_dashed_line(edge[0], edge[1], color, width, dash)
