class_name TavernScreen
extends VBoxContainer
## The tavern: new faces every hour, captives from raids, and the kitchen for provisions.

var _cards: GridContainer
var _header: Label
var _ticker := Timer.new()


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	_header = UiKit.label("", 16)
	_header.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_header)
	top.add_child(Tiles.icon_rect(Tiles.PROVISIONS, 22))
	top.add_child(UiKit.label("Kitchen:", 14, Tiles.TEXT_DIM))
	for amount in [10, 50]:
		var b := UiKit.button("Buy %d provisions, %d gold" % [amount, amount * Stronghold.PROVISION_PRICE],
			func() -> void: Stronghold.buy_provisions(amount))
		top.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_cards = GridContainer.new()
	_cards.columns = 2
	_cards.size_flags_horizontal = SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_cards)

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_tick)
	add_child(_ticker)
	Stronghold.changed.connect(refresh)
	refresh()


func refresh() -> void:
	_tick()
	UiKit.clear(_cards)
	var pool: Array = Stronghold.state.tavern.pool
	if pool.is_empty():
		_cards.add_child(UiKit.label("Nobody is looking for work right now.", 15, Tiles.TEXT_DIM))
	for i in pool.size():
		_cards.add_child(_card(pool[i], i))


func _tick() -> void:
	var beds := "%d of %d beds taken" % [Stronghold.state.fighters.size(), Stronghold.BEDS]
	var wait: float = Stronghold.state.tavern.next_refresh - Stronghold.state.clock
	_header.text = "Tavern    %s    new faces in %s" % [beds, UiKit.duration(wait)]


func _card(recruit: Dictionary, index: int) -> Control:
	var bg: Dictionary = CompanyRules.BACKGROUNDS[recruit.background]
	var stats := FighterStats.compute(recruit, {})
	var card := UiKit.panel(Tiles.PANEL_LIGHT if recruit.background == "captive" else Tiles.PANEL, 14)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	head.add_child(Tiles.icon_rect(Tiles.PERSON, 28))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(UiKit.label(recruit.name, 17))
	names.add_child(UiKit.label(bg.name, 13, Tiles.GOLD if recruit.background == "captive" else Tiles.TEXT_DIM))

	var blurb := UiKit.label(bg.text, 13, Tiles.TEXT_DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(blurb)

	var attrs: Dictionary = recruit.attributes
	column.add_child(UiKit.label("Str %d   Dex %d   Int %d   Life %d" % [attrs.str, attrs.dex, attrs.int, stats.life], 14))
	var traits := HBoxContainer.new()
	traits.add_theme_constant_override("separation", 6)
	column.add_child(traits)
	for trait_id in recruit.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = t.text
		chip.add_child(UiKit.label(t.name, 13))
		traits.add_child(chip)
	traits.add_child(UiKit.label("Best at %s" % {"str": "Strength", "dex": "Dexterity", "int": "Intelligence"}[recruit.focus], 13, Tiles.TEXT_DIM))

	var foot := HBoxContainer.new()
	column.add_child(foot)
	var wage := UiKit.label("Wage %d gold per hour" % recruit.wage, 14)
	wage.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(wage)
	var hire := UiKit.button("Hire, %d gold" % recruit.fee, func() -> void: Stronghold.hire(index))
	hire.disabled = Stronghold.state.fighters.size() >= Stronghold.BEDS or Stronghold.state.gold < recruit.fee
	foot.add_child(hire)
	return card
