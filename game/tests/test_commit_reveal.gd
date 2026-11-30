extends TestCase


func _board() -> Board:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var b := Board.new()
	b.randomize_fleet(rng)
	return b


func test_commit_verifies() -> void:
	var b := _board()
	var salt := CommitReveal.new_salt()
	var h := CommitReveal.commit(b, salt)
	check(CommitReveal.verify_commit(b.layout_to_dict(), salt, h))
	check(not CommitReveal.verify_commit(b.layout_to_dict(), "nope", h), "wrong salt")
	var moved := b.duplicate_layout()
	moved.remove_ship("destroyer")
	check(not CommitReveal.verify_commit(moved.layout_to_dict(), salt, h), "changed fleet")


func test_audit_detects_lie() -> void:
	var b := _board()
	var truth := b.duplicate_layout()
	var honest: Array = []
	var liar: Array = []
	for x in 10:
		var c := Vector2i(x, 0)
		var r := truth.receive_shot(c)
		honest.append(r)
		var fake := ShotResult.make(c, false)
		liar.append(fake)
	check(CommitReveal.audit(b.layout_to_dict(), honest).is_empty(), "honest passes")
	var any_hit := false
	for r in honest:
		any_hit = any_hit or r.hit
	if any_hit:
		check(not CommitReveal.audit(b.layout_to_dict(), liar).is_empty(), "lie caught")
