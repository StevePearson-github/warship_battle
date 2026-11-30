class_name LoopbackTransport
extends NetTransport
## In-memory transport pair for tests. Delivers on the next frame.

var other: LoopbackTransport
var tamper: Callable


static func make_pair() -> Array:
	var a := LoopbackTransport.new()
	var b := LoopbackTransport.new()
	a.other = b
	b.other = a
	a.is_host = true
	return [a, b]


func send(msg: Dictionary) -> void:
	var copy: Dictionary = JSON.parse_string(JSON.stringify(msg))
	if tamper.is_valid():
		copy = tamper.call(copy)
	other._deliver.call_deferred(copy)


func _deliver(msg: Dictionary) -> void:
	message_received.emit(msg)
