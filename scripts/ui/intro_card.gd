class_name IntroCard
extends PanelContainer
## The first time a part of the game appears (RevealRules), a short card at the top of its tab says what it is
## and why it matters: an icon, a title and two short lines, and Got it. One card at a time, once per PC
## (Settings.seen_cards), never over a button: it sits above the screen and pushes it down a little.
## Games from before the shore start show no cards.

## In the order they show on each tab. after: the RevealRules key that brings the card ("" = from the start).
const CARDS := {
	"start": {"tab": "Company", "after": "", "icon": Vector2i(24, 4), "title": "Your company",
		"text": "Fighters wear the gear you find in PoE2: better gear, a stronger company. Grow this camp into a fortress, and end the Frost King in the north.\nThe bar above always shows your next step."},
	"perks": {"tab": "Company", "after": "perks", "icon": Vector2i(43, 2), "title": "Level ups",
		"text": "Fighters level up from raids, and slowly at home. Each level adds to the attribute with the gold frame (click another to train it) and lets them pick a perk."},
	"stash": {"tab": "Company", "after": "stash", "icon": Vector2i(8, 6), "title": "The stash",
		"text": "Currency, gems and waystones from PoE2 wait in the stash. Orbs work at the forge, gems at the library, waystones open expeditions."},
	"war_table": {"tab": "War Table", "after": "war_table", "icon": Vector2i(17, 7), "title": "The war table",
		"text": "Send fighters to places on the map for gold, food and timber. Gear and numbers decide each fight; you never steer it.\nSkulls show how dangerous a place looks, the sack how much loot is left."},
	"keep_going": {"tab": "War Table", "after": "keep_going", "icon": Vector2i(44, 16), "title": "Keep going",
		"text": "With Keep going on, a warband goes back by itself after each win, so it keeps raiding while you play PoE2. It comes home when something needs you."},
	"elements": {"tab": "War Table", "after": "elements", "icon": Vector2i(14, 10), "title": "Fire, cold, lightning, chaos",
		"text": "Further out, enemies deal elemental damage. Resistances on your gear soften it. Scout a place to see what it deals."},
	"expeditions": {"tab": "War Table", "after": "expeditions", "icon": Vector2i(46, 5), "title": "Expeditions",
		"text": "A waystone from PoE2 opens one trip to far lands. Its tier sets the danger; its mods change the fight and the loot."},
	"regions": {"tab": "War Table", "after": "regions", "icon": Vector2i(14, 7), "title": "Beyond the Borderlands",
		"text": "Two more regions lie further out. Each opens with a war table upgrade and the castle that guards the way."},
	"stronghold": {"tab": "Stronghold", "after": "stronghold", "icon": Vector2i(7, 20), "title": "Your stronghold",
		"text": "Click a building to see what it does. Building takes real minutes, and the keep's level decides how much you can build.\nShort of something? Plan it, and it starts by itself later."},
	"workers": {"tab": "Stronghold", "after": "workers", "icon": Vector2i(43, 16), "title": "Workers",
		"text": "Laborers in a lumber camp, farm or quarry make resources every hour, even while the game is closed. New buildings take free workers by themselves."},
	"goals": {"tab": "Stronghold", "after": "goals", "icon": Vector2i(17, 9), "title": "First steps done",
		"text": "From here the bar above shows a goal: places to take, buildings to raise, the keep to grow. More of the game shows up as your stronghold grows."},
	"raids": {"tab": "Stronghold", "after": "raids", "icon": Vector2i(39, 4), "title": "Raids",
		"text": "Places you beat get angry, and now they may strike back. You see raiders coming; the walls and fighters at home defend, or you pay them to turn back."},
	"tavern": {"tab": "Tavern", "after": "tavern", "icon": Vector2i(1, 20), "title": "The tavern",
		"text": "People looking for work. Each fighter needs a bed in the barracks and wants wages every hour, paid from your gold."},
}

var key := ""
var on_done := Callable()


## The card to show on a tab now, or "": the first one whose part of the game is on screen and this PC has not
## seen yet.
static func pick(state: Dictionary, tab: String, seen: Dictionary) -> String:
	if not RevealRules.gradual(state):
		return ""
	for card_key in CARDS:
		var card: Dictionary = CARDS[card_key]
		if card.tab != tab or seen.has(card_key):
			continue
		if card.after == "" or RevealRules.shown(state, card.after):
			return card_key
	return ""


static func make(card_key: String, done: Callable) -> IntroCard:
	var c := IntroCard.new()
	c.key = card_key
	c.on_done = done
	return c


func _ready() -> void:
	var card: Dictionary = CARDS[key]
	var style := UiKit.box(Tiles.PANEL_LIGHT, 6, 0)
	style.content_margin_left = 14
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.border_color = Tiles.GOLD
	style.border_width_left = 4
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var picture := Tiles.icon_rect(card.icon, 40)
	picture.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(picture)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 8)
	words.add_child(title)
	title.add_child(UiKit.label(card.title, UiKit.LARGE, Tiles.GOLD))
	if key != "start":
		title.add_child(UiKit.icon_text(Tiles.UNLOCKS, "new", Tiles.GOLD, 14, UiKit.SMALL, "", Tiles.GOLD))
	var text := UiKit.label(card.text, UiKit.BODY, Tiles.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(text)
	var ok := UiKit.button("Got it", func() -> void:
		if on_done.is_valid():
			on_done.call(key))
	ok.size_flags_vertical = SIZE_SHRINK_CENTER
	ok.custom_minimum_size = Vector2(90, 34)
	ok.tooltip_text = "This card does not come back."
	row.add_child(ok)
