class_name CoopPanel
extends VBoxContainer
## The Play together box (LAN co-op, see Net): your name, then what you can do now. Alone: host this
## stronghold, or join one the game hears on the network (or by its address). Hosting: the address your
## friend joins at and who is here. Joined: whose stronghold this is and Leave.
## While it is open the game listens for hosts on the LAN; it stops when the box closes.

var _name_edit: LineEdit
var _content: VBoxContainer


static func open(from: Node) -> Modal:
	var panel := CoopPanel.new()
	return Modal.custom(from, "Play together", panel, [UiKit.button("Close", func() -> void: pass)], Tiles.COOP)


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(440, 0)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 8)
	add_child(who)
	who.add_child(UiKit.icon(Tiles.PERSON, 20, "Your name: on the items you send and on what you do."))
	_name_edit = LineEdit.new()
	_name_edit.text = Stronghold.local_player if Settings.player_name == "" else Settings.player_name
	_name_edit.placeholder_text = "Your name"
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(200, 0)
	_name_edit.tooltip_text = "Your name: on the items you send and on what you do."
	_name_edit.text_changed.connect(func(text: String) -> void:
		Settings.set_player_name(text)
		if Stronghold.net_role != "client":
			Stronghold.local_player = Stronghold.own_name())
	who.add_child(_name_edit)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	add_child(_content)
	Net.status_changed.connect(_rebuild)
	Net.hosts_changed.connect(_rebuild)
	tree_exiting.connect(func() -> void: Net.listen(false))
	Net.listen(Net.status == "solo")
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Net.listen(Net.status == "solo")
	_name_edit.editable = Net.status == "solo"
	UiKit.clear(_content)
	match Net.status:
		"hosting":
			_hosting()
		"joining":
			_waiting("Joining %s" % Net.address, "Cancel")
		"joined":
			_joined()
		"lost":
			_waiting("%s's stronghold is gone. Trying again every few seconds." % Net.host_name, "Play alone")
		_:
			_alone()
	if Net.last_error != "":
		var why := UiKit.label(Net.last_error, UiKit.SMALL, Tiles.WARN)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(why)


## Alone: join a stronghold the game hears (the green button when there is one), type an address, or host.
func _alone() -> void:
	var heard := Net.found.keys()
	if heard.is_empty():
		_content.add_child(UiKit.icon_text(Tiles.TIME, "Listening for strongholds on this network", Tiles.TEXT_DIM, 16, UiKit.SMALL,
			"A stronghold shows up here when a PC on the same network hosts one.", Tiles.GOLD))
	for ip in heard:
		var host: Dictionary = Net.found[ip]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_content.add_child(row)
		row.add_child(UiKit.icon(Tiles.COOP, 22))
		var words := UiKit.short_label("%s: %s" % [host.name, host.stronghold], UiKit.BODY)
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		words.tooltip_text = "%s hosts %s at %s." % [host.name, host.stronghold, ip]
		words.mouse_filter = MOUSE_FILTER_PASS
		row.add_child(words)
		var go := UiKit.rich_button([Tiles.BEACON_ARROW, "Join"], func() -> void: _join(ip),
			"PrimaryButton" if ip == heard[0] else "")
		if not host.same_build:
			go.disabled = true
			go.tooltip_text = "Another build of the game. Pull the same version on both PCs."
		row.add_child(go)
	var by_address := HBoxContainer.new()
	by_address.add_theme_constant_override("separation", 8)
	_content.add_child(by_address)
	var address := LineEdit.new()
	address.placeholder_text = "Host address, like 192.168.1.20"
	address.text = Settings.last_host
	address.size_flags_horizontal = SIZE_EXPAND_FILL
	address.text_submitted.connect(func(text: String) -> void: _join(text))
	by_address.add_child(address)
	var join := UiKit.button("Join", func() -> void: _join(address.text))
	join.tooltip_text = "Join the stronghold at this address."
	by_address.add_child(join)
	var host := UiKit.rich_button([StrongholdRules.icon("keep", StrongholdRules.keep_level(Stronghold.state)), "Host this stronghold"],
		func() -> void: Net.host(), "" if not heard.is_empty() else "PrimaryButton")
	host.tooltip_text = "Your friend joins your stronghold. This PC keeps the save and runs the time, so leave the game open."
	host.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_content.add_child(host)


func _join(address: String) -> void:
	Net.join(address)


## Hosting: where the friend joins, who is here, and Stop.
func _hosting() -> void:
	var here := Net.my_addresses()
	var at := HBoxContainer.new()
	at.add_theme_constant_override("separation", 8)
	_content.add_child(at)
	at.add_child(UiKit.icon(Tiles.COOP, 22, "", Tiles.GOLD))
	var address := UiKit.label(", ".join(here) if not here.is_empty() else "no network found", UiKit.LARGE, Tiles.GOLD)
	address.tooltip_text = "Your friend opens Play together and joins: this stronghold shows up there, or they type this address."
	address.mouse_filter = MOUSE_FILTER_PASS
	at.add_child(address)
	if Net.friends.is_empty():
		_content.add_child(UiKit.icon_text(Tiles.TIME, "Waiting for your friend", Tiles.TEXT_DIM, 16, UiKit.SMALL, "", Tiles.GOLD))
	for id in Net.friends:
		_content.add_child(UiKit.icon_text(Tiles.PERSON, "%s is here" % Net.friends[id], Tiles.GOOD, 20, UiKit.BODY, "", Tiles.GOOD))
	var stop := UiKit.danger("Stop hosting", func() -> void: Net.stop())
	stop.tooltip_text = "Your friend goes back to their own stronghold. Yours goes on here."
	stop.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_content.add_child(stop)


func _joined() -> void:
	_content.add_child(UiKit.icon_text(Tiles.COOP, "On %s's stronghold" % Net.host_name, Tiles.GOOD, 22, UiKit.LARGE, "", Tiles.GOOD))
	var note := UiKit.label("Everything you do happens there. Your own stronghold waits until you leave.", UiKit.SMALL, Tiles.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(note)
	var leave := UiKit.danger("Leave", func() -> void: Net.stop())
	leave.tooltip_text = "Back to your own stronghold."
	leave.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_content.add_child(leave)


func _waiting(text: String, button_text: String) -> void:
	var row := UiKit.icon_text(Tiles.TIME, text, Tiles.TEXT, 18, UiKit.BODY, "", Tiles.GOLD)
	(row.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(row.get_child(1) as Label).size_flags_horizontal = SIZE_EXPAND_FILL
	_content.add_child(row)
	var stop := UiKit.button(button_text, func() -> void: Net.stop())
	stop.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_content.add_child(stop)
