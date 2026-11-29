extends SceneTree
## One side of the two-PC co-op test: run one copy as the host and one as the joining PC (tests/run_all.sh
## does both, see tests/coop_check.sh). The joining PC builds, sends an item, tries something that cannot
## work, checks that its mirror matches the host's checksum after each answer, watches the clock tick and
## leaves. The host checks that the friend's build and item landed in its own state with the friend's name.
##
##   godot --headless --path . -s res://tests/coop_peer.gd -- --role=host --port=47920
##   godot --headless --path . -s res://tests/coop_peer.gd -- --role=join --port=47920
## The exit code is the number of failed checks.

const FRIEND := "Kai"

var failures := 0
var _role := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.trim_prefix("--role=")
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var net: Node = root.get_node("Net")
	var hold: Node = root.get_node("Stronghold")
	var settings: Node = root.get_node("Settings")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			net.port = int(arg.trim_prefix("--port="))
	if _role == "host":
		await _host(net, hold)
	else:
		settings.player_name = FRIEND
		await _join(net, hold)
	print("\n%s %s: %d failed checks" % ["FAIL" if failures else "OK", _role, failures])
	net.leave()
	quit(failures)


func _host(net: Node, hold: Node) -> void:
	net.verify = true
	hold.local_player = "Ari"
	hold.state.gold = 5000.0
	check("hosting starts", net.host(), OK)
	check("a friend joins", await _wait(func() -> bool: return net.friends.size() == 1, 20.0), true)
	check("the friend's name", net.friends.values()[0] if not net.friends.is_empty() else "", FRIEND)
	check("the friend leaves again", await _wait(func() -> bool: return net.friends.is_empty(), 40.0), true)
	var s: Dictionary = hold.state
	check("the friend's lumber camp stands on the host", s.buildings.get("p0", {}).get("kind", ""), "lumber_camp")
	var theirs: Array = s.armory.values().filter(func(i: Dictionary) -> bool: return i.get("by", "") == FRIEND)
	check("the friend's item is in the host's armory", theirs.size(), 1)
	check("joined and left are in the news", s.news.filter(func(n: Dictionary) -> bool:
		return str(n.text).begins_with(FRIEND)).size(), 2)
	check("news from the friend's actions carry their name", s.news.any(func(n: Dictionary) -> bool:
		return n.get("by", "") == FRIEND and n.kind in ["item", "upgrade"]), true)


func _join(net: Node, hold: Node) -> void:
	var notices: Array = []
	hold.notice.connect(func(text: String) -> void: notices.append(text))
	var news: Array = []
	hold.news_added.connect(func(entry: Dictionary) -> void: news.append(entry))
	# The host may still be starting: try until it answers.
	var joined := false
	for attempt in 10:
		net.join("127.0.0.1")
		if await _wait(func() -> bool: return net.status == "joined", 3.0):
			joined = true
			break
	check("joined the host", joined, true)
	if not joined:
		return
	check("this PC mirrors", hold.net_role, "client")
	check("the host knows us by our name", hold.local_player, FRIEND)
	check("the mirror matches the host after joining", StateSync.checksum(hold.state), net.last_checksum)

	# A build goes to the host; the answer comes after the change.
	var build: Dictionary = hold.build(0, "lumber_camp")
	check("an action is sent, not applied here", build.get("pending", false), true)
	var answer: Dictionary = await _answer(hold, build)
	check("the host built it", answer.get("ok", false), true)
	check("the building is in the mirror", hold.state.buildings.get("p0", {}).get("kind", ""), "lumber_camp")
	check("the mirror matches the host after a build", StateSync.checksum(hold.state), net.last_checksum)

	# Something that cannot work: the reason comes back as a notice here.
	var bad: Dictionary = await _answer(hold, hold.build(99, "farm"))
	check("an impossible build fails", bad.get("ok", true), false)
	check("its reason shows here", notices.size() >= 1, true)

	# An item from this PC's Ctrl+B.
	var arrived: Array = []
	hold.item_arrived.connect(func(event: Dictionary) -> void: arrived.append(event))
	var item := _wearable()
	var sent: Dictionary = await _answer(hold, hold.add_item(item, hold.local_player))
	check("the item arrived", sent.get("ok", false), true)
	var item_id := str(sent.get("event", {}).get("item_id", ""))
	check("it is in the mirror's armory", hold.state.armory.has(item_id), true)
	check("found by this player", hold.state.armory.get(item_id, {}).get("by", ""), FRIEND)
	check("the arrival is announced here", arrived.size(), 1)
	check("its news came over", news.any(func(n: Dictionary) -> bool: return n.kind in ["item", "upgrade"]), true)
	check("the mirror matches the host after an item", StateSync.checksum(hold.state), net.last_checksum)

	# Time runs on the host only; the mirror's clock follows it.
	var clock := float(hold.state.clock)
	hold.advance(500.0)
	check("time does not run here", float(hold.state.clock), clock)
	await _wait(func() -> bool: return float(hold.state.clock) >= clock + 1.5, 5.0)
	check("the host's clock comes over", float(hold.state.clock) >= clock + 1.5, true)

	net.leave()
	check("back to playing alone", hold.net_role, "solo")
	check("this PC's own stronghold is back", hold.state.buildings.has("p0"), false)
	await _wait(func() -> bool: return false, 0.5)


## Waits for the host's answer to a forwarded action.
func _answer(hold: Node, result: Dictionary) -> Dictionary:
	var box := {}
	hold.when_done(result, func(r: Dictionary) -> void:
		box.merge(r)
		box.done = true)
	await _wait(func() -> bool: return box.has("done"), 10.0)
	return box


func _wearable() -> Dictionary:
	for text in PoeItemParser.split_items(FileAccess.get_file_as_string("res://tests/fixtures/items_normal.txt")):
		var item := PoeItemParser.parse(text)
		if CompanyRules.is_wearable(item):
			return item
	return {}


func _wait(condition: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > until:
			return false
		await process_frame
	return true


func check(label: String, got: Variant, expected: Variant) -> void:
	var same: bool = typeof(got) == typeof(expected) and got == expected
	if not same:
		failures += 1
		print("  FAIL %s: got %s, expected %s" % [label, got, expected])
	else:
		print("  ok   %s" % label)
