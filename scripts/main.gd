extends Control
## Main screen: the top bar, then either the company (fighters and armory) or the stronghold map.
## Items from the Ctrl+B helper (or the paste button) land in the armory.

var _top: TopBar
var _company: CompanyScreen
var _stronghold: Control


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Tiles.BACKGROUND
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var column := VBoxContainer.new()
	column.set_anchors_preset(PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)

	_top = TopBar.new()
	column.add_child(_top)

	var content := MarginContainer.new()
	content.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 12)
	column.add_child(content)

	_company = CompanyScreen.new()
	content.add_child(_company)
	_stronghold = _stronghold_view()
	_stronghold.visible = false
	content.add_child(_stronghold)

	_top.tab_selected.connect(_on_tab)
	ItemBridge.item_received.connect(func(item: Dictionary) -> void: Stronghold.add_item(item, Stronghold.local_player))
	Stronghold.item_arrived.connect(_on_item_arrived)


func _on_tab(tab: String) -> void:
	_company.visible = tab == "Company"
	_stronghold.visible = tab == "Stronghold"


func _on_item_arrived(event: Dictionary) -> void:
	var upgrade: Dictionary = event.get("upgrade", {})
	if upgrade.is_empty():
		_top.show_notice("%s arrived in the armory." % event.name)
		return
	var fighter_name: String = Stronghold.state.fighters[upgrade.fighter].name.split(" ")[0]
	_top.show_notice("%s arrived: +%d%% power for %s" % [event.name, roundi(upgrade.gain * 100.0), fighter_name])
	_company.select_fighter(upgrade.fighter)


func _stronghold_view() -> Control:
	var center := CenterContainer.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)
	var note := UiKit.label("The stronghold gets its real buildings in the next update: construction, workers, tavern, forge and more.", 15, Tiles.TEXT_DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	var map := MapView.new()
	map.CELL = Tiles.SIZE * 2
	map.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(map)
	return center
