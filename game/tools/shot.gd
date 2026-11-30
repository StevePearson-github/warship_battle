extends Node
## Render the arena from a named camera shot to a PNG.
##   godot --path game res://tools/shot.tscn -- out.png [shot] [frames]

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shot.png"
	var shot := args[1] if args.size() > 1 else "battle"
	var frames := int(args[2]) if args.size() > 2 else 30
	var root := get_tree().root
	get_window().size = Vector2i(1600, 900)
	var arena := Arena.new()
	root.add_child(arena)
	await get_tree().process_frame
	arena.director.cut(shot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var b := Board.new()
	b.randomize_fleet(rng)
	arena.board.show_fleet(b, false)
	for i in 14:
		var c := Vector2i(rng.randi_range(0, 9), rng.randi_range(0, 9))
		arena.board.add_peg(BoardView.GridId.TARGET, c, i % 3 == 0, false)
	for s in b.ships.slice(0, 2):
		arena.board.add_peg(BoardView.GridId.OWN, s.cells[0], true, false)
	arena.board.add_peg(BoardView.GridId.OWN, Vector2i(0, 9), false, false)
	arena.board.show_message("YOUR TURN", "SELECT TARGET")
	arena.board.set_hover(BoardView.GridId.TARGET, Vector2i(4, 3))
	for i in frames:
		await get_tree().process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	get_tree().quit()
