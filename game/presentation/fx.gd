class_name FX
extends RefCounted
## Procedural textures and one-shot particle effects (explosions, smoke, splash).
## Works at any scale via the `s` parameter (board ~0.05, ocean ~20).

static var _dot: Texture2D
static var _smoke: Texture2D
static var _spark: Texture2D


static func soft_dot_texture() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot


static func smoke_texture() -> Texture2D:
	if _smoke == null:
		_smoke = load("res://assets/textures/smoke.png")
	return _smoke


static func spark_texture() -> Texture2D:
	if _spark == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 16
		t.height = 64
		_spark = t
	return _spark


static func _quad_material(tex: Texture2D, additive: bool, emission := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if additive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.5
	m.disable_receive_shadows = true
	if additive:
		m.albedo_color = Color(emission, emission, emission)
	return m


static func _ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _emitter(parent: Node3D, at: Vector3, amount: int, lifetime: float, pm: ParticleProcessMaterial,
		mat: Material, size: float, one_shot := true, explosiveness := 0.9) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = GameSettings.fx_count(amount)
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = explosiveness
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-1, -1, -1) * size * 40, Vector3(2, 2, 2) * size * 40)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	if one_shot:
		p.finished.connect(p.queue_free)
	return p


## Fireball + sparks + debris + lingering smoke. `s` scales everything.
static func explosion(parent: Node3D, at: Vector3, s := 1.0) -> void:
	# Fireball
	var fire := ParticleProcessMaterial.new()
	fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.4 * s
	fire.direction = Vector3.UP
	fire.spread = 70
	fire.initial_velocity_min = 2.0 * s
	fire.initial_velocity_max = 6.0 * s
	fire.gravity = Vector3(0, 1.5 * s, 0)
	fire.damping_min = 3.0 * s
	fire.damping_max = 5.0 * s
	fire.scale_min = 1.2
	fire.scale_max = 2.4
	fire.scale_curve = _curve([Vector2(0, 0.3), Vector2(0.2, 1.0), Vector2(1, 1.4)])
	fire.color_ramp = _ramp([Color(1, 0.95, 0.7, 1), Color(1, 0.55, 0.1, 0.9), Color(0.5, 0.12, 0.02, 0.5), Color(0.05, 0.03, 0.02, 0)], [0.0, 0.25, 0.6, 1.0])
	fire.angle_min = 0
	fire.angle_max = 360
	_emitter(parent, at, 36, 1.0, fire, _quad_material(smoke_texture(), true, 3.0), 2.2 * s)
	# Sparks
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3.UP
	sp.spread = 80
	sp.initial_velocity_min = 8.0 * s
	sp.initial_velocity_max = 18.0 * s
	sp.gravity = Vector3(0, -9.8 * s, 0)
	sp.scale_min = 0.3
	sp.scale_max = 0.7
	sp.color_ramp = _ramp([Color(1, 0.9, 0.6, 1), Color(1, 0.4, 0.1, 0)], [0.0, 1.0])
	var spm := _quad_material(spark_texture(), true, 4.0)
	spm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp.particle_flag_align_y = true
	spm.billboard_keep_scale = true
	_emitter(parent, at, 60, 1.4, sp, spm, 0.35 * s)
	# Debris chunks (dark, lit)
	var deb := ParticleProcessMaterial.new()
	deb.direction = Vector3.UP
	deb.spread = 60
	deb.initial_velocity_min = 5.0 * s
	deb.initial_velocity_max = 12.0 * s
	deb.gravity = Vector3(0, -9.8 * s, 0)
	deb.angular_velocity_min = -400
	deb.angular_velocity_max = 400
	deb.scale_min = 0.2
	deb.scale_max = 0.6
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.08, 0.07, 0.06)
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_emitter(parent, at, 24, 2.0, deb, dm, 0.3 * s)
	smoke_column(parent, at, s, 5.0, 0.15)


## Rising dark smoke; continuous for `duration` seconds.
static func smoke_column(parent: Node3D, at: Vector3, s := 1.0, duration := 6.0, delay := 0.0, dark := true) -> GPUParticles3D:
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm.emission_sphere_radius = 0.6 * s
	sm.direction = Vector3.UP
	sm.spread = 12
	sm.initial_velocity_min = 1.5 * s
	sm.initial_velocity_max = 3.0 * s
	sm.gravity = Vector3(0.6 * s, 0.4 * s, 0)
	sm.damping_min = 0.3 * s
	sm.damping_max = 0.6 * s
	sm.scale_min = 1.0
	sm.scale_max = 1.6
	sm.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 2.6)])
	sm.angle_min = 0
	sm.angle_max = 360
	sm.angular_velocity_min = -20
	sm.angular_velocity_max = 20
	var c := Color(0.06, 0.055, 0.05) if dark else Color(0.75, 0.78, 0.8)
	sm.color_ramp = _ramp([Color(c, 0.0), Color(c, 0.75), Color(c.lightened(0.2), 0.0)], [0.0, 0.12, 1.0])
	var m := _quad_material(smoke_texture(), false)
	var p := _emitter(parent, at, 40, 5.0, sm, m, 2.4 * s, false, 0.0)
	if delay > 0.0:
		p.emitting = false
	_stop_later(p, delay, duration)
	return p


## Start (after `delay`) and stop (after delay+duration) an emitter, then free it.
## Uses a weak reference so freed emitters are simply skipped.
static func _stop_later(p: GPUParticles3D, delay: float, duration: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var wr: WeakRef = weakref(p)
	if delay > 0.0:
		tree.create_timer(delay, false).timeout.connect(func():
			var e = wr.get_ref()
			if e:
				e.emitting = true)
	tree.create_timer(delay + duration, false).timeout.connect(func():
		var e = wr.get_ref()
		if e:
			e.emitting = false
			tree.create_timer(e.lifetime + 0.5, false).timeout.connect(func():
				var e2 = wr.get_ref()
				if e2:
					e2.queue_free()))


## Small persistent fire (burning hit on a ship).
static func fire(parent: Node3D, local_at: Vector3, s := 1.0) -> GPUParticles3D:
	var f := ParticleProcessMaterial.new()
	f.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.3 * s
	f.direction = Vector3.UP
	f.spread = 15
	f.initial_velocity_min = 1.0 * s
	f.initial_velocity_max = 2.0 * s
	f.gravity = Vector3(0, 1.0 * s, 0)
	f.scale_min = 0.6
	f.scale_max = 1.1
	f.scale_curve = _curve([Vector2(0, 0.6), Vector2(1, 0.1)])
	f.color_ramp = _ramp([Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.05, 0.8), Color(0.3, 0.05, 0.0, 0)], [0.0, 0.4, 1.0])
	f.angle_min = 0
	f.angle_max = 360
	var p := GPUParticles3D.new()
	p.amount = GameSettings.fx_count(24)
	p.lifetime = 0.8
	p.process_material = f
	var q := QuadMesh.new()
	q.size = Vector2(1.2 * s, 1.2 * s)
	q.material = _quad_material(smoke_texture(), true, 2.5)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-5, -2, -5) * s, Vector3(10, 12, 10) * s)
	parent.add_child(p)
	p.position = local_at
	return p


## Tall white water column + spray ring.
static func splash(parent: Node3D, at: Vector3, s := 1.0) -> void:
	var col := ParticleProcessMaterial.new()
	col.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	col.emission_ring_axis = Vector3.UP
	col.emission_ring_radius = 0.8 * s
	col.emission_ring_inner_radius = 0.2 * s
	col.emission_ring_height = 0.1
	col.direction = Vector3.UP
	col.spread = 8
	col.initial_velocity_min = 10.0 * s
	col.initial_velocity_max = 20.0 * s
	col.gravity = Vector3(0, -9.8 * s, 0)
	col.scale_min = 1.0
	col.scale_max = 2.0
	col.scale_curve = _curve([Vector2(0, 0.5), Vector2(1, 2.0)])
	col.color_ramp = _ramp([Color(1, 1, 1, 0.95), Color(0.85, 0.92, 0.95, 0.6), Color(0.8, 0.9, 0.95, 0)], [0.0, 0.6, 1.0])
	col.angle_min = 0
	col.angle_max = 360
	_emitter(parent, at, 70, 2.2, col, _quad_material(smoke_texture(), false), 1.6 * s, true, 0.85)
	var spray := ParticleProcessMaterial.new()
	spray.direction = Vector3.UP
	spray.spread = 55
	spray.initial_velocity_min = 6.0 * s
	spray.initial_velocity_max = 12.0 * s
	spray.gravity = Vector3(0, -9.8 * s, 0)
	spray.scale_min = 0.3
	spray.scale_max = 0.6
	spray.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0])
	_emitter(parent, at, 90, 1.6, spray, _quad_material(soft_dot_texture(), false), 0.4 * s)
	var mist := ParticleProcessMaterial.new()
	mist.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 1.5 * s
	mist.direction = Vector3.UP
	mist.spread = 90
	mist.initial_velocity_min = 1.0 * s
	mist.initial_velocity_max = 3.0 * s
	mist.gravity = Vector3(0, -0.5 * s, 0)
	mist.scale_curve = _curve([Vector2(0, 0.6), Vector2(1, 2.5)])
	mist.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(0.9, 0.95, 1, 0.45), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0])
	_emitter(parent, at, 20, 3.0, mist, _quad_material(smoke_texture(), false), 3.0 * s, true, 0.6)


## Rising bubbles / foam when a ship goes under.
static func bubbles(parent: Node3D, at: Vector3, s := 1.0, duration := 4.0) -> void:
	var b := ParticleProcessMaterial.new()
	b.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	b.emission_box_extents = Vector3(3.0, 0.1, 1.0) * s
	b.direction = Vector3.UP
	b.spread = 30
	b.initial_velocity_min = 0.5 * s
	b.initial_velocity_max = 2.0 * s
	b.gravity = Vector3(0, -2.0 * s, 0)
	b.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.8)])
	b.color_ramp = _ramp([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)], [0.0, 1.0])
	var p := _emitter(parent, at, 80, 1.5, b, _quad_material(smoke_texture(), false), 1.2 * s, false, 0.1)
	_stop_later(p, 0.0, duration)


## Exhaust trail that follows a node (attach as child).
static func trail(node: Node3D, s := 1.0) -> GPUParticles3D:
	var t := ParticleProcessMaterial.new()
	t.direction = Vector3(0, 0, 0)
	t.spread = 180
	t.initial_velocity_min = 0.0
	t.initial_velocity_max = 0.4 * s
	t.gravity = Vector3(0, 0.3 * s, 0)
	t.scale_curve = _curve([Vector2(0, 0.3), Vector2(1, 2.5)])
	t.color_ramp = _ramp([Color(1, 0.8, 0.4, 1), Color(0.8, 0.8, 0.8, 0.5), Color(0.7, 0.7, 0.7, 0)], [0.0, 0.08, 1.0])
	t.angle_min = 0
	t.angle_max = 360
	var p := GPUParticles3D.new()
	p.amount = GameSettings.fx_count(160)
	p.lifetime = 2.0
	p.local_coords = false
	p.process_material = t
	var q := QuadMesh.new()
	q.size = Vector2(1.0 * s, 1.0 * s)
	q.material = _quad_material(smoke_texture(), false)
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(p)
	return p
