class_name LanTransport
extends NetTransport
## Direct LAN play over ENet, plus UDP broadcast discovery of hosts.

const GAME_PORT := 24680
const BEACON_PORT := 24681
const DROP_GRACE := 30.0

var peer: ENetMultiplayerPeer
var peer_name := "Opponent"
var _beacon: PacketPeerUDP
var _beacon_timer := 0.0
var _my_name := ""
var _remote_id := 0
var _outbox: Array[Dictionary] = []
var _dropped_at := -1.0
var _closed := false
var _host_addr := ""


func host(my_name: String) -> Error:
	is_host = true
	_my_name = my_name
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, 1)
	if err != OK:
		return err
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", BEACON_PORT)
	connected.emit()
	status_changed.emit("Hosting on %s:%d — waiting for opponent" % [local_ip(), GAME_PORT])
	return OK


func join(address: String, my_name: String) -> Error:
	is_host = false
	_my_name = my_name
	_host_addr = address
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(address, GAME_PORT)
	if err != OK:
		return err
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	status_changed.emit("Connecting to %s…" % address)
	return OK


static func local_ip() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			return ip
	return "127.0.0.1"


func send(msg: Dictionary) -> void:
	if _remote_id == 0:
		_outbox.append(msg)
		return
	peer.set_target_peer(_remote_id)
	peer.set_transfer_mode(MultiplayerPeer.TRANSFER_MODE_RELIABLE)
	peer.put_packet(JSON.stringify(msg).to_utf8_buffer())


func close() -> void:
	_closed = true
	if peer:
		peer.close()
	if _beacon:
		_beacon.close()


func _process(delta: float) -> void:
	if _closed or peer == null:
		return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var data = _decode(peer.get_packet().get_string_from_utf8())
		if data != null:
			if data.get("t") == "lan_hello":
				peer_name = str(data.get("name", "Opponent"))
				peer_joined.emit()
			else:
				message_received.emit(data)
	if is_host and _beacon and _remote_id == 0:
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = 1.0
			_beacon.put_packet(JSON.stringify({"wb": PROTOCOL_VERSION, "name": _my_name, "port": GAME_PORT}).to_utf8_buffer())
	if _dropped_at > 0.0 and Time.get_ticks_msec() / 1000.0 - _dropped_at > DROP_GRACE:
		_dropped_at = -1.0
		_closed = true
		connection_lost.emit("opponent disconnected")
	if not is_host and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and _remote_id == 0 and _dropped_at < 0.0:
		_closed = true
		connection_lost.emit("could not connect to host")


func _on_peer_connected(id: int) -> void:
	_remote_id = id
	var was_dropped := _dropped_at > 0.0
	_dropped_at = -1.0
	if not is_host:
		connected.emit()
	send({"t": "lan_hello", "name": _my_name})
	while not _outbox.is_empty():
		send(_outbox.pop_front())
	if was_dropped:
		status_changed.emit("Opponent reconnected")


func _on_peer_disconnected(id: int) -> void:
	if id != _remote_id:
		return
	_remote_id = 0
	_dropped_at = Time.get_ticks_msec() / 1000.0
	peer_left.emit()
	status_changed.emit("Opponent connection dropped — waiting…")
	if not is_host:
		# Try to reconnect to the same host.
		if _host_addr != "":
			peer.close()
			peer = ENetMultiplayerPeer.new()
			peer.create_client(_host_addr, GAME_PORT)
			peer.peer_connected.connect(_on_peer_connected)
			peer.peer_disconnected.connect(_on_peer_disconnected)
