## 雷电家族的唯一物种目录；不以单次伤害附带感电推断所属家族。
extends RefCounted

## 模仿者以实际生成物种识别；本株不计入周围植物数量。
const SPECIES: Array[int] = [
	CharacterRegistry.PlantType.P050LightningReed,
	CharacterRegistry.PlantType.P052ElectricPeashooter,
	CharacterRegistry.PlantType.P056Citron,
]

## 判断 [param plant] 的实际物种，兼容后续模仿变形。
static func is_member(plant: Plant000Base) -> bool:
	return is_instance_valid(plant) and SPECIES.has(plant.spawn_species_id())

## 当前有效相邻实体；多格及伴生植物只计一次，重复物种仍按真实株数计。
static func neighbors(plant: Plant000Base, board: BoardRuntime) -> Array[Plant000Base]:
	var result: Array[Plant000Base] = []
	if not is_instance_valid(plant) or board == null or not is_instance_valid(plant.plant_cell) or plant.plant_cell.board != board:
		return result
	var seen: Dictionary[int,bool] = {} # 一株多格植物只有一个贡献身份。
	for cell: PlantCell in board.neighbors(plant.plant_cell,1):
		if not is_instance_valid(cell) or cell.is_queued_for_deletion():
			continue
		for neighbor: Plant000Base in cell.living_plants(true):
			if neighbor == plant or not is_member(neighbor) or neighbor.is_death or neighbor.is_queued_for_deletion() or neighbor.is_activity_blocked() or neighbor.is_hypno != plant.is_hypno:
				continue
			var identity: int = neighbor.get_instance_id()
			if not seen.has(identity):
				seen[identity] = true
				result.append(neighbor)
	return result
