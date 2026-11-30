class_name NetTransport
extends Node
## Abstract message pipe between two game clients (relay WebSocket or LAN ENet).
## Messages are JSON-able Dictionaries.

signal connected                       ## our link is up (to relay or LAN peer)
signal peer_joined                      ## opponent present
signal peer_left                        ## opponent dropped (may reconnect)
signal message_received(msg: Dictionary)
signal connection_lost(reason: String)  ## unrecoverable
signal status_changed(text: String)

const PROTOCOL_VERSION := 1

var is_host := false


func send(_msg: Dictionary) -> void:
	pass


func close() -> void:
	pass


func _decode(text: String) -> Variant:
	var data = JSON.parse_string(text)
	return data if data is Dictionary else null
