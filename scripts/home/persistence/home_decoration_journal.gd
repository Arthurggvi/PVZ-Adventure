## 真实成功的装修事务形成有限撤销历史；没有由界面构造的兼容许可。
extends RefCounted

const DEPTH := 12
var _entries: Array[Dictionary] = []

## 仅记录确实保存成功的 [param before]、[param after]；库存及种植不是撤销对象。
func remember(before: Dictionary, after: Dictionary) -> void:
	if not _entries.is_empty() and not can_undo(before):
		clear()
	_entries.append({"before": before.duplicate(true), "after": _layout_key(after)})
	if _entries.size() > DEPTH:
		_entries.pop_front()

## [param current] 的布置仍是该事务的真实结果时方可撤销。
func can_undo(current: Dictionary) -> bool:
	return not current.is_empty() and not _entries.is_empty() and _entries.back().after == _layout_key(current)

## 返回真实前态的独立副本，调用方继续使用当下库存及作物。
func target(current: Dictionary) -> Dictionary:
	return _entries.back().before.duplicate(true) if can_undo(current) else {}

## 只在仓库确认写盘成功后消费。
func consume() -> void:
	if not _entries.is_empty():
		_entries.pop_back()

## 外部布局改变或切档时撤销链失效。
func clear() -> void:
	_entries.clear()

## 装修历史不受灯光、金币、自然成长时间或库存领取影响。
static func _layout_key(snapshot: Dictionary) -> Array:
	return [snapshot.get("furniture", []).duplicate(true), snapshot.get("finishes", {}).duplicate(true)]
