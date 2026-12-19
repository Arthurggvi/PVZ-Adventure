## 石楠转职的短促贴图爆裂。表现尺度取自实际伤害矩形，独立于碰撞。
extends Node2D

const CLOUD: Texture2D = preload("res://assets/image/particles/ExplosionCloud.png")
const CORE: Texture2D = preload("res://assets/image/particles/BossExplosion2.png")
const GLOW: Texture2D = preload("res://assets/reanim/Zombie_boss_fireball_superglow.png")
const DURATION: float = 0.46
const KIND: StringName = &"heath_seeker_blast"

var _extent: Vector2
var _large: bool
var _age: float = 0.0

## 仅表现受全场预算约束；伤害在调用前已经结算。
static func spawn(game: MainGameManager, origin: Vector2, extent: Vector2, large: bool) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.bombs):
		return
	if not game.blast_fx_budget.can_start(KIND, origin):
		return
	var fx = new()
	fx._extent = extent
	fx._large = large
	game.bombs.add_child(fx)
	fx.global_position = origin
	fx.z_as_relative = false
	fx.z_index = 4001
	game.blast_fx_budget.track(fx, KIND, origin)
	SoundManager.play_character_SFX(&"Detonation", fx, origin, 3)

func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if _extent.x <= 0.0 or _extent.y <= 0.0:
		return
	var t: float = clampf(_age / DURATION, 0.0, 1.0)
	var fade: float = 1.0 - smoothstep(0.18, 1.0, t)
	var expansion: float = 1.0 - pow(1.0 - t, 3.0)
	var hot: Color = Color(1.0, 0.76, 0.32, fade) if _large else Color(1.0, 0.43, 0.18, fade)
	var glow_size: Vector2 = _extent * lerpf(0.26, 0.94, expansion)
	draw_texture_rect(GLOW, Rect2(-glow_size * 0.5, glow_size), false, Color(hot, fade * 0.65))
	var core_size: Vector2 = _extent * lerpf(0.22, 0.68, expansion)
	draw_texture_rect(CORE, Rect2(-core_size * 0.5, core_size), false, Color(1.0, 0.91, 0.67, fade))
	for i: int in range(6):
		var heading: Vector2 = Vector2.from_angle(TAU * float(i) / 6.0 + 0.24)
		var center: Vector2 = heading * _extent * (0.09 + 0.25 * expansion)
		var size: Vector2 = _extent * (0.20 + 0.18 * expansion)
		draw_texture_rect(CLOUD, Rect2(center - size * 0.5, size), false, Color(0.89, 0.66, 0.39, fade * 0.85))
		var tip: Vector2 = heading * _extent * (0.18 + 0.29 * expansion)
		draw_line(tip * 0.65, tip, hot, 2.0 * fade, true)
