class_name Tiles
extends RefCounted
## Cells in Kenney's 1-Bit Pack sheet (colored, transparent, packed: 48 x 22 tiles of 16 px).

const SHEET := preload("res://assets/kenney/1-bit-pack/colored_transparent_packed.png")
const SIZE := 16

const BACKGROUND := Color8(71, 45, 60)
const PANEL := Color8(46, 30, 42)
const PANEL_LIGHT := Color8(60, 40, 54)
const TEXT := Color8(230, 219, 200)
## At least 4.5:1 against every background, so status lines stay readable from the chair.
const TEXT_DIM := Color8(176, 158, 166)
const GOLD := Color8(255, 205, 80)
const BUTTON := Color8(92, 62, 82)
const BUTTON_HOVER := Color8(112, 78, 100)
const BUTTON_SELECTED := Color8(40, 26, 36)
## The one main action on a screen (Send, Equip, Hire). Text on it stays above 4.5:1.
const PRIMARY := Color8(40, 110, 56)
const PRIMARY_HOVER := Color8(50, 128, 68)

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

const ARROW_UP := Vector2i(28, 21)
const PROVISIONS := Vector2i(33, 16)
const TIMBER := Vector2i(6, 2)
const STONE := Vector2i(0, 13)
const IRON := Vector2i(43, 5)
const BANNER := Vector2i(17, 7)
## The walls against raiders (whole, cracked or split by the verdict).
const SHIELD := Vector2i(39, 4)
const PERSON := Vector2i(24, 0)
const RESOURCE_ICONS := {"gold": Vector2i(41, 3), "provisions": PROVISIONS, "timber": TIMBER, "stone": STONE, "iron": IRON, "captives": PERSON}
const WATER_EDGE := Vector2i(8, 4)
const ROAD := Vector2i(1, 0)

## Icons for item classes, gear slots and fighter roles.
const CLASS_ICONS := {
	"One Hand Swords": Vector2i(34, 7), "Two Hand Swords": Vector2i(32, 8), "Daggers": Vector2i(34, 6),
	"Claws": Vector2i(33, 6), "One Hand Maces": Vector2i(38, 7), "Two Hand Maces": Vector2i(37, 8),
	"One Hand Axes": Vector2i(40, 7), "Two Hand Axes": Vector2i(41, 8), "Spears": Vector2i(32, 3),
	"Flails": Vector2i(38, 8), "Quarterstaves": Vector2i(32, 2), "Staves": Vector2i(34, 4),
	"Wands": Vector2i(33, 5), "Sceptres": Vector2i(35, 4), "Bows": Vector2i(38, 6), "Crossbows": Vector2i(38, 5),
	"Talismans": Vector2i(36, 4), "Quivers": Vector2i(40, 5), "Shields": Vector2i(39, 3), "Bucklers": Vector2i(37, 2),
	"Foci": Vector2i(47, 0), "Helmets": Vector2i(34, 0), "Body Armours": Vector2i(32, 1), "Gloves": Vector2i(41, 1),
	"Boots": Vector2i(39, 1), "Amulets": Vector2i(45, 7), "Rings": Vector2i(45, 6), "Belts": Vector2i(45, 3),
	"Life Flasks": Vector2i(40, 11), "Mana Flasks": Vector2i(42, 11), "Charms": Vector2i(33, 14),
	"Jewels": Vector2i(34, 10), "Waystones": Vector2i(46, 5),
}
const CATEGORY_ICONS := {"gem": Vector2i(33, 10), "currency": Vector2i(41, 3), "waystone": Vector2i(46, 5), "other": Vector2i(37, 13)}
const SLOT_ICONS := {
	"weapon": Vector2i(34, 7), "offhand": Vector2i(39, 3), "helmet": Vector2i(34, 0), "body": Vector2i(32, 1),
	"gloves": Vector2i(41, 1), "boots": Vector2i(39, 1), "amulet": Vector2i(45, 7), "ring1": Vector2i(45, 6),
	"ring2": Vector2i(45, 6), "belt": Vector2i(45, 3), "flask1": Vector2i(40, 11), "flask2": Vector2i(40, 11),
}
const ROLE_ICONS := {"melee": Vector2i(34, 7), "ranged": Vector2i(38, 6), "caster": Vector2i(33, 5)}

const RARITY_COLORS := {
	"Normal": Color8(200, 200, 200), "Magic": Color8(136, 136, 255), "Rare": Color8(255, 255, 119),
	"Unique": Color8(220, 130, 60), "Gem": Color8(27, 162, 155), "Currency": Color8(190, 175, 140),
}
const DAMAGE_COLORS := {
	"physical": Color8(210, 205, 195), "fire": Color8(255, 112, 67), "cold": Color8(100, 181, 246),
	"lightning": Color8(255, 213, 79), "chaos": Color8(186, 104, 200),
}
const GOOD := Color8(120, 220, 120)
const BAD := Color8(240, 110, 100)
const WARN := Color8(255, 170, 80)

static var _atlas_cache := {}


static func item_icon(item: Dictionary) -> Vector2i:
	if CLASS_ICONS.has(item.get("item_class", "")):
		return CLASS_ICONS[item.item_class]
	return CATEGORY_ICONS.get(ItemStats.category(item), CATEGORY_ICONS.other)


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
