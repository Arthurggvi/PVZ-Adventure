## 只操作传入的档案和装备，兑换时由调用方提供同步保存入口，不读取全局玩家或创建窗口。
extends RefCounted
class_name PlayerEquipmentService

## 狸狸子沿用原数字秘钥，重复输入仍可触发菜单彩蛋。
const LILIZI_CODE := "20261201"
## 沿用咖啡厅服务生的秘钥和返回标识，奖励扩展为都市人生全套时装及对应角色晶石。
const BUBBLE_CAFE_CODE := "LILIZIWANSUI"
## 主菜单连续输入和手机完整提交使用相同的候选码。
const REDEEM_CODES := [LILIZI_CODE, BUBBLE_CAFE_CODE]
## 手机设置与长按弹窗允许的输入长度，给粘贴时的首尾空格留出余量。
const REDEEM_MAX_LENGTH := 24
## 旧档已领过泡泡的凭据。即使晶石已经用完，补领时也只发其余四种晶石。
const BUBBLE_CAFE_CLAIM := "redeem/bubble_cafe_waiter"
## 整套奖励每档一次。领取后消耗晶石或移除时装都不重置。
const CITY_LIFE_CLAIM := "redeem/city_life"
## 每名角色独立获得的专属晶石数量，固定奖励不受掉落加成影响。
const CITY_LIFE_CRYSTALS := 30

## 本服务绑定的唯一装备域。
var _state: PlayerEquipmentState

## 注入 [param state]，调用方负责档案身份和保存边界。
func _init(state: PlayerEquipmentState) -> void:
	assert(state != null)
	_state = state

## 授予普通装备 [param definition_id]，返回新 UID；未开放、未知、编号型装备或 UID 耗尽时返回空字符串。
func grant(definition_id: StringName) -> String:
	if definition_id in EquipmentCatalog.UNLISTED: # 兑换专属时装均拒绝普通发放。
		return ""
	var item: EquipmentDefinition = EquipmentCatalog.definition(definition_id) # 按获得时的定义固定期限。
	if item == null or ProfileEquipmentBinding.requires_certificate(definition_id) or not item.edition_inscriptions.is_empty():
		return ""
	return _grant_instance(item)

## 在 [param state] 内兑换 [param code]，忽略首尾空白和字母大小写。只有 [param persist] 同步保存成功才算领取。
## 狸狸子沿用原结果。都市人生首次领取、旧档补领和已领全套分别返回 cafe_granted、cafe_supplemented、cafe_claimed。
## 无效输入返回 invalid，发放或保存失败返回 failed，并恢复兑换前的道具、装备序号及领取标记。
static func redeem_code(code: String, state: AdventureState, persist: Callable) -> String:
	var key := code.strip_edges().to_upper() # 两个输入入口统一核对完整秘钥。
	if state == null or state.equipment == null or not persist.is_valid():
		return "invalid"
	var equipment := PlayerEquipmentService.new(state.equipment) # 时装和道具必须落在同一存档。
	if key == LILIZI_CODE:
		return equipment.redeem_lilizi(key, persist)
	if key != BUBBLE_CAFE_CODE:
		return "invalid"
	if state.claimed_rewards.get(CITY_LIFE_CLAIM, false):
		return "cafe_claimed"
	var had_cafe: bool = state.claimed_rewards.get(BUBBLE_CAFE_CLAIM, false) # 是否已领过旧版泡泡奖励。
	var previous_id := state.equipment.next_id # 发放中途失败时不消耗装备序号。
	var previous_items := state.items.duplicate() # 任一晶石溢出时恢复此前已入账的所有数量。
	var issued: Array[String] = [] # 仅回收本次新发的时装，已有实例和穿戴状态保持不变。
	var inventory := AdventureInventoryService.new(state) # 遵循原库存的物品合法性和数量上限。
	if equipment._grant_city_life(inventory, had_cafe, issued):
		var previous_claims := state.claimed_rewards.duplicate() # 同时保留旧档显式未领取和从未记录两种状态。
		state.claimed_rewards[BUBBLE_CAFE_CLAIM] = true
		state.claimed_rewards[CITY_LIFE_CLAIM] = true
		if persist.call() == true:
			return "cafe_supplemented" if had_cafe else "cafe_granted"
		state.claimed_rewards.assign(previous_claims)
	state.items.assign(previous_items)
	for uid: String in issued: # 首次领取或补领都按同一批次撤回。
		equipment.remove(uid)
	state.equipment.next_id = previous_id
	return "failed"

## 补齐图册中的时装并将新实例写入 [param issued]。按角色归属向 [param inventory] 发放晶石。
## [param had_cafe] 只排除旧码已发的泡泡晶石。任一发放失败返回 false，由调用方整体回滚。
func _grant_city_life(inventory: AdventureInventoryService, had_cafe: bool, issued: Array[String]) -> bool:
	for outfit: StringName in EquipmentCatalog.CITY_LIFE: # 按图册顺序入包，同款时装只保留原实例。
		if _state.owned.find_key(String(outfit)) == null:
			var item := EquipmentCatalog.definition(outfit) # 仅为缺少的时装解析定义。
			if item == null:
				return false
			var uid := _grant_instance(item) # 只发放，不改变当前装配。
			if uid.is_empty():
				return false
			issued.append(uid)
		if had_cafe and outfit == EquipmentCatalog.BUBBLE_CAFE:
			continue
		var crystal := CharacterSkillRoster.crystal_id(outfit) # 与对应角色的技能升级共用同一物品。
		if not inventory.add_item(crystal, CITY_LIFE_CRYSTALS):
			return false
	return true

## 核对 [param code] 后仅为本档发放一次狸狸子；[param persist] 必须成功保存。
## 返回领取结果；失败时完整回滚装备序号与新实例，不修改装配。
func redeem_lilizi(code: String, persist: Callable) -> String:
	if code != LILIZI_CODE or not persist.is_valid():
		return "invalid"
	if _state.owned.values().has("lilizi"):
		return "owned"
	var item: EquipmentDefinition = EquipmentCatalog.definition(&"lilizi") # 仅此处获准解析并发放。
	if item == null:
		return "failed"
	var previous_id: int = _state.next_id # 保存失败时恢复分配游标。
	var uid: String = _grant_instance(item) # 获得永久时装实例，不自动装备。
	if uid.is_empty():
		return "failed"
	if persist.call() == true:
		return "granted"
	remove(uid)
	_state.next_id = previous_id
	return "failed"

## 通过 [param certificate] 同时安装授权与编号装备；[param persist] 保存整个档案。
## 返回 granted、already_imported、invalid、conflict 或 failed；失败恢复所有装备字段。
func import_reward_certificate(certificate: Dictionary, persist: Callable) -> String:
	return preload("res://scripts/adventure/player/reward_import.gd").install(_state, certificate, persist, _grant_instance)

## 返回当前档案是否持有 [param definition_id] 的发行编号 [param edition_uid]。
func owns_numbered(definition_id: StringName, edition_uid: int) -> bool:
	for owned_uid: String in _state.edition_uids: # 编号只在同款装备内判重，内部装备 UID 不参与比较。
		if _state.owned.get(owned_uid, "") == str(definition_id) and _state.edition_uids[owned_uid] == edition_uid:
			return true
	return false

## 登录候选状态中迁移历史授权并补发已明确批准的历史奖励；由档案提交事务统一持久化。
func reconcile_bound_items() -> bool:
	var changed: bool = _state.authorization.needs_migration
	_state.authorization.needs_migration = false
	for delivery: Dictionary in ProfileEquipmentBinding.pending_historical_deliveries(_state.profile_uid):
		var definition_id: StringName = delivery.definition_id
		var edition_uid: int = delivery.edition_uid
		var item: EquipmentDefinition = EquipmentCatalog.definition(definition_id)
		if item == null or not item.edition_inscriptions.has(edition_uid) or item.lifetime_days != 0:
			continue
		var target: String = ""
		for uid: String in _state.edition_uids:
			if _state.owned.get(uid) == str(definition_id) and _state.edition_uids[uid] == edition_uid:
				target = uid
				break
		if not target.is_empty():
			# 不替换、降级或绕过任何已经存在的签名声明（包括无效或已撤销声明）。
			if _state.authorization.certificates.has(target) or _state.authorization.legacy.has(target):
				continue
		else:
			target = _grant_instance(item)
			if target.is_empty():
				continue
			_state.edition_uids[target] = edition_uid
		_state.authorization.legacy[target] = true
		changed = true
	return changed

## 按 [param item] 创建独立装备实例；返回装备 UID 并递增序号，耗尽或碰撞时返回空字符串。
func _grant_instance(item: EquipmentDefinition) -> String:
	if _state.next_id >= PlantCardInstance.MAX_JSON_INTEGER:
		return ""
	var uid: String = "EQ%06d" % _state.next_id # 永不复用的独立装备身份。
	if _state.owned.has(uid):
		return ""
	# 限时装备的期限必须从持久化时钟开始；失败时不占 UID、不改库存。
	var now: int = GameTimeService.checkpoint_unix_seconds() if item.lifetime_days > 0 else 0
	if item.lifetime_days > 0 and now <= 0:
		return ""
	_state.owned[uid] = str(item.id)
	if item.lifetime_days > 0:
		_state.expires_at[uid] = now + item.lifetime_days * EquipmentDefinition.SECONDS_PER_DAY
	_state.next_id += 1
	return uid

## 是否还有历史双倍卡缺少期限；仅登录或迁移重试时扫描。
func has_pending_legacy_lifetimes() -> bool:
	for uid: String in _state.owned:
		if _state.needs_legacy_lifetime(uid):
			return true
	return false

## 为旧档中尚无期限的双倍卡补发完整有效期，返回是否需要保存迁移。
func start_legacy_boost_lifetimes() -> bool:
	var pending: Array[String] = [] # 只有确实需要迁移的旧档才读取并写入时钟。
	for uid: String in _state.owned:
		if _state.needs_legacy_lifetime(uid):
			pending.append(uid)
	if pending.is_empty():
		return false
	var now: int = GameTimeService.checkpoint_unix_seconds() # 同次迁移统一起点。
	if now <= 0:
		return false
	var changed: bool = false # 即使未来某个旧定义缺失，已成功补发的实例也必须保存。
	for uid: String in pending:
		var item: EquipmentDefinition = EquipmentCatalog.definition(_state.owned[uid])
		if item == null or item.lifetime_days <= 0:
			continue
		_state.expires_at[uid] = now + item.lifetime_days * EquipmentDefinition.SECONDS_PER_DAY
		changed = true
	return changed

## 装备当前档案获准使用的 [param uid] 并替换同槽引用；不删除持有记录。
func equip(uid: String) -> bool:
	var now: int = GameTimeService.checkpoint_unix_seconds() if _state.expires_at.has(uid) else 0
	if not _state.is_usable(uid, now):
		return false
	var item: EquipmentDefinition = EquipmentCatalog.definition(_state.owned[uid]) # 服务再次校验内容，不能相信界面。
	if item == null:
		return false
	_state.equipped[EquipmentCatalog.slot_key(item.slot)] = uid
	return true

## 返回 [param slot] 上属于当前档案且未过期的装备定义副本；无有效装配时返回 null。
func equipped_definition(slot: int) -> EquipmentDefinition:
	var uid: String = _state.equipped.get(EquipmentCatalog.slot_key(slot), "") # 只查当前槽位，避免读取背包内其他美术。
	if uid.is_empty() or not _state.is_usable(uid, GameTimeService.hot_unix_seconds() if _state.expires_at.has(uid) else 0):
		return null
	var item: EquipmentDefinition = EquipmentCatalog.definition(_state.owned.get(uid, "")) # 校验实例仍由当前档案持有。
	return item if item != null and item.slot == slot else null

## 卸下 [param uid]；解除引用不授予收益，即使时间暂不可用也允许卸下。
func unequip(uid: String) -> bool:
	return _clear_slot(uid)

## 清理 [param uid] 的槽位引用；由卸下和移除共用。
func _clear_slot(uid: String) -> bool:
	var key: Variant = _state.equipped.find_key(uid) # 每件装备最多占用一个槽。
	return key != null and _state.equipped.erase(key)

## 移除 [param uid] 的持有记录并清理槽位引用，供未来回收业务复用。
func remove(uid: String) -> bool:
	if not _state.owned.has(uid):
		return false
	_clear_slot(uid)
	_state.expires_at.erase(uid)
	if _state.edition_uids.erase(uid):
		_state.authorization.erase(uid)
		_state.authorization.reindex(_state)
	return _state.owned.erase(uid)

## 仅允许丢弃已过期的 [param uid]；有效实例与永久装备不会被删除。
func discard_expired(uid: String) -> bool:
	# 丢弃不可逆，须持久化有效时间才能确认过期。
	return _state.expires_at.has(uid) and _state.is_expired(uid, GameTimeService.checkpoint_unix_seconds()) and remove(uid)

## 按背包获取顺序返回 [param allowed] 内持有且有效的装备定义 ID，重复实例只出现一次。
## 角色目录不列皮肤时按归属角色去重；装备目录包含具体皮肤时仍返回原定义。只查档案资格，不装配贴图。
func valid_owned_definition_ids(allowed: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = [] # 养成按内容 ID 保存，背包里同款的多个实例共用一份进度。
	var now: int = GameTimeService.hot_unix_seconds() if not _state.expires_at.is_empty() else 0 # 同次投影共用时钟。
	for uid: String in _state.owned: # 只遍历本档背包中的装备实例。
		var id := StringName(_state.owned[uid]) # 资格校验与装备面板共用相同的档案约束。
		if not allowed.has(id):
			id = EquipmentCatalog.role_for(id)
		if allowed.has(id) and not result.has(id) and _state.is_usable(uid, now):
			result.append(id)
	return result

## 返回当前档案获准持有的装备投影；[param slot] 为 -1 时列出全部槽位，否则按槽位过滤。
func rows(slot: int = -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 定义副本与实例身份一起提供给表现层。
	var now: int = GameTimeService.hot_unix_seconds() if not _state.expires_at.is_empty() else 0 # 同次投影共用时钟。
	for uid: String in _state.owned: # 字典插入顺序保留获取顺序。
		var item: EquipmentDefinition = EquipmentCatalog.definition(_state.owned[uid]) # 不向外暴露静态资源本体。
		if item != null and (slot < 0 or item.slot == slot) and _state.can_use_reward(uid):
			# 只有已持久化的到期点才显示为可丢弃的过期实例。
			var deadline: int = _state.expires_at.get(uid, 0)
			var expired: bool = _state.is_expired(uid, now) and GameTimeService.confirm_boundary(deadline)
			var usable: bool = _state.is_usable(uid, now)
			var row: Dictionary = {"uid": uid, "definition": item,
				"expires_at": deadline, "expired": expired,
				"time_unavailable": not usable and not expired,
				"equipped": usable and _state.equipped.get(EquipmentCatalog.slot_key(item.slot), "") == uid} # 每件装备独占一行。
			if _state.edition_uids.has(uid):
				var number: int = _state.edition_uids[uid] # 收藏编号与档案内装备 UID 相互独立。
				row["edition_uid"] = number
				row["reward_authorization"] = _state.authorization.status(_state, uid)
				row["inscription"] = item.edition_inscriptions.get(number, "")
			result.append(row)
	return result
