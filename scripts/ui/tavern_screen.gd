class_name TavernScreen
extends VBoxContainer
## The tavern: new faces every hour, captives from raids, and the kitchen for provisions.
## In a new game it starts burned (StrongholdRules.RUINS): then a card says so and rebuilds it, and only
## castaways and captives wait here.
## Each recruit is a card: the face, Str/Dex/Int as bars, life, traits with an up or down arrow, the wage,
## and Hire with its price. One green Hire for the best you can afford; a Hire you cannot use shows why
## (the beds full, the gold short). The background's story is the face's tooltip.

## Wide enough for the wage and both buttons of a captive's card on one line.
const CARD_WIDTH := 520.0

var _cards: GridContainer
var _beds: Label
var _refresh_label: Label
var _ticker := Timer.new()
## The green Hire button, for the guide's beacon.
var _guide_hire: Button
var _ruin_box: VBoxContainer
var _kitchen: Array = []
var _ruin_bar: Glyph
var _ruin_left: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	top.add_child(UiKit.label("Tavern", UiKit.TITLE))
	# Beds taken of beds there are, and when new faces come.
	var beds := HBoxContainer.new()
	beds.add_theme_constant_override("separation", 4)
	beds.size_flags_vertical = SIZE_SHRINK_CENTER
	beds.add_child(UiKit.icon(Tiles.BED, 22))
	_beds = UiKit.label("", UiKit.BODY)
	beds.add_child(_beds)
	UiKit.tip(beds, "Beds taken of beds in the barracks. Every fighter needs one.")
	top.add_child(beds)
	var fresh := HBoxContainer.new()
	fresh.add_theme_constant_override("separation", 4)
	fresh.size_flags_vertical = SIZE_SHRINK_CENTER
	fresh.size_flags_horizontal = SIZE_EXPAND_FILL
	fresh.add_child(UiKit.icon(Tiles.TIME, 18, "", Tiles.GOLD))
	_refresh_label = UiKit.label("", UiKit.BODY, Tiles.TEXT_DIM)
	fresh.add_child(_refresh_label)
	UiKit.tip(fresh, "New faces come to the tavern every hour.")
	top.add_child(fresh)
	# The kitchen: provisions for gold.
	for amount in [10, 50]:
		var b := UiKit.rich_button([Tiles.PROVISIONS, "+%d" % amount, Tiles.COIN, str(amount * Stronghold.PROVISION_PRICE)],
			func() -> void: Stronghold.buy_provisions(amount))
		b.tooltip_text = "Buy %d provisions for %d gold.\n%s" % [amount, amount * Stronghold.PROVISION_PRICE, UiKit.TIPS.provisions]
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		top.add_child(b)
		_kitchen.append([b, amount])
	_ruin_box = VBoxContainer.new()
	add_child(_ruin_box)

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
	_guide_hire = null
	UiKit.clear(_cards)
	UiKit.clear(_ruin_box)
	_ruin_bar = null
	var ruin := StrongholdRules.is_ruin(Stronghold.state, "tavern")
	for entry in _kitchen:
		var b: Button = entry[0]
		var amount: int = entry[1]
		b.disabled = ruin
		b.tooltip_text = "The kitchen burned with the tavern. Raids bring food until it is rebuilt." if ruin \
			else "Buy %d provisions for %d gold.\n%s" % [amount, amount * Stronghold.PROVISION_PRICE, UiKit.TIPS.provisions]
	if ruin:
		_ruin_box.add_child(_ruin_card())
	_tick()
	var pool: Array = Stronghold.state.tavern.pool
	if pool.is_empty() and not ruin:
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
	_beds.text = "%d/%d" % [taken, Stronghold.beds()]
	_beds.add_theme_color_override("font_color", Tiles.WARN if taken >= Stronghold.beds() else Tiles.TEXT)
	var wait: float = Stronghold.state.tavern.next_refresh - Stronghold.state.clock
	_refresh_label.get_parent().visible = not StrongholdRules.is_ruin(Stronghold.state, "tavern")
	_refresh_label.text = UiKit.duration(wait)
	var b: Dictionary = Stronghold.state.buildings.get("tavern", {})
	if _ruin_bar != null and is_instance_valid(_ruin_bar) and not b.get("build", {}).is_empty():
		var span: float = maxf(float(b.build.end) - float(b.build.start), 1.0)
		_ruin_bar.set_param("fill", clampf((Stronghold.state.clock - float(b.build.start)) / span, 0.0, 1.0))
		_ruin_left.text = UiKit.duration(float(b.build.end) - Stronghold.state.clock)


## The burned tavern: what happened, and Rebuild with its price, or how long until it stands.
func _ruin_card() -> Control:
	var state: Dictionary = Stronghold.state
	var b: Dictionary = state.buildings.tavern
	var card := UiKit.panel(Tiles.PANEL, 14)
	card.size_flags_horizontal = SIZE_SHRINK_BEGIN
	card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var picture := Control.new()
	picture.custom_minimum_size = Vector2(72, 72)
	picture.add_child(Tiles.icon_rect(StrongholdRules.icon("tavern"), 72, StrongholdMap.RUIN_TINT))
	var rubble := Tiles.icon_rect(StrongholdMap.RUBBLE, 40)
	rubble.position = Vector2(30, 36)
	picture.add_child(rubble)
	row.add_child(picture)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(UiKit.label(StrongholdMap.RUIN_NAMES.tavern if b.build.is_empty() else "Rebuilding the tavern", UiKit.LARGE,
		Tiles.GOLD))
	if b.build.is_empty():
		var why := UiKit.label("Nobody comes looking for work at a burned tavern. Rebuild it, and new faces come every hour.",
			UiKit.BODY, Tiles.TEXT_DIM)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(why)
		var price := StrongholdRules.cost("tavern", 1)
		var go := HBoxContainer.new()
		go.add_theme_constant_override("separation", 12)
		column.add_child(go)
		var problem := StrongholdRules.upgrade_problem(state, "tavern")
		var rebuild := UiKit.rich_button([Tiles.BUILDER, "Rebuild"], func() -> void: Stronghold.upgrade_building("tavern"),
			"PrimaryButton" if problem == "" else "")
		rebuild.disabled = problem != ""
		rebuild.tooltip_text = problem if problem != "" else "Rebuild the tavern."
		go.add_child(rebuild)
		go.add_child(UiKit.cost_row(price))
		go.add_child(UiKit.icon_text(Tiles.TIME, UiKit.duration(StrongholdRules.build_minutes("tavern", 1) * 60.0), Tiles.TEXT_DIM,
			16, UiKit.SMALL, "", Tiles.GOLD))
	else:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		column.add_child(line)
		line.add_child(UiKit.icon(Tiles.BUILDER, 20, "", Tiles.GOLD))
		_ruin_bar = UiKit.bar(0.0, Tiles.GOLD.darkened(0.25), 160.0, 8.0)
		_ruin_bar.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(_ruin_bar)
		var left := UiKit.icon_text(Tiles.TIME, "", Tiles.TEXT_DIM, 16, UiKit.SMALL, "", Tiles.GOLD)
		_ruin_left = left.get_child(1)
		line.add_child(left)
		var soon := UiKit.label("New faces come as soon as it stands.", UiKit.BODY, Tiles.TEXT_DIM)
		soon.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(soon)
	return card


func _card(recruit: Dictionary, index: int, main: bool) -> Control:
	var bg: Dictionary = CompanyRules.BACKGROUNDS[recruit.background]
	var stats := FighterStats.compute(recruit, {})
	var captive: bool = recruit.background == "captive"
	var card := UiKit.panel(Tiles.PANEL_LIGHT if captive else Tiles.PANEL, 12)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	var face := UiKit.portrait(recruit, 48, true, bg.text)
	head.add_child(face)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(UiKit.short_label(recruit.name, UiKit.LARGE))
	var kind := UiKit.label(bg.name, UiKit.SMALL, Tiles.GOLD if captive or int(recruit.level) > 1 else Tiles.TEXT_DIM)
	UiKit.tip(kind, bg.text + ("\nA captive: cheap to hire, or put to work as a laborer." if captive else ""))
	names.add_child(kind)
	var power := UiKit.power(stats.power, UiKit.BODY)
	power.tooltip_text = UiKit.TIPS.power + "\nWithout any gear."
	head.add_child(power)

	# Str, Dex, Int as bars (the one they train best marked gold), life, traits.
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	column.add_child(body)
	var bars := GridContainer.new()
	bars.columns = 3
	bars.add_theme_constant_override("h_separation", 6)
	bars.add_theme_constant_override("v_separation", 2)
	bars.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(bars)
	var attrs: Dictionary = recruit.attributes
	var top_value := maxf(30.0, maxf(attrs.str, maxf(attrs.dex, attrs.int)))
	for key in ["str", "dex", "int"]:
		var l := UiKit.label(key.capitalize(), UiKit.SMALL, Tiles.TEXT_DIM)
		bars.add_child(l)
		var b := UiKit.bar(float(attrs[key]) / top_value, UiKit.ATTRIBUTE_COLORS[key], 110.0, 8.0)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		bars.add_child(b)
		var value := HBoxContainer.new()
		value.add_theme_constant_override("separation", 2)
		value.add_child(UiKit.label(str(attrs[key]), UiKit.SMALL))
		if recruit.focus == key:
			value.add_child(UiKit.icon(Tiles.BETTER, 12, "", Tiles.GOLD))
		bars.add_child(value)
	UiKit.tip(bars, "Strength: life. Dexterity: evasion and attack speed. Intelligence: energy shield and spells.\nThe gold arrow: best at %s, trained first." % UiKit.ATTRIBUTE_NAMES[recruit.focus].to_lower())
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	body.add_child(side)
	side.add_child(UiKit.icon_text(Tiles.STAT_ICONS.life, UiKit.short(stats.life), Tiles.TEXT, 18, UiKit.BODY, "Life"))
	for trait_id in recruit.traits:
		var t: Dictionary = CompanyRules.TRAITS[trait_id]
		var bad: bool = trait_id in CompanyScreen.BAD_TRAITS
		var chip := UiKit.icon_text(Tiles.WORSE if bad else Tiles.BETTER, t.name, Tiles.TEXT, 12, UiKit.SMALL,
			"%s: %s" % [t.name, t.text], Tiles.BAD if bad else Tiles.GOOD)
		side.add_child(chip)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	column.add_child(foot)
	var wage := UiKit.icon_text(Tiles.COIN, "%d/h" % recruit.wage, Tiles.TEXT, 18, UiKit.BODY, UiKit.TIPS.wage)
	wage.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(wage)
	if captive:
		var work := UiKit.rich_button([Tiles.WORKER, "Work"], func() -> void: Stronghold.put_to_work(index))
		work.tooltip_text = "Free. They become a worker for the farms, lumber camps and quarries instead of a fighter."
		if StrongholdRules.open_slots(Stronghold.state) <= 0:
			work.tooltip_text += "\nNo free worker slot right now: they wait idle until a farm, camp or quarry has room."
		foot.add_child(work)
	var beds_full: bool = Stronghold.state.fighters.size() >= Stronghold.beds()
	var short_gold: bool = Stronghold.state.gold < recruit.fee
	var parts: Array = ["Hire"]
	if beds_full:
		parts = [Tiles.BED, "%d/%d" % [Stronghold.state.fighters.size(), Stronghold.beds()]]
	else:
		parts.append_array([Tiles.COIN, UiKit.label(str(recruit.fee), UiKit.BODY, Tiles.BAD if short_gold else (Color.WHITE if main else Tiles.TEXT))])
	var hire := UiKit.rich_button(parts, func() -> void: Stronghold.hire(index), "PrimaryButton" if main else "")
	hire.tooltip_text = "Hire %s for %d gold." % [recruit.name, recruit.fee]
	if beds_full:
		hire.disabled = true
		hire.tooltip_text = "All beds are taken. Dismiss someone first, or upgrade the barracks."
	elif short_gold:
		hire.disabled = true
		hire.tooltip_text = "Not enough gold yet: %d needed. Raids bring gold." % recruit.fee
	foot.add_child(hire)
	if main:
		_guide_hire = hire
	return card
