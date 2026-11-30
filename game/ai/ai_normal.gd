class_name AINormal
extends AIBrain
## Hunt/target: checkerboard hunting, then chase hits along a line.


func choose_target(k: TargetKnowledge) -> Vector2i:
	var near := _target_mode_candidates(k)
	if not near.is_empty():
		return _pick_random(near)
	var unknown := k.unknown_cells()
	var parity: Array[Vector2i] = []
	for c in unknown:
		if (c.x + c.y) % 2 == 0:
			parity.append(c)
	return _pick_random(parity if not parity.is_empty() else unknown)
