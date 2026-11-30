class_name LanDiscovery
extends Node
## Listens for host beacons on the LAN. Emits hosts_changed with
## [{name, address, port, seen}] entries.

signal hosts_changed(hosts: Array)

var _udp := PacketPeerUDP.new()
var _hosts := {}
var _ok := false


func _ready() -> void:
	_ok = _udp.bind(LanTransport.BEACON_PORT) == OK


func _process(_delta: float) -> void:
	if not _ok:
		return
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var addr := _udp.get_packet_ip()
		var d = JSON.parse_string(pkt)
		if d is Dictionary and d.has("wb"):
			if not _hosts.has(addr):
				changed = true
			_hosts[addr] = {"name": str(d.get("name", "Host")), "address": addr, "port": int(d.get("port", LanTransport.GAME_PORT)), "seen": Time.get_ticks_msec()}
	var now := Time.get_ticks_msec()
	for a in _hosts.keys():
		if now - _hosts[a].seen > 4000:
			_hosts.erase(a)
			changed = true
	if changed:
		hosts_changed.emit(_hosts.values())


func _exit_tree() -> void:
	_udp.close()
