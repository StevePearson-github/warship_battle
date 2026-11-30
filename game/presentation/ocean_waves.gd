class_name OceanWaves
extends RefCounted
## CPU-side sample of the ocean shader's Gerstner waves (for buoyancy).
## Keep in sync with assets/shaders/ocean.gdshader defaults.

const WAVES: Array[Vector4] = [
	Vector4(1.0, 0.3, 0.11, 110.0),
	Vector4(0.6, 1.0, 0.09, 64.0),
	Vector4(-0.4, 0.9, 0.07, 31.0),
	Vector4(0.9, -0.5, 0.05, 17.0),
]


## Approximate surface height at world (x, z) and shader time t.
static func height(x: float, z: float, t: float) -> float:
	var h := 0.0
	for w in WAVES:
		var k := TAU / w.w
		var c := sqrt(9.8 / k)
		var d := Vector2(w.x, w.y).normalized()
		var f := k * (d.dot(Vector2(x, z)) - c * t)
		h += (w.z / k) * sin(f)
	return h
