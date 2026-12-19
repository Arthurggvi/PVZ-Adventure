## 固定模拟步上的攻击释放时钟。动画只负责表现，不再拥有发射权限。
extends Node

class ReleaseMark:
	var at: float
	var action: Callable
	func _init(seconds: float, callback: Callable) -> void:
		at = seconds
		action = callback

class Cycle:
	var origin: float
	var next_mark: int = 0
	var marks: Array[ReleaseMark]
	func _init(start: float, program: Array[ReleaseMark]) -> void:
		origin = start
		marks = program # 每轮持有不可变快照，后续改装不覆盖已接受的攻击。

var _native_marks: Array[ReleaseMark] = []
var _program: Array[ReleaseMark] = []
var _cycles: Array[Cycle] = []
var _duration: float
var _rate: Callable
var _progress: float = 0.0
var _next_due: float = INF
var _generation: int = 0
## 已承诺的随机追加发射按独立游戏秒排序，共用本模拟时钟和暂停资格。
var _followups: Array[ReleaseMark] = []
## 追加发射的逻辑时钟；不随攻速改变原有固定间隔，零速期间不推进。
var _followup_progress: float = 0.0

func configure(times: PackedFloat32Array, duration: float, action: Callable, rate: Callable) -> void:
	assert(not times.is_empty() and duration > 0.0 and action.is_valid() and rate.is_valid())
	var previous: float = -1.0
	for at: float in times:
		assert(at >= previous and at > 0.0 and at <= duration)
		_native_marks.append(ReleaseMark.new(at, action))
		previous = at
	_program = _native_marks
	_duration = duration
	_rate = rate

func _ready() -> void:
	set_physics_process(not _cycles.is_empty() or not _followups.is_empty())

## 正常与转职都以同一份刻点表执行；额外弹药均匀分布于原生首末弹之间。
func configure_extra(count: int, action: Callable) -> bool:
	if count < 0 or count > 4 or _native_marks.size() < 2 or (count > 0 and not action.is_valid()):
		return false
	var next: Array[ReleaseMark] = _native_marks.duplicate()
	for index: int in count:
		var at: float = lerpf(_native_marks[0].at, _native_marks[-1].at, float(index + 1) / float(count + 1))
		next.append(ReleaseMark.new(at, action))
	next.sort_custom(func(a: ReleaseMark, b: ReleaseMark) -> bool: return a.at < b.at)
	_program = next
	return true

## 冷却到期即受理。即使表现层仍在播放上一轮，也不会覆盖新的逻辑轮次。
func arm() -> void:
	_cycles.append(Cycle.new(_progress, _program))
	_next_due = minf(_next_due, _progress + _program[0].at)
	set_physics_process(true)

func busy() -> bool:
	return not _cycles.is_empty() # 原生动作忙碌状态不被额外追射延长。

## [param seconds] 为固定游戏秒，[param action] 为来源仍有效时的下一次释放。
## 随机追加不新建计时器，也不占用或改写原生攻击刻点。
func schedule_followup(seconds: float, action: Callable) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or not action.is_valid() or not is_inside_tree():
		return false
	var mark := ReleaseMark.new(_followup_progress + seconds, action) # 按同一时钟上的到期点排序。
	_followups.append(mark)
	_followups.sort_custom(func(a: ReleaseMark, b: ReleaseMark) -> bool: return a.at < b.at)
	set_physics_process(true)
	return true

## 丢失攻击资格时只撤销尚未离手的追加弹，不重置已受理的原生释放。
func cancel_followups() -> void:
	_followups.clear()
	_followup_progress = 0.0
	if _cycles.is_empty():
		set_physics_process(false)

func cancel() -> void:
	_generation += 1
	_cycles.clear()
	cancel_followups()
	_progress = 0.0
	_next_due = INF
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	advance(delta)

## 常规物理步只推进一个时钟；到达下一刻点才遍历事件。
func advance(delta: float) -> void:
	if _cycles.is_empty() and _followups.is_empty():
		return
	var step: float = delta * float(_rate.call())
	if not is_finite(step) or step <= 0.0:
		return
	var generation: int = _generation # 回调同步取消或销毁时不得继续处理旧周期。
	# 先消费本步到期的追加发射；原生刻点新排入的追射不会提前消费本步时间。
	if not _followups.is_empty():
		_followup_progress += delta
		while not _followups.is_empty() and _followups[0].at <= _followup_progress + 0.000001:
			var mark: ReleaseMark = _followups.pop_front() # 先消费再调用，避免重入重复释放。
			if mark.action.is_valid():
				mark.action.call()
			if generation != _generation or is_queued_for_deletion():
				return
	if _followups.is_empty():
		_followup_progress = 0.0
	if _cycles.is_empty():
		set_physics_process(not _followups.is_empty())
		return
	_progress += step
	if _progress + 0.000001 < _next_due:
		return
	while true:
		var selected: Cycle
		var earliest: float = INF
		for cycle: Cycle in _cycles:
			if cycle.next_mark >= cycle.marks.size():
				continue
			var due: float = cycle.origin + cycle.marks[cycle.next_mark].at
			if due <= _progress + 0.000001 and due < earliest:
				selected = cycle
				earliest = due
		if selected == null:
			break
		var action: Callable = selected.marks[selected.next_mark].action
		selected.next_mark += 1 # 回调前提交，避免重入造成重复释放。
		if action.is_valid():
			action.call()
		if generation != _generation or is_queued_for_deletion():
			return
	_next_due = INF
	for index: int in range(_cycles.size() - 1, -1, -1):
		var cycle: Cycle = _cycles[index]
		var finish: float = cycle.origin + _duration
		if _progress + 0.000001 >= finish and cycle.next_mark == cycle.marks.size():
			_cycles.remove_at(index)
			continue
		var due: float = cycle.origin + cycle.marks[cycle.next_mark].at if cycle.next_mark < cycle.marks.size() else finish
		_next_due = minf(_next_due, due)
	if _cycles.is_empty():
		_progress = 0.0
		set_physics_process(not _followups.is_empty())
