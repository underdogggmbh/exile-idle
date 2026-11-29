class_name Portrait
extends Control
## A fighter's face with corner badges, like Battle Brothers: the level in a disc at the bottom left and,
## at the top right, the one thing that matters now:
##   crown = a perk to pick, hourglass = away (the face dims), broken heart = wounded, bed = healing in the infirmary.
## Ready has no badge: a calm face means ready. Make one with UiKit.portrait().

var fighter := {}
## Recruits in the tavern have no state yet: only the face and the level.
var recruit := false


func setup(f: Dictionary, pixels: int, is_recruit: bool = false, status: String = "") -> Portrait:
	fighter = f
	recruit = is_recruit
	custom_minimum_size = Vector2(pixels, pixels)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var bg: Dictionary = CompanyRules.BACKGROUNDS.get(f.get("background", ""), {})
	tooltip_text = "%s, level %d %s" % [f.get("name", ""), int(f.get("level", 1)), str(bg.get("name", "")).to_lower()]
	if status != "":
		tooltip_text += "\n" + status
	return self


## Which corner badge to show: "perk", "away", "wounded", "bed" or "".
func badge() -> String:
	if recruit or fighter.is_empty():
		return ""
	if fighter.get("status", "") == "run":
		return "away"
	if Progression.is_wounded(fighter):
		return "bed" if UiKit.hold().in_bed(fighter) else "wounded"
	if not fighter.get("perk_choices", []).is_empty():
		return "perk"
	return ""


func _draw() -> void:
	if fighter.is_empty():
		return
	var s := minf(size.x, size.y)
	var face := Rect2((size - Vector2(s, s)) / 2.0, Vector2(s, s))
	var state := badge()
	draw_rect(face, Color(0, 0, 0, 0.22))
	var bg: String = fighter.get("background", "captive")
	var tint := Tiles.portrait_tint(bg)
	if state == "away":
		tint.a = 0.35
	Glyph.draw_tile(self, Tiles.portrait_cell(bg), face.grow(-s * 0.08), tint)
	# Level disc, bottom left.
	var font := get_theme_default_font()
	var fs := maxi(UiKit.SMALL, int(s * 0.28))
	var level := str(int(fighter.get("level", 1)))
	var disc_r := maxf(fs * 0.62, s * 0.17)
	var disc_c := face.position + Vector2(disc_r, s - disc_r)
	draw_circle(disc_c, disc_r, Tiles.PANEL)
	draw_arc(disc_c, disc_r, 0.0, TAU, 24, Tiles.TEXT_DIM, 1.5)
	var w := font.get_string_size(level, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, disc_c + Vector2(-w / 2.0, fs * 0.36), level, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Tiles.TEXT)
	# State badge, top right.
	var cells := {"perk": Tiles.LEVEL_UP, "away": Tiles.TIME, "wounded": Tiles.WOUNDED, "bed": Tiles.BED}
	if cells.has(state):
		var b := s * 0.42
		var rect := Rect2(face.position + Vector2(s - b, 0), Vector2(b, b))
		draw_circle(rect.get_center(), b * 0.6, Tiles.PANEL)
		Glyph.draw_tile(self, cells[state], rect, Tiles.GOLD if state == "away" else Color.WHITE)
