## 研究所的角色养成业务入口。角色资格、费用和学习等级均由本服务核验。
extends RefCounted
class_name CharacterSkillResearch

## 同步保存期间禁止经其他窗口重入角色技能购买。
static var _committing: bool = false

## 该研究所打开时绑定的玩家档案。
var _state: AdventureState
## 与档案配对的唯一背包服务。
var _inventory: AdventureInventoryService
## 提交前核验仍是打开研究所时的玩家，由窗口宿主注入。
var _is_current: Callable
## 原子保存本档的同步入口，由窗口宿主注入。
var _persist: Callable

## 以 [param state]、[param inventory] 绑定本档，[param is_current] 和 [param persist] 分别核验身份与保存。
func _init(state: AdventureState, inventory: AdventureInventoryService, is_current: Callable,
		persist: Callable) -> void:
	_state = state
	_inventory = inventory
	_is_current = is_current
	_persist = persist

## 只展示本档拥有且采用晶石培养的角色。
func characters() -> Array[StringName]:
	return _owned_characters() if _profile_valid() else []

## 选择页优先显示正在出战的角色。
func equipped_character() -> StringName:
	return CharacterSkillLoadout.equipped_character(_state.equipment) if _profile_valid() else &""

## 只把当前穿着的时装用于角色页预览，培养、扣款仍按归属角色操作。
func equipped_outfit() -> StringName:
	return CharacterSkillLoadout.equipped_outfit(_state.equipment) if _profile_valid() else &""

## 返回 [param spec] 在本档的等级，供选择列表展示。0 代表未学或档案失效。
func rank_for(spec: Dictionary) -> int:
	return _state.character_skills.rank_for(spec) if _profile_valid() else 0

## 报价 [param character_id] 的 [param skill_id]；技能和专属晶石均由服务解析。
## 返回现有等级、费用、晶石余额和可操作状态，报价不会改变资产。
func quote(character_id: StringName, skill_id: StringName) -> Dictionary:
	if not _profile_valid():
		return _error("玩家档案已变更，请重新打开研究所。")
	if CharacterSkillRoster.crystal_id(character_id).is_empty():
		return _error("该角色不使用晶石培养。")
	if not _owned_characters().has(character_id):
		return _error("请先获得该角色。")
	var outfit := equipped_outfit() # 报价中的被动图标也要匹配当前外观。
	var preview := outfit if EquipmentCatalog.role_for(outfit) == character_id else character_id # 非出战角色仍显示原版。
	for spec: Dictionary in CharacterSkillRoster.skills_for(preview): # 通过角色归属拒绝错配与未知技能。
		if spec.id != skill_id:
			continue
		var rank: int = _state.character_skills.rank_for(spec) # 初始技能与付费学习共用 1～7 级。
		var crystal_id: String = CharacterSkillRoster.crystal_id(character_id) # 客户端选择技能，无权指定消耗品。
		var balance: int = _inventory.get_item_count(crystal_id) # 当前真正可用的本角色晶石数。
		var next_rank: int = mini(rank + 1, CharacterSkillRoster.MAX_RANK) # 满级时不再给出可购买等级。
		var cost: int = CharacterSkillRoster.crystal_cost(rank)
		var message: String = "" # 可操作时没有错误文案。
		if cost == 0:
			message = "技能已满级。"
		elif balance < cost:
			message = "该角色的晶石不足。"
		return {"ready": message.is_empty(), "message": message, "spec": spec, "rank": rank,
			"next_rank": next_rank, "crystal_id": crystal_id, "cost": cost, "balance": balance}
	return _error("请为该角色选择有效技能。")

## 以 [param expected_rank] 复核 [param character_id] 的 [param skill_id] 后扣除晶石并提升一级。
## 保存或执行失败时恢复该次消费和等级；成功返回实际结算等级。
func purchase(character_id: StringName, skill_id: StringName, expected_rank: int) -> Dictionary:
	if _committing:
		return _error("正在保存角色技能，请稍候。")
	var offer: Dictionary = quote(character_id, skill_id) # 以提交时库存、角色资格和等级重新报价。
	if not offer.get("ready", false):
		return offer
	if expected_rank != offer.rank:
		return _error("技能等级已变化，请查看新的费用。")
	_committing = true
	var progress: CharacterSkillProgress = _state.character_skills # 本次写入的档案专属等级对象。
	var snapshot: Dictionary = progress.to_dict() # 写盘失败时连同晶石一起回滚。
	var items_before: Dictionary[String, int] = _state.items.duplicate() # 保留晶石扣清前的数量和库存迭代顺序。
	var consumed: bool = _inventory.consume_item(offer.crystal_id, offer.cost) # 唯一背包入口执行校验与扣除。
	var rank: int = progress.advance(offer.spec) if consumed else 0 # 消费成功后才提升等级。
	var quests_before: Dictionary = _state.quests.to_dict() # 技能、晶石和本次培养事实同存同退。
	if rank == offer.next_rank:
		AdventureQuestService.record_event(_state, "crystal_trained", String(skill_id), AdventureQuestService.today())
	var saved: bool = rank == offer.next_rank and _profile_valid() and _persist.call() == true # 同一档案快照同时持久化技能与库存。
	if consumed and not saved:
		_state.character_skills = CharacterSkillProgress.from_dict(snapshot)
		_state.items.assign(items_before)
		_state.quests = AdventureQuestState.from_dict(quests_before)
	_committing = false
	if not saved:
		return _error("角色技能保存失败，晶石和等级已恢复。")
	var message: String = "已学会技能。" if expected_rank == 0 else "已提升至 %d 级。" % rank
	return {"ok": true, "rank": rank, "message": message}

## 角色列表与购买校验共用装备背包的持有资格。
func _owned_characters() -> Array[StringName]:
	var result: Array[StringName] = []
	if _state.equipment != null:
		var equipment := PlayerEquipmentService.new(_state.equipment) # 仅投影真实持有角色，不加载纹理。
		for character_id: StringName in equipment.valid_owned_definition_ids(CharacterSkillRoster.CHARACTERS):
			if not CharacterSkillRoster.crystal_id(character_id).is_empty():
				result.append(character_id)
	return result

## 读取或写入时都需要有效档案、匹配的库存及可用的保存回调。
func _profile_valid() -> bool:
	return _state != null and _state.character_skills != null and _inventory != null \
		and _inventory.owns_state(_state) and _persist.is_valid() and _is_current.is_valid() \
		and _is_current.call() == true

## 返回由 [param message] 描述的拒绝结果，供报价与执行共用。
static func _error(message: String) -> Dictionary:
	return {"ok": false, "ready": false, "message": message}
