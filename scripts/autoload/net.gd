extends Node
## LAN co-op. Available as "Net".
##
## One PC hosts: it keeps the one save, runs the game's time and applies every action, its own and the
## friend's. The other PC joins: it shows a mirror of the host's state and sends each click to the host as the
## same Stronghold.apply() action. The host answers with the result and sends what changed (StateSync patches):
## right after every change, and once a second for the clock, gold and stores.
##
## Finding each other: while hosting, the host calls out on the LAN every two seconds (a small UDP broadcast).
## While the Play together panel is open, the other PC listens and lists the hosts it hears, one click to join.
## Typing the host's address works too. Lost hosts are retried every few seconds.
##
## After a restart the title screen offers to pick the session up again (resume_mode, resume).
## Command line for tests: `-- --host` or `-- --join 192.168.1.20`, and `--port=N` to use another port.

signal status_changed
signal hosts_changed

const PORT := 47812
const DISCOVERY_PORT := 47813
## Bump when the messages change, so two different builds refuse each other with a clear reason.
const PROTOCOL := 1
const MAX_FRIENDS := 3
const HEARTBEAT_SECONDS := 1.0
const CALL_OUT_SECONDS := 2.0
const RETRY_SECONDS := 3.0
const FORGET_HOST_SECONDS := 7.0

## solo, hosting, joining (first try), joined, lost (the host went away; retrying).
var status := "solo"
## The host's address this PC joined or tries to join.
var address := ""
## On the joining PC: the host player's name.
var host_name := ""
## On the host: peer id -> player name of everyone who joined.
var friends := {}
## Hosts heard on the LAN: address -> {"name", "stronghold", "friends", "seen"}.
var found := {}
## Why the last host or join did not work, for the panel.
var last_error := ""
## Tests: the host adds a checksum of its state to every patch.
var verify := false
## On the joining PC: the host's checksum that came with the last patch.
var last_checksum := ""
var port := PORT

var _sync := StateSync.new()
var _beat := 0.0
var _call_out := 0.0
var _retry := 0.0
var _changed := false
var _flush_queued := false
var _caller := PacketPeerUDP.new()
var _listener := PacketPeerUDP.new()
var _listening := false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	Stronghold.changed.connect(func() -> void:
		_changed = true
		_queue_flush())
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
	if "--host" in args:
		host.call_deferred()
	elif "--join" in args:
		var i := args.find("--join")
		join.call_deferred(args[i + 1] if i + 1 < args.size() else "127.0.0.1")


## The LAN session this PC was in when the game last closed: "host", "join" or "".
func resume_mode() -> String:
	if Settings.coop_mode == "join" and Settings.last_host != "":
		return "join"
	if Settings.coop_mode == "host":
		return "host"
	return ""


## Picks that session up again (the title screen's Continue): host again, or keep trying the last host
## every few seconds until it answers.
func resume() -> void:
	match resume_mode():
		"host":
			host()
		"join":
			leave()
			Stronghold.save_game()
			address = Settings.last_host
			status = "lost"
			_retry = 0.0
			status_changed.emit()


func _process(delta: float) -> void:
	if _listening:
		_listen()
	match status:
		"hosting":
			_beat += delta
			if _beat >= HEARTBEAT_SECONDS:
				_beat = 0.0
				_flush()
			_call_out -= delta
			if _call_out <= 0.0:
				_call_out = CALL_OUT_SECONDS
				_send_call_out()
		"lost":
			_retry -= delta
			if _retry <= 0.0:
				_retry = RETRY_SECONDS
				_connect_to(address)


func _test_run() -> bool:
	return "-s" in OS.get_cmdline_args() or "--script" in OS.get_cmdline_args()


func is_host() -> bool:
	return status == "hosting"


func is_guest() -> bool:
	return status in ["joining", "joined", "lost"]


## The addresses other PCs on the LAN can join this one at.
func my_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		out.append(ip)
	return out


# --- Hosting -------------------------------------------------------------------

## Starts hosting this PC's stronghold. Returns OK or why not.
func host() -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_FRIENDS)
	if err != OK:
		last_error = "Could not open port %d: %s. Is another copy of the game hosting?" % [port, error_string(err)]
		status_changed.emit()
		return err
	multiplayer.multiplayer_peer = peer
	last_error = ""
	status = "hosting"
	friends.clear()
	_sync.reset()
	_caller.close()
	_caller.set_broadcast_enabled(true)
	_caller.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_call_out = 0.0
	Stronghold.net_role = "host"
	if not _test_run():
		Settings.set_coop_mode("host")
	print("net: hosting on port %d" % port)
	status_changed.emit()
	return OK


func _send_call_out() -> void:
	var note := {"game": "exile-idle", "protocol": PROTOCOL, "name": Stronghold.local_player,
		"stronghold": str(Stronghold.state.get("name", "")), "friends": friends.size(), "port": port}
	_caller.put_packet(JSON.stringify(note).to_utf8_buffer())


func _on_peer_connected(id: int) -> void:
	print("net: peer_connected %d" % id)


func _on_peer_disconnected(id: int) -> void:
	print("net: peer_disconnected %d" % id)
	if friends.has(id):
		var who: String = friends[id]
		friends.erase(id)
		Stronghold.note_left(who)
		status_changed.emit()


## A joining PC says hello with its player name. The host answers with the whole state.
@rpc("any_peer", "reliable")
func _hello(player: String, protocol: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_refused.rpc_id(id, "The two PCs run different builds of the game. Pull the same version on both.")
		return
	player = player.strip_edges().left(20)
	if player == "":
		player = "Friend"
	while player == Stronghold.local_player or player in friends.values():
		player += " 2"
	# Everyone already here is brought up to date, so the patches that follow fit the new PC too.
	_flush(true)
	friends[id] = player
	var packed := StateSync.pack(Stronghold.state)
	_welcome.rpc_id(id, Stronghold.local_player, player, packed, StateSync.checksum(Stronghold.state) if verify else "")
	Stronghold.note_joined(player)
	status_changed.emit()


## An action from a joining PC: applied here like our own, then the change goes out before the answer,
## so the answer finds the new state already there.
@rpc("any_peer", "reliable")
func _action(request: int, action: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not friends.has(id):
		return
	var result := Stronghold.apply_for(action, friends[id])
	_flush(true)
	_result.rpc_id(id, request, result)


func _queue_flush() -> void:
	if status != "hosting" or friends.is_empty() or _flush_queued:
		return
	_flush_queued = true
	_flush.call_deferred()


## Sends what changed to everyone who joined. force: look even with nobody here (keeps the baseline fresh).
func _flush(force: bool = false) -> void:
	_flush_queued = false
	if status != "hosting" or (friends.is_empty() and not force):
		return
	var patch := _sync.diff(Stronghold.state)
	if patch.is_empty() or friends.is_empty():
		_changed = false
		return
	# Only changes the host's screens reacted to make the joining screens rebuild; the clock ticking does not.
	patch.changed = _changed
	_changed = false
	if verify:
		patch.checksum = StateSync.checksum(Stronghold.state)
	var packed := StateSync.pack(patch)
	for id in friends:
		_patch.rpc_id(id, packed)


# --- Joining -------------------------------------------------------------------

## Joins the stronghold hosted at this address. This PC's own save is kept as it is and comes back on leave().
func join(ip: String) -> Error:
	leave()
	ip = ip.strip_edges()
	if ip == "":
		last_error = "Type the host's address, like 192.168.1.20."
		status_changed.emit()
		return ERR_INVALID_PARAMETER
	Stronghold.save_game()
	address = ip
	status = "joining"
	if not _test_run():
		Settings.set_last_host(ip)
	var err := _connect_to(ip)
	if err != OK:
		status = "solo"
		last_error = "Could not try %s: %s" % [ip, error_string(err)]
	status_changed.emit()
	return err


func _connect_to(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err


func _on_connected() -> void:
	print("net: connected_to_server")
	_hello.rpc_id(1, Stronghold.own_name(), PROTOCOL)


func _on_connection_failed() -> void:
	print("net: connection_failed")
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if status == "joining":
		status = "solo"
		last_error = "No stronghold answered at %s. Is it hosting, and on the same network?" % address
		status_changed.emit()


func _on_server_gone() -> void:
	print("net: server_disconnected")
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if status == "joined":
		status = "lost"
		_retry = RETRY_SECONDS
		Stronghold.forward_action = Callable()
		Stronghold.notice.emit("The host is gone. Retrying every few seconds; nothing you see changes meanwhile.")
		status_changed.emit()


@rpc("authority", "reliable")
func _welcome(host_player: String, your_name: String, data: PackedByteArray, checksum: String) -> void:
	var state: Variant = StateSync.unpack(data)
	if not state is Dictionary:
		_refused("The host's stronghold did not arrive in one piece. Try joining again.")
		return
	host_name = host_player
	last_checksum = checksum
	last_error = ""
	var was_lost := status == "lost"
	status = "joined"
	if not _test_run():
		Settings.set_coop_mode("join")
		Settings.set_last_host(address, host_player)
	Stronghold.forward_action = _send_action
	Settings.start_joined_news(int(state.news[0].id) if not state.get("news", []).is_empty() else 0)
	Stronghold.mirror_full(state, your_name)
	print("net: joined %s as %s" % [host_player, your_name])
	if was_lost:
		Stronghold.notice.emit("Back with %s." % host_player)
	status_changed.emit()


@rpc("authority", "reliable")
func _patch(data: PackedByteArray) -> void:
	var patch: Variant = StateSync.unpack(data)
	if not patch is Dictionary or status != "joined":
		return
	last_checksum = str(patch.get("checksum", ""))
	Stronghold.mirror_patch(patch)


@rpc("authority", "reliable")
func _result(request: int, result: Dictionary) -> void:
	Stronghold.remote_done(request, result)


@rpc("authority", "reliable")
func _refused(reason: String) -> void:
	last_error = reason
	leave()
	Stronghold.notice.emit(reason)


func _send_action(request: int, action: Dictionary) -> void:
	_action.rpc_id(1, request, action)


# --- Leaving -------------------------------------------------------------------

## Stop hosting, Leave or Play alone: back to playing alone, also after the next restart.
func stop() -> void:
	if not _test_run():
		Settings.set_coop_mode("")
	leave()


## Back to playing alone. A joining PC gets its own save back; a host keeps playing its stronghold.
func leave() -> void:
	var was_guest := is_guest()
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_caller.close()
	friends.clear()
	host_name = ""
	var was := status
	status = "solo"
	if was_guest:
		Stronghold.leave_mirror()
	elif Stronghold.net_role == "host":
		Stronghold.net_role = "solo"
	if was != "solo":
		status_changed.emit()


# --- Finding hosts on the LAN --------------------------------------------------------

## Listens for hosts calling out on the LAN while the Play together panel is open.
func listen(on: bool) -> void:
	if on == _listening:
		return
	_listening = on
	if on:
		_listener.close()
		# Another copy of the game on this PC may listen already: then this one just hears nothing.
		if _listener.bind(DISCOVERY_PORT) != OK:
			_listening = false
	else:
		_listener.close()


func _listen() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var moved := false
	while _listener.get_available_packet_count() > 0:
		var packet := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		var note: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not note is Dictionary or note.get("game", "") != "exile-idle" or ip in my_addresses():
			continue
		if not found.has(ip):
			moved = true
		found[ip] = {"name": str(note.get("name", "?")), "stronghold": str(note.get("stronghold", "")),
			"friends": int(note.get("friends", 0)), "same_build": int(note.get("protocol", 0)) == PROTOCOL, "seen": now}
	for ip in found.keys():
		if now - float(found[ip].seen) > FORGET_HOST_SECONDS:
			found.erase(ip)
			moved = true
	if moved:
		hosts_changed.emit()
