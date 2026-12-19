## 读取已验证的成长记录，并在原领域事务中累计不可撤销的旅程事实。
extends RefCounted

## [param state] 完成加载时补记养成历史；已确认事实不再扫描。
static func observe_growth(state: AdventureState) -> bool:
	var facts: Dictionary = state.quests.facts # 本档事实表，不读取全局玩家。
	var previous: Dictionary = facts.duplicate() # 由调用者决定是否标脏。
	if not facts.get("enhanced", false) or not facts.get("four_stars", false):
		for recent: Dictionary in state.integrity.enhancement_receipts: # 优先看有限的正式收据。
			if recent.outcome == AdventureState.EnhancementOutcome.SUCCESS:
				facts["enhanced"] = true
				if int(recent.after_stars) >= 4:
					facts["four_stars"] = true
					break
	if not facts.get("enhanced", false) or not facts.get("four_stars", false):
		for entry: Dictionary in state.enhancement_history: # 只有实际成功升星的记录能证明做过强化。
			if entry.outcome == AdventureState.EnhancementOutcome.SUCCESS and int(entry.after_stars) == int(entry.before_stars) + 1:
				facts["enhanced"] = true
				if int(entry.after_stars) >= 4:
					facts["four_stars"] = true
					break
	if not facts.get("four_stars", false) or not facts.get("promoted", false):
		for card: PlantCardInstance in state.cards.values(): # 持有高星卡与亲自成功操作是两项独立证据。
			if card.stars >= 4:
				facts["four_stars"] = true
			if not card.promotion_1.is_empty() and AdventurePromotionCatalog.is_valid_chain(card):
				facts["promoted"] = true
			if facts.get("four_stars", false) and facts.get("promoted", false):
				break
	if not facts.get("trained", false) and _has_crystal_growth(state):
		facts["trained"] = true
	return facts != previous

## [param state] 学过的非初始技或超过默认一级的初始技，且其角色使用晶石培养。
static func _has_crystal_growth(state: AdventureState) -> bool:
	var learned: Dictionary = state.character_skills.to_dict() # 不把默认初始技能投影当作学习。
	if learned.is_empty():
		return false
	for character: StringName in CharacterSkillRoster.CHARACTERS: # 只看当前权威角色和其技能身份。
		if CharacterSkillRoster.crystal_id(character).is_empty():
			continue
		for skill: Dictionary in CharacterSkillRoster.skills_for(character): # 园丁固定技和胜场培养均不进入本循环。
			var initial: int = int(skill.effect == CharacterSkillRoster.Effect.ORIGINAL) # 其他技能初始为零。
			if int(learned.get(String(skill.id), 0)) > initial:
				return true
	return false

## [param state] 仅采信已进入所属事务的 [param event] 和实际结果 [param target]。
static func observe_event(state: AdventureState, event: String, target: String) -> void:
	match event:
		"card_enhanced":
			if target.is_valid_int() and int(target) in range(1, PlantCardInstance.MAX_STARS + 1):
				state.quests.facts["enhanced"] = true
				if int(target) >= 4:
					state.quests.facts["four_stars"] = true
		"card_promoted":
			state.quests.facts["promoted"] = true
		"crystal_trained":
			state.quests.facts["trained"] = true

## [param state] 只使用同档 [param ladder]、[param rift] 原记录。新档与已达标玩家不加载对应玩法。
static func observe_modes(state: AdventureState, ladder: Dictionary, rift: Dictionary) -> bool:
	var facts: Dictionary = state.quests.facts # 单向确认，历史不因活动局替换而消失。
	var previous: Dictionary = facts.duplicate() # 调用者按返回值决定是否保存。
	if not ladder.is_empty() and not facts.get("ladder_boss", false):
		load("res://scripts/ladder/progression/ladder_quest_evidence.gd").observe(state, ladder)
	if not rift.is_empty() and not facts.get("rift_boss", false) and RiftModeAccess.has_content():
		load("res://scripts/rift/run/rift_quest_evidence.gd").observe(state, rift)
	return facts != previous
