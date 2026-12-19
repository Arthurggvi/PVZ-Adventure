## 角色操作的档案事务边界；服务只改内存，本层负责身份核验、持久化与失败回滚。
extends RefCounted
class_name PlayerTransaction

## 可由 UI 和获取来源调用的有限命令。
enum Action { EQUIP, UNEQUIP, GRANT, DISCARD_EXPIRED, GRANT_NUMBERED }
## 阻止保存回调间接重入装备事务。
static var _committing: bool = false

## 对 [param expected] 执行 [param action]；[param value] 为装备 UID 或授予定义 ID。
## [param edition_uid] 保留旧调用参数；编号授予必须使用证书导入入口。
## 仅操作当前已加载档案；返回错误文字，成功返回空字符串。发奖入口与 UI 共用保存边界。
static func commit(expected: AdventureState, action: Action, value: String, edition_uid: int = 0) -> String:
	if _committing:
		return "正在保存角色，请稍候。"
	if expected == null or Global.global_game_state.adventure_state != expected \
			or not Global.save_service.is_current_profile_loaded():
		return "玩家档案已变化，请重新打开角色。"
	if AdventureCombatAccess.owns_combat(Global.game_para):
		return "请返回地图后调整角色装备。"
	if action == Action.GRANT_NUMBERED:
		return "编号 #%d 需导入有效的开发者签发凭证。" % edition_uid
	_committing = true
	var before: PlayerEquipmentState = expected.equipment.copy_runtime_state() # 包括证书、使用资格和 UID 游标。
	var service := PlayerEquipmentService.new(expected.equipment) # 每次绑定权威状态，不持有跨档服务。
	var success: bool = false # 非法动作不能触发保存。
	match action:
		Action.EQUIP:
			success = service.equip(value)
		Action.UNEQUIP:
			success = service.unequip(value)
		Action.GRANT:
			success = not service.grant(StringName(value)).is_empty()
		Action.DISCARD_EXPIRED:
			success = service.discard_expired(value)
	var issue: String = "" if success else "装备不存在或当前操作无效。" # 界面只呈现业务结果。
	if success and not Global.save_service.save_now():
		expected.equipment.copy_from(before)
		issue = "保存失败，装备变更已撤销，请重试。"
	_committing = false
	if issue.is_empty():
		Global.player_changed.emit()
	return issue

## 将 [param certificate] 导入仍在地图上使用的 [param expected] 档案，返回服务的状态码。
static func import_reward_certificate(expected: AdventureState, certificate: Dictionary) -> String:
	if (_committing or expected == null or Global.global_game_state.adventure_state != expected
			or not Global.save_service.is_current_profile_loaded() or AdventureCombatAccess.owns_combat(Global.game_para)):
		return "failed"
	_committing = true
	var service := PlayerEquipmentService.new(expected.equipment) # 同步事务持有权威装备状态。
	var result: String = service.import_reward_certificate(certificate, Global.save_service.save_now) # 已安装的同包不写盘。
	_committing = false
	if result == "granted":
		Global.player_changed.emit()
	return result
