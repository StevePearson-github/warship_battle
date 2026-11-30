class_name MatchPresenter
extends Node
## Bridges a MatchController to the 3D board, the ocean cut-away, the HUD and
## audio. Also owns player input for fleet placement and targeting.

signal finished(winner: int, summary: Dictionary)
signal aborted(reason: String)

var arena: Arena
var board: BoardView
var ocean: OceanView
var hud: HUD
var audio: AudioDirector
var controller: MatchController

var focus := 0                ## seat whose perspective the board shows
var hotseat := false          ## two local humans sharing the device
var spectator := false        ## no local humans (AI vs AI, AI vs network)
var speed := 1.0

enum Mode { IDLE, PLACING, TARGETING, WAITING }
var mode := Mode.IDLE
var _place_seat: LocalHumanSeat
var _place_board: Board
var _place_selected := ""
var _place_horizontal := true
var _place_hover := Vector2i(-1, -1)
var _target_seat: LocalHumanSeat
var _target_k: TargetKnowledge
var _target_cursor := Vector2i(4, 4)
var _target_locked := false
var _last_hover := Vector2i(-1, -1)
var _confirm_fire := false     ## touch: tap to aim, tap again to fire


func setup(p_arena: Arena, p_ocean: OceanView, p_hud: HUD, p_audio: AudioDirector, mc: MatchController) -> void:
	arena = p_arena
	board = arena.board
	ocean = p_ocean
	hud = p_hud
	audio = p_audio
	controller = mc
	controller.presenter = self
	var humans := 0
	for i in 2:
		var s := controller.seats[i]
		if s is LocalHumanSeat:
			humans += 1
			s.placement_requested.connect(_on_placement_requested)
			s.target_requested.connect(_on_target_requested)
			s.autopilot_changed.connect(_on_autopilot_changed)
	hotseat = humans == 2
	spectator = humans == 0
	focus = 0
	for i in 2:
		if controller.seats[i].is_local_human():
			focus = i
			break
	if spectator:
		for i in 2:
			if not controller.seats[i].is_remote():
				focus = i
				break
	_confirm_fire = DisplayServer.is_touchscreen_available()
	controller.phase_changed.connect(_on_phase)
	controller.fleet_ready.connect(_on_fleet_ready)
	controller.turn_started.connect(_on_turn_started)
	controller.match_over.connect(_on_match_over)
	controller.match_aborted.connect(_on_aborted)
	hud.placement_action.connect(_on_placement_action)
	hud.fire_pressed.connect(_on_fire_pressed)
	hud.view_toggled.connect(_on_view_toggled)
	hud.autopilot_pressed.connect(toggle_autopilot)
	hud.speed_changed.connect(func(v): speed = v)
	board.reset_board()
	hud.setup_match(controller.seats[focus].display_name, controller.seats[1 - focus].display_name, spectator)
	audio.music("battle")


func _exit_tree() -> void:
	hud.placement_action.disconnect(_on_placement_action)
	hud.fire_pressed.disconnect(_on_fire_pressed)
	hud.view_toggled.disconnect(_on_view_toggled)
	hud.autopilot_pressed.disconnect(toggle_autopilot)
	hud.hide_placement()


func _scaled(t: float) -> float:
	return t / maxf(speed, 0.1)


func _wait(t: float) -> void:
	await get_tree().create_timer(_scaled(t), false).timeout


# --- phase / turn events --------------------------------------------------------

func _on_phase(phase: int) -> void:
	match phase:
		MatchController.Phase.PLACEMENT:
			if spectator:
				board.show_message("DEPLOYING FLEETS", "STAND BY")
		MatchController.Phase.BATTLE:
			board.show_perspective(controller.seats[focus].board, controller.knowledge[focus])
			hud.update_fleets(controller.seats[focus].board, controller.knowledge[focus], controller.knowledge[1 - focus])
			hud.announce("BATTLE STATIONS", UITheme.AMBER)
			audio.sfx("console_boot")
			audio.voice("fleet_ready")
			arena.director.go("battle", 1.4)


func _on_fleet_ready(idx: int, b: Board) -> void:
	if idx == focus:
		board.show_fleet(b, true)
		audio.sfx("piece_place")


func _on_turn_started(idx: int) -> void:
	var me := idx == focus
	var attacker := controller.seats[idx]
	var auto := attacker is LocalHumanSeat and (attacker as LocalHumanSeat).autopilot
	hud.set_turn(attacker.display_name, me and not spectator, spectator, auto)
	if auto and me:
		board.show_message("AUTOPILOT", "SELECTING TARGET", UITheme.ACCENT)
		arena.director.go("aim", 0.9)
	elif spectator:
		board.show_message("%s FIRING" % attacker.display_name, "")
		if speed <= 1.5:
			arena.director.go("battle", 0.8)
	elif not attacker.is_local_human() or auto:
		board.show_message("ENEMY TARGETING", "BRACE FOR IMPACT", UITheme.AMBER)
		audio.sfx("enemy_turn", -4.0)
		if controller.knowledge[idx].shots_fired % 4 == 0:
			audio.voice("enemy_turn")
		arena.director.go("own", 1.0)


# --- placement ---------------------------------------------------------------------

func _on_placement_requested(seat: LocalHumanSeat) -> void:
	var idx := controller.seats.find(seat)
	if hotseat and idx != focus:
		await _switch_focus(idx, "%s — DEPLOY YOUR FLEET" % seat.display_name)
	elif hotseat:
		await _curtain("%s — DEPLOY YOUR FLEET" % seat.display_name)
	_place_seat = seat
	_place_board = Board.new()
	_place_selected = Rules.FLEET[0].id
	_place_horizontal = true
	mode = Mode.PLACING
	board.reset_board()
	arena.director.go("placement", 1.4)
	board.show_message("DEPLOY FLEET", "PLACE 5 SHIPS")
	hud.show_placement()
	_refresh_placement_ui()
	audio.voice("deploy")


func _refresh_placement_ui() -> void:
	var placed := []
	for s in _place_board.ships:
		placed.append(s.id)
	hud.update_placement(placed, _place_selected, _place_board.is_complete(), _place_horizontal)


func _on_placement_action(action: String, arg: String) -> void:
	if mode != Mode.PLACING:
		return
	match action:
		"select":
			_select_ship(arg)
		"rotate":
			_rotate()
		"random":
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			_place_board.randomize_fleet(rng)
			board.hide_ghost()
			board.show_fleet(_place_board, true)
			_place_selected = ""
			audio.sfx("piece_place")
		"clear":
			_place_board.clear()
			board.clear_pieces()
			_place_selected = Rules.FLEET[0].id
			audio.sfx("piece_pickup")
		"ready":
			if _place_board.is_complete():
				mode = Mode.WAITING
				board.hide_ghost()
				hud.hide_placement()
				audio.sfx("lock_on")
				board.show_message("FLEET DEPLOYED", "AWAITING ENEMY")
				var seat := _place_seat
				_place_seat = null
				if hotseat:
					board.reset_board()
				seat.submit_fleet(_place_board)
				return
	_refresh_placement_ui()
	_update_ghost()


func _select_ship(id: String) -> void:
	if _place_board.get_ship(id) != null:
		var s := _place_board.get_ship(id)
		_place_horizontal = s.horizontal
		_place_board.remove_ship(id)
		board.remove_piece(id)
		audio.sfx("piece_pickup")
	_place_selected = id
	audio.sfx("ui_click", -6.0)


func _rotate() -> void:
	_place_horizontal = not _place_horizontal
	audio.sfx("piece_rotate")
	_update_ghost()
	_refresh_placement_ui()


func _clamped_origin(cell: Vector2i, id: String) -> Vector2i:
	var length := Rules.ship_length(id)
	if _place_horizontal:
		return Vector2i(mini(cell.x, Rules.GRID_SIZE - length), cell.y)
	return Vector2i(cell.x, mini(cell.y, Rules.GRID_SIZE - length))


func _update_ghost() -> void:
	if mode != Mode.PLACING or _place_selected == "" or _place_hover.x < 0:
		board.hide_ghost()
		return
	var o := _clamped_origin(_place_hover, _place_selected)
	board.show_ghost(_place_selected, o, _place_horizontal, _place_board.can_place(_place_selected, o, _place_horizontal))


func _placement_click(cell: Vector2i) -> void:
	if _place_selected == "":
		var s := _place_board.ship_at(cell)
		if s != null:
			_select_ship(s.id)
			_update_ghost()
			_refresh_placement_ui()
		return
	var o := _clamped_origin(cell, _place_selected)
	if _place_board.place_ship(_place_selected, o, _place_horizontal):
		board.place_piece(_place_selected, o, _place_horizontal, true)
		audio.sfx("piece_place")
		_place_selected = ""
		for def in Rules.FLEET:
			if _place_board.get_ship(def.id) == null:
				_place_selected = def.id
				break
		if _place_board.is_complete():
			board.show_message("FLEET READY", "CONFIRM DEPLOYMENT")
	else:
		audio.sfx("error")
	_update_ghost()
	_refresh_placement_ui()


# --- targeting ------------------------------------------------------------------

func _on_target_requested(seat: LocalHumanSeat, k: TargetKnowledge) -> void:
	var idx := controller.seats.find(seat)
	if hotseat and idx != focus:
		await _switch_focus(idx, "%s — YOUR TURN" % seat.display_name)
	_target_seat = seat
	_target_k = k
	_target_locked = false
	mode = Mode.TARGETING
	arena.director.go("aim", 0.9)
	board.show_message("YOUR TURN", "SELECT TARGET")
	audio.sfx("turn_alert", -2.0)
	if hotseat:
		audio.voice("player%d_turn" % (idx + 1))
	elif k.shots_fired % 3 == 0:
		audio.voice("your_turn")
	hud.set_fire_enabled(false)
	if _last_hover.x >= 0:
		_target_cursor = _last_hover
		board.set_hover(BoardView.GridId.TARGET, _target_cursor)


func _target_hover(cell: Vector2i) -> void:
	if cell == _last_hover:
		return
	_last_hover = cell
	_target_cursor = cell
	var known := _target_k.get_cell(cell) != TargetKnowledge.Cell.UNKNOWN
	board.set_hover(BoardView.GridId.TARGET, cell, UITheme.DANGER if known else UITheme.OK)
	hud.set_coordinate(Rules.cell_label(cell), not known)
	audio.sfx("target_tick", -14.0, 0.0)
	if _confirm_fire:
		hud.set_fire_enabled(not known)


func _try_fire(cell: Vector2i) -> void:
	if mode != Mode.TARGETING or _target_locked:
		return
	if _target_k.get_cell(cell) != TargetKnowledge.Cell.UNKNOWN:
		audio.sfx("error")
		return
	_target_locked = true
	mode = Mode.WAITING
	hud.set_fire_enabled(false)
	audio.sfx("lock_on")
	board.show_message("TARGET LOCKED", Rules.cell_label(cell), UITheme.AMBER)
	await _wait(0.25)
	var seat := _target_seat
	_target_seat = null
	seat.submit_target(cell)


func _on_fire_pressed() -> void:
	if mode == Mode.TARGETING and _target_cursor.x >= 0:
		_try_fire(_target_cursor)


# --- autopilot ------------------------------------------------------------------------

## The local seat the autopilot controls acts on: the player in focus (hot-seat), or the
## only local human. Null when nobody on this device is playing (spectating).
func autopilot_seat() -> LocalHumanSeat:
	if spectator:
		return null
	var s := controller.seats[focus]
	return s as LocalHumanSeat if s is LocalHumanSeat else null


func toggle_autopilot() -> void:
	var s := autopilot_seat()
	if s:
		s.set_autopilot(not s.autopilot)


func set_autopilot(on: bool, difficulty := -1) -> void:
	var s := autopilot_seat()
	if s:
		s.set_autopilot(on, difficulty)


func _on_autopilot_changed(seat: LocalHumanSeat, on: bool) -> void:
	if seat == autopilot_seat():
		hud.set_autopilot_state(on, AIBrain.difficulty_name(seat.autopilot_difficulty))
	if not on:
		if seat.awaiting_target:
			hud.set_turn(seat.display_name, true, false, false)  # target_requested follows
		return
	audio.sfx("lock_on", -4.0)
	# Hand any in-progress interaction over to the computer.
	if mode == Mode.PLACING and _place_seat == seat:
		_place_seat = null
		mode = Mode.WAITING
		board.hide_ghost()
		hud.hide_placement()
		board.show_message("AUTOPILOT", "DEPLOYING FLEET", UITheme.ACCENT)
	elif mode == Mode.TARGETING and _target_seat == seat:
		mode = Mode.WAITING
		_target_locked = true
		board.set_hover(BoardView.GridId.NONE, Vector2i(-1, -1))
		hud.set_coordinate("", true)
		hud.set_fire_enabled(false)
		hud.set_turn(seat.display_name, true, false, true)
		board.show_message("AUTOPILOT", "SELECTING TARGET", UITheme.ACCENT)


func _on_view_toggled() -> void:
	if mode == Mode.PLACING:
		return
	var next := "own" if arena.director.current in ["aim", "battle"] else ("aim" if mode == Mode.TARGETING else "battle")
	arena.director.go(next, 0.8)


# --- input ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.PLACING:
		_placement_input(event)
	elif mode == Mode.TARGETING:
		_targeting_input(event)


func _pick(pos: Vector2) -> Dictionary:
	return board.pick(arena.camera, pos)


func _placement_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var p := _pick(event.position)
		var cell: Vector2i = p.cell if p.grid == BoardView.GridId.OWN else Vector2i(-1, -1)
		if cell != _place_hover:
			_place_hover = cell
			_update_ghost()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_rotate()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var p := _pick(event.position)
			if p.grid == BoardView.GridId.OWN:
				_place_hover = p.cell
				_placement_click(p.cell)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_rotate()
	elif event is InputEventScreenTouch and event.pressed:
		var p := _pick(event.position)
		if p.grid == BoardView.GridId.OWN:
			_place_hover = p.cell
			_placement_click(p.cell)
	elif event.is_action_pressed("ui_text_backspace") or (event is InputEventKey and event.pressed and event.keycode == KEY_R):
		_rotate()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		_on_placement_action("random", "")


func _targeting_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var p := _pick(event.position)
		if p.grid == BoardView.GridId.TARGET:
			_target_hover(p.cell)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := _pick(event.position)
		if p.grid == BoardView.GridId.TARGET:
			_target_hover(p.cell)
			if not _confirm_fire:
				_try_fire(p.cell)
	elif event is InputEventScreenTouch and event.pressed:
		var p := _pick(event.position)
		if p.grid == BoardView.GridId.TARGET:
			if p.cell == _last_hover and _confirm_fire:
				_try_fire(p.cell)
			else:
				_target_hover(p.cell)
	else:
		var d := Vector2i.ZERO
		if event.is_action_pressed("ui_left"):
			d = Vector2i(-1, 0)
		elif event.is_action_pressed("ui_right"):
			d = Vector2i(1, 0)
		elif event.is_action_pressed("ui_up"):
			d = Vector2i(0, -1)
		elif event.is_action_pressed("ui_down"):
			d = Vector2i(0, 1)
		elif event.is_action_pressed("ui_accept"):
			_try_fire(_target_cursor)
			get_viewport().set_input_as_handled()
			return
		if d != Vector2i.ZERO:
			var c := _target_cursor + d
			c = Vector2i(clampi(c.x, 0, 9), clampi(c.y, 0, 9))
			_last_hover = Vector2i(-1, -1)
			_target_hover(c)
			get_viewport().set_input_as_handled()


# --- hot-seat ------------------------------------------------------------------

func _curtain(text: String) -> void:
	hud.show_curtain(text)
	await hud.curtain_dismissed


func _switch_focus(idx: int, text: String) -> void:
	board.reset_board()
	board.show_message("STAND BY", "")
	await _curtain(text)
	focus = idx
	if controller.phase == MatchController.Phase.BATTLE:
		board.show_perspective(controller.seats[focus].board, controller.knowledge[focus])
		hud.update_fleets(controller.seats[focus].board, controller.knowledge[focus], controller.knowledge[1 - focus])
	hud.setup_match(controller.seats[focus].display_name, controller.seats[1 - focus].display_name, false)


# --- the shot sequence (awaited by MatchController) ---------------------------

func play_shot(attacker: int, r: ShotResult) -> void:
	mode = Mode.WAITING
	board.set_hover(BoardView.GridId.NONE, Vector2i(-1, -1))
	var attacking := attacker == focus
	var grid := BoardView.GridId.TARGET if attacking else BoardView.GridId.OWN
	var label := Rules.cell_label(r.cell)
	var fast := speed > 1.5
	if attacking:
		board.press_fire_button()
		audio.sfx("fire_button")
	board.show_message("FIRING  %s" % label if attacking else "INCOMING  %s" % label, "", UITheme.AMBER if not attacking else Color(0.35, 1.0, 0.85))
	audio.sfx("launch", -3.0)
	var at := board.cell_global(grid, r.cell)
	arena.director.focus_point(at, board.grid_normal(grid), 1.45, 40.0, _scaled(0.7))
	await _wait(0.6)
	var cinematic := GameSettings.cinematics and speed <= 2.0
	if cinematic:
		var params := _ocean_params(attacker, r, attacking, label, fast)
		audio.sfx("incoming", -6.0)
		var impact_cb := func(hit: bool):
			audio.sfx("explosion_%d" % (1 + randi() % 2) if hit else "splash")
			if not attacking and hit:
				audio.sfx("alarm", -8.0)
		ocean.impacted.connect(impact_cb, CONNECT_ONE_SHOT)
		await ocean.play(params)
		if ocean.impacted.is_connected(impact_cb):
			ocean.impacted.disconnect(impact_cb)
		if r.sunk_id != "":
			audio.sfx("sink", -2.0)
	else:
		await _wait(0.35)
		audio.sfx("explosion_far" if r.hit else "splash", -6.0)
	# Peg goes in.
	board.add_peg(grid, r.cell, r.hit)
	audio.sfx("peg_insert")
	arena.flash(at + board.grid_normal(grid) * 0.08, UITheme.DANGER if r.hit else Color(0.7, 0.85, 1.0), 0.9 if r.hit else 0.35)
	board.pulse_grid(grid, UITheme.DANGER if r.hit else UITheme.ACCENT)
	if r.hit:
		arena.director.add_shake(0.35 if not cinematic else 0.15)
	if attacking:
		board.show_message("HIT!" if r.hit else "MISS", label, UITheme.DANGER if r.hit else Color(0.7, 0.9, 1.0))
		if r.sunk_id != "":
			board.mark_sunk_on_target(r.sunk_cells)
			audio.voice("sunk_" + r.sunk_id, true)
			hud.announce("%s DESTROYED" % Rules.ship_name(r.sunk_id).to_upper(), UITheme.AMBER)
		else:
			audio.voice("hit" if r.hit else "miss", true)
	else:
		board.show_message("WE'RE HIT!" if r.hit else "THEY MISSED", label, UITheme.DANGER if r.hit else Color(0.7, 0.9, 1.0))
		if r.sunk_id != "":
			board.mark_piece_sunk(r.sunk_id)
			audio.voice("lost_" + r.sunk_id, true)
			hud.announce("%s LOST" % Rules.ship_name(r.sunk_id).to_upper(), UITheme.DANGER)
		else:
			audio.voice("we_hit" if r.hit else "they_missed", true)
	hud.update_fleets(controller.seats[focus].board, controller.knowledge[focus], controller.knowledge[1 - focus])
	hud.log_shot(controller.seats[attacker].display_name, label, r, attacking)
	await _wait(0.9 if r.sunk_id == "" else 1.6)
	if not r.game_over:
		arena.director.go("battle", _scaled(0.8))


func _ocean_params(attacker: int, r: ShotResult, attacking: bool, label: String, fast: bool) -> Dictionary:
	var p := {"hit": r.hit, "sunk": r.sunk_id != "", "label": label, "attacking": attacking, "fast": fast}
	var defender_board: Board = controller.seats[1 - attacker].board if not attacking or spectator else null
	if not attacking and controller.seats[focus].board:
		defender_board = controller.seats[focus].board
	var ship: Board.Ship = null
	if defender_board:
		ship = defender_board.ship_at(r.cell)
	if r.sunk_id != "":
		p.ship_id = r.sunk_id
		var cells := r.sunk_cells
		p.ship_len = cells.size()
		p.cell_index = maxi(0, cells.find(r.cell))
		var prior := []
		for i in cells.size():
			if i != p.cell_index:
				prior.append(i)
		p.prior_hits = prior
	elif ship != null and not attacking:
		# Our own ship: we know exactly which one and where it was hit before.
		p.ship_id = ship.id
		p.ship_len = ship.cells.size()
		p.cell_index = ship.cells.find(r.cell)
		var prior := []
		for i in ship.cells.size():
			var c: Vector2i = ship.cells[i]
			if c != r.cell and defender_board.shots.get(c, false):
				prior.append(i)
		p.prior_hits = prior
	else:
		# Enemy ship identity is secret until sunk: show a random unsunk class.
		var pool: Array = controller.knowledge[attacker].remaining.duplicate() if attacking else Rules.FLEET.map(func(d): return d.id)
		if pool.is_empty():
			pool = ["cruiser"]
		p.ship_id = pool[randi() % pool.size()]
		p.ship_len = Rules.ship_length(p.ship_id)
		p.cell_index = randi() % p.ship_len
		p.prior_hits = []
	return p


# --- end ------------------------------------------------------------------------

func _on_match_over(winner: int, summary: Dictionary) -> void:
	mode = Mode.IDLE
	var won := winner == focus and not spectator
	if spectator:
		hud.announce("%s WINS" % controller.seats[winner].display_name.to_upper(), UITheme.AMBER)
		audio.sfx("victory")
	elif hotseat:
		hud.announce("%s WINS" % controller.seats[winner].display_name.to_upper(), UITheme.AMBER)
		audio.sfx("victory")
		audio.voice("victory")
	elif won:
		hud.announce("VICTORY", UITheme.OK)
		audio.sfx("victory")
		audio.voice("victory")
	else:
		hud.announce("DEFEAT", UITheme.DANGER)
		audio.sfx("defeat")
		audio.voice("defeat")
	# Reveal the loser's remaining fleet on the target grid.
	var enemy_board := controller.seats[1 - focus].board
	if enemy_board:
		for s in enemy_board.ships:
			if not s.is_sunk():
				board.mark_sunk_on_target(s.cells)
	board.show_message("VICTORY" if won or spectator or hotseat else "DEFEAT", "GAME OVER", UITheme.OK if won else UITheme.DANGER)
	audio.music("menu", 3.0)
	arena.director.go("results", 2.5)
	await get_tree().create_timer(2.2, false).timeout
	summary["won"] = won
	summary["focus"] = focus
	summary["spectator"] = spectator
	summary["hotseat"] = hotseat
	finished.emit(winner, summary)


func _on_aborted(reason: String) -> void:
	mode = Mode.IDLE
	hud.hide_placement()
	aborted.emit(reason)
