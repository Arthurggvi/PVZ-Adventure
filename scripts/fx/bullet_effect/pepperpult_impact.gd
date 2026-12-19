## 原版一级落地火星与原版 Wwise 命中随机音效。
extends BulletEffect000Base

## 源 PAM 仅在接触时实例化；实际受击完成后独立播放。
const VISUAL: PackedScene = preload("res://scenes/bullet/pepperpult_impact_visual.tscn")
## 原版普通地表的双层随机命中事件。
const SOUND: AudioStream = preload("res://assets/adventure/plants/pepperpult/audio/impact.tres")

## [param is_boss_hit] 复用既有命中层级，保留扣血前冻结的真实接触位置。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var bullet := owner as Bullet000NormBase # 旧弹释放前取得同一次原生碰撞落点。
	var point: Vector2 = bullet.impact_presentation_position() if is_instance_valid(bullet) and bullet.has_method(&"impact_presentation_position") else global_position
	super(is_boss_hit)
	global_position = point
	global_rotation = 0.0
	var visual := VISUAL.instantiate() as Node2D # 只创建本次火星效果。
	add_child(visual)
	show()
	var animation := visual.get_node(^"AnimationPlayer") as AnimationPlayer # 播完及时回收。
	animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	animation.play(&"impact")
	SoundManager.play_world_sfx(SOUND, self, global_position, -2.0, 1.0, &"pepperpult_impact")
