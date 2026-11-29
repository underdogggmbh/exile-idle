class_name Pill
extends Button
## A small rounded button with an icon and a few characters: the status strip's shape.
## fill >= 0 draws a thin bar along the bottom (something on its way). outlined = bad.
## Make them with UiKit.pill().

var fill := -1.0
var fill_color := Tiles.GOLD
## When set, the walls' verdict shield ("whole", "cracked", "split") is drawn where the icon goes.
var shield := ""


func set_fill(value: float) -> void:
	if is_equal_approx(value, fill):
		return
	fill = value
	queue_redraw()


func set_shield(state: String) -> void:
	if state == shield:
		return
	shield = state
	# The icon slot keeps its place; the shield is drawn over it.
	add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0))
	add_theme_color_override("icon_hover_color", Color(1, 1, 1, 0))
	queue_redraw()


func _draw() -> void:
	if shield != "":
		var style := get_theme_stylebox("normal")
		var left := style.content_margin_left if style != null else 8.0
		Glyph.draw_shield(self, Rect2(Vector2(left, (size.y - 18.0) / 2.0 - (2.0 if fill >= 0.0 else 0.0)), Vector2(18, 18)), shield)
	if fill < 0.0:
		return
	var bar := Rect2(Vector2(8.0, size.y - 5.0), Vector2(size.x - 16.0, 2.0))
	Glyph.draw_bar(self, bar, fill, fill_color, Color(0, 0, 0, 0.35))
