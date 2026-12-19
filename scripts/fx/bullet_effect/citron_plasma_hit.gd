## 等离子球真正碰撞后才创建命中分层动画，脱离弹体完整播放。
extends BulletEffect000Base

## 真实接触时才加载的源命中分层场景。
const VISUAL: PackedScene = preload("res://scenes/bullet/citron_plasma_impact.tscn")
## 原版命中音效随机池。
const IMPACT_SOUND: AudioStream = preload("res://assets/adventure/plants/citron/audio/impact.tres")

## [param is_boss_hit] 复用原生僵王的绝对表现层级；特效独立于弹体退场。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var bullet := owner as Bullet000NormBase # 脱离前取得原弹。
	var impact_angle: float = bullet.body.global_rotation # 原等离子球方向。
	var point: Vector2 = bullet.global_position
	super(is_boss_hit)
	global_position = point
	global_rotation = impact_angle
	var visual := VISUAL.instantiate() as Node2D # 命中才分配分层动画。
	add_child(visual)
	show()
	var animation := visual.get_node("AnimationPlayer") as AnimationPlayer # 播完独立销毁。
	animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	animation.play(&"impact")
	SoundManager.play_world_sfx(IMPACT_SOUND, self, global_position, -1.0, 1.0, &"citron_impact")
