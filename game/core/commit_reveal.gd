class_name CommitReveal
extends RefCounted
## Fair-play check for network games: commit to a fleet layout before play,
## reveal it afterwards, and verify every reported shot result against it.


static func new_salt() -> String:
	var crypto := Crypto.new()
	return crypto.generate_random_bytes(16).hex_encode()


static func commit(board: Board, salt: String) -> String:
	return (salt + "|" + board.layout_canonical()).sha256_text()


static func verify_commit(layout: Dictionary, salt: String, commitment: String) -> bool:
	var b := Board.from_layout(layout)
	if not b.is_complete():
		return false
	return commit(b, salt) == commitment


## Replays the shots against the revealed layout. Returns the list of
## discrepancies (empty means the opponent reported honestly).
static func audit(layout: Dictionary, reported: Array) -> Array[String]:
	var problems: Array[String] = []
	var b := Board.from_layout(layout)
	if not b.is_complete():
		problems.append("revealed fleet is incomplete or overlapping")
		return problems
	for r: ShotResult in reported:
		var truth := b.receive_shot(r.cell)
		if truth.invalid:
			problems.append("%s: duplicate or invalid shot" % Rules.cell_label(r.cell))
		elif truth.hit != r.hit or truth.sunk_id != r.sunk_id:
			problems.append("%s: reported %s, actually %s" % [
				Rules.cell_label(r.cell), _desc(r), _desc(truth)])
	return problems


static func _desc(r: ShotResult) -> String:
	if r.sunk_id != "":
		return "sunk " + r.sunk_id
	return "hit" if r.hit else "miss"
