## 真实原生票据的所有权测试；不依赖调用方显式 cancel 或额外资源请求触发回收。
extends Node

const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
const Pool = preload("res://scripts/ui/transitions/resource_load_native_pool.gd")
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3b-owner-drop"))
	Global.save_service.stop_autosave()
	await _drop("res://assets/image/background/background6boss.jpg", false)
	await _drop("res://assets/image/background/background5.jpg", true)
	await _drop("res://assets/image/background/background4.jpg", false, true)
	print("R3B_OWNER_DROP_PASS")
	get_tree().quit(0)

## [param quarantined] 模拟已失去交付资格、但实际引擎线程仍有领取责任的票据。
func _drop(path: String, quarantined: bool, forced: bool = false) -> void:
	var first := Batch.new() # 首个业务观察者。
	var second := Batch.new(forced) # 第二个业务观察者。
	assert(first.start(PackedStringArray([path])) == OK)
	var request = first._thread._pending.get(path)
	assert(request != null)
	request.polled_frame = Engine.get_process_frames()
	assert(second.start(PackedStringArray([path])) == OK)
	if forced:
		second.poll()
		assert(second._frame._waiting_request == request)
	else:
		assert(request == second._thread._pending.get(path))
	assert(request.observers == 2)
	first = null
	assert(request.observers == 1 and Checkpoint._active.has(request.checkpoint_id))
	if quarantined:
		# 固定边界状态；真实原生请求由 Pool 自行完成，不伪造引擎终态。
		request.quarantined = true
	second = null
	print("OWNER_DROP observers=", request.observers, " active=", Pool.in_flight(), " checkpoint=", Checkpoint._active.size())
	assert(request.observers == 0)
	var deadline := Time.get_ticks_msec() + 10000 # 必须独立回收，无新请求或批次轮询。
	while Pool.in_flight() > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(Pool.in_flight() == 0 and request.status == ResourceLoader.THREAD_LOAD_LOADED)
	assert(not Pool._reap_scheduled and Checkpoint._active.is_empty())
	print("R3B_DROP_CASE_PASS quarantined=",quarantined, " forced=",forced)
