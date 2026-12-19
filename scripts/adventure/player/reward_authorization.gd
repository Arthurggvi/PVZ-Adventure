## 每个装备域独立持有的授权；持久层保留声明，主线程在注入档案身份后验证。
extends RefCounted
class_name RewardAuthorizationCache

## 签发、公开核验和载入使用同一协议。
const Certificate := preload("res://scripts/adventure/player/reward_certificate.gd")
## 每份档案最多安装的独立限量奖励数量。
const MAX_GRANTS: int = 128
## 旧存档已持有的历史实例，仅在历史编号和原归属都匹配后才有使用资格。
var legacy: Dictionary = {}
## 已安装证书的装备 UID 到原始规范 JSON 包。
var certificates: Dictionary = {}
## 当前身份的已核验结果；仅保留该实例、声明和目录版本对应的结论。
var _verified: Dictionary = {}
## 同一档案内被不同有效授予同时占用的证书号；两份声明均暂时停用。
var _collisions: Dictionary = {}
## 兼容旧档后需要将显式资格写入第一次迁移提交。
var needs_migration: bool = false

## 恢复 [param data] 的授权，[param editions] 限制到持有实例；仅 [param migrate] 可认领历史候选。
func restore(data: Dictionary, editions: Dictionary, migrate: bool) -> void:
	if not data.has("reward_authorization"):
		if not migrate:
			return
		for uid: String in editions: # 旧档只有实际持有记录能成为历史候选；新建空档不会补发。
			legacy[uid] = true
		needs_migration = not editions.is_empty()
		return
	var raw: Variant = data.reward_authorization # 损坏新域不能降级到历史迁移。
	if not raw is Dictionary or raw.get("version") != 1:
		return
	var old: Variant = raw.get("legacy", {}) # 不从 UID 白名单创建不存在的实例。
	var signed_items: Variant = raw.get("certificates", {}) # 只恢复有实例的有界声明。
	if not old is Dictionary or not signed_items is Dictionary:
		return
	for uid: String in editions: # 未通过验证的签名实例不能退回普通或历史资格。
		if signed_items.has(uid):
			if certificates.size() < MAX_GRANTS:
				var wire: Variant = signed_items[uid] # 超限或损坏时保留无权限占位。
				certificates[uid] = wire if (wire is String and wire.length() <= Certificate.MAX_BYTES) else ""
		elif old.get(uid) is bool and old[uid]:
			legacy[uid] = true

## 返回独立纯值，后台保存不解析证书或访问资源。
func snapshot() -> Dictionary:
	return {"version": 1, "legacy": legacy.duplicate(), "certificates": certificates.duplicate()}

## 使用 [param state] 已注入的身份与实例映射刷新签名投影，仅在主线程载入或导入时调用。
func refresh(state: PlayerEquipmentState) -> void:
	if not SaveProfileIdentity.is_valid(state.profile_uid):
		_verified.clear()
		_collisions.clear()
		return
	for uid: String in legacy.keys(): # 收紧旧档候选，永久记录仅限已发行的历史归属。
		if not ProfileEquipmentBinding.legacy_matches(StringName(state.owned.get(uid, "")), state.edition_uids.get(uid, 0), state.profile_uid):
			legacy.erase(uid)
	for uid: String in certificates: # 运行态缓存绑定确切字节、目录版本和已验证的声明。
		var wire: String = certificates[uid] # 未安装合法证书时保留该实例但阻断装备收益。
		var cached: Dictionary = _verified.get(uid, {}) # 签名本身可在相同目录版本下复用。
		if cached.get("wire") == wire and cached.get("revision") == Certificate.Trust.REVISION:
			continue
		var claims: Dictionary = Certificate.verified(Certificate.decode(wire)) # 仅此类冷路径做 RSA。
		_verified[uid] = {"wire": wire, "revision": Certificate.Trust.REVISION, "claims": claims}
	reindex(state)

## 重新索引 [param state] 已核验且与现有实例匹配的证书身份；删除或修复冲突后可即时恢复。
func reindex(state: PlayerEquipmentState) -> void:
	_collisions.clear()
	var seen: Dictionary = {} # 只对能作用于当前档案实例的声明判重。
	for uid: String in certificates: # 读取缓存，不调用密码学或资源 API。
		var id: String = certificate_id(state, uid) # 不允许错误归属的拷贝抑制合法实例。
		if not id.is_empty():
			if seen.has(id):
				_collisions[id] = true
			seen[id] = true

## 对 [param state] 内 [param uid] 返回公开资格标签，所有实际效果复用这里的判定。
func status(state: PlayerEquipmentState, uid: String) -> String:
	if not state.owned.has(uid):
		return "invalid_or_missing_claim"
	var id := StringName(state.owned[uid]) # 与持有记录绑定，不接受 UI 请求的定义或编号。
	var edition: int = state.edition_uids.get(uid, 0) # 编号型装备必须走资格投影。
	if edition == 0 and not ProfileEquipmentBinding.requires_certificate(id):
		return "ordinary"
	if certificates.has(uid):
		var claim_id: String = certificate_id(state, uid) # 热路径只读取绑定当前档案实例的投影。
		if not claim_id.is_empty() and not _collisions.has(claim_id):
			return "signed_grant"
	elif legacy.has(uid) and ProfileEquipmentBinding.legacy_matches(id, edition, state.profile_uid):
		return "legacy_grant"
	return "invalid_or_missing_claim"

## 返回与 [param state] 实际持有的 [param uid] 匹配的已验证 ID；不匹配或缓存过期返回空。
func certificate_id(state: PlayerEquipmentState, uid: String) -> String:
	var cached: Dictionary = _verified.get(uid, {}) # 投影绑定确切的包和发行目录版本。
	var claims: Dictionary = cached.get("claims", {}) # 检查归属和发行号，不允许将声明装在其他装备上。
	if (not claims.is_empty() and cached.wire == certificates.get(uid) and cached.revision == Certificate.Trust.REVISION
			and claims.profile_uid == state.profile_uid and claims.reward_definition_id == state.owned.get(uid)
			and claims.edition_uid == state.edition_uids.get(uid)):
		return claims.certificate_id
	return ""

## 清除 [param uid] 实例的所有历史、证书和内存投影。
func erase(uid: String) -> void:
	legacy.erase(uid)
	certificates.erase(uid)
	_verified.erase(uid)

## 从 [param other] 完整复制授权以支持失败回滚，不进行 RSA 或资源加载。
func copy_from(other: RewardAuthorizationCache) -> void:
	legacy = other.legacy.duplicate()
	certificates = other.certificates.duplicate()
	_verified = other._verified.duplicate(true)
	_collisions = other._collisions.duplicate()
	needs_migration = other.needs_migration
