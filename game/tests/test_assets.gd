extends TestCase
## Generated-asset sanity checks. A board piece that is buried, floating or the wrong
## size makes a ship invisible to its owner while still occupying cells (this happened
## to the submarine: its piece sat 1.2 m under the table).


func test_pieces_sit_on_board_and_fit_cells() -> void:
	for def in Rules.FLEET:
		var path := "res://assets/models/piece_%s.glb" % def.id
		var scene: PackedScene = load(path)
		check(scene != null, "missing " + path)
		if scene == null:
			continue
		var root: Node3D = scene.instantiate()
		var box := _bounds(root)
		root.free()
		check(absf(box.position.y) < 0.005, "%s piece base at y=%.3f, expected ~0 (on the board)" % [def.id, box.position.y])
		check(box.size.y > 0.03 and box.size.y < 0.4, "%s piece height %.3f out of range" % [def.id, box.size.y])
		var expected_len: float = def.length * BoardView.CELL
		check(box.size.x > expected_len * 0.8 and box.size.x <= expected_len, "%s piece length %.3f doesn't fit %d cells" % [def.id, box.size.x, def.length])
		check(absf(box.get_center().x) < 0.01 and absf(box.get_center().z) < 0.02, "%s piece not centred on its origin" % def.id)


func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
