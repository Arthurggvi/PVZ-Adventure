extends ResourcePlantCondition
class_name ResourcePlantConditionGraveBuster

## 只种在尚未被吞噬者锁定的真实墓碑上。
func _judge_special_plants_condition(plant_cell: PlantCell) -> bool:
	var grave: TombStone = plant_cell.tombstone
	return is_instance_valid(grave) and grave.can_be_eaten_by_grave_buster() \
		and not is_instance_valid(plant_cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm))
