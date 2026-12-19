## 装备效果与本局奖励加成快照；战斗与奖励消费效果，不识别具体装备 ID。
extends RefCounted
class_name PlayerEffects

## 经验倍率，仅用于显式经验奖励来源。
var experience_multiplier: float = 1.0
## 随机材料/消耗品数量倍率。
var loot_multiplier: int = 1
## 随机材料/消耗品概率相对倍率。
var drop_chance_multiplier: float = 1.0
## 仅用于随机材料的额外概率倍率，与通用掉落概率倍率乘算。
var material_drop_chance_multiplier: float = 1.0
## 冒险战斗中击杀掉落钱币的概率相对倍率。
var coin_drop_chance_multiplier: float = 1.0
## 战场金币价值倍率。
var coin_multiplier: float = 1.0
## 每日前三局的额外双倍，在装备、技能、保底和单次掉落上限结算后生效。
var double_battle_rewards := false
## 阳光收集能力的到期 Unix 秒；-1 表示未装配，0 表示永久。
var _sun_deadline: int = -1
## 掉落收集能力的到期 Unix 秒；-1 表示未装配，0 表示永久。
var _drop_deadline: int = -1
## 装备定义副本与绝对到期时间，出战后不再读取玩家背包。
var _frozen_items: Array[Dictionary] = []

## 从 [param state] 生成独立效果；同类倍率乘算，槽位约束控制叠加来源。
static func resolve(state: PlayerEquipmentState) -> PlayerEffects:
	var result := PlayerEffects.new() # 未装备时所有数值保持中性。
	var now: int = GameTimeService.hot_unix_seconds() if not state.expires_at.is_empty() else 0 # 已到期或无法确认期限的实例不生效。
	for key: String in state.equipped: # 只解析已装配的持有实例。
		var uid: String = state.equipped[key] # 从实例读取固定期限。
		if not state.is_usable(uid, now):
			if state.is_expired(uid, now):
				GameTimeService.confirm_boundary(int(state.expires_at[uid]))
			continue
		var item: EquipmentDefinition = EquipmentCatalog.definition(state.owned.get(uid, "")) # 不读取 UI。
		if item != null: # is_usable 已统一核对授权与期限。
			result._frozen_items.append({"definition": item, "deadline": state.expires_at.get(uid, 0)})
	result._apply_equipment(now)
	return result

## 按 [param now] 重算快照中仍有效的效果，在全新结果上调用。
func _apply_equipment(now: int) -> void:
	for entry: Dictionary in _frozen_items: # 固定装备身份和数值，只重验到期时间。
		var deadline: int = entry.deadline # 0 表示永久。
		if deadline > 0 and (now <= 0 or now >= deadline):
			if now >= deadline:
				GameTimeService.confirm_boundary(deadline)
			continue
		var item: EquipmentDefinition = entry.definition # 定义是出战时的独立副本。
		experience_multiplier *= item.experience_multiplier
		loot_multiplier *= item.loot_multiplier
		drop_chance_multiplier *= item.drop_chance_multiplier
		material_drop_chance_multiplier *= item.material_drop_chance_multiplier
		coin_drop_chance_multiplier *= item.coin_drop_chance_multiplier
		coin_multiplier *= item.coin_multiplier
		if item.slot == EquipmentDefinition.Slot.SUN_COLLECTOR:
			_sun_deadline = deadline
		elif item.slot == EquipmentDefinition.Slot.DROP_COLLECTOR:
			_drop_deadline = deadline

## [param sun] 区分两类收集能力；每次判定时检查实时时钟，局中到期立即停止自动拾取。
func can_collect(sun: bool) -> bool:
	var deadline: int = _sun_deadline if sun else _drop_deadline # 出战时已冻结装备身份和到期秒。
	if deadline <= 0:
		return deadline == 0
	var now: int = GameTimeService.hot_unix_seconds()
	if now >= deadline:
		GameTimeService.confirm_boundary(deadline)
	return now > 0 and deadline > now

## 返回当前有效效果的副本，局中到期的倍率也在下一次取用时失效。
func copy() -> PlayerEffects:
	var result := PlayerEffects.new() # 从中性倍率重算，避免重复叠乘。
	result.double_battle_rewards = double_battle_rewards
	result._frozen_items.assign(_frozen_items)
	# 永久装配不取样；限时效果在同一帧共享读数。
	var now: int = 0
	for entry: Dictionary in _frozen_items:
		if int(entry.deadline) > 0:
			now = GameTimeService.hot_unix_seconds()
			break
	result._apply_equipment(now)
	return result

## 对战斗中已确定的 [param item_id] 份数 [param amount] 应用每日双倍。仅材料和配方参与，溢出返回 -1。
func battle_item_quantity(item_id: String, amount: int) -> int:
	if double_battle_rewards and ItemRegistry.get_item_definition(item_id).get("category", "") in ["material", "recipe"]:
		return scale_amount(amount, 2.0)
	return amount

## [param item_id] 是否属于可加成的普通随机掉落；钥匙、配方与装备不进入此规则。
static func is_random_loot(item_id: String) -> bool:
	return str(ItemRegistry.get_item_definition(item_id).get("category", "")) in ["material", "consumable"]

## 对 [param amount] 应用 [param multiplier] 并四舍五入；超出 JSON 安全整数返回 -1。
static func scale_amount(amount: int, multiplier: float) -> int:
	if amount < 0 or amount > PlantCardInstance.MAX_JSON_INTEGER or not is_finite(multiplier) or multiplier < 1.0:
		return -1
	if multiplier == 1.0:
		return amount
	var scaled: float = round(float(amount) * multiplier) # 先验证范围，不能让 int 转换吞掉溢出。
	return int(scaled) if is_finite(scaled) and scaled < float(PlantCardInstance.MAX_JSON_INTEGER) else -1
