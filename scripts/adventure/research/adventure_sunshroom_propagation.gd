## 阳光菇自然成长后的扩散。孢子使用独立伴生名额，月光只生成占用普通种植位的蘑菇。
extends RefCounted
class_name AdventureSunShroomPropagation

## 三转互斥。没有已识别的路线时不生成子株。
enum Mode { NONE, SPORES, MOONLIGHT }

## 来源与孢子子株共用的注册物种。
const SUN_SHROOM: CharacterRegistry.PlantType = CharacterRegistry.PlantType.P010SunShroom
## 孢子每方向最多三格，每次成长最多检查十二个固定逻辑地址。
const MAX_RADIUS: int = 3
## 行列逻辑坐标中的四个正交方向，不使用显示像素或移动平台位置。
const AXES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

## [param source] 刚完成自然成长，[param mode] 是本株冻结的三转路线，[param spore_radius] 只用于孢子扩散。
## 只冻结成长时的战局、原点与配方。物理回调结束后再读取占用，不要求母株仍然存活。
static func spread(source: Plant010SunShroom, mode: Mode, spore_radius: int) -> void:
	var game: MainGameManager = Global.main_game # 来源必须仍登记于当前战场。
	if not MushroomPlantQuery.is_active(source, game) or not source.is_grow or not game.bullets is ProjectileRuntime:
		return
	var profile: PlantSpawnProfile = source.plant_spawn_profile # 孢子直接继承，月光只取星级和转数。
	if profile == null or not profile.matches_plant_type(SUN_SHROOM):
		return
	var lease: PhaseBattleLease = (game.bullets as ProjectileRuntime).current_battle_lease() # 与攻击共用阶段及轮次身份。
	if lease == null or not _can_commit(lease, lease.generation, source.plant_cell):
		return
	match mode:
		Mode.SPORES:
			var radius: int = clampi(spore_radius, 0, MAX_RADIUS) # 限制每次扩散检查的地块数量。
			_commit_spores.call_deferred(lease, lease.generation, source.plant_cell, profile, radius)
		Mode.MOONLIGHT:
			_commit_moonlight.call_deferred(lease, lease.generation, source.plant_cell, profile)

## 沿 [param origin] 的十字方向各扩散至 [param radius] 格，子株继承 [param profile]。
## 每次种植都可能同步触发结算，下一格必须重新确认 [param lease] 的原代数 [param ticket]。
static func _commit_spores(lease: PhaseBattleLease, ticket: int, origin: PlantCell,
		profile: PlantSpawnProfile, radius: int) -> void:
	for axis: Vector2i in AXES: # 四个方向独立，缺格只跳过当前地址。
		for distance: int in range(1, radius + 1): # 从紧邻格开始，不在中心生成。
			if not _can_commit(lease, ticket, origin):
				return
			var target: PlantCell = origin.board.cell_at(origin.row_col + axis * distance) # 只查原点所在棋盘。
			if _same_surface(origin, target) and target.can_host_companion(SUN_SHROOM):
				target.create_plant(SUN_SHROOM, false, true, false, false, profile, PlantCell.PlacementOrigin.Companion)

## 以 [param origin] 为中心，依次等概率选合法格、该格可种的物种、该物种的完整路线。
## [param profile] 提供星级和转数。只准备一株，提交前复核 [param lease] 和 [param ticket]，失败不改抽。
static func _commit_moonlight(lease: PhaseBattleLease, ticket: int, origin: PlantCell,
		profile: PlantSpawnProfile) -> void:
	if not _can_commit(lease, ticket, origin):
		return
	var targets: Array[PlantCell] = [] # 满场时不枚举转职路线，也不消耗随机数。
	for cell: PlantCell in origin.board.neighbors(origin): # 与唤醒光环共用棋盘邻接关系。
		if _moonlight_cell(origin, cell):
			targets.append(cell)
	if targets.is_empty():
		return
	var routes: Dictionary[int, Array] = AdventurePromotionCatalog.routes_by_species(
		MushroomPlantQuery.SPECIES, profile.promotion_tier()) # 路线数量不影响物种权重。
	var choices: Dictionary[PlantCell, Array] = _moonlight_choices(targets, routes.keys()) # 每格只入池一次。
	if choices.is_empty():
		return
	var target: PlantCell = choices.keys().pick_random() # 物种多的格子不会更容易被选中。
	var species: CharacterRegistry.PlantType = choices[target].pick_random() as CharacterRegistry.PlantType # 只抽该格合法物种。
	var route: Array[String] = routes[species].pick_random() # 与来源具体分支无关。
	var stars: int = int(profile.snapshot().get("stars", 0)) # 缺省星级沿用卡片快照的零星语义。
	var mushroom: PlantSpawnProfile = _mushroom_profile(species, stars, route) # 临时配方不占库存。
	if mushroom == null:
		return
	var plan: PlantPlacement = PlantPlacement.prepare(target, species, false, true, false, false,
		mushroom, PlantCell.PlacementOrigin.Spawned) # 使用实际转职后的种植条件重新准备。
	if _is_normal_spawn(plan) and _can_commit(lease, ticket, origin) and _moonlight_cell(origin, target):
		plan.commit()

## 对空位 [param targets] 做无副作用预检。[param species_pool] 只含能够达到来源转数的蘑菇。
## 以原生种植条件决定入池资格，随机转职不能通过附着或升级把已有主体的格子变成可选格。
static func _moonlight_choices(targets: Array[PlantCell], species_pool: Array) -> Dictionary[PlantCell, Array]:
	var choices: Dictionary[PlantCell, Array] = {} # 仅保存有合法物种的格子，不在候选阶段构造植物。
	for cell: PlantCell in targets: # 格子能否入池只取决于是否有可种植的物种。
		var eligible: Array[int] = [] # 每种只按自己的地形、承托和占位契约预检一次。
		for species: int in species_pool: # 原生空槽预检与实际提交都使用技能生成来源。
			var quote: PlantPlacement = PlantPlacement.quote(cell, species as CharacterRegistry.PlantType,
				false, false, null, PlantCell.PlacementOrigin.Spawned) # 不安装随机转职或执行入场动作。
			if _is_normal_spawn(quote):
				eligible.append(species)
		if not eligible.is_empty():
			choices[cell] = eligible
	return choices

## [param plan] 必须独占一个普通种植位，不能变成附着基座、替换或消耗前置。
static func _is_normal_spawn(plan: PlantPlacement) -> bool:
	return plan != null and plan.slot == CharacterRegistry.PlacePlantInCell.Norm and plan.footprint.size() == 1 \
			and not plan.is_companion_placement() and plan.claims.is_empty()

## [param target] 须在 [param origin] 周围九宫格内，避开主体与独立伴生株。承托和壳层交给放置事务。
static func _moonlight_cell(origin: PlantCell, target: PlantCell) -> bool:
	if not _same_surface(origin, target):
		return false
	var offset: Vector2i = (target.row_col - origin.row_col).abs() # 显式拓扑也不能跨出九宫格。
	return offset.x <= 1 and offset.y <= 1 \
			and not is_instance_valid(target.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)) \
			and target.first_companion_plant() == null

## 将 [param species]、[param stars] 和按阶排列的 [param route] 冻结为独立临时卡，不关联真实卡槽。
static func _mushroom_profile(species: CharacterRegistry.PlantType, stars: int, route: Array[String]) -> PlantSpawnProfile:
	var card := PlantCardInstance.new() # 最终链和星级由同一出战适配器校验。
	card.uid = AdventureBattleAdapter.TEMPORARY_SOURCE_UID
	card.plant_type = species
	card.stars = stars
	for index: int in route.size(): # 路线从零索引，转职从一阶起。
		if not card.set_promotion(index + 1, route[index]):
			return null
	return AdventureBattleAdapter.profile_for(card.save_snapshot())

## [param target] 必须是与 [param origin] 同平台的其他有效地块。
static func _same_surface(origin: PlantCell, target: PlantCell) -> bool:
	return target != origin and origin.board.contains_cell(target) and Global.main_game.is_ancestor_of(target) \
			and target.board_definition.surface_id == origin.board_definition.surface_id

## [param lease] 统一核对 [param ticket] 对应的战场、棋盘、阶段与轮次，另排除暂停结算和已失效的 [param origin]。
static func _can_commit(lease: PhaseBattleLease, ticket: int, origin: PlantCell) -> bool:
	return lease.is_active(ticket) and Global.main_game.board.contains_cell(origin) and Global.main_game.is_ancestor_of(origin) \
			and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false) \
			and not TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.AdventureContinue, false)
