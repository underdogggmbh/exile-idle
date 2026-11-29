class_name Tiles
extends RefCounted
## Cells in Kenney's 1-Bit Pack sheet (colored, transparent, packed: 48 x 22 tiles of 16 px).

const SHEET := preload("res://assets/kenney/1-bit-pack/colored_transparent_packed.png")
const SIZE := 16

const BACKGROUND := Color8(71, 45, 60)
const PANEL := Color8(46, 30, 42)
const PANEL_LIGHT := Color8(60, 40, 54)
const TEXT := Color8(230, 219, 200)
const TEXT_DIM := Color8(150, 132, 140)
const GOLD := Color8(255, 205, 80)

const TREES := [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1), Vector2i(3, 2), Vector2i(4, 2)]
const GRASS := [Vector2i(5, 0), Vector2i(6, 0), Vector2i(7, 0), Vector2i(0, 2)]
const DIRT := [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]

const CAMPFIRE := Vector2i(14, 10)
const PALISADE := Vector2i(1, 3)
const WALL_TOP_LEFT := Vector2i(18, 0)
const WALL_TOP := Vector2i(19, 0)
const WALL_TOP_RIGHT := Vector2i(20, 0)
const WALL_LEFT := Vector2i(18, 1)
const WALL_RIGHT := Vector2i(20, 1)
const WALL_BOTTOM_LEFT := Vector2i(18, 2)
const WALL_BOTTOM := Vector2i(19, 2)
const WALL_BOTTOM_RIGHT := Vector2i(20, 2)
const WATER := Vector2i(8, 5)
const BRIDGE := Vector2i(16, 5)

const TENT := Vector2i(7, 20)
const HOUSE_RED := Vector2i(0, 19)
const HOUSE_RED_ROOF := Vector2i(1, 20)
const HOUSE_STONE := Vector2i(4, 20)
const HOUSE_STONE_WIDE := Vector2i(0, 21)
const KEEP := Vector2i(2, 19)
const CASTLE := Vector2i(5, 19)
const UNKNOWN := Vector2i(37, 13)

const COIN := Vector2i(41, 3)
const SWORD := Vector2i(34, 7)

static var _atlas_cache := {}


static func region(cell: Vector2i) -> Rect2:
	return Rect2(cell.x * SIZE, cell.y * SIZE, SIZE, SIZE)


## An AtlasTexture for one cell, for TextureRects and buttons.
static func texture(cell: Vector2i) -> AtlasTexture:
	if not _atlas_cache.has(cell):
		var atlas := AtlasTexture.new()
		atlas.atlas = SHEET
		atlas.region = region(cell)
		_atlas_cache[cell] = atlas
	return _atlas_cache[cell]


static func icon_rect(cell: Vector2i, pixels: int = 32) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture(cell)
	rect.custom_minimum_size = Vector2(pixels, pixels)
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return rect
