## 学校非投射载荷的有界消费队列；战局身份由共享租约提供。
extends Node

const RELEASE_PER_STEP: int = 8
## 多弹组的同帧实例化预算，沿用原生弹药缓冲的64发上限。
const SPAWNS_PER_STEP: int = 64
const Delayed=preload("res://scripts/adventure/abandoned_school/phase_delayed_tasks.gd")
## 执行窗口累计时钟与同一消费预算的延迟后续载荷。
var _clock: float=0.0
var _delayed:=Delayed.new()
var _lease: PhaseBattleLease
var _tasks: Array[PhaseCombatTask] = []
var _head: int = 0
var released_count: int = 0
var discarded_count: int = 0

func configure(lease: PhaseBattleLease) -> void:
	_lease = lease
	_lease.invalidated.connect(_discard_pending)

func pending_count() -> int:
	return _tasks.size() - _head + _delayed.size()

func enqueue(task: PhaseCombatTask) -> bool:
	_lease.synchronize()
	if task == null or not _lease.is_active(_lease.generation):
		return false
	_tasks.append(task)
	return true

## [param task] 已经承诺；[param delay] 只在实际执行窗口计时。
func enqueue_followup(task: PhaseCombatTask,delay: float) -> bool:
	_lease.synchronize()
	if task==null or not _lease.is_active(_lease.generation):
		return false
	_delayed.push(task,_clock+maxf(0.0,delay))
	return true

## 只处理本批开始前的任务；同步击杀生成的下一批不重入当前预算。
func release_step(delta: float=0.0) -> void:
	_lease.synchronize()
	var ticket: int = _lease.generation
	if not _lease.is_active(ticket):
		return
	_clock+=maxf(0.0,delta)
	var count: int=mini(RELEASE_PER_STEP,_tasks.size()-_head+_delayed.size()) # 两类载荷共用预算。
	var initial_end: int=_tasks.size() # 重入新任务下个物理步才消费。
	var spawn_budget: int=SPAWNS_PER_STEP # 不增加原有8项执行数，额外限制每项的生成总量。
	for _index: int in range(count):
		var task: PhaseCombatTask=_delayed.peek_due(_clock)
		var delayed: bool=task!=null # 到期后续攻击保持原有优先顺序。
		if not delayed:
			if _head>=initial_end:
				break
			task=_tasks[_head]
		var cost: int=clampi(task.release_cost,1,SPAWNS_PER_STEP) # 防止错误声明导致永久阻塞。
		if cost>spawn_budget:
			break # 保留队首，下一物理步继续兑现。
		spawn_budget-=cost
		if delayed:
			_delayed.pop_due(_clock)
		else:
			_tasks[_head]=null
			_head+=1
		released_count += 1
		task.execute()
		if ticket != _lease.generation:
			return # 重入的新战局已由租约清除旧队列，不清除新代数据。
		if not _lease.is_active(ticket):
			_lease.synchronize()
			if ticket == _lease.generation:
				_discard_pending()
			return
	if _head == _tasks.size():
		_tasks.clear()
		_head = 0
	elif _head >= 128 and _head * 2 >= _tasks.size():
		_tasks.assign(_tasks.slice(_head))
		_head = 0

func _discard_pending() -> void:
	discarded_count+=_delayed.discard_all()
	_clock=0.0
	for index: int in range(_head, _tasks.size()):
		var task: PhaseCombatTask = _tasks[index]
		if task != null:
			task.discard()
			discarded_count += 1
	_tasks.clear()
	_head = 0

func _exit_tree() -> void:
	_discard_pending()
