class_name Rules
extends RefCounted
## Static game rules: grid size and the classic five-ship fleet.

const GRID_SIZE := 10

## Fleet definition, ordered largest to smallest.
const FLEET: Array[Dictionary] = [
	{"id": "carrier", "name": "Carrier", "length": 5},
	{"id": "battleship", "name": "Battleship", "length": 4},
	{"id": "cruiser", "name": "Cruiser", "length": 3},
	{"id": "submarine", "name": "Submarine", "length": 3},
	{"id": "destroyer", "name": "Destroyer", "length": 2},
]

const TOTAL_SHIP_CELLS := 17


static func ship_def(ship_id: String) -> Dictionary:
	for def in FLEET:
		if def.id == ship_id:
			return def
	return {}


static func ship_name(ship_id: String) -> String:
	return ship_def(ship_id).get("name", ship_id)


static func ship_length(ship_id: String) -> int:
	return ship_def(ship_id).get("length", 0)


static func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < GRID_SIZE and cell.y < GRID_SIZE


static func ship_cells(origin: Vector2i, length: int, horizontal: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var step := Vector2i(1, 0) if horizontal else Vector2i(0, 1)
	for i in length:
		out.append(origin + step * i)
	return out


## Human-readable coordinate like "B7" (column letter, row number).
static func cell_label(cell: Vector2i) -> String:
	return "%s%d" % [char(65 + cell.x), cell.y + 1]
