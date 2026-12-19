## 验证真实 SceneTree 发布/回放时序、跨场失效、数据弹接管以及静默取消。
extends Node

## 只保存表格数据，与学校执行器一样没有场景节点。
class FlightSample extends RefCounted:
	## 弹体层局部像素。
	var position := Vector2(14.0, 9.0)

## 入树通知时所见的 ready 状态。
var _entries: Array[bool] = []
## 失败数用作进程退出码。
var _failures: int = 0

## [param value] 必须满足 [param message] 描述的契约。
func check(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error(message)

## [param child] 在实际引擎信号时点采样。
func _entered(child: Node) -> void:
	_entries.append(child.is_node_ready())

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var layer := ProjectileRuntime.new() # 正式战场与此处使用相同图层脚本。
	var second := ProjectileRuntime.new() # 模拟返回菜单后进入另一战场。
	add_child(layer)
	add_child(second)
	layer.position = Vector2(120.0, 40.0)
	var first := Node2D.new() # 订阅前已经发布。
	ProjectileRuntime.attach(layer, first)
	ProjectileRuntime.watch_entries(layer, _entered)
	var next := Node2D.new() # 订阅后真实入树。
	ProjectileRuntime.attach(layer, next)
	check(_entries == [true, false], "late replay and before-ready arrival")
	ProjectileRuntime.unwatch_entries(layer, _entered)
	var changes: Array[int] = [0] # 回调按实际兄弟顺序变化同步计数。
	ProjectileRuntime.watch_order(layer, func() -> void: changes[0] += 1)
	var art := Node2D.new() # 纯特效也是物理调度的兄弟节点，不允许越过它复用碰撞几何。
	layer.add_child(art)
	check(ProjectileRuntime.native_id_at(layer, next.get_index() + 1) == art.get_instance_id(), "FX breaks physical adjacency")
	layer.move_child(art, next.get_index())
	check(ProjectileRuntime.native_id_at(layer, first.get_index() + 1) == art.get_instance_id(), "native sibling reorder")
	art.free()
	check(changes[0] >= 3 and ProjectileRuntime.native_id_at(layer, next.get_index() + 1) == 0 and ProjectileRuntime.native_id_at(layer, -1) == 0, "order invalidation and boundary")
	var handle := ProjectileRuntime.track(layer, first) # 同一身份贯穿两次换形。
	var pending := Node2D.new() # 待发布状态可以解除订阅，但无画布坐标。
	ProjectileRuntime.inherit_identity(first, pending)
	check(handle.current() == pending and not handle.canvas_position().is_finite(), "pending transform")
	pending.position = Vector2(3.0, 4.0)
	ProjectileRuntime.attach(layer, pending)
	first.free()
	check(handle == ProjectileRuntime.track(layer, pending) and handle.canvas_position() == Vector2(123, 44), "native replacement identity")
	var data := FlightSample.new() # 引用由测试管理，模拟未压缩的行记录。
	var tracked := ProjectileRuntime.track(layer, data) # 数据在显示帧内才获得观察者。
	check(tracked.canvas_position() == Vector2(134, 49), "data canvas transform")
	var append_data := func(output: Array[ProjectileRuntime.Handle], limit: int) -> void:
		if output.size() < limit:
			output.append(tracked)
	layer.register_data_source(append_data)
	check(ProjectileRuntime.visible_handles(layer, 1) == [tracked], "provider snapshot")
	check(ProjectileRuntime.visible_handles(layer, 0).is_empty(), "zero visibility budget")
	layer.unregister_data_source(append_data)
	check(ProjectileRuntime.visible_handles(layer, 1).is_empty(), "provider detached")
	var native := Node2D.new() # 相位豌豆交回原生飞行时仍是同一发。
	ProjectileRuntime.inherit_identity(data, native)
	ProjectileRuntime.retire_data(data)
	ProjectileRuntime.attach(layer, native)
	check(tracked.current() == native and ProjectileRuntime.track(layer, native) == tracked, "data to native handoff")
	var consumed := FlightSample.new() # 旧数据仍在数组内，不应使身份复活。
	var stale := ProjectileRuntime.track(layer, consumed)
	ProjectileRuntime.retire_data(consumed)
	check(stale.current() == null, "retire before row compaction")
	native.reparent(second)
	check(tracked.current() == null and not tracked.canvas_position().is_finite(), "previous battle identity invalid")
	native.reparent(layer)
	check(tracked.current() == null, "departed identity cannot resurrect on reentry")
	native.reparent(second)
	var fresh := ProjectileRuntime.track(second, native)
	check(fresh != tracked and fresh.current() == native, "new battle identity")
	var old := Node2D.new() # 碰撞回调内先锁旧弹，直到延迟时点才发布。
	ProjectileRuntime.attach(layer, old)
	var original := ProjectileRuntime.track(layer, old)
	var promoted := Node2D.new()
	var responses: Array[bool] = []
	var on_ready := func(result: Node) -> void:
		responses.append(result.is_node_ready())
	check(ProjectileRuntime.replace_deferred(layer, old, promoted, func(): return true, on_ready), "deferred transform accepted")
	check(old.is_queued_for_deletion() and not promoted.is_inside_tree() and original.current() == promoted, "locked until deferred publish")
	var duplicate := Node2D.new() # 同步重入的第二次火炬转换不得占用第二个身份。
	check(not ProjectileRuntime.replace_deferred(layer, old, duplicate, func(): return true) and not is_instance_valid(duplicate), "duplicate rejected")
	await get_tree().process_frame
	check(responses == [true] and promoted.get_parent() == layer, "restore after ready once")
	var cancelled := Node2D.new()
	check(ProjectileRuntime.replace_deferred(layer, promoted, cancelled, func(): return false, on_ready), "cancel pending")
	await get_tree().process_frame
	check(not is_instance_valid(cancelled) and original.current() == null and responses.size() == 1, "cancel without impact or ready")
	await _destroy_pending_layer(false)
	await _destroy_pending_layer(true)
	second.free()
	layer.free()
	check(fresh.current() == null and handle.current() == null, "battle disposal")
	print("PROJECTILE_RUNTIME_RESULT failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 在释放战场前或资格回调内同步退场，检查尚未入树的替代实体被准确回收。
## [param in_callback] 模拟可重入的自定义弹种资格判断。
func _destroy_pending_layer(in_callback: bool) -> void:
	var host := ProjectileRuntime.new() # 仅本轮签发的弹体层。
	add_child(host)
	var source := Node2D.new() # 模拟碰撞时仍在战场上的原弹。
	ProjectileRuntime.attach(host, source)
	var pending := Node2D.new() # 没有场景树持有它，取消必须主动释放。
	var allowed := func() -> bool:
		if in_callback:
			host.free()
		return true
	check(ProjectileRuntime.replace_deferred(host, source, pending, allowed), "stage pending replacement")
	if not in_callback:
		host.free()
	await get_tree().process_frame
	check(not is_instance_valid(pending), "destroyed layer releases pending replacement")
