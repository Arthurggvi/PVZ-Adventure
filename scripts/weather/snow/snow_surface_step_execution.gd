## 维持原雪面分帧合同；投机计算不拥有天气、逻辑时间或GPU发布权。
extends RefCounted

const Worker = preload("res://scripts/weather/snow/snow_surface_step_worker.gd")
var _worker: Worker
## 主动换档可能撤销尚未完成的计算；旧任务回收前不再启动新的后台任务。
var _retiring: Worker
var _remaining: int = 0
## 本场首次错过提交期限后保持原增量路径，避免持续双重计算。
var deadline_missed: bool = false

## [param job] 为原增量任务；只有跨帧的任务允许独立后台准备。
func begin(job: SnowSurfaceStepJob, background: bool) -> void:
	assert(_worker == null)
	if _retiring != null and _retiring.reclaimed():
		_retiring = null
	if not background or deadline_missed or _retiring != null:
		return
	_remaining = job.remaining_cells()
	_worker = Worker.new()
	_worker.begin(job.fork())

## 查询原逻辑预算尚未消费的格数，而非后台完成进度。
func remaining(job: SnowSurfaceStepJob) -> int:
	return _remaining if _worker != null else job.remaining_cells()

## [param cells] 为原每帧像素额度；[param forced] 表示换档等主动提前收尾，不是正常期限失约。
## 返回完整结果或null，原发布时刻、计算公式及热源顺序不变。
func consume(job: SnowSurfaceStepJob, cells: int, forced: bool) -> SnowSurfaceStepJob:
	if _worker == null:
		return job if job.consume(cells) else null
	_remaining = maxi(0, _remaining - maxi(1, cells))
	if _remaining > 0:
		return null
	var completed: SnowSurfaceStepJob = _worker.take_completed()
	if completed == null:
		if not _worker.cancel():
			_retiring = _worker # 独立回收仍在运行的旧快照，禁止同一雪面并行提交第二份任务。
		if not forced:
			deadline_missed = true
		# 截止必须交付精确结果；独占原任务从冻结快照同步完成，不读后台数据。
		job.consume(job.remaining_cells())
		completed = job
	_worker = null
	return completed

## 主线程取消，已执行任务通过自己的回收路径结束，不访问场景。
func cancel() -> void:
	if _worker != null:
		_worker.cancel()
		_worker = null
	if _retiring != null:
		_retiring.cancel()
		_retiring = null
	_remaining = 0
