## 机枪命中光核沿用原素材与淡出，不参与命中判定。
extends BulletEffect000Base

func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	super(is_boss_hit)
	show()
	var glow: Sprite2D = $AllParticles2D/Glow
	var fade: Tween = create_tween().set_parallel(true)
	fade.tween_property(glow, ^"scale", Vector2(0.67, 0.67), 0.14)
	fade.tween_property(glow, ^"modulate:a", 0.0, 0.14)
	fade.chain().tween_callback(queue_free)
