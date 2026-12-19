## 冒险入场时冻结角色身份及已学技能等级，续战无须再次读取玩家档案。
extends RefCounted
class_name CharacterSkillLoadout

## 本场冻结的角色身份，用于本局技能及胜场培养资格。
var _character_id: StringName
## 本场使用的外观，与角色等级分开冻结，续战时不再读取玩家装配。
var _outfit_id: StringName
## 以稳定技能 ID 记录本场已学技能，所有未学习技能的有效等级为 0。
var _ranks: Dictionary[StringName, int] = {}
## 开战冻结的持续机制读数；掉落等热路径不重复分配目录字典。
var _persistent_values: Dictionary[int, float] = {}

## 在战斗接纳时读取 [param equipment] 和 [param progress]；有效档案无时装时使用园丁。
static func capture(equipment: PlayerEquipmentState, progress: CharacterSkillProgress) -> CharacterSkillLoadout:
	var result := CharacterSkillLoadout.new() # 只保存本场所需数据，不保留档案可写对象。
	result._outfit_id = equipped_outfit(equipment)
	result._character_id = EquipmentCatalog.role_for(result._outfit_id)
	for skill: Dictionary in CharacterSkillRoster.skills_for(result._character_id): # 开战前只读取配置和整数。
		var rank: int = progress.rank_for(skill) # 初始主动技能在旧档也返回 1 级。
		if rank > 0:
			result._ranks[skill.id] = rank
			if skill.trigger == CharacterSkillRoster.Trigger.PERSISTENT:
				result._persistent_values[skill.effect] = result._persistent_values.get(skill.effect, 0.0) + CharacterSkillRoster.potency(skill, rank)
	return result

## 返回本场已学的指定持续被动 [param mechanic] 数值总和，供装备掉落等非战场时钟入口读取。
func persistent_value(mechanic: CharacterSkillRoster.Effect) -> float:
	return _persistent_values.get(mechanic, 0.0)

## 返回本次出战角色的稳定身份。
func character_id() -> StringName:
	return _character_id

## 返回本局实际穿着的时装，供技能图标、切入和战场演出共用。
func outfit_id() -> StringName:
	return _outfit_id

## 返回 [param id] 在本局的等级；未学习或不属于当前角色时返回 0。
func rank_for(id: StringName) -> int:
	return _ranks.get(id, 0)

## 在 [param equipment] 中解析正在装备且未过期的角色，没有有效时装时返回初始园丁。
static func equipped_character(equipment: PlayerEquipmentState) -> StringName:
	return EquipmentCatalog.role_for(equipped_outfit(equipment))

## 保留 [param equipment] 的有效外观 ID，失效时回退园丁。纯外观仍可独立存在于成长目录外。
static func equipped_outfit(equipment: PlayerEquipmentState) -> StringName:
	if equipment == null:
		return CharacterSkillRoster.DEFAULT_CHARACTER
	var uid: String = str(equipment.equipped.get("outfit", "")) # 装备槽保存的是持有实例 UID。
	if not equipment.is_usable(uid, GameTimeService.hot_unix_seconds() if equipment.expires_at.has(uid) else 0):
		return CharacterSkillRoster.DEFAULT_CHARACTER
	var outfit := StringName(equipment.owned[uid]) # 角色及其皮肤只读目录键，不在捕获阶段加载立绘。
	if CharacterSkillRoster.CHARACTERS.has(EquipmentCatalog.role_for(outfit)):
		return outfit
	var item: EquipmentDefinition = EquipmentCatalog.definition(outfit) # 兼容目录中未来仅供外观的时装。
	return outfit if item != null and item.slot == EquipmentDefinition.Slot.OUTFIT else CharacterSkillRoster.DEFAULT_CHARACTER
