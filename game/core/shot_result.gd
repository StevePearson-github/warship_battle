class_name ShotResult
extends RefCounted
## Outcome of a single shot, as reported by the defending side.

var cell: Vector2i
var hit := false
var sunk_id := ""                       ## ship id if this shot sank it
var sunk_cells: Array[Vector2i] = []   ## revealed cells of the sunk ship
var game_over := false                  ## defender has no ships left
var invalid := false                    ## out of bounds or already shot


static func make(p_cell: Vector2i, p_hit: bool) -> ShotResult:
	var r := ShotResult.new()
	r.cell = p_cell
	r.hit = p_hit
	return r


func to_dict() -> Dictionary:
	var cells := []
	for c in sunk_cells:
		cells.append([c.x, c.y])
	return {
		"x": cell.x, "y": cell.y, "hit": hit, "sunk": sunk_id,
		"sunk_cells": cells, "over": game_over, "invalid": invalid,
	}


static func from_dict(d: Dictionary) -> ShotResult:
	var r := ShotResult.new()
	r.cell = Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
	r.hit = bool(d.get("hit", false))
	r.sunk_id = str(d.get("sunk", ""))
	for c in d.get("sunk_cells", []):
		if c is Array and c.size() == 2:
			r.sunk_cells.append(Vector2i(int(c[0]), int(c[1])))
	r.game_over = bool(d.get("over", false))
	r.invalid = bool(d.get("invalid", false))
	return r
