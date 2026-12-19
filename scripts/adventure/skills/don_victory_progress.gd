## 管理员老爷：仅由已接受的正式胜利事务调用，不另起保存、不读可变当前装扮。
extends RefCounted
class_name DonVictoryProgress

const ROLE: StringName = &"don_quixote_lancer"
const PASSIVE: StringName = &"don_lance_followup"
const WINS: int = 6
const NAMES: Dictionary = {
	&"don_quixote_charge":"冲锋！！！", &"don_lance_vanguard":"正义！！！",
	&"don_battle_orders":"血欲泛滥", &"don_march_supplies":"血宴", PASSIVE:"管理员老爷！"
}

## 胜利回执与角色成长同次落盘。保存失败恢复本次改变的技能及余数。
static func snapshot(state: AdventureState, loadout: CharacterSkillLoadout) -> Dictionary:
	return {"wins":state.don_victory_progress,"ranks":state.character_skills.to_dict()} if state != null and eligible(loadout) else {}

static func eligible(loadout: CharacterSkillLoadout) -> bool:
	return loadout != null and loadout.character_id() == ROLE and loadout.rank_for(PASSIVE) > 0

static func restore(state: AdventureState, before: Dictionary) -> void:
	if state == null or before.is_empty():
		return
	state.don_victory_progress = int(before.wins)
	state.character_skills = CharacterSkillProgress.from_dict(before.ranks)

## [param loadout] 冻结真实入场角色与已学被动。随机种子由同次胜利凭证提供，重试不重新抽取。
static func record(state: AdventureState, loadout: CharacterSkillLoadout, seed_value: int) -> Dictionary:
	if state == null or not eligible(loadout):
		return {}
	var candidates: Array[Dictionary] = []
	for skill: Dictionary in CharacterSkillRoster.skills_for(ROLE):
		var rank: int = state.character_skills.rank_for(skill)
		if rank > 0 and rank < CharacterSkillRoster.MAX_RANK:
			candidates.append(skill)
	if candidates.is_empty():
		state.don_victory_progress = 0
		return {}
	state.don_victory_progress += 1
	if state.don_victory_progress < WINS:
		return {}
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var skill: Dictionary = candidates[random.randi_range(0,candidates.size()-1)]
	var rank: int = state.character_skills.advance_from_victory(skill)
	if rank <= 0:
		state.don_victory_progress = WINS-1
		return {}
	state.don_victory_progress = 0
	return {"id":String(skill.id),"name":NAMES.get(skill.id,String(skill.id)),"rank":rank}
