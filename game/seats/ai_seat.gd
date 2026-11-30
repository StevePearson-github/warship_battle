class_name AISeat
extends Seat
## Computer-controlled seat.

var brain: AIBrain
var difficulty: int
## Multiplier for think delay; 0 for headless/fast simulation.
var think_scale := 1.0
var _cancelled := false


func _init(p_difficulty: int, rng: RandomNumberGenerator = null) -> void:
	difficulty = p_difficulty
	brain = AIBrain.create(p_difficulty, rng)
	display_name = "CPU (%s)" % AIBrain.difficulty_name(p_difficulty)


func kind() -> int:
	return Kind.AI


func setup_fleet() -> Board:
	board = brain.place_fleet()
	return board


func choose_target(k: TargetKnowledge) -> Vector2i:
	var delay := brain.think_time() * think_scale
	if delay > 0.01:
		var tree := Engine.get_main_loop() as SceneTree
		await tree.create_timer(delay, false).timeout
	if _cancelled:
		return Vector2i(-1, -1)
	return brain.choose_target(k)


func cancel() -> void:
	_cancelled = true
