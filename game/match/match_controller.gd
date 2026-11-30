class_name MatchController
extends Node
## Runs one match between two Seats. Pure orchestration: no rendering.
## A presenter (optional) is awaited after each shot so animations can play.

signal phase_changed(phase: int)
signal fleet_ready(seat_idx: int, board: Board)
signal turn_started(seat_idx: int)
signal shot_fired(seat_idx: int, cell: Vector2i)
signal shot_resolved(seat_idx: int, result: ShotResult)
signal match_over(winner_idx: int, summary: Dictionary)
signal match_aborted(reason: String)

enum Phase { IDLE, PLACEMENT, BATTLE, OVER, ABORTED }

const MAX_SHOTS := 2 * Rules.GRID_SIZE * Rules.GRID_SIZE + 2

var seats: Array[Seat] = []
var knowledge: Array[TargetKnowledge] = []
var phase := Phase.IDLE
var turn := 0
var first_turn := 0
var winner := -1
var history: Array[Dictionary] = []   ## {seat, result}
## Object with `func play_shot(seat_idx: int, result: ShotResult)` (may await).
var presenter: Object = null
var _aborted := false
var _started_ms := 0


func setup(p_seats: Array[Seat], p_first_turn := 0) -> void:
	assert(p_seats.size() == 2)
	seats = p_seats
	first_turn = p_first_turn
	knowledge = [TargetKnowledge.new(), TargetKnowledge.new()]


func run() -> void:
	_started_ms = Time.get_ticks_msec()
	_set_phase(Phase.PLACEMENT)
	for i in 2:
		var s := seats[i]
		if s.is_remote():
			continue
		var b: Board = await s.setup_fleet()
		if _aborted:
			return
		if b == null or not b.is_complete():
			abort("fleet placement cancelled")
			return
		fleet_ready.emit(i, b)

	for i in 2:
		var ok: bool = await seats[i].prepare(seats[1 - i].board)
		if _aborted:
			return
		if not ok:
			abort("opponent did not get ready")
			return

	_set_phase(Phase.BATTLE)
	turn = first_turn
	var shots := 0
	while not _aborted:
		shots += 1
		if shots > MAX_SHOTS:
			abort("match exceeded shot limit")
			return
		var attacker := seats[turn]
		var defender := seats[1 - turn]
		turn_started.emit(turn)
		var cell: Vector2i = await attacker.choose_target(knowledge[turn])
		if _aborted:
			return
		if not Rules.in_bounds(cell):
			abort("%s left the match" % attacker.display_name)
			return
		if knowledge[turn].get_cell(cell) != TargetKnowledge.Cell.UNKNOWN:
			if attacker.is_remote():
				abort("protocol error: repeated shot from opponent")
				return
			continue  # local seat picked a used cell; ask again
		shot_fired.emit(turn, cell)
		var result: ShotResult = await defender.resolve_shot(cell)
		if _aborted:
			return
		if result == null:
			abort("%s disconnected" % defender.display_name)
			return
		if result.invalid:
			abort("protocol error: invalid shot result")
			return
		knowledge[turn].apply(result)
		history.append({"seat": turn, "result": result})
		attacker.notify_result(result)
		shot_resolved.emit(turn, result)
		if presenter != null:
			await presenter.play_shot(turn, result)
			if _aborted:
				return
		if result.game_over:
			winner = turn
			break
		turn = 1 - turn

	if _aborted:
		return
	_set_phase(Phase.OVER)
	var problems: Array[String] = []
	for i in 2:
		if seats[i].is_remote():
			problems.append_array(await seats[i].finish(seats[1 - i].board))
	match_over.emit(winner, _summary(problems))


func abort(reason: String) -> void:
	if _aborted or phase == Phase.OVER:
		return
	_aborted = true
	for s in seats:
		s.cancel()
	_set_phase(Phase.ABORTED)
	match_aborted.emit(reason)


func is_running() -> bool:
	return phase == Phase.PLACEMENT or phase == Phase.BATTLE


func _set_phase(p: int) -> void:
	phase = p
	phase_changed.emit(p)


func _summary(problems: Array[String]) -> Dictionary:
	var per_seat := []
	for i in 2:
		var k := knowledge[i]
		per_seat.append({
			"name": seats[i].display_name,
			"shots": k.shots_fired,
			"hits": k.hits,
			"accuracy": k.accuracy(),
			"ships_sunk": k.sunk_ships.size(),
		})
	return {
		"winner": winner,
		"seats": per_seat,
		"duration_s": (Time.get_ticks_msec() - _started_ms) / 1000.0,
		"fair_play_problems": problems,
	}
