## 逆时草在出手帧兑现的植物与卡槽效果。只接受施法前冻结的选择，不读取背包。
extends RefCounted

## 植物行动时钟与短暂无敌共用一个可回溯状态。
const Haste = preload("res://scripts/adventure/research/thymewarp_haste.gd")

## [param battle] 标识原战场，[param choices] 为本株分支。先回溯再加速，复生的植物也能获得加速。
static func apply(battle: RepeaterShotContext, choices: Dictionary) -> void:
	var game := battle.game # 施法后原植株可能已被回溯移除。
	var skills := game.character_skill_runtime # 未装配角色时仍可清空卡槽冷却。
	if choices.has("thymewarp_rewind") and is_instance_valid(skills):
		var history := skills.plant_history() # 出战时就已开始记录。
		if is_instance_valid(history):
			history.rewind_from_plant(battle)
	if not battle.is_active():
		return
	if choices.has("thymewarp_haste"):
		var effect: Dictionary = choices.thymewarp_haste # 只选取施法时真实存在的植株。
		for cell: PlantCell in battle.board.cells(): # 多格、承托和附属植物仅从自己的原点进入一次。
			for plant: Plant000Base in cell.living_plants(true): # 技能召唤物同样接受加速。
				if plant.plant_cell == cell and not plant.is_zombie_mode:
					Haste.grant(plant, battle, effect)
	var reset := choices.has("thymewarp_destiny") # 只重置已消耗的冷却。
	var stars := int(choices.get("thymewarp_stars", {}).get("stars", 0)) # 本次施法增加的卡面星数。
	if reset and is_instance_valid(skills):
		skills.refresh_active_cooldowns()
	if not reset and stars == 0:
		return
	var slots := game.card_manager.card_slot_battle # 限正式出战栏，不包括候选、派送和临时手牌。
	if not is_instance_valid(slots):
		return
	for card: Card in slots.curr_cards: # 相同物种的不同 UID 各自结算。
		if not is_instance_valid(card) or card.is_queued_for_deletion() or card.card_reference == null:
			continue
		var ref := card.card_reference # 模仿卡的内容编号是实际模仿对象。
		if stars > 0 and ref.card_type == ResourceCardReference.CardType.Plant and PlantCardInstance.is_plant_type(ref.content_id):
			_raise_stars(card, stars)
		if reset and not (ref.card_type == ResourceCardReference.CardType.Plant and ref.content_id == CharacterRegistry.PlantType.P065ThymeWarp):
			card.set_card_cool_end()
		card.judge_sun_enough(slots.sun_value)

## [param card] 的冻结配方复制后提升 [param stars] 星。保留实卡 UID 和转职，不改库存、已有植株或正在走的冷却。
static func _raise_stars(card: Card, stars: int) -> void:
	var data := card.battle_card_data # 从实卡取得深副本，关卡赠卡没有持久 UID。
	if data.is_empty():
		data = {"uid": AdventureBattleAdapter.TEMPORARY_SOURCE_UID, "plant_type": card.card_reference.content_id}
	var before := int(data.get("stars", 0)) # 本局连续施放按上一次升星后的结果累计。
	if before >= PlantCardInstance.MAX_STARS:
		return
	data.stars = mini(PlantCardInstance.MAX_STARS, before + stars)
	var upgraded := AdventureBattleAdapter.profile_for(data) # 由统一的星级成长和分支校验生成新配方。
	if upgraded != null:
		card.plant_spawn_profile = upgraded
