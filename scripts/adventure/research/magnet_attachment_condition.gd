## 附着是伴生占用契约，与玩家放置、复生等来源独立。
extends ResourcePlantCondition
const BaseVisual=preload("res://scripts/adventure/research/magnet_base_visual.gd")

func _init(native:ResourcePlantCondition=null)->void:
	if native!=null:
		plant_condition=native.plant_condition
		place_plant_in_cell=native.place_plant_in_cell
		required_terrain_tags=native.required_terrain_tags.duplicate()
		forbidden_terrain_tags=native.forbidden_terrain_tags.duplicate()

## 只有本格实际普通层植物才是宿主；南瓜壳及承托物不是宿主。
static func host_at(cell:PlantCell)->Plant000Base:
	if not is_instance_valid(cell):
		return null
	var host:Plant000Base=cell.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm)
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_death or host.is_queued_for_deletion() or host.is_hypno or host.plant_cell!=cell:
		return null
	return host

func uses_companion_slot(cell:PlantCell)->bool:
	return host_at(cell)!=null

## 以 [param promotion_rank] 转的磁铁配色绘制附着落点。
func create_placement_preview(promotion_rank: int = 0) -> Node2D:
	var preview := BaseVisual.new() # 只绘制基座与静止时的能量灯。
	preview.promotion_rank = promotion_rank
	return preview

func judge_is_can_plant(cell:PlantCell,species:CharacterRegistry.PlantType,_companion:bool=false)->bool:
	if not is_instance_valid(cell) or not cell.can_host_companion(int(species)):
		return false
	return super(cell,species,uses_companion_slot(cell))

func judge_revival_allowed(cell:PlantCell,species:CharacterRegistry.PlantType)->bool:
	# 复生空格中的普通磁力菇不能自动寄生在另一株植物上。
	return super.judge_is_can_plant(cell,species,false)

func judge_relocation_allowed(cell:PlantCell,footprint:Array[PlantCell],plant:Plant000Base,companion:bool)->bool:
	return super(cell,footprint,plant,companion) if companion else super.judge_is_can_plant(cell,plant.plant_type,false)
