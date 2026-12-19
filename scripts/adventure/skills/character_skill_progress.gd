## 当前档案持有的技能等级。格式与装备实例、资源路径及战场对象无关。
extends RefCounted
class_name CharacterSkillProgress

## 仅记录实际学习和升级的技能。空表表示所有角色均处于初始状态。
var _ranks: Dictionary[String, int] = {}

## 返回 [param skill] 的有效等级，初始技默认 1 级，其他技能默认未学习。
func rank_for(skill: Dictionary) -> int:
	var growth: CharacterSkillRoster.Growth = skill.get("growth", CharacterSkillRoster.Growth.CRYSTAL)
	var initial: int = 1 if skill.effect == CharacterSkillRoster.Effect.ORIGINAL or growth == CharacterSkillRoster.Growth.VICTORY else 0
	return CharacterSkillRoster.effective_rank(skill, _ranks.get(String(skill.id), initial))

## 研究所专用等级入口；固定及胜场培养技能不能通过普通升级写入。
func advance(skill: Dictionary) -> int:
	if skill.get("growth", CharacterSkillRoster.Growth.CRYSTAL) != CharacterSkillRoster.Growth.CRYSTAL:
		return 0
	return _advance(skill)

## 仅正式胜利事务使用，固定角色和晶石角色都不能通过此入口升级。
func advance_from_victory(skill: Dictionary) -> int:
	if skill.get("growth", CharacterSkillRoster.Growth.CRYSTAL) != CharacterSkillRoster.Growth.VICTORY:
		return 0
	return _advance(skill)

## 私有等级写入，统一处理最高等级限制。
func _advance(skill: Dictionary) -> int:
	var next_rank: int = rank_for(skill) + 1 # 初次学习从有效等级 0 进入 1。
	if next_rank > CharacterSkillRoster.MAX_RANK:
		return 0
	_ranks[String(skill.id)] = next_rank
	return next_rank

## 返回供保存或事务快照使用的独立字典。
func to_dict() -> Dictionary:
	return _ranks.duplicate()

## 恢复 [param data] 中的有效等级。保存仍可保留未知但格式合法的 ID，避免临时下架丢失进度。
## 旧档由调用方传入空字典；非法格式返回 null。
static func validate_snapshot(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for id: Variant in data: # 校验 JSON 键及可安全转成整数的等级。
		var rank: Variant = data[id] # JSON 读取后整数可能以浮点表示。
		if not id is String or not id.is_valid_identifier() or id.length() > 128 \
				or not PlantCardInstance.is_positive_integer(rank) or int(rank) > CharacterSkillRoster.MAX_RANK:
			return false
	return true


static func from_dict(data: Variant) -> CharacterSkillProgress:
	if not validate_snapshot(data):
		return null
	return _restore_validated(data)

## 内部恢复入口：仅由同一协议校验成功后调用，不重复扫描已核准的字段。
static func _restore_validated(data: Dictionary) -> CharacterSkillProgress:
	var result := CharacterSkillProgress.new()
	for id: String in data:
		result._ranks[id] = int(data[id])
	return result
