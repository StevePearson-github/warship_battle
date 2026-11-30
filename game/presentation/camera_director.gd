class_name CameraDirector
extends Node
## Named camera shots with smooth blends, idle sway and trauma-based shake.

var camera: Camera3D
var shots := {}
var current := ""
var shake_trauma := 0.0
var sway := 1.0
var orbit_active := false
var orbit_center := Vector3(0, 0.4, 0.4)
var orbit_radius := 2.6
var orbit_height := 1.3
var orbit_speed := 0.08
var _base := Transform3D.IDENTITY
var _tween: Tween
var _t := 0.0
var _noise := FastNoiseLite.new()
var _orbit_angle := 0.6


func _init(p_camera: Camera3D) -> void:
	camera = p_camera
	_noise.frequency = 0.6
	_define_shots()


func _define_shots() -> void:
	add_shot("battle", Vector3(0, 1.55, 2.55), Vector3(0, 0.55, 0.15), 46.0)
	add_shot("aim", Vector3(0, 1.4, 1.62), Vector3(0, 1.03, -0.2), 46.0)
	add_shot("own", Vector3(0, 1.62, 1.95), Vector3(0, 0.0, 0.78), 42.0)
	add_shot("placement", Vector3(0, 1.75, 1.72), Vector3(0, 0.0, 0.84), 44.0)
	add_shot("console", Vector3(0.05, 0.5, 0.78), Vector3(-0.02, 0.15, 0.14), 40.0)
	add_shot("overview", Vector3(1.7, 1.45, 2.3), Vector3(0, 0.45, 0.35), 40.0)
	add_shot("results", Vector3(-1.6, 1.0, 2.0), Vector3(0, 0.5, 0.2), 40.0)


func add_shot(name: String, pos: Vector3, look: Vector3, fov: float) -> void:
	shots[name] = {"xf": Transform3D(Basis.IDENTITY, pos).looking_at(look, Vector3.UP), "fov": fov}


func cut(name: String) -> void:
	orbit_active = false
	if _tween:
		_tween.kill()
	current = name
	_base = shots[name].xf
	camera.fov = shots[name].fov


func go(name: String, duration := 1.2, trans := Tween.TRANS_CUBIC) -> Tween:
	orbit_active = false
	if not shots.has(name):
		return null
	current = name
	if _tween:
		_tween.kill()
	var from := _base
	var to: Transform3D = shots[name].xf
	_tween = camera.create_tween().set_parallel()
	_tween.tween_method(func(v: float): _base = from.interpolate_with(to, v), 0.0, 1.0, duration).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(camera, "fov", shots[name].fov, duration).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	return _tween


## Temporary shot toward an arbitrary point (e.g. a struck cell).
func focus_point(point: Vector3, normal: Vector3, distance := 0.9, fov := 36.0, duration := 0.6) -> Tween:
	var pos := point + normal.normalized() * distance + Vector3(0, distance * 0.25, distance * 0.15)
	shots["_focus"] = {"xf": Transform3D(Basis.IDENTITY, pos).looking_at(point, Vector3.UP), "fov": fov}
	return go("_focus", duration)


func start_orbit() -> void:
	if _tween:
		_tween.kill()
	orbit_active = true


func add_shake(amount: float) -> void:
	shake_trauma = clampf(shake_trauma + amount, 0.0, 1.0)


func process(delta: float) -> void:
	_t += delta
	if orbit_active:
		_orbit_angle += delta * orbit_speed
		var target := Vector3(sin(_orbit_angle) * orbit_radius, orbit_height + sin(_t * 0.2) * 0.1, cos(_orbit_angle) * orbit_radius) + Vector3(0, 0, orbit_center.z)
		var xf := Transform3D(Basis.IDENTITY, target).looking_at(orbit_center, Vector3.UP)
		_base = _base.interpolate_with(xf, clampf(delta * 1.5, 0.0, 1.0))
		camera.fov = lerpf(camera.fov, 42.0, delta)
	var xf := _base
	# Breathing sway.
	var s := 0.004 * sway
	xf.origin += Vector3(_noise.get_noise_2d(_t * 6.0, 0.0), _noise.get_noise_2d(0.0, _t * 6.0), 0) * s
	# Shake.
	if shake_trauma > 0.0:
		var k := shake_trauma * shake_trauma
		var off := Vector3(_noise.get_noise_2d(_t * 60.0, 10.0), _noise.get_noise_2d(20.0, _t * 60.0), _noise.get_noise_2d(_t * 60.0, 30.0))
		xf.origin += off * 0.04 * k
		xf.basis = xf.basis.rotated(xf.basis.z.normalized(), _noise.get_noise_2d(_t * 50.0, 40.0) * 0.05 * k)
		shake_trauma = maxf(0.0, shake_trauma - delta * 1.4)
	camera.global_transform = xf
