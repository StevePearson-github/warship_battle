class_name OceanView
extends Control
## Cinematic "live feed" cut-away: a separate 3D world with ocean, warships,
## missile strikes, explosions and sinking. Shown full-screen over the board.

const SHIP_SCENES := {
	"carrier": "res://assets/models/warship_carrier.glb",
	"battleship": "res://assets/models/warship_battleship.glb",
	"cruiser": "res://assets/models/warship_cruiser.glb",
	"submarine": "res://assets/models/warship_submarine.glb",
	"destroyer": "res://assets/models/warship_destroyer.glb",
}

signal impacted(hit: bool)

var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var ocean: MeshInstance3D
var ocean_mat: ShaderMaterial
var sun: DirectionalLight3D
var env: Environment
var flash: OmniLight3D
var overlay: Control
var feed_label: Label
var target_label: Label
var status_label: Label
var rec_dot: ColorRect
var playing := false

var _ships := {}          ## id -> Node3D (pivot) currently in scene
var _scenes := {}
var _wave_time := 0.0
var _floaters: Array[Node3D] = []
var _cam_look := Vector3.ZERO
var _shake := 0.0
var _noise := FastNoiseLite.new()
var _missile_scene: PackedScene
var _time_of_day := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	for id in SHIP_SCENES:
		_scenes[id] = load(SHIP_SCENES[id])
	_missile_scene = load("res://assets/models/missile.glb")
	var container := SubViewportContainer.new()
	container.stretch = true
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	_build_world()
	_build_overlay()


func _build_world() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_energy = 1.0
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 900.0
	world.add_child(sun)
	ocean = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	pm.subdivide_width = 300
	pm.subdivide_depth = 300
	ocean.mesh = pm
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = load("res://assets/shaders/ocean.gdshader")
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	var fnl := FastNoiseLite.new()
	fnl.frequency = 0.03
	fnl.fractal_octaves = 4
	nt.noise = fnl
	ocean_mat.set_shader_parameter("foam_noise", nt)
	ocean.material_override = ocean_mat
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean.extra_cull_margin = 50.0
	world.add_child(ocean)
	camera = Camera3D.new()
	camera.far = 4000.0
	camera.near = 0.5
	camera.fov = 50
	world.add_child(camera)
	flash = OmniLight3D.new()
	flash.omni_range = 260.0
	flash.light_energy = 0.0
	flash.light_color = Color(1.0, 0.6, 0.25)
	world.add_child(flash)
	_noise.frequency = 1.0
	set_time_of_day(randi() % 3)


## 0 = golden dusk, 1 = overcast day, 2 = night with moon
func set_time_of_day(mode: int) -> void:
	_time_of_day = mode
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	sm.sky_energy_multiplier = 1.0
	match mode:
		0:
			sm.sky_top_color = Color(0.14, 0.24, 0.45)
			sm.sky_horizon_color = Color(0.95, 0.62, 0.42)
			sm.ground_horizon_color = Color(0.5, 0.4, 0.38)
			sm.ground_bottom_color = Color(0.05, 0.07, 0.1)
			sm.sun_angle_max = 12.0
			sun.light_color = Color(1.0, 0.72, 0.48)
			sun.light_energy = 1.6
			sun.rotation_degrees = Vector3(-9, -35, 0)
			env.fog_light_color = Color(0.85, 0.6, 0.5)
			env.ambient_light_energy = 0.7
			ocean_mat.set_shader_parameter("deep", Color(0.01, 0.04, 0.08))
			ocean_mat.set_shader_parameter("shallow", Color(0.05, 0.16, 0.22))
		1:
			sm.sky_top_color = Color(0.35, 0.42, 0.5)
			sm.sky_horizon_color = Color(0.7, 0.74, 0.78)
			sm.ground_horizon_color = Color(0.55, 0.6, 0.64)
			sm.ground_bottom_color = Color(0.1, 0.12, 0.14)
			sm.sun_angle_max = 40.0
			sun.light_color = Color(0.95, 0.97, 1.0)
			sun.light_energy = 1.1
			sun.rotation_degrees = Vector3(-38, 30, 0)
			env.fog_light_color = Color(0.7, 0.75, 0.8)
			env.ambient_light_energy = 1.0
			ocean_mat.set_shader_parameter("deep", Color(0.02, 0.07, 0.1))
			ocean_mat.set_shader_parameter("shallow", Color(0.06, 0.24, 0.27))
		_:
			sm.sky_top_color = Color(0.02, 0.035, 0.08)
			sm.sky_horizon_color = Color(0.16, 0.22, 0.36)
			sm.ground_horizon_color = Color(0.1, 0.14, 0.22)
			sm.ground_bottom_color = Color(0.01, 0.02, 0.04)
			sm.sun_angle_max = 3.0
			sm.sky_energy_multiplier = 1.6
			sun.light_color = Color(0.6, 0.72, 1.0)
			sun.light_energy = 0.9
			sun.rotation_degrees = Vector3(-22, 150, 0)
			env.fog_light_color = Color(0.12, 0.16, 0.26)
			env.ambient_light_energy = 1.2
			ocean_mat.set_shader_parameter("deep", Color(0.003, 0.01, 0.02))
			ocean_mat.set_shader_parameter("shallow", Color(0.01, 0.04, 0.07))
	ocean_mat.set_shader_parameter("sun_dir", -sun.global_basis.z if sun.is_inside_tree() else Vector3(0.5, 0.3, -0.8))


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	var scan := ColorRect.new()
	scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/feed_overlay.gdshader")
	scan.material = sm
	overlay.add_child(scan)
	feed_label = UITheme.caption("● LIVE  //  SAT-LINK 7  //  TACTICAL FEED", 18, Color(1, 1, 1, 0.85))
	feed_label.position = Vector2(48, 36)
	overlay.add_child(feed_label)
	target_label = UITheme.caption("", 30, UITheme.AMBER)
	target_label.add_theme_font_override("font", UITheme.display_font())
	target_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	target_label.position = Vector2(-420, 30)
	target_label.size = Vector2(380, 40)
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	overlay.add_child(target_label)
	status_label = UITheme.heading("", 84, Color.WHITE)
	status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_label.position.y = -200
	status_label.add_theme_constant_override("outline_size", 12)
	status_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	overlay.add_child(status_label)


func _process(delta: float) -> void:
	if not playing:
		return
	_wave_time += delta
	ocean_mat.set_shader_parameter("wave_time", _wave_time)
	# Keep the ocean plane under the camera (snapped to avoid swimming).
	var cp := camera.global_position
	ocean.global_position = Vector3(snappedf(cp.x, 8.0), 0, snappedf(cp.z, 8.0))
	for f in _floaters:
		if not is_instance_valid(f) or f.get_meta("sinking", false):
			continue
		var p := f.global_position
		var L: float = f.get_meta("length", 100.0)
		var bow := OceanWaves.height(p.x + L * 0.4, p.z, _wave_time)
		var stern := OceanWaves.height(p.x - L * 0.4, p.z, _wave_time)
		var port := OceanWaves.height(p.x, p.z - 10.0, _wave_time)
		var stbd := OceanWaves.height(p.x, p.z + 10.0, _wave_time)
		var target_y := (bow + stern + port + stbd) * 0.25 * 0.7
		f.position.y = lerpf(f.position.y, target_y, delta * 2.0)
		f.rotation.z = lerp_angle(f.rotation.z, atan2(bow - stern, L * 0.8) * 0.7, delta * 2.0)
		f.rotation.x = lerp_angle(f.rotation.x, atan2(port - stbd, 20.0) * 0.5, delta * 2.0)
	camera.look_at(_cam_look, Vector3.UP)
	if _shake > 0.0:
		var k := _shake * _shake
		camera.rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(_wave_time * 40.0, 0) * 0.03 * k)
		camera.rotate_object_local(Vector3.UP, _noise.get_noise_2d(0, _wave_time * 40.0) * 0.03 * k)
		_shake = maxf(0.0, _shake - delta * 1.2)


func _spawn_ship(id: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var pivot := Node3D.new()
	var model: Node3D = _scenes[id].instantiate()
	pivot.add_child(model)
	world.add_child(pivot)
	pivot.position = pos
	pivot.rotation.y = yaw
	var aabb := _model_aabb(model)
	pivot.set_meta("length", aabb.size.x)
	pivot.set_meta("aabb", aabb)
	_floaters.append(pivot)
	return pivot


func _model_aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).get_aabb()
		a = (mi as Node3D).transform * a
		out = a if first else out.merge(a)
		first = false
	return out


## Cut-away render settings follow the preset (render scale + FSR, MSAA, ocean detail).
func apply_quality() -> void:
	var P := GameSettings.profile(GameSettings.quality)
	# The cut-away is a small picture-in-picture, so it can render a bit lower than the table.
	var sc: float = minf(P.scale, 0.9) if GameSettings.quality < GameSettings.Quality.ULTRA else 1.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sc < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = sc
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][P.msaa]
	var pm := ocean.mesh as PlaneMesh
	if pm.subdivide_width != P.ocean_sub:
		pm.subdivide_width = P.ocean_sub
		pm.subdivide_depth = P.ocean_sub


func _clear_world() -> void:
	for f in _floaters:
		if is_instance_valid(f):
			f.queue_free()
	_floaters.clear()
	for c in world.get_children():
		if c is GPUParticles3D or c.has_meta("transient"):
			c.queue_free()


## Plays one strike. Keys: ship_id, hit, sunk, cell_index, ship_len, label,
## attacking (bool), prior_hits (Array[int]), fast (bool).
func play(p: Dictionary) -> void:
	playing = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	apply_quality()
	_clear_world()
	set_time_of_day(_time_of_day)
	_wave_time = randf() * 100.0
	var hit: bool = p.get("hit", false)
	var sunk: bool = p.get("sunk", false)
	var attacking: bool = p.get("attacking", true)
	var ship_id: String = p.get("ship_id", "cruiser")
	var cells: int = p.get("ship_len", Rules.ship_length(ship_id))
	var idx: int = p.get("cell_index", cells / 2)
	var heading := randf_range(-0.35, 0.35)
	var ship := _spawn_ship(ship_id, Vector3.ZERO, heading)
	var aabb: AABB = ship.get_meta("aabb")
	var L := aabb.size.x
	# Escorts in the haze for scale.
	var others := Rules.FLEET.map(func(d): return d.id).filter(func(i): return i != ship_id)
	others.shuffle()
	_spawn_ship(others[0], Vector3(randf_range(-500, -300), 0, randf_range(-900, -600)), heading + 0.2)
	_spawn_ship(others[1], Vector3(randf_range(300, 600), 0, randf_range(-1300, -900)), heading - 0.15)
	# Previous damage: fires on earlier hit sections.
	for pi in p.get("prior_hits", []):
		var lx := aabb.position.x + (float(pi) + 0.5) / cells * L
		FX.fire(ship, Vector3(lx, aabb.end.y * 0.35, 0), 6.0)
		FX.smoke_column(world, ship.to_global(Vector3(lx, aabb.end.y * 0.4, 0)), 6.0, 30.0)
	# Impact point.
	var impact_local: Vector3
	if hit:
		var lx := aabb.position.x + (float(idx) + 0.5) / cells * L
		impact_local = Vector3(lx, aabb.end.y * 0.35, 0)
	else:
		var side := -1.0 if randf() < 0.5 else 1.0
		impact_local = Vector3(randf_range(-L * 0.4, L * 0.4), 0, side * randf_range(28, 60))
	var impact := ship.to_global(impact_local)
	# Camera: low, three-quarter view, slow push.
	var side_sign := 1.0 if randf() < 0.5 else -1.0
	var dist := clampf(L * 1.05, 120.0, 300.0)
	var cam_from := ship.to_global(Vector3(impact_local.x + dist * 0.55, 22.0, side_sign * dist))
	var cam_to := ship.to_global(Vector3(impact_local.x + dist * 0.35, 17.0, side_sign * dist * 0.82))
	camera.global_position = cam_from
	_cam_look = ship.to_global(Vector3(impact_local.x * 0.5, 8.0, 0))
	camera.fov = 42
	var fast: bool = p.get("fast", false)
	var label: String = p.get("label", "")
	target_label.text = ("TARGET  %s" % label) if attacking else ("INCOMING  %s" % label)
	feed_label.text = "● LIVE  //  %s  //  T+%02d:%02d" % ["STRIKE CAM" if attacking else "FLEET CAM", randi() % 60, randi() % 60]
	status_label.text = ""
	status_label.modulate.a = 0.0
	# Fade in.
	visible = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.25)
	var ct := create_tween().set_parallel()
	ct.tween_property(camera, "global_position", cam_to, 4.5 if not sunk else 7.0).set_trans(Tween.TRANS_SINE)
	ct.tween_property(self, "_cam_look", impact, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(0.35 if fast else 0.6)
	# Missile.
	var flight := 0.9 if fast else 1.25
	var start := impact + Vector3(-side_sign * 120.0 + randf_range(-80, 80), 260.0, side_sign * 220.0)
	await _fly_missile(start, impact, flight)
	# Impact.
	if hit:
		FX.explosion(world, impact, 12.0)
		FX.fire(ship, impact_local, 6.0)
		_flash(Color(1.0, 0.55, 0.2), 40.0)
		_shake = 0.8
		_show_status("DIRECT HIT" if attacking else "WE'RE HIT", UITheme.DANGER)
	else:
		FX.splash(world, Vector3(impact.x, 0.0, impact.z), 8.0)
		_flash(Color(0.8, 0.9, 1.0), 6.0)
		_shake = 0.35
		_show_status("MISS" if attacking else "THEY MISSED", Color(0.8, 0.92, 1.0))
	impacted.emit(hit)
	if sunk:
		await _wait(0.9)
		_show_status("%s DESTROYED" % Rules.ship_name(ship_id).to_upper() if attacking else "%s LOST" % Rules.ship_name(ship_id).to_upper(), UITheme.AMBER)
		await _sink(ship, aabb)
	else:
		await _wait(1.0 if fast else 1.7)
	var out := create_tween()
	out.tween_property(self, "modulate:a", 0.0, 0.3)
	await out.finished
	visible = false
	playing = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_clear_world()


func _show_status(text: String, color: Color) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", color)
	status_label.pivot_offset = status_label.size * 0.5
	status_label.scale = Vector2(1.4, 1.4)
	var t := create_tween().set_parallel()
	t.tween_property(status_label, "modulate:a", 1.0, 0.12)
	t.tween_property(status_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _flash(color: Color, energy: float) -> void:
	flash.global_position = _cam_look + Vector3(0, 20, 0)
	flash.light_color = color
	flash.light_energy = energy
	var t := create_tween()
	t.tween_property(flash, "light_energy", 0.0, 1.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _fly_missile(from: Vector3, to: Vector3, duration: float) -> void:
	var m := Node3D.new()
	m.set_meta("transient", true)
	var model: Node3D = _missile_scene.instantiate()
	model.rotation.y = PI / 2  # model +X -> node -Z
	model.scale = Vector3.ONE * 1.6
	m.add_child(model)
	world.add_child(m)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.6, 0.3)
	glow.light_energy = 6.0
	glow.omni_range = 40.0
	glow.position = Vector3(0, 0, 6)
	m.add_child(glow)
	var tr := FX.trail(m, 3.0)
	tr.position = Vector3(0, 0, 6.5)
	var ctrl := (from + to) * 0.5 + Vector3(0, 60, 0)
	var prev := from
	m.global_position = from
	var t := 0.0
	while t < duration:
		await get_tree().process_frame
		t += get_process_delta_time()
		var u := clampf(t / duration, 0.0, 1.0)
		u = u * u * 0.4 + u * 0.6  # accelerate
		var a := from.lerp(ctrl, u)
		var b := ctrl.lerp(to, u)
		var pos := a.lerp(b, u)
		if pos.distance_to(prev) > 0.01:
			m.look_at_from_position(pos, pos + (pos - prev), Vector3.UP)
		prev = pos
		# Camera tracks the missile a little.
		_cam_look = _cam_look.lerp(pos, 0.04)
	model.visible = false
	glow.visible = false
	tr.emitting = false
	var wr: WeakRef = weakref(m)
	get_tree().create_timer(2.5, false).timeout.connect(func():
		var n = wr.get_ref()
		if n:
			n.queue_free())


func _sink(ship: Node3D, aabb: AABB) -> void:
	ship.set_meta("sinking", true)
	var L := aabb.size.x
	for i in 3:
		var lx := aabb.position.x + randf_range(0.15, 0.85) * L
		var at := ship.to_global(Vector3(lx, aabb.end.y * 0.3, 0))
		FX.explosion(world, at, 9.0)
		_flash(Color(1.0, 0.5, 0.2), 30.0)
		_shake = 0.6
		await _wait(0.45)
	FX.smoke_column(world, ship.global_position + Vector3(0, 10, 0), 9.0, 6.0)
	FX.bubbles(world, ship.global_position, 8.0, 4.5)
	var t := create_tween().set_parallel()
	var nose_down := 1.0 if randf() < 0.5 else -1.0
	t.tween_property(ship, "rotation:z", deg_to_rad(18.0 * nose_down), 4.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(ship, "rotation:x", deg_to_rad(randf_range(-25, 25)), 4.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(ship, "position:y", -aabb.size.y * 1.6 - 20.0, 4.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _wait(4.0)


func _wait(s: float) -> void:
	await get_tree().create_timer(s, false).timeout
