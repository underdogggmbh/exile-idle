class_name TavernScreen
extends VBoxContainer
## The tavern: new faces every hour, captives from raids, and the kitchen for provisions.

## Wide enough for the wage and both buttons of a captive's card on one line.
const CARD_WIDTH := 520.0

var _cards: GridContainer
var _beds: Label
var _refresh_label: Label
var _ticker := Timer.new()
## The green Hire button, for the guide's beacon.
var _guide_hire: Button


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	top.add_child(UiKit.label("Tavern", UiKit.TITLE))
	_beds = UiKit.label("", UiKit.BODY)
	_beds.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_beds)
	_refresh_label = UiKit.label("", UiKit.BODY, Tiles.TEXT_DIM)
	_refresh_label.size_flags_vertical = SIZE_SHRINK_CENTER
	_refresh_label.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_refresh_label)
	top.add_child(UiKit.tip(Tiles.icon_rect(Tiles.PROVISIONS, 24), UiKit.TIPS.provisions))
	top.add_child(UiKit.tip(UiKit.label("Kitchen:", UiKit.BODY, Tiles.TEXT_DIM), UiKit.TIPS.provisions))
	for amount in [10, 50]:
		var b := UiKit.button("%d provisions, %d gold" % [amount, amount * Stronghold.PROVISION_PRICE],
			func() -> void: Stronghold.buy_provisions(amount))
		b.tooltip_text = UiKit.TIPS.provisions
		b.size_flags_vertical = SIZE_SHRINK_CENTER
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
	# Wide screens get more cards per row.
	scroll.resized.connect(func() -> void: _cards.columns = clampi(int(scroll.size.x / CARD_WIDTH), 1, 4))

	_ticker.wait_time = 1.0
	_ticker.autostart = true
	_ticker.timeout.connect(_tick)
	add_child(_ticker)
	Stronghold.changed.connect(refresh)
	refresh()


func refresh() -> void:
	_tick()
	_guide_hire = null
	UiKit.clear(_cards)
	var pool: Array = Stronghold.state.tavern.pool
	if pool.is_empty():
		_cards.add_child(UiKit.label("Nobody is looking for work right now.", UiKit.BODY, Tiles.TEXT_DIM))
	# One green Hire: the strongest recruit you can afford right now.
	var best := -1
	var best_power := -1.0
	if Stronghold.state.fighters.size() < Stronghold.beds():
		for i in pool.size():
			var power: float = FighterStats.compute(pool[i], {}).power
			if Stronghold.state.gold >= int(pool[i].fee) and power > best_power:
				best = i
				best_power = power
	for i in pool.size():
		_cards.add_child(_card(pool[i], i, i == best))


func guide_rect(step_id: String) -> Rect2:
	if step_id == "hire" and _guide_hire != null and is_instance_valid(_guide_hire) and _guide_hire.is_visible_in_tree():
		return _guide_hire.get_global_rect()
	return Rect2()


func _tick() -> void:
	var taken: int = Stronghold.state.fighters.size()
	_beds.text = "%d of %d beds taken" % [taken, Stronghold.beds()]
	_beds.add_theme_color_override("font_color", Tiles.WARN if taken >= Stronghold.beds() else Tiles.TEXT)
	var wait: float = Stronghold.state.tavern.next_refresh - Stronghold.state.clock
	_refresh_label.text = "New faces in %s" % UiKit.duration(wait)


func _card(recruit: Dictionary, index: int, main: bool) -> Control:
	var bg: Dictionary = CompanyRules.BACKGROUNDS[recruit.background]
	var stats := FighterStats.compute(recruit, {})
	var captive: bool = recruit.background == "captive"
	var card := UiKit.panel(Tiles.PANEL_LIGHT if captive else Tiles.PANEL, 14)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	head.add_child(Tiles.icon_rect(Tiles.PERSON, 30))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(UiKit.short_label(recruit.name, UiKit.LARGE))
	var level_text := "" if int(recruit.level) <= 1 else ", level %d veteran" % recruit.level
	names.add_child(UiKit.label("Captive: hire cheap or put to work" if captive else bg.name + level_text, UiKit.SMALL,
		Tiles.GOLD if captive or int(recruit.level) > 1 else Tiles.TEXT_DIM))
	head.add_child(UiKit.tip(UiKit.label("power %s" % UiKit.short(stats.power), UiKit.SMALL, Tiles.GOLD), UiKit.TIPS.power + "\nWithout any gear."))

	var blurb := UiKit.label(bg.text, UiKit.SMALL, Tiles.TEXT_DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(blurb)

	var attrs: Dictionary = recruit.attributes
	column.add_child(UiKit.label("Str %d   Dex %d   Int %d   Life %d" % [attrs.str, attrs.dex, attrs.int, stats.life], UiKit.BODY))
	var traits := HFlowContainer.new()
	traits.add_theme_constant_override("h_separation", 6)
	column.add_child(traits)
	for trait_id in recruit.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var chip := UiKit.panel(Tiles.PANEL_LIGHT, 4)
		chip.tooltip_text = t.text
		chip.add_child(UiKit.label(t.name, UiKit.SMALL))
		traits.add_child(chip)
	traits.add_child(UiKit.label("Best at %s" % {"str": "Strength", "dex": "Dexterity", "int": "Intelligence"}[recruit.focus], UiKit.SMALL, Tiles.TEXT_DIM))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	column.add_child(foot)
	var wage := UiKit.tip(UiKit.label("Wage %d gold per hour" % recruit.wage, UiKit.BODY), UiKit.TIPS.wage)
	wage.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(wage)
	if captive:
		var work := UiKit.button("Put to work", func() -> void: Stronghold.put_to_work(index))
		work.tooltip_text = "Free. They become a worker for the farms, lumber camps and quarries instead of a fighter."
		if StrongholdRules.open_slots(Stronghold.state) <= 0:
			work.tooltip_text += "\nNo free worker slot right now: they wait idle until a farm, camp or quarry has room."
		foot.add_child(work)
	var hire := UiKit.primary("Hire for %d gold" % recruit.fee, func() -> void: Stronghold.hire(index)) if main \
		else UiKit.button("Hire for %d gold" % recruit.fee, func() -> void: Stronghold.hire(index))
	if Stronghold.state.fighters.size() >= Stronghold.beds():
		hire.disabled = true
		hire.tooltip_text = "All beds are taken. Dismiss someone first."
	elif Stronghold.state.gold < recruit.fee:
		hire.disabled = true
		hire.tooltip_text = "Not enough gold yet. Raids bring gold."
	foot.add_child(hire)
	if main:
		_guide_hire = hire
	return card
