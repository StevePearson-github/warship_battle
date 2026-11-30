class_name Board
extends RefCounted
## A player's own ocean: ship placement and incoming shots.

class Ship:
	var id: String
	var origin: Vector2i
	var horizontal: bool
	var cells: Array[Vector2i] = []
	var hits := 0

	func is_sunk() -> bool:
		return hits >= cells.size()

var ships: Array[Ship] = []
var shots: Dictionary = {}   ## Vector2i -> bool (hit)
var _occupied: Dictionary = {}   ## Vector2i -> Ship


func get_ship(ship_id: String) -> Ship:
	for s in ships:
		if s.id == ship_id:
			return s
	return null


func ship_at(cell: Vector2i) -> Ship:
	return _occupied.get(cell)


## True when every ship in the standard fleet has been placed.
func is_complete() -> bool:
	for def in Rules.FLEET:
		if get_ship(def.id) == null:
			return false
	return true


## Whether a ship may go here. `ignore_id` lets a ship be moved over its own cells.
func can_place(ship_id: String, origin: Vector2i, horizontal: bool, ignore_id := "") -> bool:
	var length := Rules.ship_length(ship_id)
	if length <= 0:
		return false
	for c in Rules.ship_cells(origin, length, horizontal):
		if not Rules.in_bounds(c):
			return false
		var other: Ship = _occupied.get(c)
		if other != null and other.id != ignore_id and other.id != ship_id:
			return false
	return true


func place_ship(ship_id: String, origin: Vector2i, horizontal: bool) -> bool:
	if not can_place(ship_id, origin, horizontal, ship_id):
		return false
	remove_ship(ship_id)
	var s := Ship.new()
	s.id = ship_id
	s.origin = origin
	s.horizontal = horizontal
	s.cells = Rules.ship_cells(origin, Rules.ship_length(ship_id), horizontal)
	ships.append(s)
	for c in s.cells:
		_occupied[c] = s
	return true


func remove_ship(ship_id: String) -> void:
	var s := get_ship(ship_id)
	if s == null:
		return
	for c in s.cells:
		_occupied.erase(c)
	ships.erase(s)


func clear() -> void:
	ships.clear()
	shots.clear()
	_occupied.clear()


## Random legal layout. With `spaced`, ships never touch (even diagonally)
## when possible; falls back to unspaced after repeated failures.
func randomize_fleet(rng: RandomNumberGenerator, spaced := false) -> void:
	for attempt in 200:
		clear()
		if _try_random_layout(rng, spaced):
			return
	clear()
	_try_random_layout(rng, false)


func _try_random_layout(rng: RandomNumberGenerator, spaced: bool) -> bool:
	for def in Rules.FLEET:
		var placed := false
		for tries in 300:
			var horizontal := rng.randi() % 2 == 0
			var origin := Vector2i(rng.randi_range(0, Rules.GRID_SIZE - 1), rng.randi_range(0, Rules.GRID_SIZE - 1))
			if not can_place(def.id, origin, horizontal):
				continue
			if spaced and _touches_other(def.id, origin, horizontal):
				continue
			place_ship(def.id, origin, horizontal)
			placed = true
			break
		if not placed:
			return false
	return true


func _touches_other(ship_id: String, origin: Vector2i, horizontal: bool) -> bool:
	for c in Rules.ship_cells(origin, Rules.ship_length(ship_id), horizontal):
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				if _occupied.has(n) and _occupied[n].id != ship_id:
					return true
	return false


func all_sunk() -> bool:
	if ships.is_empty():
		return false
	for s in ships:
		if not s.is_sunk():
			return false
	return true


func remaining_ship_ids() -> Array[String]:
	var out: Array[String] = []
	for s in ships:
		if not s.is_sunk():
			out.append(s.id)
	return out


## Resolve an incoming shot against this board.
func receive_shot(cell: Vector2i) -> ShotResult:
	var r := ShotResult.make(cell, false)
	if not Rules.in_bounds(cell) or shots.has(cell):
		r.invalid = true
		return r
	var s: Ship = _occupied.get(cell)
	r.hit = s != null
	shots[cell] = r.hit
	if s != null:
		s.hits += 1
		if s.is_sunk():
			r.sunk_id = s.id
			r.sunk_cells = s.cells.duplicate()
	r.game_over = all_sunk()
	return r


## Serialise ship layout (not shots) for commit/reveal.
func layout_to_dict() -> Dictionary:
	var out := {}
	var ids := []
	for def in Rules.FLEET:
		ids.append(def.id)
	for id in ids:
		var s := get_ship(id)
		if s != null:
			out[id] = [s.origin.x, s.origin.y, 1 if s.horizontal else 0]
	return out


static func from_layout(d: Dictionary) -> Board:
	var b := Board.new()
	for def in Rules.FLEET:
		var v = d.get(def.id)
		if v is Array and v.size() == 3:
			b.place_ship(def.id, Vector2i(int(v[0]), int(v[1])), int(v[2]) == 1)
	return b


## Deterministic canonical string for hashing.
func layout_canonical() -> String:
	var parts := PackedStringArray()
	for def in Rules.FLEET:
		var s := get_ship(def.id)
		if s == null:
			parts.append("%s:-" % def.id)
		else:
			parts.append("%s:%d,%d,%d" % [def.id, s.origin.x, s.origin.y, 1 if s.horizontal else 0])
	return ";".join(parts)


func duplicate_layout() -> Board:
	return Board.from_layout(layout_to_dict())
