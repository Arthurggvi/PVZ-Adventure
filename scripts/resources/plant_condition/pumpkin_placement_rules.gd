extends RefCounted
## Classic shell compatibility, shared by preview, placement, relocation and revival.
const Plant = CharacterRegistry.PlantType
const Slot = CharacterRegistry.PlacePlantInCell
const UNSUPPORTED = [Plant.P012GraveBuster, Plant.P020TangleKelp, Plant.P025SeaShroom, Plant.P048CobCannon]

## Check only ordinary planting layers; attached bases and promoted parasite slots
## retain their own independent placement contracts.
static func allows(cell: PlantCell, species: CharacterRegistry.PlantType,
		slot: CharacterRegistry.PlacePlantInCell) -> bool:
	if slot == Slot.Shell:
		for host_slot: CharacterRegistry.PlacePlantInCell in [Slot.Norm, Slot.Imitater]:
			var host: Variant = cell.plant_in_cell.get(host_slot)
			if not is_instance_valid(host):
				continue
			if host.spawn_species_id() in UNSUPPORTED or host.spawn_species_id() == Plant.P031Pumpkin:
				return false
			if not is_instance_valid(host.plant_cell):
				continue
			var condition: ResourcePlantCondition = Global.character_registry.get_plant_info(
				host.spawn_species_id(), CharacterRegistry.PlantInfoAttribute.PlantConditionResource)
			if condition != null and condition.placement_cells(host.plant_cell).size() > 1:
				return false
	elif slot == Slot.Norm and species in UNSUPPORTED:
		var shell: Variant = cell.plant_in_cell.get(Slot.Shell)
		if is_instance_valid(shell):
			return false
		var imitater: Variant = cell.plant_in_cell.get(Slot.Imitater)
		if is_instance_valid(imitater) and imitater.spawn_species_id() == Plant.P031Pumpkin:
			return false
	return true
