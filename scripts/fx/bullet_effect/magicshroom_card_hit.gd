## 魔术菇命中表现适配器。真实原生命中仍由弹体决定；绘制交给本场共享批次。
extends BulletEffect000Base

const ImpactLayer = preload("res://scripts/fx/magicshroom_impact_layer.gd")

## [param is_boss_hit] 保留原生僵王层级。此处不再脱离并实例化每枚旧白色碎片。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	_publish_impact(is_boss_hit,false)

## 撞地不可重用上一次贯穿的受击坐标。
func activate_terrain_effect() -> void:
	_publish_impact(false,true)

func _publish_impact(is_boss_hit: bool, terrain: bool) -> void:
	var bullet := owner as Bullet000NormBase
	if not is_instance_valid(bullet):
		queue_free()
		return
	var point: Vector2 = bullet.global_position
	var style: Vector2i = Vector2i.ZERO
	if bullet.has_method(&"magic_visual_contact"):
		if not terrain:
			point = bullet.call(&"magic_visual_contact")
		style = bullet.call(&"magic_visual_style")
	var depth: int = BOSS_HIT_EFFECT_Z_INDEX if is_boss_hit else bullet.z_index
	ImpactLayer.emit_hit(Global.main_game,point,bullet.direction.angle(),style.x,style.y!=0,depth)
	hide()
	queue_free() # 原生持续贯穿会为每次接触复制这个轻量适配器。
