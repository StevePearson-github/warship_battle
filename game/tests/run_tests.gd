extends SceneTree
## Run: godot --headless --path game -s res://tests/run_tests.gd
## Discovers tests/test_*.gd, runs every func test_*(), supports awaits.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var total := 0
	var failed := 0
	var dir := DirAccess.open("res://tests")
	var files := []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			var inst: TestCase = script.new()
			inst.current = "%s::%s" % [f, name]
			total += 1
			await inst.call(name)
			if inst.failures.is_empty():
				print("  ok   ", inst.current)
			else:
				failed += 1
				for msg in inst.failures:
					printerr("  FAIL ", msg)
	print("\n%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
