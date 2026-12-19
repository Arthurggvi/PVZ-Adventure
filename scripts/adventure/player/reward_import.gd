## 正式客户端与开发者离线导入复用一次签发校验、一次装备事务。
extends RefCounted

## 独立验签无需读取玩家私钥或当前时间。
const Certificate := preload("res://scripts/adventure/player/reward_certificate.gd")
## 限定数量由存档与导入共同遵守。
const Authorization := preload("res://scripts/adventure/player/reward_authorization.gd")

## 在 [param state] 安装 [param raw]；[param grant] 只分配基础实例，[param persist] 保存完整档案。
## 同证书幂等，已拥有的历史实例可补签；保存失败则原地恢复。
static func install(state: PlayerEquipmentState, raw: Dictionary, persist: Callable, grant: Callable) -> String:
	if not persist.is_valid() or not grant.is_valid():
		return "failed"
	var claims: Dictionary = Certificate.verified(raw) # 先验签，再相信档案身份、发行号或证书编号。
	if claims.is_empty() or claims.profile_uid != state.profile_uid:
		return "invalid"
	var wire: String = JSON.stringify(Certificate.envelope(raw)) # 幂等判定覆盖签名和规范声明。
	var target: String = "" # 同一发行号可给历史实例补签，避免重复占用编号。
	for uid: String in state.edition_uids: # 扫描本档已持有的编号与证书。
		var same_item: bool = state.owned[uid] == claims.reward_definition_id and state.edition_uids[uid] == claims.edition_uid
		if state.authorization.certificate_id(state, uid) == claims.certificate_id and not same_item:
			return "conflict"
		if state.authorization.status(state, uid) == "signed_grant":
			if state.authorization.certificate_id(state, uid) == claims.certificate_id:
				return "already_imported" if same_item and state.authorization.certificates[uid] == wire else "conflict"
			if same_item:
				return "conflict"
		if same_item:
			target = uid
	if not state.authorization.certificates.has(target) and state.authorization.certificates.size() >= Authorization.MAX_GRANTS:
		return "failed"
	var before: PlayerEquipmentState = state.copy_runtime_state() # 回滚包括资格缓存与发行编号。
	if target.is_empty():
		var item: EquipmentDefinition = EquipmentCatalog.definition(claims.reward_definition_id) # 定义和发行号已通过验签入口核验。
		target = grant.call(item)
		if target.is_empty():
			return "failed"
		state.edition_uids[target] = int(claims.edition_uid)
	state.authorization.legacy.erase(target)
	state.authorization.certificates[target] = wire
	state.refresh_reward_authorization()
	if state.authorization.status(state, target) == "signed_grant" and persist.call() == true:
		return "granted"
	state.copy_from(before)
	return "failed"
