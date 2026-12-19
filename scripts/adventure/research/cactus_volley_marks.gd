## 同轮仙人掌弹幕共享的目标状态资格；伤害仍由每颗尖刺独立结算。
extends RefCounted

## 只记录实际承伤者的实例号，不持有角色或战场引用。
var _marked: Dictionary[int, bool] = {}

## [param target] 已完成本次伤害；允许致死命中兑现第五层或亡语，但同轮不重复叠状态。
func claim(target: Zombie000Base) -> bool:
	if not is_instance_valid(target):
		return false
	var identity: int = target.get_instance_id() # 保护者转伤后用最终承伤者去重。
	if _marked.has(identity):
		return false
	_marked[identity] = true
	return true
