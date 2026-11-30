extends TestCase


func _play_solo(difficulty: int, seed: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var target := Board.new()
	target.randomize_fleet(rng)
	var brain := AIBrain.create(difficulty, rng)
	var k := TargetKnowledge.new()
	for i in 100:
		var c := brain.choose_target(k)
		if not k.is_unknown(c):
			check(false, "AI %d chose non-unknown cell %s" % [difficulty, c])
			return 999
		var r := target.receive_shot(c)
		k.apply(r)
		if r.game_over:
			return k.shots_fired
	check(false, "never finished")
	return 999


func test_ai_always_finishes_and_ranks() -> void:
	var avg := [0.0, 0.0, 0.0]
	var n := 60
	for d in 3:
		for i in n:
			avg[d] += _play_solo(d, 1000 + i)
		avg[d] /= n
	print("    avg shots to win: easy %.1f  normal %.1f  hard %.1f" % avg)
	check(avg[2] < avg[1], "hard better than normal")
	check(avg[1] < avg[0], "normal better than easy")
	check(avg[2] < 52.0, "hard is genuinely strong")
