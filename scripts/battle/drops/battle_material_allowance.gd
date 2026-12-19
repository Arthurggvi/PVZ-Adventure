## 一个阶段的材料名额。生成预留、成功拾取提交、未收取离树释放。
extends RefCounted

var _limit: int
var _collected: int = 0
var _next_ticket: int = 1
var _reserved: Dictionary[int, bool] = {}

func _init(limit: int) -> void:
	_limit = maxi(0, limit)

## 返回独立预留身份；0 表示没有名额。已生成的物品仍享有其名额。
func reserve() -> int:
	if _collected + _reserved.size() >= _limit:
		return 0
	var ticket: int = _next_ticket
	_next_ticket += 1
	_reserved[ticket] = true
	return ticket

## 只在真实入账成功的信号到达时提交；重复提交或释放均无效。
func commit(ticket: int) -> void:
	if _reserved.erase(ticket):
		_collected += 1

## 未抽中、超时消失、场景卸载或入账失败均释放预留。
func release(ticket: int) -> void:
	_reserved.erase(ticket)

func collected_count() -> int:
	return _collected

func reserved_count() -> int:
	return _reserved.size()
