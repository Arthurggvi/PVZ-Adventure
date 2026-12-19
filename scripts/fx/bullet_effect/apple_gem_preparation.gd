## 第一株带宝石转职的苹果迫击炮入场时，分别提交果体、轨迹和断面。只在独立小画布绘制，不创建战斗弹体。
extends SubViewport

## 使用正式果体的共享网格和材质。
const Art = preload("res://scripts/fx/bullet_effect/apple_gem_art.gd")
## 尾迹需要走带状图元路径。
const Trail = preload("res://scripts/fx/bullet_effect/apple_gem_trail.gd")
## 同时准备单网格和多实例的断面。
const Burst = preload("res://scripts/fx/bullet_effect/apple_gem_burst.gd")
## 与脚本资源同寿命，多个炮口只发起一次准备，不持有场景引用。
static var _prepared := false
## 多株同帧落地时防止重复提交，准备中退场则允许下局重试。
static var _pending := false

## [param game] 是当前战场，[param kind] 是该株已经装配的第一种矿物。离场或无渲染时不申请视口。
static func request(game: MainGameManager, kind: StringName) -> void:
	if _prepared or _pending or not is_instance_valid(game) or not game.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_pending = true
	_begin.call_deferred(game, kind)

## [param game] 释放时会同步回收小画布。[param kind] 仅选择色板，不参与离手抽签。
static func _begin(game: MainGameManager, kind: StringName) -> void:
	if not is_instance_valid(game) or game.is_queued_for_deletion():
		_pending = false
		return
	var view := new() # 独立的二维世界，灯和阴影均不进入战场。
	view.world_2d = World2D.new()
	view.size = Vector2i(32, 32)
	view.disable_3d = true
	view.render_target_update_mode = UPDATE_DISABLED
	view.process_mode = Node.PROCESS_MODE_DISABLED
	game.add_child(view)
	view._submit(kind)

## 分帧提交 [param kind] 对应的真实绘制变体，每帧只保留当前样本。
func _submit(kind: StringName) -> void:
	var lamp := PointLight2D.new() # 让折射材质走与实战相同的逐灯路径。
	var lens := GradientTexture2D.new() # 仅小视口使用，和样本一起释放。
	lens.width = 32
	lens.height = 32
	lens.gradient = Gradient.new()
	lamp.texture = lens
	lamp.position = Vector2(16, 16)
	add_child(lamp)
	var fruit := Art.new(kind) # 果体和梗叶的两个表面。
	fruit.position = lamp.position
	add_child(fruit)
	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	fruit.queue_free()
	var trail := Trail.new(kind) # 提交有长度的带状网格，避免空轨迹被剔除。
	add_child(trail)
	trail.follow(0.0, 0.0)
	trail.position = Vector2(31, 16)
	trail.follow(0.05, 0.25)
	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	trail.queue_free()
	var burst := Burst.new(kind, Vector2(32, 32), PackedVector2Array([Vector2.RIGHT]), 0.0, 0.0, 10.0) # 只读首帧，不向战场登记光源。
	burst.position = lamp.position
	add_child(burst)
	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	_prepared = true
	queue_free()

## 正常完成或中途切场都解除占用。
func _exit_tree() -> void:
	_pending = false
