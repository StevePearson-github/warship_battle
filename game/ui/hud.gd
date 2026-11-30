class_name HUD
extends Control
## In-match heads-up display: turn banner, fleet status, shot log, placement
## panel, fire button (touch), spectator speed and the hot-seat curtain.

signal placement_action(action: String, arg: String)
signal fire_pressed
signal view_toggled
signal speed_changed(v: float)
signal curtain_dismissed
signal pause_pressed
signal autopilot_pressed

var _banner: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _own_panel: VBoxContainer
var _enemy_panel: VBoxContainer
var _own_title: Label
var _enemy_title: Label
var _own_rows := {}
var _enemy_rows := {}
var _stats: Label
var _log: VBoxContainer
var _coord: Label
var _hint: Label
var _fire_btn: Button
var _speed_box: HBoxContainer
var _announce: Label
var _placement: PanelContainer
var _ship_buttons := {}
var _rotate_btn: Button
var _ready_btn: Button
var _curtain: ColorRect
var _curtain_label: Label
var _top_right: HBoxContainer
var _auto_btn: Button
var _left_col: PanelContainer
var _right_col: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UITheme.theme()
	_build()
	visible = false


func _build() -> void:
	# Turn banner.
	_banner = PanelContainer.new()
	_pin(_banner, Control.PRESET_CENTER_TOP, Vector2(0, 14))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.add_child(bv)
	_banner_title = UITheme.heading("", 28)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_banner_title)
	_banner_sub = UITheme.caption("", 13)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_banner_sub)
	add_child(_banner)

	# Fleet panels.
	_left_col = _fleet_panel(true)
	_pin(_left_col, Control.PRESET_TOP_LEFT, Vector2(24, 24))
	add_child(_left_col)
	_right_col = _fleet_panel(false)
	_pin(_right_col, Control.PRESET_TOP_RIGHT, Vector2(-24, 92))
	add_child(_right_col)

	# Top-right buttons.
	_top_right = HBoxContainer.new()
	_pin(_top_right, Control.PRESET_TOP_RIGHT, Vector2(-24, 24))
	_top_right.add_theme_constant_override("separation", 10)
	_auto_btn = UITheme.button("AUTO", 130)
	_auto_btn.toggle_mode = true
	_auto_btn.tooltip_text = "Autopilot: let the computer play your side (A)"
	_auto_btn.pressed.connect(func(): autopilot_pressed.emit())
	_top_right.add_child(_auto_btn)
	var view := UITheme.button("VIEW", 110)
	view.tooltip_text = "Toggle camera view (Tab)"
	view.pressed.connect(func(): view_toggled.emit())
	_top_right.add_child(view)
	var pause := UITheme.button("❚❚", 70)
	pause.tooltip_text = "Pause (Esc)"
	pause.pressed.connect(func(): pause_pressed.emit())
	_top_right.add_child(pause)
	add_child(_top_right)

	# Bottom-left log + stats.
	var bl := VBoxContainer.new()
	_pin(bl, Control.PRESET_BOTTOM_LEFT, Vector2(28, -28))
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log = VBoxContainer.new()
	_log.add_theme_constant_override("separation", 2)
	bl.add_child(_log)
	_stats = UITheme.caption("", 15, UITheme.ACCENT)
	bl.add_child(_stats)
	add_child(bl)

	# Bottom-centre coordinate + hint.
	var bc := VBoxContainer.new()
	_pin(bc, Control.PRESET_CENTER_BOTTOM, Vector2(0, -30))
	bc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coord = UITheme.heading("", 44, UITheme.OK)
	_coord.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bc.add_child(_coord)
	_hint = UITheme.caption("", 15)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bc.add_child(_hint)
	add_child(bc)

	# Fire button (touch / gamepad-friendly).
	_fire_btn = Button.new()
	_fire_btn.text = "FIRE"
	_fire_btn.custom_minimum_size = Vector2(170, 170)
	_pin(_fire_btn, Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -40))
	var round_box := StyleBoxFlat.new()
	round_box.bg_color = Color(0.7, 0.05, 0.03)
	round_box.set_corner_radius_all(85)
	round_box.border_color = Color(1, 0.6, 0.5)
	round_box.set_border_width_all(4)
	round_box.shadow_color = Color(1, 0.1, 0.05, 0.5)
	round_box.shadow_size = 16
	_fire_btn.add_theme_stylebox_override("normal", round_box)
	var rb_h := round_box.duplicate()
	rb_h.bg_color = Color(0.9, 0.1, 0.05)
	_fire_btn.add_theme_stylebox_override("hover", rb_h)
	_fire_btn.add_theme_stylebox_override("pressed", rb_h)
	var rb_d := round_box.duplicate()
	rb_d.bg_color = Color(0.2, 0.05, 0.05)
	rb_d.border_color = Color(0.4, 0.2, 0.2)
	rb_d.shadow_size = 0
	_fire_btn.add_theme_stylebox_override("disabled", rb_d)
	_fire_btn.add_theme_font_size_override("font_size", 40)
	_fire_btn.pressed.connect(func(): fire_pressed.emit())
	_fire_btn.visible = false
	add_child(_fire_btn)

	# Spectator speed.
	_speed_box = HBoxContainer.new()
	_pin(_speed_box, Control.PRESET_BOTTOM_RIGHT, Vector2(-28, -28))
	_speed_box.add_theme_constant_override("separation", 8)
	_speed_box.add_child(UITheme.caption("SIM SPEED", 15))
	for v in [1.0, 2.0, 4.0]:
		var b := UITheme.button("%dx" % int(v), 64)
		b.toggle_mode = true
		b.button_pressed = v == 1.0
		b.pressed.connect(func():
			for c in _speed_box.get_children():
				if c is Button:
					c.button_pressed = c == b
			speed_changed.emit(v))
		_speed_box.add_child(b)
	_speed_box.visible = false
	add_child(_speed_box)

	# Announcement.
	_announce = UITheme.heading("", 96)
	_announce.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_announce.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_announce.grow_vertical = Control.GROW_DIRECTION_BOTH
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.add_theme_constant_override("outline_size", 14)
	_announce.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_announce.modulate.a = 0.0
	_announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_announce)

	_build_placement()
	_build_curtain()


## Anchor `c` to a screen corner/edge with a pixel offset. The rect is collapsed
## onto the anchor point and grows away from the screen edge as content sizes it,
## so right/bottom-anchored panels never spill off-screen.
static func _pin(c: Control, preset: Control.LayoutPreset, off: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if c.anchor_left == 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_left == 0.5 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if c.anchor_top == 1.0 else (Control.GROW_DIRECTION_BOTH if c.anchor_top == 0.5 else Control.GROW_DIRECTION_END)


func _fleet_panel(own: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(250, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var title := UITheme.caption("YOUR FLEET" if own else "ENEMY FLEET", 15, UITheme.ACCENT if own else UITheme.DANGER)
	v.add_child(title)
	var rows := {}
	for def in Rules.FLEET:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		var name := UITheme.caption(def.name.to_upper(), 14, UITheme.TEXT)
		name.custom_minimum_size.x = 120
		h.add_child(name)
		var segs := []
		for i in def.length:
			var r := ColorRect.new()
			r.custom_minimum_size = Vector2(20, 12)
			r.color = UITheme.ACCENT_DIM
			h.add_child(r)
			segs.append(r)
		v.add_child(h)
		rows[def.id] = {"name": name, "segs": segs, "row": h}
	if own:
		_own_panel = v
		_own_title = title
		_own_rows = rows
	else:
		_enemy_panel = v
		_enemy_title = title
		_enemy_rows = rows
	return p


func _build_placement() -> void:
	_placement = PanelContainer.new()
	_pin(_placement, Control.PRESET_CENTER_RIGHT, Vector2(-30, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_placement.add_child(v)
	v.add_child(UITheme.heading("DEPLOY FLEET", 34, UITheme.ACCENT))
	v.add_child(UITheme.caption("CLICK GRID TO PLACE\nRIGHT-CLICK / R TO ROTATE\nCLICK A PLACED SHIP TO MOVE", 13))
	v.add_child(HSeparator.new())
	for def in Rules.FLEET:
		var b := UITheme.button("%s  %s" % [def.name.to_upper(), "■".repeat(def.length)], 300)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		var id: String = def.id
		b.pressed.connect(func(): placement_action.emit("select", id))
		v.add_child(b)
		_ship_buttons[id] = b
	v.add_child(HSeparator.new())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_rotate_btn = UITheme.button("ROTATE", 140)
	_rotate_btn.pressed.connect(func(): placement_action.emit("rotate", ""))
	h.add_child(_rotate_btn)
	var rnd := UITheme.button("RANDOM", 140)
	rnd.pressed.connect(func(): placement_action.emit("random", ""))
	h.add_child(rnd)
	v.add_child(h)
	var clr := UITheme.button("CLEAR", 300)
	clr.pressed.connect(func(): placement_action.emit("clear", ""))
	v.add_child(clr)
	_ready_btn = UITheme.button("READY FOR BATTLE", 300)
	_ready_btn.custom_minimum_size.y = 64
	_ready_btn.add_theme_color_override("font_color", UITheme.OK)
	_ready_btn.pressed.connect(func(): placement_action.emit("ready", ""))
	v.add_child(_ready_btn)
	_placement.visible = false
	add_child(_placement)


func _build_curtain() -> void:
	_curtain = ColorRect.new()
	_curtain.color = Color(0.0, 0.01, 0.03, 0.98)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := VBoxContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_theme_constant_override("separation", 30)
	_curtain.add_child(c)
	var t := UITheme.caption("PASS THE DEVICE — NO PEEKING", 18, UITheme.AMBER)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(t)
	_curtain_label = UITheme.heading("", 56)
	_curtain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(_curtain_label)
	var b := UITheme.button("I'M READY", 320)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		_curtain.visible = false
		curtain_dismissed.emit())
	c.add_child(b)
	_curtain.visible = false
	add_child(_curtain)


# --- API --------------------------------------------------------------------

func setup_match(me: String, enemy: String, spectator: bool) -> void:
	visible = true
	_own_title.text = ("%s — FLEET" % me).to_upper()
	_enemy_title.text = ("%s — FLEET" % enemy).to_upper()
	_speed_box.visible = spectator
	_auto_btn.visible = not spectator
	set_autopilot_state(false, "")
	_fire_btn.visible = DisplayServer.is_touchscreen_available() and not spectator
	_fire_btn.disabled = true
	for c in _log.get_children():
		c.queue_free()
	_coord.text = ""
	_hint.text = ""
	_stats.text = ""
	for rows in [_own_rows, _enemy_rows]:
		for id in rows:
			for s in rows[id].segs:
				s.color = UITheme.ACCENT_DIM
			rows[id].name.add_theme_color_override("font_color", UITheme.TEXT)


## Reflect the local seat's autopilot on the AUTO button.
func set_autopilot_state(on: bool, difficulty_name: String) -> void:
	_auto_btn.set_pressed_no_signal(on)
	_auto_btn.text = "AUTO ●" if on else "AUTO"
	_auto_btn.tooltip_text = ("Autopilot ON (%s): click to take control (A)" % difficulty_name) if on else "Autopilot: let the computer play your side (A)"


func set_turn(name: String, my_turn: bool, spectator: bool, autopilot := false) -> void:
	if my_turn and autopilot:
		_banner_title.text = "AUTOPILOT  ·  FIRING"
		_banner_sub.text = ""
		_banner_title.add_theme_color_override("font_color", UITheme.ACCENT)
		_hint.text = "PRESS AUTO (A) TO TAKE CONTROL"
		_coord.text = ""
	elif spectator:
		_banner_title.text = "%s FIRING" % name.to_upper()
		_banner_sub.text = "SPECTATING"
		_banner_title.add_theme_color_override("font_color", UITheme.TEXT)
	elif my_turn:
		# Single line while aiming so the banner stays clear of the target grid's top row.
		_banner_title.text = "YOUR TURN  ·  PICK A TARGET"
		_banner_sub.text = ""
		_banner_title.add_theme_color_override("font_color", UITheme.OK)
		_hint.text = "TAP A TARGET, THEN FIRE" if DisplayServer.is_touchscreen_available() else "CLICK TO FIRE  ·  ARROWS + ENTER  ·  TAB: VIEW"
	else:
		_banner_title.text = "ENEMY TURN"
		_banner_sub.text = "%s IS TARGETING YOUR FLEET" % name.to_upper()
		_banner_title.add_theme_color_override("font_color", UITheme.AMBER)
		_hint.text = ""
		_coord.text = ""
	_banner_sub.visible = _banner_sub.text != ""
	_pin(_banner, Control.PRESET_CENTER_TOP, Vector2(0, 14))  # re-collapse so it shrinks to the new text
	_banner.pivot_offset = _banner.get_combined_minimum_size() * Vector2(0.5, 0.5)
	_banner.scale = Vector2(1.08, 1.08)
	create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func set_coordinate(label: String, valid: bool) -> void:
	_coord.text = label
	_coord.add_theme_color_override("font_color", UITheme.OK if valid else UITheme.DANGER)


func set_fire_enabled(on: bool) -> void:
	_fire_btn.disabled = not on


func update_fleets(own: Board, my_k: TargetKnowledge, enemy_k: TargetKnowledge) -> void:
	if own:
		for s in own.ships:
			var row = _own_rows[s.id]
			for i in s.cells.size():
				var hit: bool = own.shots.get(s.cells[i], false)
				row.segs[i].color = UITheme.DANGER if hit else UITheme.ACCENT
			if s.is_sunk():
				row.name.add_theme_color_override("font_color", UITheme.DANGER.darkened(0.3))
				for seg in row.segs:
					seg.color = UITheme.DANGER.darkened(0.5)
	elif enemy_k:
		for id in _own_rows:
			var row = _own_rows[id]
			var sunk: bool = enemy_k.sunk_ships.has(id)
			for seg in row.segs:
				seg.color = UITheme.DANGER.darkened(0.5) if sunk else UITheme.ACCENT
	if my_k:
		for id in _enemy_rows:
			var row = _enemy_rows[id]
			var sunk: bool = my_k.sunk_ships.has(id)
			for seg in row.segs:
				seg.color = UITheme.DANGER if sunk else Color(0.35, 0.15, 0.15)
			row.name.add_theme_color_override("font_color", UITheme.DANGER if sunk else UITheme.TEXT)
		_stats.text = "SHOTS %d   HITS %d   ACCURACY %d%%" % [my_k.shots_fired, my_k.hits, int(round(my_k.accuracy() * 100))]


func log_shot(who: String, label: String, r: ShotResult, mine: bool) -> void:
	var text := "%s ▸ %s  %s" % [who.to_upper(), label, ("SUNK " + Rules.ship_name(r.sunk_id).to_upper()) if r.sunk_id != "" else ("HIT" if r.hit else "MISS")]
	var l := UITheme.caption(text, 14, (UITheme.DANGER if r.hit else UITheme.TEXT_DIM) if mine else (UITheme.AMBER if r.hit else UITheme.TEXT_DIM))
	_log.add_child(l)
	while _log.get_child_count() > 6:
		var old := _log.get_child(0)
		_log.remove_child(old)
		old.queue_free()


func announce(text: String, color: Color) -> void:
	_announce.text = text
	_announce.add_theme_color_override("font_color", color)
	_announce.pivot_offset = _announce.size * 0.5
	_announce.scale = Vector2(1.6, 1.6)
	var t := create_tween().set_parallel()
	t.tween_property(_announce, "modulate:a", 1.0, 0.15)
	t.tween_property(_announce, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.chain().tween_interval(1.3)
	t.chain().tween_property(_announce, "modulate:a", 0.0, 0.5)


func show_placement() -> void:
	_placement.visible = true
	_right_col.visible = false
	_banner_title.text = "DEPLOY YOUR FLEET"
	_banner_sub.text = "POSITION ALL FIVE SHIPS ON YOUR OCEAN GRID"
	_banner_sub.visible = true
	_pin(_banner, Control.PRESET_CENTER_TOP, Vector2(0, 14))
	_banner_title.add_theme_color_override("font_color", UITheme.ACCENT)
	_hint.text = "R / RIGHT-CLICK: ROTATE   ·   SPACE: RANDOM"


func hide_placement() -> void:
	_placement.visible = false
	_right_col.visible = true
	_hint.text = ""


func update_placement(placed: Array, selected: String, complete: bool, horizontal: bool) -> void:
	for id in _ship_buttons:
		var b: Button = _ship_buttons[id]
		b.button_pressed = id == selected
		b.modulate = Color(0.55, 0.65, 0.7) if id in placed else Color.WHITE
	_ready_btn.disabled = not complete
	_rotate_btn.text = "ROTATE ↔" if horizontal else "ROTATE ↕"


func show_curtain(text: String) -> void:
	_curtain_label.text = text
	_curtain.visible = true


func hide_all() -> void:
	visible = false
	_placement.visible = false
	_curtain.visible = false
