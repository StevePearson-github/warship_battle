class_name RelayTransport
extends NetTransport
## Internet play through the Warship Battle relay server (server/).
## Rooms are joined by a 4-character code; drops auto-resume with a token.

enum State { IDLE, CONNECTING, IN_ROOM, RECONNECTING, CLOSED }

var url := ""
var room_code := ""
var peer_name := ""
var state := State.IDLE
var _ws := WebSocketPeer.new()
var _token := ""
var _pending_op: Dictionary = {}
var _outbox: Array[Dictionary] = []
var _ws_open := false
var _retry_at := 0.0
var _reconnect_deadline := 0.0
var _ping_timer := 0.0
var _peer_present := false

const RESUME_WINDOW := 60.0


## Create a new room. Emits status_changed with the code once ready.
func host(p_url: String, my_name: String) -> void:
	is_host = true
	url = p_url
	_pending_op = {"op": "create", "name": my_name, "v": PROTOCOL_VERSION}
	_open()


func join(p_url: String, code: String, my_name: String) -> void:
	is_host = false
	url = p_url
	room_code = code.strip_edges().to_upper()
	_pending_op = {"op": "join", "code": room_code, "name": my_name, "v": PROTOCOL_VERSION}
	_open()


func _open() -> void:
	_ws = WebSocketPeer.new()
	_ws.heartbeat_interval = 10.0
	var err := _ws.connect_to_url(url)
	if err != OK:
		_fail("could not reach relay server (%s)" % error_string(err))
		return
	state = State.CONNECTING if state != State.RECONNECTING else State.RECONNECTING
	_ws_open = false
	status_changed.emit("Connecting to %s…" % url)


func send(msg: Dictionary) -> void:
	if state == State.IN_ROOM and _ws_open:
		_ws.send_text(JSON.stringify({"op": "relay", "msg": msg}))
	else:
		_outbox.append(msg)


func close() -> void:
	if _ws_open:
		_ws.send_text(JSON.stringify({"op": "leave"}))
		_ws.close(1000, "bye")
	state = State.CLOSED


func _process(delta: float) -> void:
	if state == State.IDLE or state == State.CLOSED:
		return
	if state == State.RECONNECTING and not _ws_open and _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		var now := Time.get_ticks_msec() / 1000.0
		if now > _reconnect_deadline:
			_fail("connection to the relay was lost")
			return
		if now >= _retry_at:
			_retry_at = now + 2.0
			_pending_op = {"op": "resume", "code": room_code, "token": _token}
			_open()
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_open:
			_ws_open = true
			_ws.send_text(JSON.stringify(_pending_op))
		while _ws.get_available_packet_count() > 0:
			var data = _decode(_ws.get_packet().get_string_from_utf8())
			if data != null:
				_handle(data)
		_ping_timer += delta
		if _ping_timer > 15.0:
			_ping_timer = 0.0
			_ws.send_text('{"op":"ping"}')
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_open := _ws_open
		_ws_open = false
		if state == State.IN_ROOM and _token != "":
			state = State.RECONNECTING
			_reconnect_deadline = Time.get_ticks_msec() / 1000.0 + RESUME_WINDOW
			_retry_at = 0.0
			status_changed.emit("Connection dropped — reconnecting…")
		elif state == State.RECONNECTING:
			pass
		elif not was_open:
			_fail("could not connect to relay server at %s" % url)
		else:
			_fail("relay closed the connection (%s)" % _ws.get_close_reason())


func _handle(d: Dictionary) -> void:
	match str(d.get("op", "")):
		"created":
			room_code = str(d.code)
			_token = str(d.token)
			state = State.IN_ROOM
			connected.emit()
			status_changed.emit("Room %s — waiting for opponent" % room_code)
		"joined":
			_token = str(d.token)
			peer_name = str(d.get("peer", "Opponent"))
			state = State.IN_ROOM
			connected.emit()
			_peer_present = true
			peer_joined.emit()
		"peer_joined":
			peer_name = str(d.get("peer", "Opponent"))
			_peer_present = true
			peer_joined.emit()
		"resumed":
			state = State.IN_ROOM
			status_changed.emit("Reconnected")
			_flush()
		"peer_left":
			peer_left.emit()
			status_changed.emit("Opponent connection dropped — waiting…")
		"peer_resumed":
			status_changed.emit("Opponent reconnected")
		"peer_gone":
			_fail("opponent left the game")
		"msg":
			var m = d.get("msg")
			if m is Dictionary:
				message_received.emit(m)
		"error":
			_fail(str(d.get("reason", "relay error")))
		"pong":
			pass
	if state == State.IN_ROOM:
		_flush()


func _flush() -> void:
	while not _outbox.is_empty() and _ws_open:
		_ws.send_text(JSON.stringify({"op": "relay", "msg": _outbox.pop_front()}))


func _fail(reason: String) -> void:
	if state == State.CLOSED:
		return
	state = State.CLOSED
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close()
	connection_lost.emit(reason)
