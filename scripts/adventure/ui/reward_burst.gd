## 复用礼盒原版星屑，不实例化礼盒或花园动画树；每个任务窗口仅保留一个发射器。
extends RefCounted

const PARTICLES = preload("res://scenes/item/game_scenes_item/drop/present_reward_particles.tscn")

## 在窗口创建时初始化发射器；关窗随父节点释放，不额外保留全局缓存。
static func create(parent: Control, center: Vector2) -> GPUParticles2D:
	var burst := PARTICLES.instantiate() as GPUParticles2D
	burst.position = center
	burst.scale = Vector2.ONE * 1.8
	parent.add_child(burst)
	return burst

## 成功领取后重播同一发射器和原版音效。
static func play(burst: GPUParticles2D) -> void:
	burst.restart()
	burst.emitting = true
	SoundManager.play_other_SFX(&"prize")
