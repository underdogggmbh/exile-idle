class_name Beacon
extends Control
## The guide's "do this next": gold corner brackets around the exact control to click, with a gold arrow
## that bobs for two seconds and then holds still. It never covers or blocks anything (mouse ignored), and it
## only redraws when the target moves, checked once a second (and once more right after it moved), so PoE2
## keeps its frames.
## Main gives it a provider: a Callable that returns the target's rect on screen, or an empty Rect2 for none.

const BOB_SECONDS := 2.0

var provider := Callable()
var _rect := Rect2()
var _bob := 0.0
var _ticker := Timer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 50
	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(update)
	add_child(_ticker)
	set_process(false)


## Looks for the target again. A new target bobs for two seconds.
func update() -> void:
	var rect := Rect2()
	if provider.is_valid():
		rect = provider.call()
	if rect.has_area():
		rect = Rect2(rect.position - global_position, rect.size)
	if rect.is_equal_approx(_rect):
		return
	var moved_far := not _rect.has_area() or _rect.get_center().distance_to(rect.get_center()) > 40.0
	_rect = rect
	# A target in a fresh panel can still move while its containers settle: look once more shortly after.
	if is_inside_tree():
		get_tree().create_timer(0.15).timeout.connect(update)
	if moved_far and rect.has_area():
		_bob = BOB_SECONDS
		set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_bob -= delta
	if _bob <= 0.0:
		_bob = 0.0
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if not _rect.has_area():
		return
	var box := _rect.grow(4.0)
	Glyph.draw_brackets(self, box, Tiles.GOLD, 10.0, 3.0)
	var lift := sin(_bob * 7.0) * 3.0 if _bob > 0.0 else 0.0
	var arrow := 20.0
	if box.position.y > arrow + 6.0:
		# Above the target, pointing down.
		Glyph.draw_tile(self, Tiles.BEACON_ARROW, Rect2(Vector2(box.get_center().x - arrow / 2.0, box.position.y - arrow - 2.0 - lift),
			Vector2(arrow, arrow)), Tiles.GOLD)
	else:
		# Too close to the top: below it, pointing up.
		Glyph.draw_tile(self, Tiles.UPGRADE_MAYBE, Rect2(Vector2(box.get_center().x - arrow / 2.0, box.end.y + 2.0 + lift),
			Vector2(arrow, arrow)), Tiles.GOLD)
