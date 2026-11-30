class_name Seat
extends RefCounted
## One side of a match. MatchController talks to seats only through this
## interface, so any mix of local humans, AI and network players works.
## All methods may be coroutines; callers always `await` them.

enum Kind { LOCAL_HUMAN, AI, NETWORK }

var display_name := "Player"
var board: Board   ## own fleet; null for remote seats (we never see it until reveal)


func kind() -> int:
	return Kind.LOCAL_HUMAN


func is_local_human() -> bool:
	return kind() == Kind.LOCAL_HUMAN


func is_remote() -> bool:
	return kind() == Kind.NETWORK


## Produce (or await) this seat's fleet. Returns null on abort.
func setup_fleet() -> Board:
	return board


## Called once both fleets exist, before the first shot.
## `local_board` is the fleet of the local seat on this device (for network commit).
func prepare(_local_board: Board) -> bool:
	return true


## Pick a cell to fire at. Returns Vector2i(-1, -1) on abort.
func choose_target(_k: TargetKnowledge) -> Vector2i:
	return Vector2i(-1, -1)


## The opponent fires at this seat. Returns the result (null on abort).
func resolve_shot(cell: Vector2i) -> ShotResult:
	return board.receive_shot(cell)


## The result of this seat's own shot is known.
func notify_result(_result: ShotResult) -> void:
	pass


## Called when the match ends. Network seats exchange reveals and audit.
## Returns a list of fair-play problems (empty when fine).
func finish(_local_board: Board) -> Array[String]:
	return []


## Abort any pending await (e.g. leaving the match).
func cancel() -> void:
	pass
