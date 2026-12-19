## 装备持有与槽位引用；与普通道具数量库存独立，仍属于同一 AdventureState。
extends RefCounted
class_name PlayerEquipmentState

## 档案私有授权，包括持久证书和仅主线程生成的验证投影。
var authorization := preload("res://scripts/adventure/player/reward_authorization.gd").new()

## 当前档案的稳定 UID，由读档方注入；装备序列化不单独保存该身份。
var profile_uid: String = ""
## 装备 UID 到定义 ID；同款也拥有独立身份。
var owned: Dictionary[String, String] = {}
## 限时实例的 UID 到绝对 Unix 到期秒；缺项表示永久，包括旧档中的永久版。
var expires_at: Dictionary[String, int] = {}
## 编号型装备的档案内 UID 到发行编号；普通装备没有条目。
var edition_uids: Dictionary[String, int] = {}
## 槽位稳定键到已持有装备 UID；空槽不保存。
var equipped: Dictionary[String, String] = {}
## 下一 UID 编号，删除装备不回退。
var next_id: int = 1

## 返回独立序列化数据，不暴露运行态容器。
func to_dict() -> Dictionary:
	var data: Dictionary = {"owned": owned.duplicate(), "equipped": equipped.duplicate(),
		"next_id": next_id, "expires_at": expires_at.duplicate()} # 保留普通装备的存档格式。
	if not edition_uids.is_empty():
		data["edition_uids"] = edition_uids.duplicate()
	data["reward_authorization"] = authorization.snapshot()
	return data

## [param uid] 的期限是否已到达 [param now]（Unix 秒）；永久实例永不过期。
func is_expired(uid: String, now: int) -> bool:
	var deadline: int = expires_at.get(uid, 0) # 缺少时间戳的实例视为永久。
	return deadline > 0 and now > 0 and now >= deadline

## 判定 [param uid] 在 [param now] 时能否使用；限时要有有效时钟，编号装备还须具备授予资格。
func is_usable(uid: String, now: int) -> bool:
	if not can_use_reward(uid):
		return false
	if expires_at.has(uid):
		return now > 0 and not is_expired(uid, now)
	return not needs_legacy_lifetime(uid)

## 保留旧收集器的永久语义，仅旧版经验/掉落双倍卡需要补发期限。
func needs_legacy_lifetime(uid: String) -> bool:
	if not owned.has(uid) or expires_at.has(uid):
		return false
	# 历史上仅这两款双倍卡需要补期限；不为普通永久装备反复加载贴图定义。
	return owned[uid] in ["double_experience", "double_loot"]

## 从 [param data] 恢复装备；[param allow_legacy_migration] 只由源冒险版本 1 开启。
static func from_dict(data: Variant, allow_legacy_migration: bool = false) -> PlayerEquipmentState:
	if not data is Dictionary or not data.get("owned") is Dictionary \
			or not data.get("equipped") is Dictionary or not PlantCardInstance.is_positive_integer(data.get("next_id")):
		return null
	var editions: Variant = data.get("edition_uids", {}) # 旧档没有编号字段，按空字典恢复。
	if not editions is Dictionary:
		return null
	var result := PlayerEquipmentState.new() # 恢复期间不修改调用方的存档对象。
	result.next_id = int(data.next_id)
	var seen_editions: Dictionary = {} # 每款装备已恢复的发行编号集合。
	for uid: Variant in data.owned: # UID 数值必须小于下一可分配编号。
		if not uid is String or not uid.begins_with("EQ"):
			return null
		var number: int = uid.substr(2).to_int() # 后续格式回比拒绝非规范字符串。
		if number < 1 or number >= result.next_id or uid != "EQ%06d" % number or not data.owned[uid] is String:
			return null
		var definition_id: String = data.owned[uid] # 内容 ID 决定是否要求发行编号。
		var item: EquipmentDefinition = EquipmentCatalog.definition(definition_id) # 拒绝已不存在或无效的定义。
		if item == null:
			return null
		result.owned[uid] = definition_id
		if item.edition_inscriptions.is_empty():
			continue
		var edition_uid: Variant = editions.get(uid) # 编号型装备必须对应合法发行编号。
		if not PlantCardInstance.is_positive_integer(edition_uid):
			return null
		var serial: int = int(edition_uid) # 统一 JSON 读回的整数表示。
		var seen: Dictionary = seen_editions.get(definition_id, {}) # 同款发行编号不能重复持有。
		if seen.has(serial):
			return null
		seen[serial] = true
		seen_editions[definition_id] = seen
		result.edition_uids[uid] = serial
	if result.edition_uids.size() != editions.size():
		return null # 多余记录引用了不存在的装备或普通装备。
	var deadlines: Variant = data.get("expires_at", {}) # 旧档没有期限字段。
	if not deadlines is Dictionary:
		return null
	for uid: Variant in deadlines: # 到期时间必须引用仍然持有、支持期限的装备。
		if not uid is String or not result.owned.has(uid) or not PlantCardInstance.is_positive_integer(deadlines[uid]):
			return null
		var item: EquipmentDefinition = EquipmentCatalog.definition(result.owned[uid]) # 持有记录已经通过内容校验。
		if not item.supports_lifetime():
			return null
		result.expires_at[uid] = int(deadlines[uid])
	for key: Variant in data.equipped: # 槽位只能引用合法、已拥有且适配的装备。
		var uid: Variant = data.equipped[key] # 保存值必须是字符串，不隐式转换。
		if not key is String or not uid is String or not result.owned.has(uid):
			return null
		var item: EquipmentDefinition = EquipmentCatalog.definition(result.owned[uid]) # 已验证的装备定义。
		if EquipmentCatalog.slot_key(item.slot) != key:
			return null
		result.equipped[key] = uid
	result.authorization.restore(data, result.edition_uids, allow_legacy_migration)
	return result

## 为读档方刚注入的 profile_uid 计算资格；切档或导入后在主线程调用。
func refresh_reward_authorization() -> void:
	authorization.refresh(self)

## 返回 [param uid] 是否具备当前档案的实际使用资格。
func can_use_reward(uid: String) -> bool:
	return authorization.status(self, uid) != "invalid_or_missing_claim"

## 返回全部装备字段的独立副本，用于同一事务失败回滚。
func copy_runtime_state() -> PlayerEquipmentState:
	var result := PlayerEquipmentState.new() # 不重新从资源或磁盘构造回滚副本。
	result.copy_from(self)
	return result

## 从 [param source] 原地恢复装备、游标、身份、证书和已验证投影。
func copy_from(source: PlayerEquipmentState) -> void:
	profile_uid = source.profile_uid
	next_id = source.next_id
	owned.assign(source.owned)
	equipped.assign(source.equipped)
	expires_at.assign(source.expires_at)
	edition_uids.assign(source.edition_uids)
	authorization.copy_from(source.authorization)
