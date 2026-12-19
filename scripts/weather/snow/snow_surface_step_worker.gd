## 单次雪面纯CPU任务。既有WorkerThreadPool负责执行，不持有战场、Node、Image或GPU对象。
extends RefCounted

## 仅线程完成后才向主线程交付，取消不等待尚在运行的工作。
var _task_id: int = -1
var _job: SnowSurfaceStepJob
var _cancelled: bool = false

## [param job] 为主线程创建的独占数值快照，任务期间所有者不得读写。
func begin(job: SnowSurfaceStepJob) -> void:
	assert(_task_id == -1 and _job == null)
	_job = job
	var worker: RefCounted = self # 强引用由工作任务持有，场景离开不会销毁正在计算的数组。
	_task_id = WorkerThreadPool.add_task(func(): worker._compute(), false, "Snow surface step")

## 只推进本任务的数据数组；不碰任何场景节点、资源加载或纹理提交。
func _compute() -> void:
	_job.consume(_job.remaining_cells())
	_reap.call_deferred() # 结束边界交回主线程，取消也必须回收引擎任务编号。

## 主线程只领取已经完成的任务；同一编号只回收一次。
func _join_completed() -> bool:
	if _task_id < 0:
		return true
	if not WorkerThreadPool.is_task_completed(_task_id):
		return false
	var keep_alive: RefCounted = self # wait释放任务闭包时当前对象仍然存活。
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1
	if _cancelled:
		_job = null
	assert(keep_alive == self)
	return true

## 主线程截止点尝试接纳结果，未完成返回null，不等待工作线程。
func take_completed() -> SnowSurfaceStepJob:
	if not _join_completed() or _cancelled:
		return null
	var result: SnowSurfaceStepJob = _job
	_job = null
	return result

## 取消发布资格；已完成直接释放，仍执行的工作由唯一回收路径处理。
func cancel() -> bool:
	_cancelled = true
	return reclaimed()

## 仅用于已取消任务的生命周期检查；不发布旧结果。
func reclaimed() -> bool:
	if not _join_completed():
		return false
	_job = null
	return true

## 工作线程最后一次deferred可能略早于引擎的完成标志，沿用现有John任务的回收约定。
func _reap() -> void:
	if _join_completed():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.create_timer(0.01, true, false, true).timeout.connect(_reap, CONNECT_ONE_SHOT)
