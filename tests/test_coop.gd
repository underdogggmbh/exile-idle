extends "res://tests/test_base.gd"
## LAN co-op without a network: the patches (StateSync) and the Stronghold's client mode.
## The real two-PC run is tests/coop_check.sh.
## Run: godot --headless --path . -s res://tests/test_coop.gd


func _run() -> bool:
	var hold: Node = root.get_node("Stronghold")
	_patches(hold)
	_client_mode(hold)
	_host_side(hold)
	return true


func _patches(hold: Node) -> void:
	hold.state = hold.new_state()
	hold.advance(600.0)
	var sync := StateSync.new()
	var first := sync.diff(hold.state)
	var copy := {}
	StateSync.apply_patch(copy, first)
	check("a first patch rebuilds the whole state", StateSync.checksum(copy), StateSync.checksum(hold.state))
	check("nothing changed, nothing to send", sync.diff(hold.state).is_empty(), true)

	var f: Dictionary = hold.state.fighters.values()[0]
	f.wage = float(f.wage) + 1.0
	var one := sync.diff(hold.state)
	check("one fighter changed: only that fighter goes", one.get("split", {}).get("fighters", {}).get("changed", {}).keys(), [f.id])
	check("and nothing else", one.get("set", {}).is_empty() and one.split.size() == 1, true)
	StateSync.apply_patch(copy, one)
	check("the copy follows", StateSync.checksum(copy), StateSync.checksum(hold.state))

	hold.state.fighters.erase(f.id)
	hold.state.gold = 12345.0
	var gone := sync.diff(hold.state)
	check("a removed fighter is named", gone.split.fighters.removed, [f.id])
	check("gold goes as a whole value", gone.set.get("gold", 0.0), 12345.0)
	StateSync.apply_patch(copy, gone)
	check("the copy loses the fighter too", copy.fighters.has(f.id), false)
	check("the copy is the same again", StateSync.checksum(copy), StateSync.checksum(hold.state))

	var packed := StateSync.pack(hold.state)
	check("packing is smaller than the plain bytes", packed.size() < var_to_bytes(hold.state).size(), true)
	check("unpacking gives the state back", StateSync.checksum(StateSync.unpack(packed)), StateSync.checksum(hold.state))
	check("broken bytes give nothing", StateSync.unpack(PackedByteArray([1, 2, 3, 4, 5, 6])), null)


func _client_mode(hold: Node) -> void:
	hold.state = hold.new_state()
	var host_state: Dictionary = hold.state.duplicate(true)
	var sent: Array = []
	hold.mirror_full(host_state.duplicate(true), "Kai")
	hold.forward_action = func(request: int, action: Dictionary) -> void: sent.append([request, action])
	check("joined: client mode", hold.net_role, "client")
	check("the host's name for us", hold.local_player, "Kai")

	var gold := float(hold.state.gold)
	var result: Dictionary = hold.build(0, "lumber_camp")
	check("a click is sent to the host", sent.size(), 1)
	check("and not applied here", hold.state.buildings.has("p0"), false)
	check("the answer is pending", result.get("pending", false), true)
	var later := {}
	hold.when_done(result, func(r: Dictionary) -> void: later.merge(r))
	var notices: Array = []
	hold.notice.connect(func(text: String) -> void: notices.append(text))
	hold.remote_done(int(result.request), {"ok": false, "reason": "Not enough timber."})
	check("the host's answer reaches the waiting screen", later.get("ok", true), false)
	check("a failed answer shows its reason", notices, ["Not enough timber."])

	hold.advance(3600.0)
	check("time does not run on the joining PC", float(hold.state.gold), gold)
	hold.save_game("user://coop_should_not_exist.json")
	check("the joining PC never saves the host's stronghold", FileAccess.file_exists("user://coop_should_not_exist.json"), false)

	# A patch with new news announces only the new entries, and screens rebuild only when the host's did.
	var heard: Array = []
	var rebuilt := [0]
	hold.news_added.connect(func(entry: Dictionary) -> void: heard.append(entry.id))
	hold.changed.connect(func() -> void: rebuilt[0] += 1)
	var news: Array = hold.state.news.duplicate(true)
	var top := int(news[0].id) if not news.is_empty() else 0
	news.push_front({"id": top + 1, "text": "b", "kind": "info", "at": 0.0, "link": {}, "action": {}})
	news.push_front({"id": top + 2, "text": "c", "kind": "info", "at": 0.0, "link": {}, "action": {}})
	hold.mirror_patch({"set": {"news": news, "clock": 99.0}, "split": {}, "changed": false})
	check("new news is announced, oldest first", heard, [top + 1, top + 2])
	check("the clock ticking alone does not rebuild screens", rebuilt[0], 0)
	check("but the clock follows", float(hold.state.clock), 99.0)
	hold.mirror_patch({"set": {"gold": 7.0}, "split": {}, "changed": true})
	check("a real change rebuilds them", rebuilt[0], 1)

	hold.forward_action = Callable()
	var lost: Dictionary = hold.build(0, "farm")
	check("with the host gone a click says so", lost.get("ok", true), false)

	hold.leave_mirror()
	check("leaving: back to playing alone", hold.net_role, "solo")
	check("this PC's name is back", hold.local_player != "Kai", true)


func _host_side(hold: Node) -> void:
	hold.state = hold.new_state()
	hold.net_role = "host"
	hold.local_player = "Ari"
	var notices: Array = []
	hold.notice.connect(func(text: String) -> void: notices.append(text))
	var friend: Dictionary = hold.apply_for({"type": "build", "plot": 99, "kind": "farm"}, "Kai")
	check("a friend's impossible click fails on the host", friend.get("ok", true), false)
	check("without a message on the host's screen", notices.size(), 0)
	hold.apply({"type": "build", "plot": 99, "kind": "farm"})
	check("the host's own failed click still shows why", notices.size(), 1)
	hold.note_joined("Kai")
	check("the host hears who joined", str(hold.state.news[0].text).begins_with("Kai joined"), true)
	var item := PoeItemParser.parse(PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_normal.txt"))[0])
	hold.apply_for({"type": "add_item", "item": item, "by": "Kai"}, "Kai")
	check("news from a friend's action carries their name", hold.state.news[0].get("by", ""), "Kai")
	var second := PoeItemParser.parse(PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_normal.txt"))[1])
	hold.add_item(second, "Ari")
	check("the host's own actions carry the host's name", hold.state.news[0].get("by", ""), "Ari")
	hold.advance(30.0)
	check("news from time passing carries no name", hold.state.news.all(func(n: Dictionary) -> bool:
		return n.has("by") or not n.kind in ["item", "upgrade", "info"] or str(n.text).begins_with("Kai")), true)
	hold.net_role = "solo"
