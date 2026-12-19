## 全场唯一词条延迟队列；由既有物理步推进，不拥有 Timer 或 Autoload。
extends RefCounted
class_name RiftAffixTimeline

## 当前战斗秒数。
var elapsed: float = 0.0
## 按到期时间排序的冻结事件，已消费前缀不再参与比较。
var _events: Array[Dictionary] = []
## 已消费前缀的游标；及时释放事件引用，低频压实数组。
var _head: int = 0
## 已消费槽共享空字典，避免为每次出队重复分配空容器。
var _vacant: Dictionary = {}

## [param event] 已冻结事件，[param seconds] 延迟战斗秒。
func schedule(event: Dictionary, seconds: float) -> void:
	var entry: Dictionary = {"due": elapsed + maxf(0.0, seconds), "event": event} # 同一队列保持提交顺序。
	var high: int = _events.size() # 单调追加是常见路径，无需搜索。
	if high == _head or float(_events[high - 1].due) <= float(entry.due):
		_events.append(entry)
		return
	var low: int = _head # 上界二分：相同到期时间保持原提交顺序。
	while low < high:
		var middle: int = (low + high) >> 1 # 当前候选插入区间的中点。
		if float(_events[middle].due) <= float(entry.due):
			low = middle + 1
		else:
			high = middle
	_events.insert(low, entry)

## [param delta] 原战斗物理秒；返回当前已到期事件，不递归执行新插入事件。
func advance(delta: float) -> Array[Dictionary]:
	elapsed += maxf(0.0, delta)
	var ready: Array[Dictionary] = [] # 到期后仍走原派生队列。
	while _head < _events.size() and float(_events[_head].due) <= elapsed:
		ready.append(_events[_head].event)
		_events[_head] = _vacant # 即时断开派生快照的引用，不延长持有周期。
		_head += 1
	if _head == _events.size():
		clear()
	elif _head >= 128 and _head * 2 >= _events.size():
		_events = _events.slice(_head) # 按倍比摊销搬移；未来队列短小后回收空槽。
		_head = 0
	return ready

## 战斗结束不保留未兑现的延时攻击。
func clear() -> void:
	_events.clear()
	_head = 0
