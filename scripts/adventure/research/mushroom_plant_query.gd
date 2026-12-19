## 蘑菇物种与实际在场查询；光环和群落共用，不以当前睡眠状态辨认物种。
extends RefCounted
class_name MushroomPlantQuery

## 统一物种目录：按实际物种分类，与是否日眠、是否拥有攻击组件无关。
## 光环、咖啡、月光随机繁殖、裂隙菌群均消费同一目录。
const SPECIES: Array[int] = [
	CharacterRegistry.PlantType.P009PuffShroom,
	CharacterRegistry.PlantType.P010SunShroom,
	CharacterRegistry.PlantType.P011FumeShroom,
	CharacterRegistry.PlantType.P013HypnoShroom,
	CharacterRegistry.PlantType.P014ScaredyShroom,
	CharacterRegistry.PlantType.P015IceShroom,
	CharacterRegistry.PlantType.P016DoomShroom,
	CharacterRegistry.PlantType.P025SeaShroom,
	CharacterRegistry.PlantType.P032MagnetShroom,
	CharacterRegistry.PlantType.P043GloomShroom,
	CharacterRegistry.PlantType.P046GoldMagnet,
	CharacterRegistry.PlantType.P057MagicShroom,
]

## [param plant] 按真实生成物种判断；原生日眠标记兼容后续注册的蘑菇。
static func is_mushroom(plant: Plant000Base) -> bool:
	return is_instance_valid(plant) and (
		SPECIES.has(plant.spawn_species_id()) or plant.native_day_sleep)

## [param plant] 必须仍在 [param game] 的有效地格内，且可以提供战斗词条。
## 保留平台平移和同帧承托重挂的格子身份，不按像素距离重新寻找归属。
static func is_active(plant: Plant000Base, game: MainGameManager) -> bool:
	if not is_instance_valid(plant) or not is_instance_valid(game) \
			or plant.is_death or plant.is_queued_for_deletion() or not plant.is_inside_tree() \
			or game.is_queued_for_deletion() or not game.is_inside_tree() or game != Global.main_game \
			or game.get_tree().current_scene != game or not game.is_ancestor_of(plant) \
			or game.board == null or plant.is_activity_blocked() \
			or plant.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return false
	var cell: PlantCell = plant.plant_cell # 离场与死亡已在上面排除，仅需确认普通层或伴生层仍登记该实例。
	return is_instance_valid(cell) and not cell.is_queued_for_deletion() \
		and cell.board == game.board and cell.contains_plant_entity(plant)

## 统计 [param plant] 在 [param game] 中自身九宫格内的不同蘑菇物种，包含自身。
static func species_count(plant: Plant000Base, game: MainGameManager) -> int:
	if not is_instance_valid(plant) or not is_instance_valid(game) or game.board == null \
			or not is_instance_valid(plant.plant_cell) or plant.plant_cell.board != game.board:
		return 0
	var species: Dictionary[int, bool] = {} # 同种不同卡牌、星级和伴生身份均只计一次。
	for cell: PlantCell in game.board.neighbors(plant.plant_cell): # 邻接查询含中心格并适配移动平台。
		if not is_instance_valid(cell) or cell.is_queued_for_deletion():
			continue
		for target: Plant000Base in cell.living_plants(true): # 已死或真正离场的实体不会被计入。
			if is_mushroom(target):
				species[target.spawn_species_id()] = true
	return species.size()
