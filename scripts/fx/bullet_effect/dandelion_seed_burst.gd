## 命中的种子爆炸独立播放，复用普通弹体退场时的挂载和僵王层级。
extends BulletEffect000Base

## 原版种子的双层命中音效。
const BURST_SOUND: AudioStream = preload("res://assets/adventure/plants/dandelion/audio/impact.tres")
## 原 PAM 爆炸帧的播放器；动画结束后释放特效。
@onready var _animation: AnimationPlayer = $DandelionSeedBurstVisual/AnimationPlayer

## [param is_boss_hit] 为真时让效果位于僵王表层，声音从实际爆点播放。
func activate_bullet_effect(is_boss_hit: bool = false) -> void:
	var seed := owner as DandelionSeed # 仅在真实蒲公英命中事务中读取冻结空间。
	var has_contact: bool = is_instance_valid(seed) and seed.has_impact_context() # 地形退场保持原生表现。
	var layer: int = seed.impact_effect_layer() if has_contact else 0 # 脱离弹体前冻结实际受击层级。
	if has_contact:
		global_position = seed.impact_effect_position()
	super(is_boss_hit)
	if has_contact and not is_boss_hit:
		z_index = layer
	show()
	_animation.animation_finished.connect(queue_free.unbind(1), CONNECT_ONE_SHOT)
	_animation.play(&"burst")
	SoundManager.play_world_sfx(BURST_SOUND, self, global_position, 0.0, 1.0, &"dandelion_impact")
