class_name Arena
extends Node3D
## The tabletop "war room": lighting, environment, table, the game unit and camera.

var board: BoardView
var camera: Camera3D
var director: CameraDirector
var env: Environment
var world_env: WorldEnvironment
var lamp: SpotLight3D
var flash_light: OmniLight3D
var cam_attr: CameraAttributesPractical
var _dust: GPUParticles3D
var _wood: ShaderMaterial
var _floor_mat: StandardMaterial3D


func _ready() -> void:
	_build_environment()
	_build_room()
	_build_lights()
	board = BoardView.new()
	board.name = "BoardView"
	add_child(board)
	camera = Camera3D.new()
	camera.near = 0.02
	camera.far = 60.0
	camera.attributes = cam_attr
	add_child(camera)
	camera.current = true
	director = CameraDirector.new(camera)
	director.cut("overview")
	director.start_orbit()
	apply_quality(GameSettings.quality)
	GameSettings.changed.connect(func(): apply_quality(GameSettings.quality))


func _process(delta: float) -> void:
	director.process(delta)
	# Keep DOF focused on what the camera is looking at.
	var focus_dist := camera.global_position.distance_to(Vector3(0, 0.45, 0.4))
	cam_attr.dof_blur_far_distance = focus_dist + 1.4
	cam_attr.dof_blur_near_distance = maxf(0.05, focus_dist - 1.6)


func _build_environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.05, 0.09)
	sky_mat.sky_horizon_color = Color(0.08, 0.1, 0.14)
	sky_mat.ground_bottom_color = Color(0.02, 0.015, 0.01)
	sky_mat.ground_horizon_color = Color(0.08, 0.06, 0.05)
	sky_mat.sky_energy_multiplier = 0.6
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.008, 0.014)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(1, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.6)
	env.ssao_enabled = true
	env.ssao_radius = 0.25
	env.ssao_intensity = 1.6
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color(0.9, 0.85, 0.8)
	env.volumetric_fog_length = 12.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = true
	cam_attr.dof_blur_far_transition = 2.5
	cam_attr.dof_blur_near_enabled = false
	cam_attr.dof_blur_amount = 0.06


func _build_room() -> void:
	# Table.
	var table := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(5.0, 0.08, 3.6)
	table.mesh = tm
	table.position = Vector3(0, -0.04, 0.6)
	var wood := ShaderMaterial.new()
	wood.shader = load("res://assets/shaders/wood.gdshader")
	table.material_override = wood
	_wood = wood
	add_child(table)
	# Floor.
	var floor_mi := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(30, 30)
	floor_mi.mesh = fm
	floor_mi.position = Vector3(0, -0.85, 0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.03, 0.03, 0.035)
	fmat.roughness = 0.7
	floor_mi.material_override = fmat
	_floor_mat = fmat
	add_child(floor_mi)
	# Back wall with glowing tactical displays (blurred by DOF).
	var wall := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(14, 5)
	wm.orientation = PlaneMesh.FACE_Z
	wall.mesh = wm
	wall.position = Vector3(0, 1.5, -4.5)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.04, 0.045, 0.055)
	wmat.roughness = 0.9
	wall.material_override = wmat
	add_child(wall)
	for i in 3:
		var screen := MeshInstance3D.new()
		var sm := QuadMesh.new()
		sm.size = Vector2(3.2, 1.6)
		screen.mesh = sm
		screen.position = Vector3(-3.6 + i * 3.6, 1.9, -4.45)
		var smat := ShaderMaterial.new()
		smat.shader = load("res://assets/shaders/tactical_wall.gdshader")
		smat.set_shader_parameter("tint", [Color(0.1, 0.55, 0.8), Color(0.15, 0.7, 0.5), Color(0.8, 0.35, 0.1)][i])
		smat.set_shader_parameter("energy", 1.6)
		screen.material_override = smat
		screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(screen)
	# Dust motes in the lamp beam.
	_dust = GPUParticles3D.new()
	_dust.amount = 220
	_dust.lifetime = 12.0
	_dust.preprocess = 12.0
	_dust.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.4, 1.0, 1.2)
	pm.gravity = Vector3(0, -0.004, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.02
	pm.direction = Vector3(1, 0.2, 0)
	pm.spread = 180
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.3
	pm.turbulence_noise_scale = 2.0
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	_dust.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.004, 0.004)
	var qm := StandardMaterial3D.new()
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(1.0, 0.9, 0.75, 0.35)
	qm.albedo_texture = FX.soft_dot_texture()
	q.material = qm
	_dust.draw_pass_1 = q
	_dust.position = Vector3(0, 1.0, 0.5)
	add_child(_dust)


func _build_lights() -> void:
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.68)
	lamp.light_energy = 9.0
	lamp.spot_range = 6.0
	lamp.spot_angle = 38.0
	lamp.spot_angle_attenuation = 0.8
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.5
	lamp.light_volumetric_fog_energy = 1.4
	lamp.position = Vector3(0.6, 2.9, 1.2)
	lamp.look_at_from_position(lamp.position, Vector3(0, 0.2, 0.45), Vector3.UP)
	add_child(lamp)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.35, 0.6, 1.0)
	fill.light_energy = 0.7
	fill.omni_range = 5.0
	fill.position = Vector3(-2.2, 1.2, 1.8)
	add_child(fill)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.3, 0.7, 1.0)
	rim.light_energy = 1.5
	rim.omni_range = 3.0
	rim.position = Vector3(0, 1.0, -1.6)
	add_child(rim)
	flash_light = OmniLight3D.new()
	flash_light.light_energy = 0.0
	flash_light.omni_range = 0.7
	flash_light.shadow_enabled = false
	add_child(flash_light)


## Brief coloured flash at a point (peg impacts).
func flash(at: Vector3, color: Color, energy := 3.0, duration := 0.5) -> void:
	flash_light.global_position = at
	flash_light.light_color = color
	flash_light.light_energy = energy
	var t := create_tween()
	t.tween_property(flash_light, "light_energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func apply_quality(q: int) -> void:
	var P := GameSettings.profile(q)
	var high := q >= GameSettings.Quality.HIGH
	var ultra := q >= GameSettings.Quality.ULTRA
	env.ssao_enabled = q >= GameSettings.Quality.MEDIUM
	env.ssr_enabled = P.ssr_steps > 0
	env.ssr_max_steps = maxi(P.ssr_steps, 1)
	env.ssil_enabled = ultra
	env.volumetric_fog_enabled = high
	env.glow_enabled = q >= GameSettings.Quality.MEDIUM
	cam_attr.dof_blur_far_enabled = q >= GameSettings.Quality.MEDIUM
	_dust.amount = GameSettings.fx_count(220)
	_dust.emitting = q >= GameSettings.Quality.MEDIUM
	var vp := get_viewport()
	# Render below native resolution and upscale with FSR on lower presets.
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if P.scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = P.scale
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][P.msaa]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q <= GameSettings.Quality.MEDIUM else Viewport.SCREEN_SPACE_AA_DISABLED
	# Shadow maps: size follows the preset; Ultra also gets the softest filter.
	RenderingServer.directional_shadow_atlas_set_size(P.shadow, true)
	vp.positional_shadow_atlas_size = P.shadow
	var sq := RenderingServer.SHADOW_QUALITY_SOFT_HIGH if ultra else (RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if high else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(sq)
	# Ultra: finer, higher-quality ambient occlusion.
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if ultra else RenderingServer.ENV_SSAO_QUALITY_LOW,
		true, 0.5, 2, 50, 300)
	# Differences you can see on the table:
	#  Low    plain: no lamp shadows, no colour grading, flat and matte
	#  High   glossy floor reflecting the wall displays, lamp haze
	#  Ultra  mirror-like floor, glossy lacquered table, strong bloom, visible light shafts
	lamp.shadow_enabled = q >= GameSettings.Quality.MEDIUM
	env.adjustment_enabled = q >= GameSettings.Quality.MEDIUM
	_floor_mat.roughness = [0.7, 0.7, 0.3, 0.1][q]
	_floor_mat.metallic_specular = 0.9 if high else 0.5
	_wood.set_shader_parameter("rough_mul", [1.0, 1.0, 0.8, 0.45][q])
	env.glow_intensity = 1.1 if ultra else 0.7
	env.glow_bloom = 0.14 if ultra else 0.06
	env.volumetric_fog_density = 0.045 if ultra else 0.035
	lamp.light_volumetric_fog_energy = 2.2 if ultra else 1.4
