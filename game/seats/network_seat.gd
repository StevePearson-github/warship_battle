class_name NetworkSeat
extends Seat
## Remote human (or remote AI) reached through a NetTransport.
## Messages are buffered so arrival order relative to our awaits never matters.

signal _inbox_changed

var transport: NetTransport
var their_commit := ""
var my_salt := ""
var reported_results: Array = []   ## ShotResults they told us about our shots
var _inbox: Array[Dictionary] = []
var _aborted := false


func _init(p_transport: NetTransport, p_name := "Opponent") -> void:
	transport = p_transport
	display_name = p_name
	transport.message_received.connect(_on_message)
	transport.connection_lost.connect(_on_lost)


func kind() -> int:
	return Kind.NETWORK


func setup_fleet() -> Board:
	return null  # remote fleet stays secret


func prepare(local_board: Board) -> bool:
	my_salt = CommitReveal.new_salt()
	transport.send({"t": "commit", "h": CommitReveal.commit(local_board, my_salt)})
	var msg := await _take("commit")
	if msg.is_empty():
		return false
	their_commit = str(msg.get("h", ""))
	return true


func choose_target(_k: TargetKnowledge) -> Vector2i:
	var msg := await _take("fire")
	if msg.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(msg.get("x", -1)), int(msg.get("y", -1)))


func resolve_shot(cell: Vector2i) -> ShotResult:
	transport.send({"t": "fire", "x": cell.x, "y": cell.y})
	var msg := await _take("result")
	if msg.is_empty():
		return null
	var r := ShotResult.from_dict(msg)
	if r.cell != cell:
		r.invalid = true
	reported_results.append(r)
	return r


func notify_result(result: ShotResult) -> void:
	# Our local seat resolved their shot; tell them how it went.
	var d := result.to_dict()
	d["t"] = "result"
	transport.send(d)


func finish(local_board: Board) -> Array[String]:
	transport.send({"t": "reveal", "layout": local_board.layout_to_dict(), "salt": my_salt})
	var msg := await _take("reveal", 10.0)
	var problems: Array[String] = []
	if msg.is_empty():
		problems.append("opponent did not reveal their fleet")
		return problems
	var layout: Dictionary = msg.get("layout", {})
	var salt := str(msg.get("salt", ""))
	if not CommitReveal.verify_commit(layout, salt, their_commit):
		problems.append("revealed fleet does not match the committed fleet")
		return problems
	board = Board.from_layout(layout)
	problems.append_array(CommitReveal.audit(layout, reported_results))
	return problems


func cancel() -> void:
	_aborted = true
	_inbox_changed.emit()


const SEAT_TYPES := ["commit", "fire", "result", "reveal"]


## Stop listening to the transport (call when the match ends).
func detach() -> void:
	if transport.message_received.is_connected(_on_message):
		transport.message_received.disconnect(_on_message)
	if transport.connection_lost.is_connected(_on_lost):
		transport.connection_lost.disconnect(_on_lost)


func _on_message(msg: Dictionary) -> void:
	if msg.get("t") in SEAT_TYPES:
		_inbox.append(msg)
		_inbox_changed.emit()


func _on_lost(_reason: String) -> void:
	cancel()


## Wait for the next message of a type. Empty dict on abort/timeout.
func _take(type: String, timeout := 0.0) -> Dictionary:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while true:
		for i in _inbox.size():
			if _inbox[i].get("t") == type:
				return _inbox.pop_at(i)
		if _aborted:
			return {}
		if timeout > 0.0:
			if Time.get_ticks_msec() >= deadline:
				return {}
			var tree := Engine.get_main_loop() as SceneTree
			tree.create_timer(0.25).timeout.connect(func(): _inbox_changed.emit(), CONNECT_ONE_SHOT)
		await _inbox_changed
	return {}
