extends ResourcePlantCondition
## Only the frozen repair-card recipe may replace its own degraded shell.
var _native: ResourcePlantCondition
var _uid: String

func _init(native: ResourcePlantCondition = null, uid: String = "") -> void:
	_native = native if native != null else ResourcePlantCondition.new()
	_uid = uid
	plant_condition = _native.plant_condition
	place_plant_in_cell = _native.place_plant_in_cell
	required_terrain_tags = _native.required_terrain_tags.duplicate()
	forbidden_terrain_tags = _native.forbidden_terrain_tags.duplicate()

## Explicit replacement claim: the normal placement transaction validates it twice.
func get_upgrade_claims(cell: PlantCell, species: CharacterRegistry.PlantType) -> Array[Dictionary]:
	if not is_instance_valid(cell) or species != CharacterRegistry.PlantType.P031Pumpkin:
		return []
	var shell := cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Shell) as Plant031Pumpkin
	if not is_instance_valid(shell) or not shell.can_repair(_uid):
		return []
	return [{"cell":cell,"slot":CharacterRegistry.PlacePlantInCell.Shell,"plant":shell,"repair":true}]

## Moving or reviving a plant must never consume a live shell.
func judge_relocation_allowed(cell: PlantCell, footprint: Array[PlantCell], plant: Plant000Base, companion: bool) -> bool:
	return _native.judge_relocation_allowed(cell, footprint, plant, companion)

func judge_revival_allowed(cell: PlantCell, species: CharacterRegistry.PlantType) -> bool:
	return _native.judge_revival_allowed(cell, species)
