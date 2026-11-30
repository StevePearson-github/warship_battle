extends TestCase
## Autopilot: a LocalHumanSeat handed to the computer (and back) at any point.


func _ai(d: int, seed: int) -> AISeat:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := AISeat.new(d, rng)
	s.think_scale = 0.0
	return s


func _human(autopilot: bool) -> LocalHumanSeat:
	var h := LocalHumanSeat.new("Tester")
	h.think_scale = 0.0
	h.autopilot = autopilot
	return h


## Plays the human by hand (first unknown cell), toggling autopilot at set shot counts.
## `plan` maps the human's shot index -> autopilot state to switch to before that shot.
func _drive(h: LocalHumanSeat, plan: Dictionary, log: Dictionary) -> void:
	h.placement_requested.connect(func(seat: LocalHumanSeat):
		log["manual_place"] = true
		var b := Board.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		b.randomize_fleet(rng)
		seat.submit_fleet.call_deferred(b))
	h.target_requested.connect(func(seat: LocalHumanSeat, k: TargetKnowledge):
		var n: int = log.get("turns", 0)
		log["turns"] = n + 1
		if plan.has(n):
			seat.set_autopilot.call_deferred(plan[n])  # hand over mid-request
			log["handovers"] = log.get("handovers", 0) + 1
			return
		log["manual"] = log.get("manual", 0) + 1
		seat.submit_target.call_deferred(k.unknown_cells()[0]))


func _run(mc: MatchController) -> Dictionary:
	var res := {}
	mc.match_over.connect(func(w, s): res["w"] = w; res["s"] = s)
	mc.match_aborted.connect(func(r): res["abort"] = r)
	await mc.run()
	return res


func test_autopilot_from_start_plays_full_match() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mc := MatchController.new()
	tree.root.add_child(mc)
	var h := _human(true)
	var log := {}
	_drive(h, {}, log)
	mc.setup([h, _ai(1, 11)] as Array[Seat], 0)
	var res := await _run(mc)
	check(res.has("w"), "match finished: %s" % [res.get("abort", "")])
	check(not log.has("manual_place"), "fleet placed by autopilot")
	check_eq(log.get("turns", 0), 0, "human was never asked to aim")
	mc.queue_free()


func test_autopilot_toggled_mid_match() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mc := MatchController.new()
	tree.root.add_child(mc)
	var h := _human(false)
	var log := {}
	# Manual for 3 turns, hand over on the 4th request; take back after a few auto shots.
	_drive(h, {3: true}, log)
	var took_back := {}
	mc.shot_resolved.connect(func(turn: int, _r):
		if turn == 0 and h.autopilot and mc.knowledge[0].shots_fired == 8 and not took_back.has("x"):
			took_back["x"] = true
			h.set_autopilot(false))
	mc.setup([h, _ai(1, 12)] as Array[Seat], 0)
	var res := await _run(mc)
	check(res.has("w"), "match finished: %s" % [res.get("abort", "")])
	check(log.get("manual_place", false), "human placed fleet by hand")
	check_eq(log.get("handovers", 0), 1, "one hand-over mid-request")
	check(took_back.has("x"), "control was taken back")
	check(log.get("manual", 0) > 3, "human fired again after taking control back")
	mc.queue_free()


func test_autopilot_during_placement() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mc := MatchController.new()
	tree.root.add_child(mc)
	var h := _human(false)
	# Never place by hand: switch autopilot on while placement is pending.
	h.placement_requested.connect(func(seat: LocalHumanSeat): seat.set_autopilot.call_deferred(true))
	mc.setup([h, _ai(1, 13)] as Array[Seat], 0)
	var res := await _run(mc)
	check(res.has("w"), "match finished after autopilot placement: %s" % [res.get("abort", "")])
	check(h.board != null and h.board.is_complete(), "autopilot fleet complete")
	mc.queue_free()


func test_autopilot_over_network_both_ends() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var pair := LoopbackTransport.make_pair()
	tree.root.add_child(pair[0])
	tree.root.add_child(pair[1])
	var mc_a := MatchController.new()
	var mc_b := MatchController.new()
	tree.root.add_child(mc_a)
	tree.root.add_child(mc_b)
	var ha := _human(false)
	var hb := _human(false)
	var la := {}
	var lb := {}
	_drive(ha, {2: true}, la)   # A hands over on its 3rd turn
	_drive(hb, {5: true}, lb)   # B hands over on its 6th turn
	mc_a.setup([ha, NetworkSeat.new(pair[0])] as Array[Seat], 0)
	mc_b.setup([hb, NetworkSeat.new(pair[1])] as Array[Seat], 1)
	var res := {}
	mc_a.match_over.connect(func(w, s): res["a"] = [w, s])
	mc_b.match_over.connect(func(w, s): res["b"] = [w, s])
	mc_a.match_aborted.connect(func(r): res["abort_a"] = r)
	mc_b.match_aborted.connect(func(r): res["abort_b"] = r)
	mc_a.run()
	await mc_b.run()
	for i in 50:
		if res.has("a"):
			break
		await tree.process_frame
	check(res.has("a") and res.has("b"), "both finished: %s" % [res])
	if res.has("a") and res.has("b"):
		check_eq(res.a[0], 1 - res.b[0], "winners agree")
		check(res.a[1].fair_play_problems.is_empty(), "A audit clean")
		check(res.b[1].fair_play_problems.is_empty(), "B audit clean")
	check_eq(la.get("handovers", 0), 1, "A handed over")
	check_eq(lb.get("handovers", 0), 1, "B handed over")
