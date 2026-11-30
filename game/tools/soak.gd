extends SceneTree
## AI-vs-AI soak test. Usage:
##   godot --headless --path game -s res://tools/soak.gd -- [games=300]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var games := 300
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			games = int(a)
	var pairs := [[0, 1], [1, 2], [0, 2], [2, 2]]
	var errors := 0
	for p in pairs:
		var wins := [0, 0]
		var shots := 0
		for g in games:
			var rng_a := RandomNumberGenerator.new(); rng_a.seed = g * 7 + 1
			var rng_b := RandomNumberGenerator.new(); rng_b.seed = g * 13 + 2
			var sa := AISeat.new(p[0], rng_a); sa.think_scale = 0.0
			var sb := AISeat.new(p[1], rng_b); sb.think_scale = 0.0
			var mc := MatchController.new()
			root.add_child(mc)
			mc.setup([sa, sb] as Array[Seat], g % 2)
			var out := {}
			mc.match_over.connect(func(w, s): out["w"] = w; out["s"] = s)
			mc.match_aborted.connect(func(r): out["abort"] = r)
			await mc.run()
			if not out.has("w"):
				errors += 1
				printerr("game %d aborted: %s" % [g, out.get("abort", "?")])
			else:
				wins[out.w] += 1
				shots += out.s.seats[out.w].shots
			mc.free()
		print("%-6s vs %-6s : %4d - %4d   (avg winner shots %.1f)" % [
			AIBrain.difficulty_name(p[0]), AIBrain.difficulty_name(p[1]),
			wins[0], wins[1], float(shots) / games])
	print("errors: %d" % errors)
	quit(1 if errors else 0)
