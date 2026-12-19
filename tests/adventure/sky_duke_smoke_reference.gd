## Exact pre-optimization smoke draw path retained only as an A/B test oracle.
extends RefCounted

const SMOKE: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_smoke.png")
const LIFE := 0.82

static func draw_wake(item: CanvasItem, from_world: Transform2D, trajectory: Callable, age: float, stop: float,
		exhaust: Vector2, wind: Vector2, strength: float, reduced: bool) -> void:
	if age < 0.0 or age >= stop + LIFE:
		return
	var interval: float = 0.087 if reduced else 0.054
	var cutoff: float = minf(age, stop)
	var oldest: int = maxi(0, ceili((age - LIFE) / interval))
	var newest: int = floori(cutoff / interval)
	var pose: Transform2D = trajectory.call(oldest * interval)
	for sample: int in range(oldest, newest + 1):
		var emitted: float = sample * interval
		var float_time: float = age - emitted
		var fade: float = clampf(float_time / LIFE, 0.0, 1.0)
		var next_pose: Transform2D = trajectory.call(minf(emitted + interval, cutoff))
		var stream: Vector2 = next_pose * exhaust - pose * exhaust
		var swirl: float = sin(sample * 2.39996 + pose.origin.x * 0.014)
		var center: Vector2 = pose * exhaust + stream * 0.47 + wind * float_time * (0.14 + 0.51 * fade) + Vector2(swirl * 17.0, (1.0 - swirl) * 8.0 * fade) * fade * pose.x.length()
		var width: float = lerpf(74.0, 252.0, sqrt(fade)) * pose.x.length() * (0.91 + 0.13 * swirl)
		var shape := Vector2(maxf(width * 1.12, stream.length() * 2.55 + width * 0.45), width)
		var rotation: float = stream.angle() if stream.length_squared() > 0.01 else pose.get_rotation()
		var tint: Color = Color(0.18, 0.17, 0.175).lerp(Color(0.53, 0.54, 0.58), fade)
		tint.a = (1.0 - smoothstep(0.23, 1.0, fade)) * strength
		item.draw_set_transform_matrix(from_world * Transform2D(rotation, center))
		item.draw_texture_rect(SMOKE, Rect2(shape * -0.5, shape), false, tint)
		pose = next_pose
