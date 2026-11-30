class_name BoardView
extends Node3D
## The physical electronic game unit: tray with own ocean, hinged lid with the
## target grid, console display, pegs and ship pieces. Also handles cell picking.

signal lid_opened

const CELL := 0.1
const H := 0.09
const WELL_C := 0.88
const OWN_GRID_Y := 0.0685
const LID_GRID_Y := -0.0215
const OPEN_ANGLE := 76.0

const CASE_SCENE := "res://assets/models/game_case.glb"
const PEG_SCENE := "res://assets/models/peg.glb"
const GRID_SHADER := preload("res://assets/shaders/grid_surface.gdshader")

enum GridId { NONE, OWN, TARGET }

var lid_pivot: Node3D
var own_grid: MeshInstance3D
var target_grid: MeshInstance3D
var own_mat: ShaderMaterial
var target_mat: ShaderMaterial
var display_main: Label3D
var display_sub: Label3D
var display_light: OmniLight3D
var btn_fire: Node3D
var _btn_fire_rest: Vector3
var _btn_fire_normal: Vector3

var _peg_scene: PackedScene
var _piece_scenes := {}
var _pieces := {}            ## ship_id -> Node3D on own grid
var _ghost: Node3D
var _own_pegs := {}          ## Vector2i -> Node3D
var _target_pegs := {}       ## Vector2i -> Node3D
var _sunk_markers: Array[Node3D] = []
var _hover_tweens := {}
var _display_tween: Tween
var _mat_red: StandardMaterial3D
var _mat_white: StandardMaterial3D
var _mat_piece: StandardMaterial3D
var _mat_ghost_ok: StandardMaterial3D
var _mat_ghost_bad: StandardMaterial3D
var _mat_sunk: StandardMaterial3D


func _ready() -> void:
	_make_materials()
	_peg_scene = load(PEG_SCENE)
	for def in Rules.FLEET:
		_piece_scenes[def.id] = load("res://assets/models/piece_%s.glb" % def.id)
	_build_case()
	_build_grids()
	_build_labels()
	_build_display()


# --- construction -----------------------------------------------------------

func _make_materials() -> void:
	_mat_red = StandardMaterial3D.new()
	_mat_red.albedo_color = Color(0.85, 0.05, 0.04)
	_mat_red.roughness = 0.25
	_mat_red.clearcoat_enabled = true
	_mat_red.emission_enabled = true
	_mat_red.emission = Color(1.0, 0.1, 0.05)
	_mat_red.emission_energy_multiplier = 0.6
	_mat_white = StandardMaterial3D.new()
	_mat_white.albedo_color = Color(0.92, 0.94, 0.96)
	_mat_white.roughness = 0.3
	_mat_white.clearcoat_enabled = true
	_mat_white.emission_enabled = true
	_mat_white.emission = Color(0.6, 0.8, 1.0)
	_mat_white.emission_energy_multiplier = 0.08
	_mat_piece = StandardMaterial3D.new()
	_mat_piece.albedo_color = Color(0.46, 0.49, 0.52)
	_mat_piece.roughness = 0.38
	_mat_piece.clearcoat_enabled = true
	_mat_piece.clearcoat = 0.6
	_mat_ghost_ok = StandardMaterial3D.new()
	_mat_ghost_ok.albedo_color = Color(0.3, 1.0, 0.6, 0.45)
	_mat_ghost_ok.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ghost_ok.emission_enabled = true
	_mat_ghost_ok.emission = Color(0.2, 1.0, 0.5)
	_mat_ghost_ok.emission_energy_multiplier = 0.8
	_mat_ghost_bad = _mat_ghost_ok.duplicate()
	_mat_ghost_bad.albedo_color = Color(1.0, 0.25, 0.2, 0.45)
	_mat_ghost_bad.emission = Color(1.0, 0.15, 0.1)
	_mat_sunk = StandardMaterial3D.new()
	_mat_sunk.albedo_color = Color(0.5, 0.02, 0.02, 0.55)
	_mat_sunk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_sunk.emission_enabled = true
	_mat_sunk.emission = Color(1.0, 0.12, 0.05)
	_mat_sunk.emission_energy_multiplier = 1.4


func _build_case() -> void:
	var case_scene: PackedScene = load(CASE_SCENE)
	var case_root := case_scene.instantiate()
	add_child(case_root)
	var lid := case_root.find_child("lid", true, false) as Node3D
	btn_fire = case_root.find_child("btn_fire", true, false) as Node3D
	lid_pivot = Node3D.new()
	lid_pivot.name = "LidPivot"
	lid_pivot.position = Vector3(0, H, 0)
	add_child(lid_pivot)
	if lid:
		lid.get_parent().remove_child(lid)
		lid_pivot.add_child(lid)
		lid.transform = Transform3D.IDENTITY
	lid_pivot.rotation_degrees.x = OPEN_ANGLE
	_set_shadows(case_root)
	if btn_fire:
		_btn_fire_rest = btn_fire.position
		_btn_fire_normal = btn_fire.basis.y.normalized()


func _set_shadows(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in n.get_children():
		_set_shadows(c)


func _make_grid(mode: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = GRID_SHADER
	mat.set_shader_parameter("mode", mode)
	if mode == 1:
		mat.set_shader_parameter("deep_color", Color(0.01, 0.025, 0.05))
		mat.set_shader_parameter("line_color", Color(0.2, 0.75, 1.0))
		mat.set_shader_parameter("line_glow", 0.9)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_grids() -> void:
	own_grid = _make_grid(0)
	own_grid.name = "OwnGrid"
	own_grid.position = Vector3(0, OWN_GRID_Y, WELL_C)
	add_child(own_grid)
	own_mat = own_grid.material_override
	target_grid = _make_grid(1)
	target_grid.name = "TargetGrid"
	target_grid.position = Vector3(0, LID_GRID_Y, -WELL_C)
	lid_pivot.add_child(target_grid)
	target_mat = target_grid.material_override


func _label(text: String, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0009
	l.modulate = color
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.font = UITheme.mono_font()
	l.rotation_degrees.x = -90
	return l


func _build_labels() -> void:
	var c := Color(0.45, 0.85, 1.0, 0.9)
	for i in Rules.GRID_SIZE:
		var col_x := (i + 0.5) * CELL - 0.5
		var a := _label(char(65 + i), 44, c)
		a.position = own_grid.position + Vector3(col_x, H - OWN_GRID_Y + 0.001, -0.565)
		add_child(a)
		var n := _label(str(i + 1), 44, c)
		n.position = own_grid.position + Vector3(-0.585, H - OWN_GRID_Y + 0.001, col_x)
		add_child(n)
		var ta := _label(char(65 + i), 44, c)
		ta.position = Vector3(col_x, 0.001 - LID_GRID_Y, -0.565)
		target_grid.add_child(ta)
		var tn := _label(str(i + 1), 44, c)
		tn.position = Vector3(-0.585, 0.001 - LID_GRID_Y, col_x)
		target_grid.add_child(tn)


func _build_display() -> void:
	# Console slope (Godot coords): front (z .27, y .115) -> back (z .03, y .19).
	var slope := atan2(0.075, 0.24)
	var rot_x := -(PI / 2 - slope)
	var normal := Vector3(0, cos(slope), sin(slope))
	var center := Vector3(-0.02, 0.1525, 0.15) + normal * 0.0085
	display_main = Label3D.new()
	display_main.font = UITheme.mono_font()
	display_main.font_size = 64
	display_main.pixel_size = 0.00042
	display_main.modulate = Color(0.35, 1.0, 0.85)
	display_main.outline_size = 0
	display_main.shaded = false
	display_main.position = center + Vector3(0, 0, 0) + _slope_up(slope) * 0.018
	display_main.rotation.x = rot_x
	display_main.text = ""
	add_child(display_main)
	display_sub = display_main.duplicate()
	display_sub.font_size = 40
	display_sub.modulate = Color(0.3, 0.8, 0.7, 0.85)
	display_sub.position = center - _slope_up(slope) * 0.03
	add_child(display_sub)
	display_light = OmniLight3D.new()
	display_light.light_color = Color(0.3, 1.0, 0.8)
	display_light.light_energy = 0.25
	display_light.omni_range = 0.35
	display_light.position = center + normal * 0.05
	add_child(display_light)


func _slope_up(slope: float) -> Vector3:
	return Vector3(0, sin(slope), -cos(slope))


# --- display -----------------------------------------------------------------

## Typewriter text on the console LCD.
func show_message(main: String, sub := "", color := Color(0.35, 1.0, 0.85)) -> void:
	if _display_tween:
		_display_tween.kill()
	display_main.modulate = color
	display_light.light_color = color
	display_sub.text = sub.to_upper()
	_display_tween = create_tween()
	var full := main.to_upper()
	display_main.text = ""
	_display_tween.tween_method(func(v: float): display_main.text = full.substr(0, int(v)), 0.0, float(full.length()), 0.025 * full.length())


func flash_display(color: Color, times := 3) -> void:
	var t := create_tween()
	for i in times:
		t.tween_property(display_light, "light_energy", 1.2, 0.06)
		t.tween_property(display_light, "light_energy", 0.25, 0.12)
	display_main.modulate = color


func press_fire_button() -> void:
	if btn_fire == null:
		return
	var t := create_tween()
	t.tween_property(btn_fire, "position", _btn_fire_rest - _btn_fire_normal * 0.008, 0.06)
	t.tween_property(btn_fire, "position", _btn_fire_rest, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- coordinates & picking ----------------------------------------------------

static func cell_local(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL - 0.5, 0, (cell.y + 0.5) * CELL - 0.5)


func cell_global(grid: int, cell: Vector2i) -> Vector3:
	var g := own_grid if grid == GridId.OWN else target_grid
	return g.to_global(cell_local(cell))


func grid_normal(grid: int) -> Vector3:
	var g := own_grid if grid == GridId.OWN else target_grid
	return g.global_basis.y.normalized()


## Returns {grid, cell} for a screen position, or grid NONE.
func pick(camera: Camera3D, screen_pos: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var best := {"grid": GridId.NONE, "cell": Vector2i(-1, -1)}
	var best_t := INF
	for pair in [[GridId.OWN, own_grid], [GridId.TARGET, target_grid]]:
		var g: MeshInstance3D = pair[1]
		var plane := Plane(g.global_basis.y.normalized(), g.global_position)
		var hit = plane.intersects_ray(origin, dir)
		if hit == null:
			continue
		var local: Vector3 = g.to_local(hit)
		if absf(local.x) > 0.5 or absf(local.z) > 0.5:
			continue
		var t := origin.distance_to(hit)
		if t < best_t:
			best_t = t
			var cx := clampi(int(floor((local.x + 0.5) / CELL)), 0, 9)
			var cy := clampi(int(floor((local.z + 0.5) / CELL)), 0, 9)
			best = {"grid": pair[0], "cell": Vector2i(cx, cy)}
	return best


func set_hover(grid: int, cell: Vector2i, color := Color(0.2, 1.0, 0.6)) -> void:
	for pair in [[GridId.OWN, own_mat], [GridId.TARGET, target_mat]]:
		var mat: ShaderMaterial = pair[1]
		if pair[0] == grid and cell.x >= 0:
			mat.set_shader_parameter("hover_cell", Vector2(cell))
			mat.set_shader_parameter("hover_color", color)
			mat.set_shader_parameter("hover_strength", 1.0)
		else:
			mat.set_shader_parameter("hover_strength", 0.0)
			mat.set_shader_parameter("hover_cell", Vector2(-1, -1))


func pulse_grid(grid: int, color: Color) -> void:
	var mat := own_mat if grid == GridId.OWN else target_mat
	mat.set_shader_parameter("line_color", color)
	var t := create_tween()
	t.tween_method(func(v): mat.set_shader_parameter("pulse", v), 1.0, 0.0, 0.6)
	var base := Color(0.45, 0.85, 1.0) if grid == GridId.OWN else Color(0.2, 0.75, 1.0)
	t.tween_callback(func(): mat.set_shader_parameter("line_color", base))


# --- ship pieces -------------------------------------------------------------

func _piece_transform(ship_id: String, origin: Vector2i, horizontal: bool) -> Transform3D:
	var length := Rules.ship_length(ship_id)
	var cells := Rules.ship_cells(origin, length, horizontal)
	var center := (cell_local(cells[0]) + cell_local(cells[cells.size() - 1])) * 0.5
	var basis := Basis.IDENTITY if horizontal else Basis(Vector3.UP, -PI / 2)
	return Transform3D(basis, center)


func _make_piece(ship_id: String, mat: Material) -> Node3D:
	var n: Node3D = _piece_scenes[ship_id].instantiate()
	_apply_material(n, mat)
	return n


func _apply_material(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = mat
	for c in n.get_children():
		_apply_material(c, mat)


func show_fleet(board: Board, animate := false) -> void:
	clear_pieces()
	if board == null:
		return
	var i := 0
	for s in board.ships:
		place_piece(s.id, s.origin, s.horizontal, animate, i * 0.08)
		i += 1


func place_piece(ship_id: String, origin: Vector2i, horizontal: bool, animate := true, delay := 0.0) -> void:
	remove_piece(ship_id)
	var p := _make_piece(ship_id, _mat_piece)
	p.name = "piece_" + ship_id
	own_grid.add_child(p)
	var xf := _piece_transform(ship_id, origin, horizontal)
	p.transform = xf
	_pieces[ship_id] = p
	if animate:
		p.position.y += 0.12
		var t := create_tween()
		t.tween_interval(delay)
		t.tween_property(p, "position:y", xf.origin.y, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func remove_piece(ship_id: String) -> void:
	if _pieces.has(ship_id):
		_pieces[ship_id].queue_free()
		_pieces.erase(ship_id)


func clear_pieces() -> void:
	for id in _pieces:
		_pieces[id].queue_free()
	_pieces.clear()


func lift_piece(ship_id: String, lifted: bool) -> void:
	if not _pieces.has(ship_id):
		return
	var p: Node3D = _pieces[ship_id]
	var t := create_tween()
	t.tween_property(p, "position:y", 0.04 if lifted else 0.0, 0.12)


func show_ghost(ship_id: String, origin: Vector2i, horizontal: bool, valid: bool) -> void:
	if _ghost == null or _ghost.get_meta("ship_id", "") != ship_id:
		hide_ghost()
		_ghost = _make_piece(ship_id, _mat_ghost_ok)
		_ghost.set_meta("ship_id", ship_id)
		own_grid.add_child(_ghost)
	_apply_material(_ghost, _mat_ghost_ok if valid else _mat_ghost_bad)
	var target := _piece_transform(ship_id, origin, horizontal)
	target.origin.y = 0.03
	_ghost.transform = _ghost.transform.interpolate_with(target, 0.5) if _ghost.visible else target
	_ghost.visible = true
	var cells := Rules.ship_cells(origin, Rules.ship_length(ship_id), horizontal)
	var a: Vector2i = cells[0]
	var b: Vector2i = cells[cells.size() - 1]
	own_mat.set_shader_parameter("ghost_rect", Vector4(a.x, a.y, b.x, b.y))
	own_mat.set_shader_parameter("ghost_color", Color(0.2, 1.0, 0.5) if valid else Color(1.0, 0.2, 0.15))


func hide_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	own_mat.set_shader_parameter("ghost_rect", Vector4(-1, -1, -2, -2))


# --- pegs ---------------------------------------------------------------------

func _peg_height_on_own(cell: Vector2i) -> float:
	# Find the top of any ship piece at this cell with a downward ray.
	var top := 0.0
	var pos := cell_local(cell)
	for id in _pieces:
		var p: Node3D = _pieces[id]
		for mi in p.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var to_mesh := (own_grid.global_transform.affine_inverse() * m.global_transform).affine_inverse()
			var o := to_mesh * (pos + Vector3(0, 0.5, 0))
			var d := (to_mesh.basis * Vector3.DOWN).normalized()
			var faces := m.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(o, d, faces[i], faces[i + 1], faces[i + 2])
				if hit != null:
					var world_y := (own_grid.global_transform.affine_inverse() * m.global_transform * (hit as Vector3)).y
					top = maxf(top, world_y)
	return top


func add_peg(grid: int, cell: Vector2i, hit: bool, animate := true) -> Node3D:
	var store := _own_pegs if grid == GridId.OWN else _target_pegs
	if store.has(cell):
		return store[cell]
	var peg: Node3D = _peg_scene.instantiate()
	var mat := (_mat_red if hit else _mat_white).duplicate() as StandardMaterial3D
	_apply_material(peg, mat)
	var parent := own_grid if grid == GridId.OWN else target_grid
	parent.add_child(peg)
	var rest := cell_local(cell)
	if grid == GridId.OWN and hit:
		rest.y = _peg_height_on_own(cell) - 0.004
	peg.position = rest
	store[cell] = peg
	if animate:
		peg.position = rest + Vector3(0, 0.16, 0)
		peg.scale = Vector3(0.6, 1.6, 0.6)
		var t := create_tween().set_parallel()
		t.tween_property(peg, "position", rest, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(peg, "scale", Vector3(1.25, 0.7, 1.25), 0.22).set_delay(0.0)
		t.chain().tween_property(peg, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		mat.emission_energy_multiplier = 5.0 if hit else 2.0
		var t2 := create_tween()
		t2.tween_interval(0.22)
		t2.tween_property(mat, "emission_energy_multiplier", 0.6 if hit else 0.08, 1.2)
	return peg


func mark_sunk_on_target(cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	var a := cell_local(cells[0])
	var b := cell_local(cells[cells.size() - 1])
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var horizontal := cells[0].y == cells[cells.size() - 1].y
	var length := CELL * cells.size() - 0.02
	bm.size = Vector3(length, 0.006, 0.07) if horizontal else Vector3(0.07, 0.006, length)
	bar.mesh = bm
	bar.material_override = _mat_sunk.duplicate()
	bar.position = (a + b) * 0.5 + Vector3(0, 0.003, 0)
	target_grid.add_child(bar)
	_sunk_markers.append(bar)
	bar.scale = Vector3(0.01, 1, 0.01)
	var t := create_tween()
	t.tween_property(bar, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Darken a sunk piece on our own board.
func mark_piece_sunk(ship_id: String) -> void:
	if not _pieces.has(ship_id):
		return
	var m := _mat_piece.duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.12, 0.1, 0.09)
	m.roughness = 0.8
	_apply_material(_pieces[ship_id], m)
	var p: Node3D = _pieces[ship_id]
	var t := create_tween()
	t.tween_property(p, "rotation:z", deg_to_rad(6), 0.6).set_trans(Tween.TRANS_SINE)


func clear_pegs() -> void:
	for d in [_own_pegs, _target_pegs]:
		for c in d:
			d[c].queue_free()
		d.clear()
	for m in _sunk_markers:
		m.queue_free()
	_sunk_markers.clear()


func reset_board() -> void:
	clear_pegs()
	clear_pieces()
	hide_ghost()
	set_hover(GridId.NONE, Vector2i(-1, -1))


## Rebuild visible state from a seat's board + knowledge (used for hot-seat switches).
func show_perspective(board: Board, knowledge: TargetKnowledge) -> void:
	reset_board()
	show_fleet(board, false)
	if board:
		for c in board.shots:
			add_peg(GridId.OWN, c, board.shots[c], false)
	if knowledge:
		for y in Rules.GRID_SIZE:
			for x in Rules.GRID_SIZE:
				var st := knowledge.get_cell(Vector2i(x, y))
				if st != TargetKnowledge.Cell.UNKNOWN:
					add_peg(GridId.TARGET, Vector2i(x, y), st != TargetKnowledge.Cell.MISS, false)
		for id in knowledge.sunk_ships:
			mark_sunk_on_target(knowledge.sunk_ships[id])
	if board:
		for s in board.ships:
			if s.is_sunk():
				mark_piece_sunk(s.id)
