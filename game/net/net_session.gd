class_name NetSession
extends Node
## Pre-match handshake over a NetTransport: exchange names and versions, then
## the host picks who fires first. Also coordinates rematches.

signal match_ready(local_first: bool)
signal status(text: String)
signal failed(reason: String)
signal opponent_joined(name: String)

var transport: NetTransport
var my_name := "Admiral"
var opponent_name := "Opponent"
var _got_hello := false
var _want_rematch_local := false
var _want_rematch_remote := false


func _init(p_transport: NetTransport, p_name: String) -> void:
	transport = p_transport
	my_name = p_name


func _ready() -> void:
	transport.message_received.connect(_on_msg)
	transport.peer_joined.connect(_on_peer_joined)
	transport.connection_lost.connect(func(r): failed.emit(r))
	transport.status_changed.connect(func(t): status.emit(t))


func _on_peer_joined() -> void:
	if not transport.is_host:
		_send_hello()


func _send_hello() -> void:
	transport.send({"t": "hello", "name": my_name, "v": NetTransport.PROTOCOL_VERSION})


func _on_msg(m: Dictionary) -> void:
	match m.get("t"):
		"hello":
			if int(m.get("v", 0)) != NetTransport.PROTOCOL_VERSION:
				failed.emit("opponent is running an incompatible version")
				return
			opponent_name = str(m.get("name", "Opponent")).substr(0, 20)
			opponent_joined.emit(opponent_name)
			if transport.is_host and not _got_hello:
				_got_hello = true
				_send_hello()
				_start()
			_got_hello = true
		"start":
			if not transport.is_host:
				match_ready.emit(not bool(m.get("host_first", true)))
		"rematch":
			_want_rematch_remote = true
			status.emit("%s wants a rematch" % opponent_name)
			_check_rematch()


func _start() -> void:
	var host_first := randi() % 2 == 0
	transport.send({"t": "start", "host_first": host_first})
	match_ready.emit(host_first)


func request_rematch() -> void:
	_want_rematch_local = true
	transport.send({"t": "rematch"})
	status.emit("Waiting for %s…" % opponent_name)
	_check_rematch()


func _check_rematch() -> void:
	if _want_rematch_local and _want_rematch_remote:
		_want_rematch_local = false
		_want_rematch_remote = false
		if transport.is_host:
			_start()
