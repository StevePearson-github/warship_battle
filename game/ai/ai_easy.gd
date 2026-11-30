class_name AIEasy
extends AIBrain
## Mostly random; follows up on a hit only some of the time.


func choose_target(k: TargetKnowledge) -> Vector2i:
	if rng.randf() < 0.5:
		var near := _target_mode_candidates(k)
		if not near.is_empty():
			return _pick_random(near)
	return _pick_random(k.unknown_cells())
