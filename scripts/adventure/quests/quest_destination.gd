## 从任务行和真实库存选择可执行入口，调用方只负责展示或定位。
extends RefCounted

## 用已开放关卡的正式掉落定义核对水面配方和材料来源。
const Water = preload("res://scripts/adventure/ui/quest_water_source.gd")

## [param state] 与 [param inventory]、[param wallet] 必须属于同档，返回一个准备目标。
static func water(state: AdventureState, inventory: AdventureInventoryService, wallet: GlobalGameState) -> Dictionary:
	return Water.resolve(state, inventory, wallet)

## [param row] 已经过任务域发行过滤。返回稳定业务身份及按钮文案。
static func for_row(state: AdventureState, row: Dictionary) -> Dictionary:
	var id: String = row.id # 任务标题随语言变化，永不参与路由。
	if row.status == "complete" or row.get("choice_pending", false):
		return {"feature": "quests", "task_id": id, "label": "查看奖励"}
	if row.status == "claimed":
		return {}
	var next: String = row.get("next_stage", "") # 章节的首个未通关检查点由任务服务计算。
	if not next.is_empty():
		var dest: Dictionary = stage(state, next) # 章节已解析到实际可执行入口。
		if not dest.is_empty() and not str(row.get("next_hint", "")).is_empty():
			dest["hint"] = "下一站 · %s" % row.next_hint # 统一保留实际路线及阶段，展示层不再重组。
		return dest
	match id:
		"first_craft":
			var dest := research(state, "craft", "去合成")
			if dest.get("mode") == "craft" and state.items.get("recipe_wall_nut", 0) > 0:
				dest["recipe_id"] = "recipe_wall_nut"
			return dest
		"first_enhancement", "tempered_card", "first_promotion": return _growth(state, id)
		"character_training":
			var dest := research(state, "character", "去培养角色")
			var equipment := PlayerEquipmentService.new(state.equipment)
			if dest.get("mode") == "character":
				for role: StringName in equipment.valid_owned_definition_ids(CharacterSkillRoster.CHARACTERS):
					if state.items.get(CharacterSkillRoster.crystal_id(role), 0) > 0:
						dest["character_id"] = str(role)
						break
			return dest
		"daily_ladder_clear", "ladder_first_boss":
			if not LadderEntry.is_unlocked(state):
				return {}
			var result := {"feature": "ladder", "label": "去天梯"}
			if id == "ladder_first_boss":
				var repo := LadderEntry.repository() # 只读当前合法前沿，不进入战斗。
				if repo != null:
					result["floor"] = mini(5, int(repo.view().get("highest", 0)) + 1)
			return result
		"daily_rift_settlement", "rift_first_boss":
			return {"feature": "rift", "label": "去" + RiftModeAccess.DISPLAY_NAME} if RiftModeAccess.is_unlocked(state) else {}
		"unravel_the_clues":
			var held: Array = state.quests.records.get(id, {}).get("collected_items", [])
			var upper := "zombie_island.edgar_temple.nightmare_key"
			var number := 4 if upper in held or state.items.has(upper) else 2
			var dest := stage(state, str(AdventureStageRegistry.stage_id(number)))
			dest["hint"] = "墓地下游噩梦 · 击败白爵士" if number == 4 else "没落营地噩梦 · 击败黑将军"
			return dest
		"daily_boss":
			return stage(state, str(AdventureStageRegistry.stage_id(2 if AdventureStageCatalog.is_unlocked(2, state) else 1)))
		"daily_ascent", "daily_frontline_sweep", "rising_adventurer": return Water.island_frontier(state)
	var target: String = str(row.get("target", "")).get_slice("/", 0) # 阶段或首领身份属于登记关卡。
	for number: int in AdventureStageRegistry.STAGES:
		var registered: String = str(AdventureStageRegistry.stage_id(number)) # 发行不可用时为空。
		if not registered.is_empty() and (target == registered or target.begins_with(registered + ".")):
			return stage(state, registered)
	return {}

## [param mode] 通过真实研究解锁条件。尚未开放时仅定位可领取的开门任务。
static func research(state: AdventureState, mode: String, caption: String) -> Dictionary:
	if AdventureQuestService.feature_unlocked(state, "research"):
		return {"feature": "research", "mode": mode, "label": caption}
	if AdventureQuestService.completed(state, "first_expedition"):
		return {"feature": "quests", "task_id": "first_expedition", "label": "去领研究室奖励"}
	return stage(state, str(AdventureStageCatalog.LAWN_ID))

## 按 [param id] 解析可用关卡；无效或尚未开放时不生成死入口。
static func stage(state: AdventureState, id: String) -> Dictionary:
	for number: int in AdventureStageRegistry.STAGES:
		if str(AdventureStageRegistry.stage_id(number)) == id and AdventureStageCatalog.is_unlocked(number, state):
			return {"feature": "stage", "stage_id": id, "label": "查看关卡", "stage_name": AdventureStageRegistry.display_name(number)}
	return {}

## 真实种植条件资源中“水”的地形位，与普通植物的睡莲承托位不同。
const OPEN_WATER := 8

## [param plant_type] 能否直接种在空水面；需前身的升级植物不能单独展开。
static func water_species(plant_type: int) -> bool:
	var condition: ResourcePlantCondition = Global.character_registry.get_plant_info(plant_type, CharacterRegistry.PlantInfoAttribute.PlantConditionResource)
	return condition != null and not condition.is_purple_card and bool(condition.plant_condition & OPEN_WATER)

## [param state] 持有的物种是否可在空水面展开；配方和历史阵容不算卡片。
static func water_ready(state: AdventureState) -> bool:
	if state == null:
		return false
	var seen := {} # 同种多张只读一次真实种植条件。
	for card: PlantCardInstance in state.cards.values():
		if not seen.has(card.plant_type):
			if water_species(card.plant_type):
				return true
			seen[card.plant_type] = true
	return false

## [param row] 对应的手册短页；未知玩法交给公共目录，不引入第二份规则。
static func lesson(row: Dictionary) -> String:
	match str(row.get("id", "")):
		"first_craft": return "craft"
		"tempered_card", "first_enhancement": return "enhance"
		"first_promotion": return "promotion"
		"character_training": return "character"
		"thank_you", "rising_adventurer": return "equipment"
		"daily_ladder_clear", "ladder_first_boss": return "ladder"
		"unravel_the_clues", "hundred_night_battle", "peril_on_the_lawn", AdventureQuestCatalog.BESIEGED_CAMP, "graveyard_sunset", "return_of_the_dead": return "nightmare"
	match str(row.get("next_stage", "")):
		"wonderland.psychedelic_current": return "water"
		"wonderland.zombie_church": return "church"
		"wonderland.snow_mountains": return "snow"
		"wonderland.garden_airship": return "airship"
		"wonderland.mushroom_forest": return "mushroom"
		"wonderland.abandoned_school": return "school"
	return ""

## [param id] 的主卡取真实背包与研究室校验。导航只传主卡，耗材、书本均由玩家挑选。
static func _growth(state: AdventureState, id: String) -> Dictionary:
	var dest := research(state, "upgrade", "去强化")
	if dest.get("mode") != "upgrade":
		return dest
	var service := AdventureResearchService.new(state, Global.adventure_inventory, Global.global_game_state, Callable())
	var first_tier: int = AdventurePromotionCatalog.REQUIREMENTS[0] # 研究室真实的一转星级下限。
	var best: PlantCardInstance # 按包内顺序打破同分，重开不会来回换卡。
	var best_score := -10000
	for uid: String in state.card_order_uids:
		var card: PlantCardInstance = state.cards.get(uid)
		if card == null:
			continue
		if id == "first_promotion":
			if AdventurePromotionCatalog.next_tier(card) != 1 or AdventurePromotionCatalog.options(card).is_empty():
				continue
			if service.main_card_issue("promotion", uid).is_empty():
				return {"feature": "research", "mode": "promotion", "card_uid": uid, "label": "去转职"}
			if card.stars >= first_tier:
				continue
		if not service.main_card_issue("upgrade", uid).is_empty() or (id == "tempered_card" and card.stars >= 4):
			continue
		var score := card.stars # 四星目标和一转准备优先离门槛最近的合法主卡。
		if id == "first_enhancement":
			score = -card.stars * 8 # 先找零星，再优先豌豆和未编入历史出战阵容的备用卡。
			if card.plant_type == CharacterRegistry.PlantType.P001PeaShooterSingle:
				score += 2
			if uid not in state.selected_card_uids:
				score += 1
		if best == null or score > best_score:
			best_score = score
			best = card
	if id == "first_promotion":
		dest["hint"] = "一转先升到%d星，再到转职页查看路线。" % first_tier
		dest["label"] = "先去强化"
	if best != null:
		dest["card_uid"] = best.uid
	elif id == "first_promotion":
		dest["hint"] = "先获得有一转路线的植物卡，再培养至%d星。" % first_tier
	return dest
