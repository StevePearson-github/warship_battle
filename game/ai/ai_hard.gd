class_name AIHard
extends AIBrain
## Probability density targeting: counts every legal placement of each
## remaining ship and fires at the most likely cell.

const HIT_WEIGHT := 30


func place_fleet() -> Board:
	var b := Board.new()
	# Spaced fleets defeat naive adjacency hunting; mix it up so it is not predictable.
	b.randomize_fleet(rng, rng.randf() < 0.7)
	return b


func think_time() -> float:
	return rng.randf_range(0.6, 1.2)


func choose_target(k: TargetKnowledge) -> Vector2i:
	var n := Rules.GRID_SIZE
	var density := PackedInt32Array()
	density.resize(n * n)
	var open_hits := k.open_hits()
	var target_mode := not open_hits.is_empty()

	for ship_id in k.remaining:
		var length := Rules.ship_length(ship_id)
		for horizontal in [true, false]:
			for y in n:
				for x in n:
					var cells := Rules.ship_cells(Vector2i(x, y), length, horizontal)
					var ok := true
					var covered_hits := 0
					for c in cells:
						if not Rules.in_bounds(c):
							ok = false
							break
						var st := k.get_cell(c)
						if st == TargetKnowledge.Cell.MISS or st == TargetKnowledge.Cell.SUNK:
							ok = false
							break
						if st == TargetKnowledge.Cell.HIT:
							covered_hits += 1
					if not ok:
						continue
					if target_mode and covered_hits == 0:
						continue
					var w := 1 + covered_hits * HIT_WEIGHT * covered_hits
					for c in cells:
						if k.get_cell(c) == TargetKnowledge.Cell.UNKNOWN:
							density[c.y * n + c.x] += w

	var best := -1
	var best_cells: Array[Vector2i] = []
	var min_len := 99
	for id in k.remaining:
		min_len = mini(min_len, Rules.ship_length(id))
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			if k.get_cell(c) != TargetKnowledge.Cell.UNKNOWN:
				continue
			var d := density[y * n + x]
			# In hunt mode, prefer the parity lattice for the smallest remaining ship.
			if not target_mode and min_len > 1 and (x + y) % min_len != 0:
				d = int(d * 0.6)
			if d > best:
				best = d
				best_cells = [c]
			elif d == best:
				best_cells.append(c)
	if best_cells.is_empty() or best <= 0:
		var unknown := k.unknown_cells()
		return _pick_random(unknown)
	return _pick_random(best_cells)
