class_name LocalHumanSeat
extends Seat
## A human on this device. The UI listens for the *_requested signals and
## answers via submit_fleet() / submit_target().
##
## Autopilot: the player can hand this seat to the computer at any time (and take it
## back). While on, an AIBrain places the fleet / picks targets; nothing changes for
## the MatchController or a network opponent, who see the same seat either way.

signal placement_requested(seat: LocalHumanSeat)
signal target_requested(seat: LocalHumanSeat, knowledge: TargetKnowledge)
signal autopilot_changed(seat: LocalHumanSeat, on: bool)
signal _fleet_submitted(b: Board)
signal _target_submitted(cell: Vector2i)

var awaiting_target := false
var awaiting_fleet := false
var autopilot := false
var autopilot_difficulty := AIBrain.Difficulty.NORMAL
## Multiplier for autopilot think delay (0 in headless tests).
var think_scale := 1.0

var _brain: AIBrain
var _k: TargetKnowledge
var _auto_token := 0   ## invalidates a pending autopilot shot when control changes


func _init(p_name := "Player") -> void:
	display_name = p_name


func kind() -> int:
	return Kind.LOCAL_HUMAN


func setup_fleet() -> Board:
	awaiting_fleet = true
	if autopilot:
		_auto_place.call_deferred()
	else:
		placement_requested.emit(self)
	var b: Board = await _fleet_submitted
	awaiting_fleet = false
	board = b
	return b


func submit_fleet(b: Board) -> void:
	if awaiting_fleet:
		_fleet_submitted.emit(b)


func choose_target(k: TargetKnowledge) -> Vector2i:
	awaiting_target = true
	_k = k
	if autopilot:
		_auto_fire.call_deferred()  # deferred: the answer must arrive after we start awaiting it
	else:
		target_requested.emit(self, k)
	var cell: Vector2i = await _target_submitted
	awaiting_target = false
	return cell


func submit_target(cell: Vector2i) -> void:
	if awaiting_target:
		_target_submitted.emit(cell)


## Hand the seat to the computer (or take it back). Safe at any point in the match:
## a pending turn or placement is handed over immediately.
func set_autopilot(on: bool, difficulty := -1) -> void:
	if difficulty >= 0 and difficulty != autopilot_difficulty:
		autopilot_difficulty = difficulty
		_brain = null
	if on == autopilot:
		autopilot_changed.emit(self, on)  # difficulty may have changed; let the UI refresh
		return
	autopilot = on
	_auto_token += 1
	autopilot_changed.emit(self, on)  # UI tidies up before we act on the pending request
	if awaiting_fleet:
		if on:
			_auto_place()
		else:
			placement_requested.emit(self)
	elif awaiting_target:
		if on:
			_auto_fire()
		else:
			target_requested.emit(self, _k)


func cancel() -> void:
	_auto_token += 1
	if awaiting_fleet:
		_fleet_submitted.emit(null)
	if awaiting_target:
		_target_submitted.emit(Vector2i(-1, -1))


func _brain_now() -> AIBrain:
	if _brain == null:
		_brain = AIBrain.create(autopilot_difficulty)
	return _brain


func _auto_place() -> void:
	if awaiting_fleet and autopilot:
		submit_fleet(_brain_now().place_fleet())


func _auto_fire() -> void:
	var token := _auto_token
	var delay := _brain_now().think_time() * think_scale
	if delay > 0.01:
		var tree := Engine.get_main_loop() as SceneTree
		await tree.create_timer(delay, false).timeout
	# Control may have changed hands (or the match ended) while "thinking".
	if token != _auto_token or not awaiting_target or not autopilot:
		return
	submit_target(_brain_now().choose_target(_k))
