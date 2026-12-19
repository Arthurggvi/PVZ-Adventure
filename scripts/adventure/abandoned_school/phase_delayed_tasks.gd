## 胶片执行时钟上的有界延迟工作，复用原战斗队列预算。
extends RefCounted

## 同时刻按提交先后消费。
class Entry:
	var due: float
	var serial: int
	var task: PhaseCombatTask

var _heap: Array[Entry]=[]
var _serial: int=0

func size() -> int:
	return _heap.size()

func _less(a: Entry,b: Entry) -> bool:
	return a.due<b.due or (a.due==b.due and a.serial<b.serial)

## [param task] 的到期时间 [param due] 为累计执行游戏秒。
func push(task: PhaseCombatTask,due: float) -> void:
	var item:=Entry.new()
	item.task=task
	item.due=due
	item.serial=_serial
	_serial+=1
	var index: int=_heap.size()
	_heap.append(item)
	while index>0:
		@warning_ignore("integer_division")
		var parent: int=(index-1)/2
		if not _less(item,_heap[parent]):
			break
		_heap[index]=_heap[parent]
		index=parent
	_heap[index]=item

## 预算核验仅查看已经到期的队首，未获额度时不消费。
func peek_due(now: float) -> PhaseCombatTask:
	return null if _heap.is_empty() or _heap[0].due>now+0.000001 else _heap[0].task

## 尚未到期返回空；不移动不相关的队列成员。
func pop_due(now: float) -> PhaseCombatTask:
	if _heap.is_empty() or _heap[0].due>now+0.000001:
		return null
	var task: PhaseCombatTask=_heap[0].task
	var tail: Entry=_heap.pop_back()
	if _heap.is_empty():
		return task
	var index: int=0
	while index*2+1<_heap.size():
		var child: int=index*2+1
		if child+1<_heap.size() and _less(_heap[child+1],_heap[child]):
			child+=1
		if not _less(_heap[child],tail):
			break
		_heap[index]=_heap[child]
		index=child
	_heap[index]=tail
	return task

func discard_all() -> int:
	var count: int=_heap.size()
	for item: Entry in _heap:
		item.task.discard()
	_heap.clear()
	return count
