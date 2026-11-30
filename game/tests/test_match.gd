extends TestCase


func _ai(d: int, seed: int) -> AISeat:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := AISeat.new(d, rng)
	s.think_scale = 0.0
	return s


func test_ai_vs_ai_match_completes() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in 10:
		var mc := MatchController.new()
		tree.root.add_child(mc)
		mc.setup([_ai(i % 3, i), _ai(2, 500 + i)] as Array[Seat], i % 2)
		var result := {}
		mc.match_over.connect(func(w, s): result["w"] = w; result["s"] = s)
		await mc.run()
		check(result.has("w"), "match ended")
		check(result.get("w", -1) in [0, 1])
		check(mc.knowledge[result.w].sunk_ships.size() == 5, "winner sank all 5")
		mc.queue_free()


func test_network_pair_via_loopback() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var pair := LoopbackTransport.make_pair()
	tree.root.add_child(pair[0])
	tree.root.add_child(pair[1])
	# Device A: local AI (seat 0) vs network (seat 1). Device B mirrors.
	var mc_a := MatchController.new()
	var mc_b := MatchController.new()
	tree.root.add_child(mc_a)
	tree.root.add_child(mc_b)
	mc_a.setup([_ai(2, 1), NetworkSeat.new(pair[0])] as Array[Seat], 0)
	mc_b.setup([_ai(1, 2), NetworkSeat.new(pair[1])] as Array[Seat], 1)
	var res := {}
	mc_a.match_over.connect(func(w, s): res["a"] = [w, s])
	mc_b.match_over.connect(func(w, s): res["b"] = [w, s])
	mc_a.run()
	await mc_b.run()
	for i in 50:
		if res.has("a"):
			break
		await tree.process_frame
	check(res.has("a") and res.has("b"), "both sides finished")
	if res.has("a") and res.has("b"):
		# Winner is seat 0 on one device and seat 1 on the other.
		check_eq(res.a[0], 1 - res.b[0], "winners agree")
		check(res.a[1].fair_play_problems.is_empty(), "A audit clean: %s" % [res.a[1].fair_play_problems])
		check(res.b[1].fair_play_problems.is_empty(), "B audit clean: %s" % [res.b[1].fair_play_problems])


func test_network_cheat_detected() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var pair := LoopbackTransport.make_pair()
	tree.root.add_child(pair[0])
	tree.root.add_child(pair[1])
	pair[1].tamper = func(msg: Dictionary) -> Dictionary:
		if msg.get("t") == "result" and msg.get("hit") and msg.get("sunk") == "":
			msg["hit"] = false  # B lies about hits
		return msg
	var mc_a := MatchController.new()
	var mc_b := MatchController.new()
	tree.root.add_child(mc_a)
	tree.root.add_child(mc_b)
	mc_a.setup([_ai(2, 3), NetworkSeat.new(pair[0])] as Array[Seat], 0)
	mc_b.setup([_ai(2, 4), NetworkSeat.new(pair[1])] as Array[Seat], 1)
	var res := {}
	mc_a.match_over.connect(func(w, s): res["a"] = s)
	mc_a.match_aborted.connect(func(r): res["abort"] = r)
	mc_b.run()
	await mc_a.run()
	# Lying about hits means A never sinks, so A may hit the shot cap or B wins; either
	# way any finished match must flag problems on A's side.
	if res.has("a"):
		check(not res.a.fair_play_problems.is_empty(), "cheat flagged")
	else:
		check(res.has("abort"), "ended somehow")
	mc_a.abort("cleanup")
	mc_b.abort("cleanup")
