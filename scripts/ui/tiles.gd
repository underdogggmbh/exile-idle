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
## Gems are drawn (GemGlyph); this cell is only the fallback. Currency shows as a chaos orb, so the coin means gold.
const CATEGORY_ICONS := {"gem": Vector2i(33, 10), "currency": Vector2i(43, 12), "waystone": Vector2i(46, 5), "other": Vector2i(37, 13)}
const SLOT_ICONS := {
	"weapon": Vector2i(34, 7), "offhand": Vector2i(39, 3), "helmet": Vector2i(34, 0), "body": Vector2i(32, 1),
	"gloves": Vector2i(41, 1), "boots": Vector2i(39, 1), "amulet": Vector2i(45, 7), "ring1": Vector2i(45, 6),
	"ring2": Vector2i(45, 6), "belt": Vector2i(45, 3), "flask1": Vector2i(40, 11), "flask2": Vector2i(40, 11),
}
## Skill gem tags as icons (UiKit.tag_icons). Elements use DAMAGE_ICONS and the bolt.
const TAG_ICONS := {
	"Spell": Vector2i(33, 5), "Attack": Vector2i(34, 7), "Minion": Vector2i(29, 6), "AoE": Vector2i(36, 11),
	"Nova": Vector2i(36, 11), "Projectile": Vector2i(40, 5), "Chain": Vector2i(35, 11), "Bow": Vector2i(38, 6),
	"Crossbow": Vector2i(38, 5), "Mace": Vector2i(38, 7), "Quarterstaff": Vector2i(32, 2), "Spear": Vector2i(32, 3),
	"Sword": Vector2i(34, 7), "Axe": Vector2i(40, 7), "Dagger": Vector2i(34, 6), "Claw": Vector2i(33, 6),
	"Flail": Vector2i(38, 8), "Herald": Vector2i(42, 2), "Buff": Vector2i(42, 2),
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

# --- The visual language: one meaning per icon (docs/SHOW_DONT_TELL.md) ------------------

## Time left (always with a short duration).
const TIME := Vector2i(39, 12)
## Something waits here (a gold bubble over a building or place).
const WAITING := Vector2i(36, 13)
## The guide's arrow, pointing down at the next step.
const BEACON_ARROW := Vector2i(30, 20)
## A perk to pick.
const LEVEL_UP := Vector2i(43, 2)
## An upgrade: filled = do this one, outline = possible.
const UPGRADE := Vector2i(28, 21)
const UPGRADE_MAYBE := Vector2i(28, 20)
## Better, worse, the same (always with a number).
const BETTER := Vector2i(23, 20)
const WORSE := Vector2i(25, 20)
const SAME := Vector2i(40, 20)
## Locked by progress: it opens later. Shown with what opens it.
const LOCKED := Vector2i(0, 10)
## Does not fit (wrong weapon, attributes too low). Shown with the missing thing.
const NO_FIT := Vector2i(37, 21)
## Only in "next level unlocks" previews.
const UNLOCKS := Vector2i(32, 11)
const PLUS := Vector2i(36, 20)
const MINUS := Vector2i(37, 20)
const DICE := Vector2i(47, 14)
## Danger: 0 to 3 of these. None means easy.
const DANGER := Vector2i(38, 11)
const FIGHT := Vector2i(30, 11)
## Your flag: a place taken, a fight won, a castle banner.
const WON := Vector2i(17, 9)
const LOST := Vector2i(36, 21)
const WARNING := Vector2i(35, 21)
const WOUNDED := Vector2i(41, 10)
const HEALING := Vector2i(43, 11)
const BED := Vector2i(5, 8)
const WARBAND := Vector2i(44, 16)
const WORKER := Vector2i(43, 16)
const BUILDER := Vector2i(42, 5)
const SCAFFOLD := Vector2i(3, 5)
const LOOT := Vector2i(45, 4)
const REPORT := Vector2i(33, 15)
const WAR_TABLE := Vector2i(17, 7)
const SIGNPOST := Vector2i(14, 7)
const TAVERN := Vector2i(1, 20)
const LIBRARY := Vector2i(45, 5)
const WAYSTONE := Vector2i(46, 5)
const FLASK := Vector2i(40, 11)
const CLOSE := Vector2i(40, 13)
const SOUND_ON := Vector2i(38, 16)
const SOUND_OFF := Vector2i(37, 16)
const HOTKEY_READY := Vector2i(27, 21)
const CAMPFIRE_ICON := Vector2i(14, 10)
## Play together (LAN co-op): a gamepad.
const COOP := Vector2i(31, 15)
## The overlay over PoE2: a window in a frame.
const OVERLAY := Vector2i(26, 15)
## The end of the rivals' fuse: a raid.
const BOMB := Vector2i(45, 9)
## Mood faces: calm, restless, angry (tinted good, warn, bad).
const MOODS := {"good": Vector2i(35, 14), "warn": Vector2i(38, 14), "bad": Vector2i(36, 14)}

## Fighter stats. Lightning has no cell: it is drawn (Glyph "bolt").
const STAT_ICONS := {
	"life": Vector2i(39, 10), "energy_shield": Vector2i(25, 21), "armour": Vector2i(38, 4), "evasion": Vector2i(29, 11),
	"block": Vector2i(39, 3), "crit": Vector2i(37, 11), "speed": Vector2i(24, 20), "travel": Vector2i(39, 1),
	"loot": Vector2i(41, 4), "regen": Vector2i(42, 10), "flask": Vector2i(40, 11), "dps": Vector2i(34, 7),
	"life_on_kill": Vector2i(38, 11), "unknown": Vector2i(37, 13),
}
const DAMAGE_ICONS := {"physical": Vector2i(26, 11), "fire": Vector2i(15, 10), "cold": Vector2i(28, 12), "chaos": Vector2i(41, 20)}
const STAT_TINTS := {"energy_shield": Color8(100, 181, 246), "evasion": Color8(150, 220, 140)}

## A face per background, never a cell an enemy uses, with a light tint to tell similar faces apart.
const PORTRAITS := {
	"farmhand": [Vector2i(25, 1), Color8(240, 215, 150)], "poacher": [Vector2i(31, 2), Color8(170, 220, 150)],
	"hedge_knight": [Vector2i(28, 0), Color.WHITE], "witch": [Vector2i(24, 1), Color8(210, 170, 230)],
	"deserter": [Vector2i(26, 0), Color.WHITE], "brawler": [Vector2i(24, 3), Color.WHITE],
	"monk": [Vector2i(25, 4), Color8(235, 225, 200)], "sellsword": [Vector2i(31, 3), Color.WHITE],
	"captive": [Vector2i(24, 0), Color8(200, 190, 185)], "castaway": [Vector2i(24, 4), Color8(170, 205, 215)],
}

## One icon per orb, like PoE2's currency tab.
const ORB_ICONS := {
	"transmute": Vector2i(47, 13), "augment": Vector2i(33, 10), "regal": Vector2i(44, 13), "alchemy": Vector2i(32, 10),
	"exalt": Vector2i(43, 13), "chaos": Vector2i(43, 12), "annul": Vector2i(39, 13), "divine": Vector2i(44, 12),
	"vaal": Vector2i(34, 10), "essence": Vector2i(46, 13),
}

## Icons by name, for things that are saved (news) or built from data. named() also knows the resources.
const NAMED := {
	"time": TIME, "waiting": WAITING, "level_up": LEVEL_UP, "upgrade": UPGRADE, "better": BETTER, "worse": WORSE,
	"same": SAME, "locked": LOCKED, "no_fit": NO_FIT, "plus": PLUS, "danger": DANGER, "fight": FIGHT, "won": WON,
	"lost": LOST, "warning": WARNING, "wounded": WOUNDED, "healing": HEALING, "bed": BED, "warband": WARBAND,
	"worker": WORKER, "builder": BUILDER, "loot": LOOT, "report": REPORT, "war_table": WAR_TABLE, "tavern": TAVERN,
	"library": LIBRARY, "waystone": WAYSTONE, "flask": FLASK, "shield": SHIELD, "keep": KEEP, "ready": SWORD,
	"person": PERSON, "coin": COIN, "unknown": UNKNOWN, "life": Vector2i(39, 10), "scout": Vector2i(37, 11),
	"unlocks": UNLOCKS,
}

static var _atlas_cache := {}


static func item_icon(item: Dictionary) -> Vector2i:
	var orb := ItemCraft.orb_of(item)
	if not orb.is_empty() and ORB_ICONS.has(orb.id):
		return ORB_ICONS[orb.id]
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


## An icon by name: NAMED, a resource ("gold", "timber"...), an orb id, or "?".
static func named(icon_name: String) -> Vector2i:
	if NAMED.has(icon_name):
		return NAMED[icon_name]
	if RESOURCE_ICONS.has(icon_name):
		return RESOURCE_ICONS[icon_name]
	if ORB_ICONS.has(icon_name):
		return ORB_ICONS[icon_name]
	return UNKNOWN


static func portrait_cell(background: String) -> Vector2i:
	return PORTRAITS.get(background, PORTRAITS.captive)[0]


static func portrait_tint(background: String) -> Color:
	return PORTRAITS.get(background, PORTRAITS.captive)[1]


static func icon_rect(cell: Vector2i, pixels: int = 32, tint: Color = Color.WHITE) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture(cell)
	if tint != Color.WHITE:
		rect.modulate = tint
	rect.custom_minimum_size = Vector2(pixels, pixels)
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return rect
