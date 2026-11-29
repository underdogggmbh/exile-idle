extends Control
## Main screen, top to bottom: the top bar, the status strip (next step, warbands out, what waits),
## the screen of the current tab, and the news bar. Nothing ever pops up over the screens on its own.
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
var _screens := {}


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

	_top.tab_selected.connect(_on_tab)
	_strip.navigate.connect(go)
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
	_welcome_back.call_deferred()


## Goes where a link points: {"tab", "fighter", "location", "reports", "expeditions", "building", "empty_plot",
## "library_fighter"}.
func go(link: Dictionary) -> void:
	var tab: String = link.get("tab", "")
	if not _screens.has(tab):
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
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F8:
		var index := TEST_SPEEDS.find(Stronghold.time_scale)
		Stronghold.time_scale = TEST_SPEEDS[(index + 1) % TEST_SPEEDS.size()]
		_news.show_message("Test speed x%d" % Stronghold.time_scale if Stronghold.time_scale > 1.0 else "Normal speed", "info")
	elif event.keycode >= KEY_1 and event.keycode <= KEY_4:
		_top.select(TopBar.TABS[event.keycode - KEY_1])


func _on_tab(tab: String) -> void:
	for screen_name in _screens:
		_screens[screen_name].visible = screen_name == tab
	if tab == "War Table" and Stronghold.state.reports.any(func(r: Dictionary) -> bool: return not r.read):
		_war.show_reports()


## Points at the tab of the current first step. Goals stay calm.
func _on_guide(guide: Dictionary) -> void:
	if guide.get("kind", "") == "step":
		_top.point_at(guide.link.tab)
	else:
		_top.point_at("")


func _on_item_arrived(event: Dictionary) -> void:
	var upgrade: Dictionary = event.get("upgrade", {})
	if not upgrade.is_empty() and Stronghold.state.fighters.has(upgrade.fighter):
		_company.select_fighter(upgrade.fighter)
	_company.flash_item(event.item_id)


## A short summary when the game was closed for a while.
func _welcome_back() -> void:
	var away: Dictionary = Stronghold.away_report
	if away.is_empty():
		return
	Stronghold.away_report = {}
	var lines: Array = []
	var gone := "You were away for %s." % UiKit.duration(float(away.seconds))
	if away.capped:
		gone += " The company kept going for the first %d hours." % roundi(Stronghold.OFFLINE_CAP_SECONDS / 3600.0)
	lines.append(gone)
	var gold := int(away.gold)
	if gold != 0:
		lines.append("Gold %+d." % gold)
	var happened: Array = Stronghold.state.news.filter(func(n: Dictionary) -> bool: return int(n.id) >= int(away.first_news))
	for i in mini(happened.size(), 5):
		lines.append(happened[i].text)
	if happened.size() > 5:
		lines.append("And %d more in All news." % (happened.size() - 5))
	if happened.is_empty():
		lines.append("Nothing else happened. Send a warband out before you go next time.")
	Modal.inform(self, "Welcome back", lines)
