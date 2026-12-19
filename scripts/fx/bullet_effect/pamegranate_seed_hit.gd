## 单颗原版石榴籽的命中表现，真实碰撞后脱离原弹。
extends BulletEffect000Base

## 原始 PAMEGRANATE_BULLET_HIT 普通攻击段。
const VISUAL: PackedScene = preload("res://scenes/bullet/pamegranate_hit_visual.tscn")

## [param is_boss_hit] 使用现有 Boss 受击层级及原生回收机制。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var bullet := owner as Bullet000NormBase # 原弹离场前保留实际来弹方向。
	var angle: float = bullet.body.global_rotation
	var point: Vector2 = bullet.global_position
	super(is_boss_hit)
	global_position = point
	global_rotation = angle
	var visual := VISUAL.instantiate() as Node2D # 命中才分配表现。
	add_child(visual)
	show()
	var animation := visual.get_node(^"AnimationPlayer") as AnimationPlayer
	animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	animation.play(&"impact")
