extends Node
## Capture frames of an ocean strike.  godot --path game res://tools/ocean_shot.tscn -- out_prefix ship hit sunk tod

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var prefix := a[0]
	get_window().size = Vector2i(1600, 900)
	var ov := OceanView.new()
	add_child(ov)
	await get_tree().process_frame
	ov.set_time_of_day(int(a[4]) if a.size() > 4 else 0)
	ov._time_of_day = int(a[4]) if a.size() > 4 else 0
	ov.play({"ship_id": a[1], "hit": a[2] == "1", "sunk": a[3] == "1", "cell_index": 2, "label": "E5", "attacking": true, "prior_hits": [0]})
	var times := [0.9, 1.75, 2.2, 3.4, 5.5]
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < times.size():
		await get_tree().process_frame
		if (Time.get_ticks_msec() - t0) / 1000.0 >= times[i]:
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [prefix, i])
			i += 1
	get_tree().quit()
