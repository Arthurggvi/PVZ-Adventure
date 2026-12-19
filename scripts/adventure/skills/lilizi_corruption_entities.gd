## 错乱实体的离树预构造及原生占位/波次交接。
## 只处理具有稳定单格、普通行走语义的物种；其他实体仍参与行为与数值错乱。
extends RefCounted

## 可被重编译为普通单格植物的注册物种。
const PLANTS: Array[int] = [1, 2, 4, 6, 8, 9, 10, 11, 14, 19, 24, 26, 27, 29, 30, 33, 35, 37, 38, 40, 50, 51, 52, 54, 55]
## 可继承同一自然波和脚点的独立行走物种。
const ZOMBIES: Array[int] = [1, 3, 5, 6, 7, 8, 25]
## 单次昂贵场景构造预算；其余实体仍使用参数/行为重编译。
const PLANT_LIMIT: int = 20
const ZOMBIE_LIMIT: int = 24

## [param species] 新物种；[param previous] 冻结旧卡配方；[param rng] 本场专用随机源。
## 临时编号不能解析为玩家背包中的真实卡。
static func profile_for(species: int, previous: PlantSpawnProfile, rng: RandomNumberGenerator) -> PlantSpawnProfile:
	var card := PlantCardInstance.new() # 独立可验证的临时配方，不读玩家研究状态。
	card.uid = AdventureBattleAdapter.TEMPORARY_SOURCE_UID
	card.plant_type = species
	var old: Dictionary = previous.snapshot() if previous != null else {} # 不复用可写永久字典。
	card.stars = clampi(int(old.get("stars", 0)) + rng.randi_range(-1, 2), 0, 10)
	var tier: int = clampi((previous.promotion_tier() if previous != null else 0) + rng.randi_range(-1, 1), 0, 4)
	for _step: int in range(tier): # 每阶从权威兼容目录抽取，不能跨阶或混入另一物种的私有实现。
		var choices: Array[Dictionary] = AdventurePromotionCatalog.options(card)
		if choices.is_empty():
			break
		var book: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
		card.set_promotion(int(book.tier), str(book.id))
	return AdventureBattleAdapter.profile_for(card.to_dict())

## [param context] 为战局快照，[param rng] 本次施放的确定随机流。
## 先构造整批候选，再进入现有棋盘恢复事务，原占位失效时保留旧株。
static func rewrite_plants(context: CharacterSkillContext, rng: RandomNumberGenerator, limit: int = PLANT_LIMIT) -> int:
	var plans: Array[Dictionary] = [] # 只持有本次即将提交的离树实例。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context):
		if plans.size() >= limit:
			break
		if rng.randf() > 0.55 or not _plant_eligible(plant):
			continue
		var cell: PlantCell = plant.plant_cell # 不移动或重建承托层。
		var options: Array[int] = PLANTS.duplicate() # 按实体重新洗牌。
		options.erase(int(plant.spawn_species_id()))
		var start: int = rng.randi_range(0, options.size() - 1)
		for step: int in range(options.size()):
			var species: int = options[(start + step) % options.size()]
			var condition: ResourcePlantCondition = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.PlantConditionResource)
			if condition == null or condition.place_plant_in_cell != CharacterRegistry.PlacePlantInCell.Norm \
				or not condition.judge_is_can_plant(cell, species as CharacterRegistry.PlantType, true):
				continue
			var profile: PlantSpawnProfile = profile_for(species, plant.plant_spawn_profile, rng)
			if profile == null:
				continue
			var plan: PlantPlacement = PlantPlacement.prepare(cell, species as CharacterRegistry.PlantType, false, false, false, false, profile, PlantCell.PlacementOrigin.SaveRestore)
			if plan == null or plan.footprint.size() != 1 or plan.slot != CharacterRegistry.PlacePlantInCell.Norm:
				continue
			var health: HpComponent = plan.plant.get_node_or_null("HpComponent") as HpComponent
			if health == null:
				continue
			var hp: int = clampi(roundi(float(health.max_hp) * plant.hp_component.living_health_fraction()), health.death_hp + 1, health.max_hp)
			var state: Dictionary = {"plant_type": species, "curr_hp": hp, "is_imitater_material": false, "is_permanently_awake": false}
			if not plan.prepare_saved_state(state):
				continue
			plans.append({"old": plant, "plan": plan})
			break
	if plans.is_empty() or not context.is_active():
		return 0
	var lock := RefCounted.new() # 复用已有棋盘独占恢复协议，不在提交间 await。
	if not context.board.begin_restore(lock):
		return 0
	var changed: Array[PlantPlacement] = []
	for entry: Dictionary in plans:
		var old: Plant000Base = entry.old
		var plan: PlantPlacement = entry.plan
		if not _plant_eligible(old) or plan.cell != old.plant_cell:
			continue
		old.death_recording_enabled = false
		old.is_can_death_language = false
		PlantRevivalArchive.clear(plan.cell)
		old.character_death_disappear() # 转化不兑现旧植株亡语。
		plan.cell.commit_prepared_plant(plan, false)
		changed.append(plan)
	context.game.plant_cell_manager.rebuild_plant_counts()
	for plan: PlantPlacement in changed:
		plan.cell.signal_plant_create.emit(plan.cell, plan.plant.plant_type)
	context.board.end_restore(lock)
	EventBus.push_event("update_card_purple_sun_cost")
	return changed.size()

## 原株必须是单格正常宿主且没有会随宿主退场的附属对象。
static func _plant_eligible(plant: Plant000Base) -> bool:
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion() \
		or plant.is_zombie_mode or plant.is_floor_companion() or plant is Plant999Imitater \
		or not PLANTS.has(int(plant.spawn_species_id())) or plant.battle_placement_cells.size() != 1:
		return false
	var cell: PlantCell = plant.plant_cell # 采用权威占位而不是外观位置。
	if not is_instance_valid(cell) or cell.has_planting_block() or cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm) != plant:
		return false
	for other: Plant000Base in cell.living_plants(true):
		if other != plant and other.is_floor_companion():
			return false
	return true

## [param context] 本场合法敌方快照；不转化 Boss、载具、母子编组和专属状态机。
static func rewrite_zombies(context: CharacterSkillContext, rng: RandomNumberGenerator, limit: int = ZOMBIE_LIMIT, uniform_species: int = -1) -> int:
	var manager: ZombieManager = context.game.zombie_manager # 同一真实登记权威。
	var count: int = 0
	for actor: Character000Base in context.hostile_targets(false):
		var old := actor as Zombie000Base
		if count >= limit or not context.is_active():
			break
		if old == null or not ZOMBIES.has(int(old.zombie_type)) or int(old.zombie_type) == uniform_species or (uniform_species < 0 and rng.randf() > 0.45):
			continue
		if not CharacterSkillTargetQuery.is_live_grid_cell(context.board, CharacterSkillTargetQuery.grid_target_cell(context.board, old)):
			continue
		var choices: Array[int] = ZOMBIES.duplicate()
		if uniform_species >= 0:
			choices.clear()
			choices.append(uniform_species)
		choices.erase(int(old.zombie_type))
		var offset: int = rng.randi_range(0, choices.size() - 1)
		for step: int in range(choices.size()):
			var species: CharacterRegistry.ZombieType = choices[(offset + step) % choices.size()] as CharacterRegistry.ZombieType
			if not manager.can_spawn_zombie_in_lane(species, old.lane):
				continue
			var tiers: Array[StringName] = AdventureZombieTierCatalog.tier_ids()
			var old_rank: int = maxi(0, tiers.find(old.adventure_tier_id))
			var tier: StringName = tiers[clampi(old_rank + rng.randi_range(-1, 1), 0, tiers.size() - 1)]
			var next: Zombie000Base = manager.create_norm_zombie(species, manager.all_zombie_rows[old.lane], {
				Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
				Zombie000Base.E_ZInitAttr.Lane: old.lane,
				Zombie000Base.E_ZInitAttr.CurrWave: old.curr_wave,
				Zombie000Base.E_ZInitAttr.CurrZombieRowType: old.curr_zombie_row_type,
				Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: old.participates_natural_refresh,
			}, old.global_position, Callable(), AdventureZombieTierBinding.new(tier), null, old)
			if next == null:
				continue
			var health: HpComponent = next.hp_component
			health.curr_hp = clampi(roundi(health.max_hp * old.hp_component.living_health_fraction()), health.death_hp + 1, health.max_hp)
			var difference: int = int(old.hp_component.get_all_hp()) - int(health.get_all_hp())
			manager.zombie_wave_manager.transfer_wave_member(old, next, difference)
			manager.retire_converted_zombie(old) # 不走死亡/掉落/档案击杀。
			count += 1
			break
	return count
