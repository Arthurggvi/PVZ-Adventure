## 飞镖命中特效随接触方向播放，在飞镖退场之后仍可播完。
extends BulletEffect000Base

## 原版一级飞镖命中动画首帧触发的音效。
const HIT_SOUND: AudioStream = preload("res://assets/adventure/plants/heath_seeker/impact.wav")
## 原 PAM 转换的命中动画播放器，特效脱离时保留进度。
@onready var _animation: AnimationPlayer = $HeathSeekerHitVisual/AnimationPlayer

## 在 [param is_boss_hit] 为 true 时复用原有的僵王表层绘制规则。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var dart := owner as Bullet000NormBase # 先取旋转，脱离后不再需要依赖弹体。
	var impact_angle: float = dart.body.global_rotation # 原命中 PAM 沿来弹方向布置。
	var heath := dart as HeathSeekerDart
	if heath != null:
		global_position = heath.global_position
		modulate = heath._art.modulate
		if heath._child:
			scale *= 0.62
	super(is_boss_hit)
	global_rotation = impact_angle
	show()
	_animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	_animation.play(&"animation")
	SoundManager.play_world_sfx(HIT_SOUND, self, global_position, 0.0, 1.0, &"heath_seeker_hit")
