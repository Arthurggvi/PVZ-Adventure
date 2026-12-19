## 水面卡准备只解释实际库存缺口，不更改关卡许可或消耗任何物品。
extends RefCounted

## 睡莲的稳定配方身份。
const RECIPE := "recipe_p017"
## 当前难度下已登记的材料候选及胜利、首领掉落。
const Drops = preload("res://scripts/adventure/ui/stage_preview_drops.gd")

## [param state] 的岛内下一关；全部通关时回到真实配方奖励所在的墓地下游。
static func island_frontier(state: AdventureState) -> Dictionary:
	for number: int in AdventureStageRegistry.STAGES:
		var id := AdventureStageRegistry.stage_id(number) # 只选择当前合法的岛内普通关。
		if AdventureStageRegistry.region_for(id) == AdventureStageRegistry.REGION_ID and AdventureStageCatalog.is_unlocked(number, state) \
				and not AdventureStageCatalog.is_cleared(state, id, StagePhaseDefinition.Kind.NORMAL):
			return _stage(number)
	return _stage(4)

## 依次核对 [param state] 可领的睡莲资源、[param inventory] 材料与 [param wallet] 余额。
static func resolve(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState) -> Dictionary:
	if state == null or inventory == null or wallet == null or wallet.adventure_state != state or not inventory.owns_state(state):
		return {}
	if AdventureQuestService.completed(state, "silent_hour") and not AdventureQuestService.claimed(state, "silent_hour"):
		return {"feature": "quests", "task_id": "silent_hour", "label": "去领睡莲材料", "hint": "墓地下游奖励含睡莲配方和材料。"}
	var recipe := AdventureRecipeCatalog.definition(RECIPE) # 材料和费用取真实合成目录。
	var missing := PackedStringArray() # 仅列出尚缺的配方或材料。
	if inventory.get_item_count(RECIPE) < 1:
		missing.append(RECIPE)
	for id: String in recipe.materials:
		if inventory.get_item_count(id) < 1:
			missing.append(id)
	var fallback := island_frontier(state) # 缺少可用来源时仍能继续推进原地图。
	if missing.is_empty():
		if wallet.coin_value >= int(recipe.coin) and AdventureQuestService.feature_unlocked(state, "research"):
			return {"feature": "research", "mode": "craft", "recipe_id": RECIPE, "label": "去合成睡莲", "hint": "睡莲材料已齐，可在研究室确认合成。"}
		if not AdventureQuestService.feature_unlocked(state, "research") and AdventureQuestService.completed(state, "first_expedition"):
			return {"feature": "quests", "task_id": "first_expedition", "label": "去领奖", "hint": "领取草坪奖励后开放研究室。"}
		fallback["hint"] = "合成睡莲需 %d 金币，当前 %d。" % [int(recipe.coin), wallet.coin_value]
		return fallback
	if not AdventureQuestService.completed(state, "silent_hour") and RECIPE in missing:
		fallback["hint"] = "推进至墓地下游，任务奖励含睡莲配方和材料。"
		return fallback
	var names := PackedStringArray() # 缺口使用注册名称，避免显示内部编号。
	for id: String in missing:
		names.append(str(ItemRegistry.get_item_definition(id).get("name", id)))
	fallback["hint"] = "尚缺%s，可继续推进僵尸岛。" % "、".join(names)
	for number: int in AdventureStageRegistry.STAGES:
		var stage_id := AdventureStageRegistry.stage_id(number) # 只检查玩家已见过情报的可重打关卡。
		if stage_id == &"" or not AdventureStageCatalog.is_cleared(state, stage_id, StagePhaseDefinition.Kind.NORMAL):
			continue
		var stage := AdventureStageRegistry.resolve(number, false) # 不准备战场音乐或实体。
		var phase := AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
		if phase == null:
			continue
		var drops := Drops.from_table(phase.drop_table) # 只找本次普通战斗可取得的候选。
		drops.append_array(Drops.for_clear(phase.events))
		for boss: BossEncounterDefinition in phase.boss_encounters:
			drops.append_array(Drops.for_boss(phase.events, boss.encounter_id))
		for entry: Dictionary in drops:
			if str(entry.id) in missing:
				var destination := _stage(number) # 来源为概率候选，绝不承诺必得。
				destination["label"] = "查看材料来源"
				destination["hint"] = "尚缺%s；%s普通可能获得%s。" % ["、".join(names), destination.stage_name, entry.title]
				return destination
	return fallback

## 将 [param number] 已核验的真实来源映射为地图定位。
static func _stage(number: int) -> Dictionary:
	return {"feature": "stage", "stage_id": str(AdventureStageRegistry.stage_id(number)), "label": "查看关卡", "stage_name": AdventureStageRegistry.display_name(number)}
