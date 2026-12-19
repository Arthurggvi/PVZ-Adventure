## 成功吞噬的额外奖励和四转生成；不持有已经消耗的植物实例。
extends RefCounted

const Visual = preload("res://scripts/adventure/research/grave_buster_visual.gd")
const RICH_COUNT := &"grave_buster_rich_count"
const P := CharacterRegistry.PlantType
const Z := CharacterRegistry.ZombieType
const ALLIES := [Z.Z001Norm, Z.Z003Cone, Z.Z004PoleVaulter, Z.Z005Bucket, Z.Z006Paper,
	Z.Z007ScreenDoor, Z.Z008Football, Z.Z011Duckytube, Z.Z012Snorkle, Z.Z015Dolphinrider,
	Z.Z019Pogo, Z.Z022Ladder, Z.Z024Gargantuar, Z.Z025Imp, Z.Z026AllStar, Z.Z027Explorer]

static func _active(game: MainGameManager, cell: PlantCell) -> bool:
	return is_instance_valid(game) and is_instance_valid(cell) and game == Global.main_game \
		and not game.is_queued_for_deletion() and game.is_ancestor_of(cell) \
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

## 真实可拾取的阳光，拆为不超过50的小份并交错抛落。
static func sun(game: MainGameManager, origin: Vector2, value: int, foot: Vector2) -> void:
	if value <= 0:
		return
	SoundManager.play_character_SFX(&"Throw1")
	var index: int = 0
	var piece: int = 25 if value <= 150 else 50
	while value > 0:
		var amount: int = mini(value, piece)
		var item: Sun = SceneRegistry.SUN.instantiate()
		item.init_sun(amount, game.suns.to_local(origin))
		game.suns.add_child(item)
		item.scale = Vector2.ONE * clampf(float(amount) / 25.0, 0.5, 1.15)
		var motion: Tween = item.create_tween()
		var dx: float = float((index % 5) - 2) * 39.0
		var landing: Vector2 = game.suns.to_local(foot + Vector2(dx, 25.0 + float(index % 2) * 18.0 + float(index / 5) * 27.0))
		motion.tween_property(item, ^"position", item.position.lerp(landing, 0.52) + Vector2(0.0, -24.0), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		motion.tween_property(item, ^"position", landing, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		item.spawn_sun_tween = motion
		index += 1
		value -= amount

## 额外金币按战场共享计数；原生银币不计入上限。
static func rich(game: MainGameManager, origin: Vector2, foot: Vector2) -> void:
	if not game.allows_profile_battle_rewards():
		return
	var used: int = int(game.get_meta(RICH_COUNT, 0))
	var amount: int = clampi(1000 - used, 0, 5)
	game.set_meta(RICH_COUNT, used + amount)
	for index: int in range(amount):
		game.drop_item_manager.dim_coin.spawn_coin(SceneRegistry.COIN_GOLD, origin,
			foot - origin + Vector2(float(index - 2) * 24.0, 35.0 + float(index % 2) * 18.0))

## 只对实际源卡增加一次完整冷却；不修改未来基础冷却及其他同物种卡。
static func cleanup_penalty(game: MainGameManager, card: Card) -> void:
	if not is_instance_valid(card) or card.is_queued_for_deletion():
		return
	var slots: CardSlotBattle = game.card_manager.card_slot_battle
	if slots == null or slots.cheat_no_cooldown_enabled or not slots.curr_cards.has(card):
		return
	card.queue_next_placement_cooldown_multiplier(2.0)

## 生成在实际水陆兼容的攻击行，不占自然出怪名额。
static func dead(game: MainGameManager, cell: PlantCell) -> void:
	if not _active(game, cell):
		return
	var manager: ZombieManager = game.zombie_manager
	var lane: int = cell.combat_lane
	var choices: Array[int] = []
	for species: int in ALLIES:
		var row_type: CharacterRegistry.ZombieRowType = Global.character_registry.get_zombie_info(species, CharacterRegistry.ZombieInfoAttribute.ZombieRowType)
		if ZombieRow.supports_spawn(row_type, cell.get_spawn_terrain_type()) and manager.can_spawn_zombie_in_lane(species, lane):
			choices.append(species)
	if choices.is_empty():
		return
	var species: CharacterRegistry.ZombieType = choices.pick_random() as CharacterRegistry.ZombieType
	var ally: Zombie000Base = manager.create_norm_zombie(species, manager.all_zombie_rows[lane], {
		Zombie000Base.E_ZInitAttr.Lane: lane,
		Zombie000Base.E_ZInitAttr.CurrZombieRowType: cell.get_spawn_terrain_type(),
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
		Zombie000Base.E_ZInitAttr.StartsHypnotized: true,
	}, cell.get_spawn_global_position(), Callable(), AdventureZombieTierBinding.new(&"tier5"))
	if is_instance_valid(ally):
		Visual.emit(cell, ally.global_position, &"dead")

## 只抽取有完整四转目录的物种；逐阶使用合法选项，不生成无效组合。
static func _random_profile(species: int, stars: int, uid: String) -> PlantSpawnProfile:
	var record := PlantCardInstance.new()
	record.uid = uid
	record.stars = stars
	record.plant_type = species
	for rank: int in range(1, 5):
		var options: Array[Dictionary] = AdventurePromotionCatalog.options(record)
		if options.is_empty():
			return null
		record.set_promotion(rank, str(options.pick_random().id))
	return PlantSpawnProfile.create(record.to_dict(), AdventureResearchBattleEffects.new())

## 等墓碑/临时株的占格事务完成，再复核原地资格；不消费阳光或卡槽。
static func living(game: MainGameManager, cell: PlantCell, stars: int, source_id: int) -> void:
	if not _active(game, cell):
		return
	var tree: SceneTree = game.get_tree()
	await tree.process_frame
	await tree.process_frame
	if not _active(game, cell) or not cell.can_common_plant \
			or is_instance_valid(cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)):
		return
	var species_pool: Array[int] = []
	for book: Dictionary in AdventurePromotionCatalog.BOOKS.values():
		var species: int = int(book.plant_type)
		if int(book.tier) == 4 and species not in species_pool \
				and species not in [P.P012GraveBuster, P.P036CoffeeBean, P.P999Imitater]:
			species_pool.append(species)
	species_pool.shuffle()
	# 生成卡仅存在于战场，不进入永久库存；使用独立规范 UID。
	var uid: String = "PC%06d" % (1000000000000 + source_id % 1000000000000)
	for species: int in species_pool:
		var profile: PlantSpawnProfile = _random_profile(species, stars, uid)
		if profile == null:
			continue
		var base: ResourcePlantCondition = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.PlantConditionResource)
		var condition: ResourcePlantCondition = profile.placement_condition(base)
		if condition == null or condition.is_special_plants or condition.is_purple_card \
				or condition.placement_cells(cell).size() != 1 or condition.uses_companion_slot(cell) \
				or not condition.judge_is_can_plant(cell, species as CharacterRegistry.PlantType):
			continue
		var generated: Plant000Base = cell.create_plant(species as CharacterRegistry.PlantType, false, true, false, false,
				profile, PlantCell.PlacementOrigin.Spawned)
		if is_instance_valid(generated):
			Visual.emit(cell, generated.global_position, &"living")
			return
