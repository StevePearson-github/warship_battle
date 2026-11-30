class_name LocalHumanSeat
extends Seat
## A human on this device. The UI listens for the *_requested signals and
## answers via submit_fleet() / submit_target().

signal placement_requested(seat: LocalHumanSeat)
signal target_requested(seat: LocalHumanSeat, knowledge: TargetKnowledge)
signal _fleet_submitted(b: Board)
signal _target_submitted(cell: Vector2i)

var awaiting_target := false
var awaiting_fleet := false


func _init(p_name := "Player") -> void:
	display_name = p_name


func kind() -> int:
	return Kind.LOCAL_HUMAN


func setup_fleet() -> Board:
	awaiting_fleet = true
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
	target_requested.emit(self, k)
	var cell: Vector2i = await _target_submitted
	awaiting_target = false
	return cell


func submit_target(cell: Vector2i) -> void:
	if awaiting_target:
		_target_submitted.emit(cell)


func cancel() -> void:
	if awaiting_fleet:
		_fleet_submitted.emit(null)
	if awaiting_target:
		_target_submitted.emit(Vector2i(-1, -1))
