## 每张冻结转职卡独立投影合法目标；不改写全局原生种植条件。
extends ResourcePlantCondition
const Targets = preload("res://scripts/adventure/research/grave_buster_targets.gd")
var _rules: Dictionary

func _init(native: ResourcePlantCondition, rules: Dictionary) -> void:
	plant_condition = native.plant_condition
	place_plant_in_cell = native.place_plant_in_cell
	required_terrain_tags = native.required_terrain_tags.duplicate()
	forbidden_terrain_tags = native.forbidden_terrain_tags.duplicate()
	_rules = rules.duplicate(true)

## 非墓碑目标用独立伴生名额，不覆盖目标的原有占格。
func uses_companion_slot(cell: PlantCell) -> bool:
	return is_instance_valid(cell) and not is_instance_valid(cell.tombstone)

func judge_is_can_plant(cell: PlantCell, _species: CharacterRegistry.PlantType, _companion: bool = false) -> bool:
	if not is_instance_valid(cell) or not _terrain_allows_footprint(cell, [cell]):
		return false
	var target: Node = Targets.select(cell, _rules)
	if not is_instance_valid(target):
		return false
	if target is TombStone:
		return not is_instance_valid(cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm))
	return cell.can_host_companion(int(CharacterRegistry.PlantType.P012GraveBuster))

## 临时吞噬动作不能作为无目标尸体被移动或复活。
func judge_relocation_allowed(_cell: PlantCell, _footprint: Array[PlantCell], _plant: Plant000Base, _companion: bool) -> bool:
	return false

func judge_revival_allowed(_cell: PlantCell, _species: CharacterRegistry.PlantType) -> bool:
	return false
