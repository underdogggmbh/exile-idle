extends Control
## Main screen: the stronghold map on the left, the side panel on the right.
## Items from the Ctrl+B helper (or the paste button) go straight into the stronghold.

var _map: MapView
var _panel: SidePanel


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Tiles.BACKGROUND
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var row := HBoxContainer.new()
	row.set_anchors_preset(PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	_map = MapView.new()
	row.add_child(_map)
	_panel = SidePanel.new()
	_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_panel)

	_map.building_clicked.connect(_panel.select)
	ItemBridge.item_received.connect(_on_item_received)


func _on_item_received(item: Dictionary) -> void:
	var result := Stronghold.add_item(item, Stronghold.local_player)
	if result.get("ok", false):
		_map.selected = result.event.building
		_panel.select(result.event.building)
