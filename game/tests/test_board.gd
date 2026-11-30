extends TestCase


func test_place_and_overlap() -> void:
	var b := Board.new()
	check(b.place_ship("carrier", Vector2i(0, 0), true))
	check(not b.can_place("battleship", Vector2i(2, 0), false), "overlap rejected")
	check(not b.can_place("battleship", Vector2i(8, 5), true), "out of bounds rejected")
	check(b.place_ship("carrier", Vector2i(0, 1), true), "move ship over itself")
	check_eq(b.ships.size(), 1)
	check(b.ship_at(Vector2i(0, 0)) == null)


func test_random_fleet_complete() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 200:
		var b := Board.new()
		b.randomize_fleet(rng, i % 2 == 0)
		check(b.is_complete(), "complete")
		var cells := 0
		for s in b.ships:
			cells += s.cells.size()
		check_eq(cells, Rules.TOTAL_SHIP_CELLS)


func test_shots_and_sinking() -> void:
	var b := Board.new()
	b.place_ship("destroyer", Vector2i(3, 3), false)
	var r := b.receive_shot(Vector2i(0, 0))
	check(not r.hit and not r.invalid)
	check(b.receive_shot(Vector2i(0, 0)).invalid, "repeat shot invalid")
	r = b.receive_shot(Vector2i(3, 3))
	check(r.hit and r.sunk_id == "")
	r = b.receive_shot(Vector2i(3, 4))
	check_eq(r.sunk_id, "destroyer")
	check_eq(r.sunk_cells.size(), 2)
	check(r.game_over, "only ship sunk -> game over")


func test_layout_roundtrip() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b := Board.new()
	b.randomize_fleet(rng)
	var b2 := Board.from_layout(JSON.parse_string(JSON.stringify(b.layout_to_dict())))
	check_eq(b2.layout_canonical(), b.layout_canonical())


func test_shot_result_roundtrip() -> void:
	var r := ShotResult.make(Vector2i(4, 5), true)
	r.sunk_id = "cruiser"
	r.sunk_cells = [Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5)]
	var r2 := ShotResult.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	check_eq(r2.cell, r.cell)
	check_eq(r2.sunk_id, "cruiser")
	check_eq(r2.sunk_cells, r.sunk_cells)


func test_cell_label() -> void:
	check_eq(Rules.cell_label(Vector2i(0, 0)), "A1")
	check_eq(Rules.cell_label(Vector2i(9, 9)), "J10")
