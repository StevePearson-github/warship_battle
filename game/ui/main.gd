extends Node
## Application root: builds the 3D arena, overlays and menus, and runs matches
## (local, hot-seat, AI-vs-AI, internet relay and LAN).

## Stamped into project.godot by CI (.github/scripts/set_version.py) for each build.
var VERSION: String = ProjectSettings.get_setting("application/config/version", "dev")

var arena: Arena
var audio: AudioDirector
var ocean: OceanView
var hud: HUD
var ui_root: Control
var fader: ColorRect
var screen: Control

var controller: MatchController
var presenter: MatchPresenter
var transport: NetTransport
var session: NetSession
var discovery: LanDiscovery

var last_config: Dictionary = {}
var _pause_menu: Control
var _net_local_cfg: Dictionary = {}
var _status_label: Label


func _ready() -> void:
	get_window().min_size = Vector2i(1024, 576)
	# The app root (menus, networking) always runs; gameplay nodes are PAUSABLE
	# so the pause menu freezes the match.
	process_mode = Node.PROCESS_MODE_ALWAYS
	audio = AudioDirector.new()
	audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(audio)
	arena = Arena.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	var hud_layer := CanvasLayer.new()
	hud_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud_layer.layer = 1
	add_child(hud_layer)
	hud = HUD.new()
	hud_layer.add_child(hud)
	hud.pause_pressed.connect(_toggle_pause)
	var ocean_layer := CanvasLayer.new()
	ocean_layer.layer = 5
	ocean_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ocean_layer)
	ocean = OceanView.new()
	ocean_layer.add_child(ocean)
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UITheme.theme()
	ui_layer.add_child(ui_root)
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 20
	add_child(fade_layer)
	fader = ColorRect.new()
	fader.color = Color.BLACK
	fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fader)
	create_tween().tween_property(fader, "color:a", 0.0, 1.6).set_delay(0.3)
	_boot.call_deferred()


func _boot() -> void:
	audio.music("menu", 3.0)
	audio.sfx("console_boot")
	arena.board.show_message("WARSHIP BATTLE", "ELECTRONIC NAVAL COMMAND")
	get_tree().create_timer(1.2).timeout.connect(func(): audio.voice("welcome"))
	var args := OS.get_cmdline_user_args()
	var ci := args.find("--capture")
	if ci >= 0 and ci + 2 < args.size():
		_capture_loop(args[ci + 1], float(args[ci + 2]))
	var bi := args.find("--bench")
	if bi >= 0:
		_bench(float(args[bi + 1]) if bi + 1 < args.size() else 20.0)
	if "--bot-human" in args:
		_bot_human_loop()
	if "--autoplay" in args:
		_start_local({"seats": [{"kind": "ai", "difficulty": 2, "name": "BLUE FLEET"}, {"kind": "ai", "difficulty": 2, "name": "RED FLEET"}], "first": -1})
		return
	if "--quickplay" in args:
		_start_local(_quick_config())
		return
	var hi := args.find("--host-relay")
	if hi >= 0:
		_net_local_cfg = {"kind": "ai", "difficulty": 2} if "--ai" in args else {"kind": "human"}
		_host_relay(GameSettings.relay_url)
		return
	if "--host-lan" in args:
		_net_local_cfg = {"kind": "ai", "difficulty": 2} if "--ai" in args else {"kind": "human"}
		var lt := LanTransport.new()
		_wire_session(lt)
		lt.host(GameSettings.player_name)
		_waiting_screen("HOSTING ON LAN", LanTransport.local_ip())
		return
	var li := args.find("--join-lan")
	if li >= 0 and li + 1 < args.size():
		_net_local_cfg = {"kind": "ai", "difficulty": 1} if "--ai" in args else {"kind": "human"}
		var lt := LanTransport.new()
		_wire_session(lt)
		lt.join(args[li + 1], GameSettings.player_name)
		_waiting_screen("JOINING", args[li + 1])
		return
	var ji := args.find("--join-relay")
	if ji >= 0 and ji + 1 < args.size():
		_net_local_cfg = {"kind": "ai", "difficulty": 1} if "--ai" in args else {"kind": "human"}
		_join_relay(GameSettings.relay_url, args[ji + 1])
		return
	_show_main_menu()


## Debug/verification: drive the human seat through the real presenter code paths.
func _bot_human_loop() -> void:
	while true:
		await get_tree().create_timer(0.7).timeout
		if presenter == null:
			continue
		if presenter.mode == MatchPresenter.Mode.PLACING:
			presenter._on_placement_action("random", "")
			await get_tree().create_timer(0.5).timeout
			presenter._on_placement_action("ready", "")
		elif presenter.mode == MatchPresenter.Mode.TARGETING:
			var cells := presenter._target_k.unknown_cells()
			var c: Vector2i = cells[randi() % cells.size()]
			presenter._target_hover(c)
			await get_tree().create_timer(0.3).timeout
			presenter._try_fire(c)


## Debug/verification: save a screenshot every `interval` seconds into `dir`.
## Prints average/min fps over `secs` seconds (after a 5 s warm-up), vsync off, then quits.
func _bench(secs: float) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await get_tree().create_timer(5.0).timeout
	var t0 := Time.get_ticks_msec()
	var frames := 0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	while (Time.get_ticks_msec() - t0) < secs * 1000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	print("BENCH quality=%d avg_fps=%.1f worst_frame_ms=%.1f" % [GameSettings.quality, frames / secs, worst])
	get_tree().quit()


func _capture_loop(dir: String, interval: float) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var n := 0
	while true:
		await get_tree().create_timer(interval).timeout
		get_viewport().get_texture().get_image().save_png("%s/frame_%03d.png" % [dir, n])
		n += 1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _pause_menu and not _pause_menu.visible and screen != null and screen.has_meta("back"):
			(screen.get_meta("back") as Callable).call()  # settings opened from the pause menu
		elif controller != null and controller.is_running():
			_toggle_pause()
		elif screen != null and screen.has_meta("back"):
			(screen.get_meta("back") as Callable).call()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_A and presenter and not get_tree().paused:
		presenter.toggle_autopilot()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB and presenter:
		presenter._on_view_toggled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		GameSettings.fullscreen = not GameSettings.fullscreen
		GameSettings.apply()
		GameSettings.save_settings()


# --- screen helpers --------------------------------------------------------------

func _set_screen(c: Control) -> void:
	if screen != null:
		var old := screen
		var t := old.create_tween()
		t.tween_property(old, "modulate:a", 0.0, 0.15)
		t.tween_callback(old.queue_free)
	screen = c
	if c == null:
		return
	ui_root.add_child(c)
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.25)


func _panel(title: String, subtitle := "") -> Array:
	## Returns [root, vbox] for a centred menu panel.
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.position = Vector2(90, 0)
	p.custom_minimum_size = Vector2(520, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UITheme.heading(title, 44, UITheme.ACCENT))
	if subtitle != "":
		v.add_child(UITheme.caption(subtitle, 15))
	v.add_child(HSeparator.new())
	return [root, v]


func _btn(v: Control, text: String, cb: Callable, w := 460) -> Button:
	var b := UITheme.button(text, w)
	b.pressed.connect(func():
		audio.sfx("ui_click")
		cb.call())
	b.mouse_entered.connect(func(): audio.sfx("ui_hover", -10.0, 0.0))
	b.focus_entered.connect(func(): audio.sfx("ui_hover", -10.0, 0.0))
	v.add_child(b)
	return b


func _option(items: Array, selected: int) -> OptionButton:
	var o := OptionButton.new()
	for i in items:
		o.add_item(i)
	o.selected = selected
	o.custom_minimum_size = Vector2(260, 48)
	o.item_selected.connect(func(_i): audio.sfx("ui_click", -6.0))
	return o


func _row(v: Control, label: String, control: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var l := UITheme.caption(label, 16, UITheme.TEXT)
	l.custom_minimum_size.x = 170
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	v.add_child(h)


# --- main menu -----------------------------------------------------------------

func _show_main_menu() -> void:
	_cleanup_match()
	hud.hide_all()
	arena.director.start_orbit()
	arena.board.reset_board()
	arena.board.show_message("WARSHIP BATTLE", "ELECTRONIC NAVAL COMMAND")
	audio.music("menu")
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.director.orbit_center = Vector3(-0.75, 0.35, 0.3)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.position = Vector2(110, 0)
	v.add_theme_constant_override("separation", 12)
	root.add_child(v)
	var title := UITheme.heading("WARSHIP\nBATTLE", 120, Color.WHITE)
	title.add_theme_constant_override("line_spacing", -30)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0, 0.05, 0.1, 0.6))
	v.add_child(title)
	v.add_child(UITheme.caption("E L E C T R O N I C   N A V A L   C O M M A N D", 16, UITheme.ACCENT))
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 24
	v.add_child(spacer)
	var first := _btn(v, "QUICK BATTLE", func(): _start_local(_quick_config()))
	_btn(v, "CUSTOM MATCH", _show_setup)
	_btn(v, "PLAY ONLINE", _show_online)
	_btn(v, "LOCAL NETWORK (LAN)", _show_lan)
	_btn(v, "SETTINGS", func(): _show_settings(_show_main_menu))
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		_btn(v, "QUIT", func(): get_tree().quit())
	var ver := UITheme.caption("v%s" % VERSION, 13)
	root.add_child(ver)
	UITheme.pin(ver, Control.PRESET_BOTTOM_RIGHT, Vector2(-24, -20))
	_set_screen(root)
	first.grab_focus.call_deferred()


func _quick_config() -> Dictionary:
	return {"seats": [{"kind": "human", "name": GameSettings.player_name}, {"kind": "ai", "difficulty": 1, "name": "CPU"}], "first": -1}


# --- custom match setup ----------------------------------------------------------

func _show_setup() -> void:
	var pv := _panel("CUSTOM MATCH", "EACH SEAT CAN BE A HUMAN ON THIS DEVICE OR A COMPUTER ADMIRAL")
	var v: VBoxContainer = pv[1]
	var kinds := ["Human", "CPU — Easy", "CPU — Normal", "CPU — Hard"]
	var s0 := _option(kinds, 0)
	var s1 := _option(kinds, 2)
	var n0 := LineEdit.new()
	n0.text = GameSettings.player_name
	n0.max_length = 16
	var n1 := LineEdit.new()
	n1.text = "Player 2"
	n1.max_length = 16
	_row(v, "SEAT 1", s0)
	_row(v, "  NAME", n0)
	_row(v, "SEAT 2", s1)
	_row(v, "  NAME", n1)
	var first := _option(["Random", "Seat 1", "Seat 2"], 0)
	_row(v, "FIRST SHOT", first)
	var note := UITheme.caption("", 14, UITheme.AMBER)
	v.add_child(note)
	var update := func(_i := 0):
		var h := int(s0.selected == 0) + int(s1.selected == 0)
		note.text = "TWO HUMANS: PASS-AND-PLAY ON ONE DEVICE" if h == 2 else ("NO HUMANS: SPECTATE A COMPUTER BATTLE" if h == 0 else "")
	s0.item_selected.connect(update)
	s1.item_selected.connect(update)
	update.call()
	v.add_child(HSeparator.new())
	var mk := func(o: OptionButton, n: LineEdit) -> Dictionary:
		if o.selected == 0:
			return {"kind": "human", "name": n.text.strip_edges() if n.text.strip_edges() != "" else "Player"}
		return {"kind": "ai", "difficulty": o.selected - 1, "name": "CPU %s" % AIBrain.difficulty_name(o.selected - 1).to_upper()}
	_btn(v, "START MATCH", func():
		GameSettings.player_name = n0.text.strip_edges() if n0.text.strip_edges() != "" else GameSettings.player_name
		GameSettings.save_settings()
		var c0: Dictionary = mk.call(s0, n0)
		var c1: Dictionary = mk.call(s1, n1)
		if c0.kind == "ai" and c1.kind == "ai":
			c0.name = "BLUE " + c0.name
			c1.name = "RED " + c1.name
		_start_local({"seats": [c0, c1], "first": first.selected - 1}))
	_btn(v, "BACK", _show_main_menu)
	pv[0].set_meta("back", _show_main_menu)
	_set_screen(pv[0])


# --- local match ---------------------------------------------------------------

func _make_seat(cfg: Dictionary) -> Seat:
	if cfg.kind == "ai":
		var s := AISeat.new(int(cfg.get("difficulty", 1)))
		if cfg.has("name"):
			s.display_name = cfg.name
		return s
	return LocalHumanSeat.new(str(cfg.get("name", GameSettings.player_name)))


func _start_local(config: Dictionary) -> void:
	last_config = config
	var seats: Array[Seat] = [_make_seat(config.seats[0]), _make_seat(config.seats[1])]
	var first: int = config.get("first", -1)
	if first < 0:
		first = randi() % 2
	_run_match(seats, first)


func _run_match(seats: Array[Seat], first: int) -> void:
	_cleanup_match(false)
	_set_screen(null)
	controller = MatchController.new()
	controller.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(controller)
	controller.setup(seats, first)
	presenter = MatchPresenter.new()
	presenter.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(presenter)
	presenter.setup(arena, ocean, hud, audio, controller)
	presenter.speed = GameSettings.ai_speed if presenter.spectator else 1.0
	if "--fast" in OS.get_cmdline_user_args():
		presenter.speed = 6.0
	presenter.finished.connect(_on_match_finished)
	presenter.aborted.connect(_on_match_aborted)
	arena.director.go("overview", 1.5)
	controller.run()


func _cleanup_match(close_net := true) -> void:
	if controller:
		controller.abort("left")
		for s in controller.seats:
			if s is NetworkSeat:
				s.detach()
		controller.queue_free()
		controller = null
	if presenter:
		# Leave the tree now, not at end of frame: its _exit_tree resets the shared HUD, and a
		# rematch has already shown the placement panel by then (Ready button vanished).
		remove_child(presenter)
		presenter.queue_free()
		presenter = null
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
	get_tree().paused = false
	if close_net:
		_close_net()


func _close_net() -> void:
	if session:
		session.queue_free()
		session = null
	if transport:
		transport.close()
		transport.queue_free()
		transport = null
	if is_instance_valid(discovery):
		discovery.queue_free()
	discovery = null


func _on_match_finished(winner: int, summary: Dictionary) -> void:
	print("MATCH OVER winner=%d won=%s problems=%s shots=%s" % [winner, summary.get("won"), summary.get("fair_play_problems"), [summary.seats[0].shots, summary.seats[1].shots]])
	if "--exit-after-match" in OS.get_cmdline_user_args():
		get_tree().create_timer(1.0).timeout.connect(get_tree().quit)
	for s in controller.seats:
		if s is NetworkSeat:
			s.detach()
	_show_results(winner, summary)


func _on_match_aborted(reason: String) -> void:
	if reason == "left":
		return
	_show_message("MATCH ENDED", reason.to_upper(), _show_main_menu)


# --- results ----------------------------------------------------------------------

func _show_results(winner: int, summary: Dictionary) -> void:
	hud.hide_all()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(720, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var won: bool = summary.get("won", false)
	var head := "VICTORY" if won else "DEFEAT"
	var color := UITheme.OK if won else UITheme.DANGER
	if summary.get("spectator", false) or summary.get("hotseat", false):
		head = "%s WINS" % summary.seats[winner].name.to_upper()
		color = UITheme.AMBER
	var h := UITheme.heading(head, 84, color)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var dur := int(summary.get("duration_s", 0))
	var sub := UITheme.caption("BATTLE TIME %d:%02d" % [dur / 60, dur % 60], 15)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	for t in ["ADMIRAL", "SHOTS", "HITS", "ACCURACY", "SHIPS SUNK"]:
		grid.add_child(UITheme.caption(t, 14))
	for i in 2:
		var s: Dictionary = summary.seats[i]
		var c := UITheme.OK if i == winner else UITheme.TEXT
		grid.add_child(UITheme.caption(s.name.to_upper() + ("  ★" if i == winner else ""), 18, c))
		grid.add_child(UITheme.caption(str(s.shots), 18, c))
		grid.add_child(UITheme.caption(str(s.hits), 18, c))
		grid.add_child(UITheme.caption("%d%%" % int(round(s.accuracy * 100)), 18, c))
		grid.add_child(UITheme.caption("%d / 5" % s.ships_sunk, 18, c))
	v.add_child(grid)
	var problems: Array = summary.get("fair_play_problems", [])
	if not problems.is_empty():
		v.add_child(HSeparator.new())
		v.add_child(UITheme.caption("⚠ FAIR-PLAY CHECK FAILED — RESULT DISPUTED", 16, UITheme.DANGER))
		for pr in problems.slice(0, 4):
			v.add_child(UITheme.caption("  " + str(pr), 13, UITheme.DANGER))
	elif session != null:
		v.add_child(UITheme.caption("✓ FAIR-PLAY CHECK PASSED (FLEET COMMITMENTS VERIFIED)", 14, UITheme.OK))
	v.add_child(HSeparator.new())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	_status_label = UITheme.caption("", 14, UITheme.AMBER)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status_label)
	if session != null:
		var rb := _btn(hb, "REMATCH", func():
			session.request_rematch(), 300)
		rb.grab_focus.call_deferred()
	else:
		var rb := _btn(hb, "PLAY AGAIN", func(): _start_local(last_config), 300)
		rb.grab_focus.call_deferred()
	_btn(hb, "MAIN MENU", _show_main_menu, 300)
	_set_screen(root)


func _show_message(title: String, text: String, back: Callable) -> void:
	_cleanup_match()
	hud.hide_all()
	var pv := _panel(title)
	var v: VBoxContainer = pv[1]
	var l := UITheme.caption(text, 18, UITheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size.x = 460
	v.add_child(l)
	_btn(v, "OK", back)
	pv[0].set_meta("back", back)
	_set_screen(pv[0])
	arena.director.start_orbit()


# --- pause ----------------------------------------------------------------------

func _toggle_pause() -> void:
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
		get_tree().paused = false
		return
	get_tree().paused = session == null
	var pv := _panel("PAUSED", "NETWORK GAMES CONTINUE IN THE BACKGROUND" if session else "")
	var v: VBoxContainer = pv[1]
	var root: Control = pv[0]
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	root.move_child(dim, 0)
	_btn(v, "RESUME", _toggle_pause).grab_focus.call_deferred()
	var ap_seat: LocalHumanSeat = presenter.autopilot_seat() if presenter else null
	if ap_seat:
		# Hand your side to the computer (or take it back) mid-match; works in network games too.
		var ap := _option(["Off — I'm playing", "Easy CPU", "Normal CPU", "Hard CPU"], (ap_seat.autopilot_difficulty + 1) if ap_seat.autopilot else 0)
		ap.item_selected.connect(func(i: int):
			if presenter:
				presenter.set_autopilot(i > 0, i - 1 if i > 0 else -1))
		_row(v, "AUTOPILOT", ap)
	_btn(v, "SETTINGS", func():
		_pause_menu.visible = false
		_show_settings(func():
			_set_screen(null)
			if _pause_menu:
				_pause_menu.visible = true))
	_btn(v, "FORFEIT & QUIT TO MENU", func():
		_pause_menu.queue_free()
		_pause_menu = null
		get_tree().paused = false
		_show_main_menu())
	ui_root.add_child(root)
	_pause_menu = root


# --- settings --------------------------------------------------------------------

func _show_settings(back: Callable) -> void:
	var pv := _panel("SETTINGS")
	var v: VBoxContainer = pv[1]
	var name := LineEdit.new()
	name.text = GameSettings.player_name
	name.max_length = 16
	_row(v, "PLAYER NAME", name)
	var q := _option(["Low", "Medium", "High", "Ultra"], GameSettings.quality)
	_row(v, "GRAPHICS", q)
	var qnote := Label.new()
	qnote.add_theme_font_size_override("font_size", 14)
	qnote.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
	qnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qnote.custom_minimum_size = Vector2(520, 0)
	var qhint := func(i: int):
		if i == GameSettings.Quality.ULTRA:
			qnote.text = "Ultra is very demanding. On older graphics cards it can freeze the PC. If the game doesn't close cleanly it falls back to High next launch."
		elif GameSettings.safe_mode_notice:
			qnote.text = "Last session didn't exit cleanly on Ultra, so graphics were reset to High."
		else:
			qnote.text = ""
	q.item_selected.connect(qhint)
	qhint.call(q.selected)
	v.add_child(qnote)
	var fs := CheckButton.new()
	# Reflect the real window state (e.g. macOS green-button fullscreen), and apply
	# the toggle live; CANCEL reverts it by reloading the saved settings.
	if DisplayServer.get_name() != "headless":
		GameSettings.fullscreen = GameSettings.window_is_fullscreen()
	fs.button_pressed = GameSettings.fullscreen
	fs.toggled.connect(func(on):
		GameSettings.fullscreen = on
		GameSettings.apply_window_mode())
	if not OS.has_feature("mobile"):
		_row(v, "FULLSCREEN", fs)
	var cine := CheckButton.new()
	cine.button_pressed = GameSettings.cinematics
	_row(v, "STRIKE CINEMATICS", cine)
	var sliders := {}
	for key in ["master_volume", "music_volume", "sfx_volume", "voice_volume"]:
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = GameSettings.get(key)
		s.custom_minimum_size = Vector2(260, 32)
		s.value_changed.connect(func(val):
			GameSettings.set(key, val)
			GameSettings.apply())
		_row(v, key.replace("_volume", "").to_upper() + " VOLUME", s)
		sliders[key] = s
	var spd := _option(["1x", "2x", "4x"], [1.0, 2.0, 4.0].find(GameSettings.ai_speed) if [1.0, 2.0, 4.0].has(GameSettings.ai_speed) else 0)
	_row(v, "CPU vs CPU SPEED", spd)
	var relay := LineEdit.new()
	relay.text = GameSettings.relay_url
	_row(v, "RELAY SERVER", relay)
	v.add_child(HSeparator.new())
	var save := func():
		GameSettings.player_name = name.text.strip_edges() if name.text.strip_edges() != "" else "Admiral"
		GameSettings.quality = q.selected
		GameSettings.fullscreen = fs.button_pressed
		GameSettings.cinematics = cine.button_pressed
		GameSettings.ai_speed = [1.0, 2.0, 4.0][spd.selected]
		GameSettings.relay_url = relay.text.strip_edges()
		GameSettings.apply()
		GameSettings.save_settings()
		back.call()
	_btn(v, "SAVE", save)
	_btn(v, "CANCEL", func():
		GameSettings.load_settings()
		GameSettings.apply()
		back.call())
	pv[0].set_meta("back", back)
	_set_screen(pv[0])


# --- online (relay) ---------------------------------------------------------------

func _local_seat_option() -> OptionButton:
	return _option(["Me (Human)", "My CPU — Easy", "My CPU — Normal", "My CPU — Hard"], 0)


func _local_cfg_from(o: OptionButton) -> Dictionary:
	if o.selected == 0:
		return {"kind": "human"}
	return {"kind": "ai", "difficulty": o.selected - 1}


func _show_online() -> void:
	var pv := _panel("PLAY ONLINE", "HOST A GAME AND SHARE THE CODE, OR JOIN A FRIEND'S GAME")
	var v: VBoxContainer = pv[1]
	var name := LineEdit.new()
	name.text = GameSettings.player_name
	name.max_length = 16
	_row(v, "YOUR NAME", name)
	var who := _local_seat_option()
	_row(v, "PLAYING AS", who)
	var url := LineEdit.new()
	url.text = GameSettings.relay_url
	_row(v, "RELAY SERVER", url)
	v.add_child(HSeparator.new())
	var commit := func():
		GameSettings.player_name = name.text.strip_edges() if name.text.strip_edges() != "" else "Admiral"
		GameSettings.relay_url = url.text.strip_edges()
		GameSettings.save_settings()
		_net_local_cfg = _local_cfg_from(who)
	_btn(v, "HOST GAME", func():
		commit.call()
		_host_relay(GameSettings.relay_url))
	var code := LineEdit.new()
	code.placeholder_text = "CODE"
	code.max_length = 4
	code.custom_minimum_size = Vector2(150, 54)
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.text_changed.connect(func(t):
		var c := code.caret_column
		code.text = t.to_upper()
		code.caret_column = c)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(code)
	v.add_child(h)
	_btn(h, "JOIN GAME", func():
		if code.text.strip_edges().length() != 4:
			audio.sfx("error")
			return
		commit.call()
		_join_relay(GameSettings.relay_url, code.text), 296)
	_btn(v, "BACK", _show_main_menu)
	pv[0].set_meta("back", _show_main_menu)
	_set_screen(pv[0])


func _waiting_screen(title: String, big := "", hint := "") -> void:
	var pv := _panel(title)
	var v: VBoxContainer = pv[1]
	if big != "":
		var b := UITheme.heading(big, 110, UITheme.AMBER)
		b.add_theme_font_override("font", UITheme.mono_font())
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(b)
	if hint != "":
		v.add_child(UITheme.caption(hint, 15))
	_status_label = UITheme.caption("", 16, UITheme.TEXT)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_label.custom_minimum_size.x = 460
	v.add_child(_status_label)
	_btn(v, "CANCEL", _show_main_menu)
	pv[0].set_meta("back", _show_main_menu)
	_set_screen(pv[0])
	arena.director.start_orbit()


func _set_status(t: String) -> void:
	if is_instance_valid(_status_label):
		_status_label.text = t.to_upper()


func _wire_session(t: NetTransport) -> void:
	transport = t
	add_child(t)
	session = NetSession.new(t, GameSettings.player_name)
	add_child(session)
	session.status.connect(_set_status)
	session.failed.connect(func(r):
		if controller and controller.is_running():
			controller.abort(r)
		else:
			audio.voice("disconnected")
			_show_message("CONNECTION", r.to_upper(), _show_main_menu))
	session.opponent_joined.connect(func(n):
		audio.voice("connected")
		_set_status("%s joined — preparing battle" % n))
	session.match_ready.connect(_on_net_match_ready)
	t.peer_left.connect(func():
		if controller and controller.is_running():
			hud.announce("OPPONENT RECONNECTING…", UITheme.AMBER))


func _host_relay(url: String) -> void:
	_cleanup_match()
	var t := RelayTransport.new()
	_wire_session(t)
	_waiting_screen("HOSTING", "····", "SHARE THIS CODE WITH YOUR OPPONENT")
	t.connected.connect(func():
		print("ROOM CODE: ", t.room_code)
		_waiting_screen("HOSTING", t.room_code, "SHARE THIS CODE WITH YOUR OPPONENT")
		_set_status("Waiting for opponent to join…"))
	t.host(url, GameSettings.player_name)


func _join_relay(url: String, code: String) -> void:
	_cleanup_match()
	var t := RelayTransport.new()
	_wire_session(t)
	_waiting_screen("JOINING", code.to_upper())
	t.join(url, code, GameSettings.player_name)


func _on_net_match_ready(local_first: bool) -> void:
	var local := _make_seat(_net_local_cfg.merged({"name": GameSettings.player_name}))
	if local is AISeat:
		local.display_name = "%s (CPU)" % GameSettings.player_name
	var remote := NetworkSeat.new(transport, session.opponent_name)
	var seats: Array[Seat] = [local, remote]
	_run_match(seats, 0 if local_first else 1)


# --- LAN -----------------------------------------------------------------------

func _show_lan() -> void:
	_cleanup_match()
	var pv := _panel("LOCAL NETWORK", "PLAY AGAINST SOMEONE ON THE SAME WI-FI / LAN — NO SERVER NEEDED")
	var v: VBoxContainer = pv[1]
	var who := _local_seat_option()
	_row(v, "PLAYING AS", who)
	_btn(v, "HOST ON THIS DEVICE", func():
		_net_local_cfg = _local_cfg_from(who)
		var t := LanTransport.new()
		_wire_session(t)
		var err := t.host(GameSettings.player_name)
		if err != OK:
			_show_message("LAN", "COULD NOT OPEN PORT %d (%s)" % [LanTransport.GAME_PORT, error_string(err)], _show_lan)
			return
		_waiting_screen("HOSTING ON LAN", LanTransport.local_ip(), "OPPONENT: CHOOSE LAN ▸ JOIN, OR ENTER THIS ADDRESS"))
	v.add_child(HSeparator.new())
	v.add_child(UITheme.caption("GAMES FOUND ON YOUR NETWORK", 14, UITheme.ACCENT))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	v.add_child(list)
	var empty := UITheme.caption("SEARCHING…", 14)
	list.add_child(empty)
	discovery = LanDiscovery.new()
	pv[0].add_child(discovery)  # lives and dies with this screen, so it never updates a freed list
	var join := func(addr: String):
		_net_local_cfg = _local_cfg_from(who)
		if is_instance_valid(discovery):
			discovery.queue_free()
		discovery = null
		var t := LanTransport.new()
		_wire_session(t)
		_waiting_screen("JOINING", addr)
		var err := t.join(addr, GameSettings.player_name)
		if err != OK:
			_show_message("LAN", "COULD NOT CONNECT (%s)" % error_string(err), _show_lan)
	discovery.hosts_changed.connect(func(hosts: Array):
		for c in list.get_children():
			c.queue_free()
		if hosts.is_empty():
			list.add_child(UITheme.caption("SEARCHING…", 14))
		for hst in hosts:
			_btn(list, "JOIN  %s  (%s)" % [hst.name.to_upper(), hst.address], func(): join.call(hst.address)))
	var ip := LineEdit.new()
	ip.placeholder_text = "192.168.1.20"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	ip.custom_minimum_size = Vector2(220, 54)
	h.add_child(ip)
	_btn(h, "JOIN BY ADDRESS", func():
		if ip.text.strip_edges() != "":
			join.call(ip.text.strip_edges()), 226)
	v.add_child(h)
	_btn(v, "BACK", _show_main_menu)
	pv[0].set_meta("back", _show_main_menu)
	_set_screen(pv[0])
