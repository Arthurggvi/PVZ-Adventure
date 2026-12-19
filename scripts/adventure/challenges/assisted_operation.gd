## 已支持修改器的显式来源边界；只记录已接受动作，不判作弊或撤销玩家成长。
extends RefCounted
class_name AssistedOperation

## 把 [param reason] 与调用方已经修改的资产一起提交；失败恢复来源，资产由调用方原事务回滚。
static func save(reason: String) -> bool:
	return run_bool(reason, Global.save_service.save_now)

## 在 [param action] 的布尔保存事务内加入 [param reason]；失败不留下已提交辅助事实。
static func run_bool(reason: String, action: Callable) -> bool:
	var state: AdventureState = _current() # 资格来自当前玩家唯一存档服务。
	if state == null or not action.is_valid():
		return false
	var before: Array[String] = state.integrity.assistance_reasons.duplicate() # 只回滚本模块拥有的来源字段。
	state.integrity.mark_assisted(reason)
	if action.call() == true:
		return true
	state.integrity.assistance_reasons.assign(before)
	return false

## [param action] 沿用“空字符串成功”的装备、任务或旅程事务；[param reason] 与实际资产同次保存。
static func run_issue(reason: String, action: Callable) -> String:
	var state: AdventureState = _current() # 非当前或尚未加载档案不得写来源。
	if state == null or not action.is_valid():
		return "玩家存档尚未加载。"
	var before: Array[String] = state.integrity.assistance_reasons.duplicate() # 不改其他完整性材料。
	state.integrity.mark_assisted(reason)
	var issue: String = str(action.call()) # 调用者只传入返回 String 的既有正式事务。
	if not issue.is_empty():
		state.integrity.assistance_reasons.assign(before)
	return issue

## 返回可写的唯一当前档案；辅助模块不创建玩家或绕过写权限。
static func _current() -> AdventureState:
	if Global.save_service == null or not Global.save_service.is_current_profile_loaded():
		return null
	return Global.global_game_state.adventure_state
