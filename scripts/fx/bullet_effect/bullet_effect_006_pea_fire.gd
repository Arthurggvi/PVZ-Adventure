extends BulletEffect000Base
class_name BulletEffect006PeaFire

## 表现根节点沿用原生火焰场景；原有动画和裁片只在实际命中或变种显式调色时创建。
var animation_player: AnimationPlayer

## 允许变种在发布前调色，也允许贯穿弹复制表现后重新绑定自己的播放器。
func ensure_visual() -> void:
	if not is_instance_valid(animation_player):
		animation_player = get_node(^"AnimationPlayer") as AnimationPlayer

## 脱离子弹后播放 fire_done，动画完成时独立释放。[br]
## [param is_boss_hit] 原样传给基类，保证火豌豆命中僵王时同样显示在机甲前方。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	super(is_boss_hit)
	ensure_visual()
	visible = true
	animation_player.play("fire_done")
	await animation_player.animation_finished
	queue_free()
