## 共享预算的纯时序边界与真实调度器队列合同。
extends Node

const Budget = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3c-budget-test"))
	Global.save_service.stop_autosave()
	_ledger()
	await _queue()
	print("R3C_FRAME_WORK_PASS")
	get_tree().quit(0)

## 注入明确帧号和已执行耗时，不用机器性能决定分配断言。
func _ledger() -> void:
	var work := Budget.new()
	assert(work.atomic_allowance(5500, 1) == 5500)
	work.charge(6000, false, 1)
	assert(work.atomic_allowance(8500, 1) == 2500)
	assert(work.preparation_allowance(&"a", 2000, 1) == 2000)
	work.charge(1600, true, 1)
	assert(work.preparation_allowance(&"a", 2000, 1) == 0)
	assert(work.preparation_allowance(&"b", 2000, 1) == 0)
	assert(work.report(1).total_usec == 7600)
	work.charge(2200, false, 2)
	assert(work.atomic_allowance(8500, 2) == 6300)
	for frame: int in range(2,4):
		work.charge(9000, false, frame)
		assert(work.preparation_allowance(&"b", 2000, frame) == 0)
		assert(work.atomic_allowance(5500, frame) == 0)
	work.charge(9000, false, 4)
	assert(work.preparation_allowance(&"b", 2000, 4) == Budget.MIN_PROGRESS_USEC)
	work.charge(900, true, 4) # 原子单项如实计入超额。
	assert(work.report(4).total_usec == 9900 and work.report(4).forced_slices == 1)
	assert(work.report(5).total_usec == 0 and work.report(5).forced_slices == 0)
	assert(work.preparation_allowance(&"a", 0, 5) == 0)
	work.charge(9000, false, 10)
	assert(work.preparation_allowance(&"b", 2000, 10) == 0) # 不沿用离场前旧等待。
	assert(Budget.new().report(10).total_usec == 0) # 新战场不继承旧账本。
	print("R3C_LEDGER_PASS")

## 真实 FIFO 队列，回调中追加工作不得挤入当次快照。
func _queue() -> void:
	var scheduler := ZombieUpdateScheduler.new()
	add_child(scheduler)
	var completed: Array[int] = []
	var later: Callable = func(): completed.append(4)
	scheduler.enqueue_battle_spawn(func():
		completed.append(1)
		scheduler.enqueue_battle_spawn(later))
	scheduler.enqueue_battle_spawn(func(): completed.append(2))
	scheduler.enqueue_battle_spawn(func(): completed.append(3))
	# 该帧已经用尽软预算；第一个已承诺事务仍必须执行。
	var frame: int = Engine.get_process_frames()
	scheduler.frame_work.charge(20000, false, frame)
	scheduler._advance_queued_work()
	assert(completed == [1])
	assert(scheduler.has_pending_appearance_producers())
	await get_tree().process_frame
	# 让实际处理帧执行其余任务，顺序不得改变。
	var deadline: int = Time.get_ticks_msec() + 3000
	while scheduler.has_pending_appearance_producers() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(completed == [1,2,3,4] and not scheduler.has_pending_appearance_producers())
	scheduler.queue_free()
	await get_tree().process_frame
	assert(not is_instance_valid(scheduler))
	print("R3C_QUEUE_PASS")
