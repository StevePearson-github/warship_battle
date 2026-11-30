class_name TargetKnowledge
extends RefCounted
## What an attacker knows about the enemy ocean (their "tracking grid").

enum Cell { UNKNOWN, MISS, HIT, SUNK }

var grid: PackedByteArray
var remaining: Array[String] = []   ## enemy ship ids not yet sunk
var sunk_ships: Dictionary = {}     ## ship_id -> Array[Vector2i]
var shots_fired := 0
var hits := 0


func _init() -> void:
	grid = PackedByteArray()
	grid.resize(Rules.GRID_SIZE * Rules.GRID_SIZE)
	grid.fill(Cell.UNKNOWN)
	for def in Rules.FLEET:
		remaining.append(def.id)


func get_cell(c: Vector2i) -> int:
	return grid[c.y * Rules.GRID_SIZE + c.x]


func set_cell(c: Vector2i, v: int) -> void:
	grid[c.y * Rules.GRID_SIZE + c.x] = v


func is_unknown(c: Vector2i) -> bool:
	return Rules.in_bounds(c) and get_cell(c) == Cell.UNKNOWN


func unknown_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in Rules.GRID_SIZE:
		for x in Rules.GRID_SIZE:
			if grid[y * Rules.GRID_SIZE + x] == Cell.UNKNOWN:
				out.append(Vector2i(x, y))
	return out


## Hits that are not yet attributed to a sunk ship.
func open_hits() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in Rules.GRID_SIZE:
		for x in Rules.GRID_SIZE:
			if grid[y * Rules.GRID_SIZE + x] == Cell.HIT:
				out.append(Vector2i(x, y))
	return out


func apply(result: ShotResult) -> void:
	if result.invalid:
		return
	shots_fired += 1
	set_cell(result.cell, Cell.HIT if result.hit else Cell.MISS)
	if result.hit:
		hits += 1
	if result.sunk_id != "":
		remaining.erase(result.sunk_id)
		sunk_ships[result.sunk_id] = result.sunk_cells.duplicate()
		for c in result.sunk_cells:
			if Rules.in_bounds(c):
				set_cell(c, Cell.SUNK)


func accuracy() -> float:
	return 0.0 if shots_fired == 0 else float(hits) / float(shots_fired)
