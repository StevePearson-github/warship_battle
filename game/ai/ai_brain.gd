class_name AIBrain
extends RefCounted
## Base class for computer opponents. Subclasses pick targets from knowledge.

enum Difficulty { EASY, NORMAL, HARD }

var rng: RandomNumberGenerator


func _init(p_rng: RandomNumberGenerator = null) -> void:
	rng = p_rng if p_rng != null else RandomNumberGenerator.new()
	if p_rng == null:
		rng.randomize()


static func create(difficulty: int, p_rng: RandomNumberGenerator = null) -> AIBrain:
	match difficulty:
		Difficulty.EASY:
			return AIEasy.new(p_rng)
		Difficulty.HARD:
			return AIHard.new(p_rng)
		_:
			return AINormal.new(p_rng)


static func difficulty_name(difficulty: int) -> String:
	return ["Easy", "Normal", "Hard"][clampi(difficulty, 0, 2)]


func place_fleet() -> Board:
	var b := Board.new()
	b.randomize_fleet(rng, false)
	return b


func choose_target(_k: TargetKnowledge) -> Vector2i:
	return Vector2i.ZERO


## Rough "thinking" time in seconds, so AI turns feel deliberate.
func think_time() -> float:
	return rng.randf_range(0.4, 0.9)


func _pick_random(cells: Array[Vector2i]) -> Vector2i:
	return cells[rng.randi() % cells.size()]


## Unknown neighbours of open hits, preferring cells that extend a line of hits.
func _target_mode_candidates(k: TargetKnowledge) -> Array[Vector2i]:
	var hits := k.open_hits()
	if hits.is_empty():
		return []
	var hit_set := {}
	for h in hits:
		hit_set[h] = true
	var line: Array[Vector2i] = []
	var adj: Array[Vector2i] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for h in hits:
		for d in dirs:
			var n: Vector2i = h + d
			if not k.is_unknown(n):
				continue
			if hit_set.has(h - d):
				if not line.has(n):
					line.append(n)
			elif not adj.has(n):
				adj.append(n)
	return line if not line.is_empty() else adj
