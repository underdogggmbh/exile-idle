extends Control
## Main screen, top to bottom: the top bar, the status strip (next step, warbands out, what waits),
## the screen of the current tab, and the news bar. Nothing ever pops up over the screens on its own.
## Every start opens on the title screen (TitleScreen) over it; a new game plays the story (StoryIntro) first.
## Items from the Ctrl+B helper (or the paste button) land in the armory.
## F8 cycles a test speed so raids and healing can be tried quickly. Keys 1 to 4 switch tabs.

const TEST_SPEEDS := [1.0, 30.0, 300.0]

var _top: TopBar
var _strip: StatusStrip
var _company: CompanyScreen
var _war: WarTableScreen
var _tavern: TavernScreen
var _stronghold: StrongholdScreen
var _news: NewsBar
var _feed: NewsFeed
var _beacon: Beacon
var _screens := {}
## The explanation card for the open tab, when something there is new to this player (IntroCard).
var _card_slot: MarginContainer
## Off for screenshot runs that start straight in the game.
var show_title := true
## The overlay over PoE2 (OverlayWindow). Off for screenshot runs.
var show_overlay := true
var overlay: OverlayWindow


func _ready() -> void:
	add_to_group(Modal.HOST_GROUP)
	get_window().theme = UiKit.theme()
	get_window().min_size = Vector2i(1024, 600)
	var background := ColorRect.new()
	background.color = Tiles.BACKGROUND
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(background)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)

	_top = TopBar.new()
	column.add_child(_top)
	_strip = StatusStrip.new()
	column.add_child(_strip)
	_card_slot = MarginContainer.new()
	for side in ["left", "right"]:
		_card_slot.add_theme_constant_override("margin_" + side, 10)
	_card_slot.add_theme_constant_override("margin_top", 8)
	column.add_child(_card_slot)

	var content := MarginContainer.new()
	content.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 10)
	column.add_child(content)

	_company = CompanyScreen.new()
	_war = WarTableScreen.new()
	_tavern = TavernScreen.new()
	_stronghold = StrongholdScreen.new()
	_screens = {"Company": _company, "War Table": _war, "Stronghold": _stronghold, "Tavern": _tavern}
	for screen in _screens.values():
		content.add_child(screen)

	_news = NewsBar.new()
	column.add_child(_news)
	_feed = NewsFeed.new()
	_feed.bar = _news
	add_child(_feed)
	# The guide's brackets go on top of everything, but never take a click.
	_beacon = Beacon.new()
	_beacon.provider = _guide_rect
	add_child(_beacon)

	_top.tab_selected.connect(_on_tab)
	_strip.navigate.connect(go)
	_top.navigate.connect(go)
	Stronghold.changed.connect(func() -> void:
		_beacon.update.call_deferred()
		_refresh_card())
	_strip.guide_changed.connect(_on_guide)
	_news.navigate.connect(go)
	_news.feed_requested.connect(_feed.toggle)
	_feed.navigate.connect(go)
	_stronghold.navigate.connect(go)
	ItemBridge.item_received.connect(func(item: Dictionary) -> void: Stronghold.add_item(item, Stronghold.local_player))
	ItemBridge.item_missed.connect(func() -> void:
		_news.show_message("Nothing copied. Hover an item in PoE2, then press %s." % ItemBridge.hotkey))
	Stronghold.item_arrived.connect(_on_item_arrived)
	_on_tab("Company")
	_strip.refresh()
	if show_overlay:
		overlay = OverlayWindow.new()
		overlay.covered = Callable(self, "covered")
		overlay.open_link = go
		add_child(overlay)
	if show_title:
		var title := TitleScreen.new()
		title.closed.connect(_on_title_closed)
		add_child(title)
	else:
		_welcome_back.call_deferred()


func _on_title_closed(how: String) -> void:
	match how:
		"continue", "hosting":
			# Straight past the naming (hosting on a first start): the story still comes first.
			if not Settings.intro_seen and _fresh_from_shore():
				_story("Begin")
			else:
				_welcome_back()
		"new":
			_on_tab("Company")
			_story("Begin")
		"joined":
			# A friend's first time: the story first, so they know what this place is.
			if not Settings.intro_seen:
				_story("Join in")
	_beacon.update.call_deferred()


## A game from the shore where nothing happened yet.
func _fresh_from_shore() -> bool:
	var guide := GuideRules.current(Stronghold.state)
	return GuideRules.from_shore(Stronghold.state) and guide.kind == "step" and int(guide.number) == 1


## The story in five pictures; the guide's first step waits behind it.
func _story(last_words: String) -> void:
	var story := StoryIntro.new()
	story.last_words = last_words
	story.finished.connect(func() -> void:
		Settings.set_intro_seen(true)
		go({"tab": "Company"})
		_beacon.update.call_deferred())
	add_child(story)


## True while the title screen or the story covers the game.
func covered() -> bool:
	for child in get_children():
		if child is TitleScreen or child is StoryIntro:
			return true
	return false


## Goes where a link points: {"tab", "fighter", "location", "reports", "expeditions", "building", "empty_plot",
## "library_fighter"}.
func go(link: Dictionary) -> void:
	var tab: String = link.get("tab", "")
	if not _screens.has(tab) or not RevealRules.tab_shown(Stronghold.state, tab):
		return
	_top.select(tab)
	if link.has("fighter"):
		_company.select_fighter(link.fighter)
	if link.has("location"):
		_war.select_location(link.location)
	if link.get("reports", false):
		_war.show_reports()
	if link.get("expeditions", false):
		_war.show_expeditions()
	if link.has("building"):
		_stronghold.select(link.building)
	if link.has("library_fighter"):
		_stronghold.pick_library_fighter(link.library_fighter)
	if link.get("empty_plot", false):
		_stronghold.select_empty_plot()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or covered():
		return
	if event.keycode == KEY_F8 and Stronghold.net_role != "client":
		var index := TEST_SPEEDS.find(Stronghold.time_scale)
		Stronghold.time_scale = TEST_SPEEDS[(index + 1) % TEST_SPEEDS.size()]
		_news.show_message("Test speed x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else "Normal speed", "info")
	elif event.keycode >= KEY_1 and event.keycode <= KEY_4:
		var shown: Array = TopBar.TABS.filter(func(t: String) -> bool: return RevealRules.tab_shown(Stronghold.state, t))
		if event.keycode - KEY_1 < shown.size():
			_top.select(shown[event.keycode - KEY_1])


func _on_tab(tab: String) -> void:
	Settings.visit_tab(tab)
	for screen_name in _screens:
		_screens[screen_name].visible = screen_name == tab
	if tab == "War Table" and Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
		_war.show_reports()
	if _beacon != null:
		_beacon.update.call_deferred()
	_refresh_card()


## Shows the open tab's explanation card, if it has one this player has not seen (IntroCard.pick).
func _refresh_card() -> void:
	if _card_slot == null or _top == null:
		return
	var want := IntroCard.pick(Stronghold.state, _top.current_tab, Settings.seen_cards)
	var have: IntroCard = _card_slot.get_child(0) if _card_slot.get_child_count() > 0 else null
	if have != null and have.key == want and not have.is_queued_for_deletion():
		return
	for child in _card_slot.get_children():
		child.queue_free()
	_card_slot.visible = want != ""
	if want != "":
		_card_slot.add_child(IntroCard.make(want, func(seen: String) -> void:
			Settings.see_card(seen)
			_refresh_card()))


func _on_guide(_guide: Dictionary) -> void:
	_beacon.update.call_deferred()


## Where the guide's beacon goes: the exact control for the current first step. Its tab first, then the
## control once the tab is open. Goals stay calm: the strip names them, nothing blinks.
func _guide_rect() -> Rect2:
	var guide: Dictionary = _strip.guide
	if Settings.guide_hidden or guide.get("kind", "") != "step" or _feed.visible or covered():
		return Rect2()
	for child in get_children():
		if child is Modal:
			return Rect2()
	if guide.id == "item":
		return _top.keycap_rect()
	# Waiting for a warband: nothing to click until their report is in.
	if guide.id == "report" and not Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
		return Rect2()
	var tab: String = guide.link.tab
	if guide.id == "report" and _top.current_tab != tab:
		var chip := _strip.chip_rect("reports")
		if chip.has_area():
			return chip
	if _top.current_tab != tab:
		return _top.tab_rect(tab)
	return _screens[tab].guide_rect(guide.id)


func _on_item_arrived(event: Dictionary) -> void:
	# In co-op only the player who sent the item jumps to it; the other screen stays where it is.
	if str(event.get("by", Stronghold.local_player)) != Stronghold.local_player:
		return
	var upgrade: Dictionary = event.get("upgrade", {})
	if not upgrade.is_empty() and Stronghold.state.fighters.has(upgrade.fighter):
		_company.select_fighter(upgrade.fighter)
	_company.flash_item(event.item_id)


## Welcome back as a ledger: how long you were away, the stores as icons and changes, one tile per kind of
## news (click: go there), and the most useful action from the news as the green button.
const AWAY_TILES := [
	["win", Vector2i(17, 9), "won"], ["loss", Vector2i(36, 21), "lost"], ["upgrade", Vector2i(28, 21), "upgrades"],
	["level", Vector2i(43, 2), "level ups"], ["item", Vector2i(45, 4), "items"], ["built", Vector2i(42, 5), "built"],
	["healed", Vector2i(43, 11), "healed"], ["raid", Vector2i(35, 21), "raids"],
]


func _welcome_back() -> void:
	var away: Dictionary = Stronghold.away_report
	# Rejoining a friend's stronghold after a restart: this PC's own news would only confuse.
	if away.is_empty() or Net.is_guest():
		return
	Stronghold.away_report = {}
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	# The stores: gold and each resource with how much it changed.
	var stores := HBoxContainer.new()
	stores.add_theme_constant_override("separation", 14)
	body.add_child(stores)
	var changes: Dictionary = {"gold": int(away.get("gold", 0))}
	changes.merge(away.get("stores", {}))
	for key in changes:
		var amount := int(changes[key])
		stores.add_child(UiKit.icon_text(Tiles.RESOURCE_ICONS.get(key, Tiles.UNKNOWN), "%+d" % amount if amount != 0 else "0",
			Tiles.GOOD if amount > 0 else (Tiles.WARN if amount < 0 else Tiles.TEXT_DIM), 18, UiKit.BODY,
			"%s: %+d while you were away." % [key.capitalize(), amount]))
	# One tile per kind of news, newest link first.
	var happened: Array = Stronghold.state.news.filter(func(n: Dictionary) -> bool: return int(n.id) >= int(away.first_news))
	var counts := {}
	var links := {}
	for n in happened:
		var kinds: Array = [{"keep": "built", "raid_safe": "raid"}.get(n.kind, n.kind)]
		if str(n.get("action", {}).get("type", "")) == "equip":
			kinds.append("upgrade")
		for kind in kinds:
			counts[kind] = int(counts.get(kind, 0)) + 1
			if not links.has(kind):
				links[kind] = n.get("link", {})
	var tiles := HFlowContainer.new()
	tiles.add_theme_constant_override("h_separation", 6)
	tiles.add_theme_constant_override("v_separation", 6)
	body.add_child(tiles)
	for spec in AWAY_TILES:
		var kind: String = spec[0]
		if not counts.has(kind):
			continue
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var top := UiKit.icon_text(spec[1], str(counts[kind]), Tiles.TEXT, 22, UiKit.LARGE)
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(top)
		var word := UiKit.label(spec[2], UiKit.SMALL, Tiles.TEXT_DIM)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(word)
		var link: Dictionary = links[kind]
		var tile := UiKit.rich_button([col], func() -> void:
			for child in get_children():
				if child is Modal:
					child.close()
			go(link))
		tile.custom_minimum_size = Vector2(92, 64)
		tile.tooltip_text = "Click to go there."
		tiles.add_child(tile)
	if happened.is_empty():
		body.add_child(UiKit.tip(UiKit.label("Nothing else happened", UiKit.BODY, Tiles.TEXT_DIM),
			"Send a warband out before you go next time."))
	# The most useful thing to do now: the action of the most important news, else Got it.
	var best := {}
	for n in happened:
		if not n.get("action", {}).is_empty() and NewsBar.action_possible(n.action) and (best.is_empty()
				or int(UiKit.NEWS_PRIORITY.get(n.kind, 0)) > int(UiKit.NEWS_PRIORITY.get(best.kind, 0))):
			best = n
	var buttons: Array = []
	if not happened.is_empty():
		buttons.append(UiKit.button("All news", func() -> void: _feed.open()))
	if not best.is_empty():
		var action: Dictionary = best.action
		buttons.append(UiKit.primary(str(action.get("label", "Do it")), func() -> void: NewsBar.run_action(action, _news)))
	else:
		buttons.append(UiKit.primary("Got it", func() -> void: pass))
	var title := "Away %s" % UiKit.duration(float(away.seconds))
	var modal := Modal.custom(self, title, body, buttons, Tiles.TIME)
	if away.capped:
		modal.tooltip_text = "The company kept going for the first %d hours." % roundi(Stronghold.OFFLINE_CAP_SECONDS / 3600.0)
