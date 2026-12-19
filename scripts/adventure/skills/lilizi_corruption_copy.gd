## 原异常复制行为的无状态执行入口，保持原生成预算与RNG顺序。
extends RefCounted
const Entities=preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")

static func one(context: CharacterSkillContext, rng: RandomNumberGenerator, runtime: Node, enemy: bool, giant: bool=false) -> bool:
	var cells: Array[PlantCell] = context.board.cells()
	if cells.is_empty():
		return false
	var friends: Array[Plant000Base] = CharacterSkillTargetQuery.friendly_plants(context)
	var enemies: Array[Character000Base] = context.hostile_targets(false)
	var original: Plant000Base = friends[rng.randi_range(0, friends.size() - 1)] if not friends.is_empty() else null
	var source: Zombie000Base = enemies[rng.randi_range(0, enemies.size() - 1)] as Zombie000Base if not enemies.is_empty() else null
	var offset: int = rng.randi_range(0, cells.size() - 1)
	for i: int in range(mini(cells.size(), 18)):
		var cell: PlantCell = cells[(offset + i) % cells.size()]
		if not CharacterSkillTargetQuery.is_live_grid_cell(context.board, cell): continue
		if enemy:
			# 额外普通敌方实体沿用原生行、名额及胜负计数，巨人仅走正常普通巨人协议。
			var copied: bool = not giant and source != null and Entities.ZOMBIES.has(int(source.zombie_type)) # 随机生成的敌人没有复制来源。
			var species: int = 24 if giant else (int(source.zombie_type) if copied else Entities.ZOMBIES[rng.randi_range(0, Entities.ZOMBIES.size() - 1)])
			var parameters: Dictionary = {Zombie000Base.E_ZInitAttr.AllowsLootDrops: not copied or source.allows_loot_drops} # 复制体继承原体的掉落资格。
			var zombie: Zombie000Base = context.game.zombie_manager.create_skill_zombie(species as CharacterRegistry.ZombieType, cell.combat_lane,
				cell.get_spawn_global_position().x, source.adventure_tier_id if source != null and not source.adventure_tier_id.is_empty() and not giant else &"base",
				null, Callable(), parameters)
			if zombie != null:
				runtime.infect_actor(zombie, false)
				return true
		elif cell.living_plants().is_empty():
			var species: int = int(original.spawn_species_id()) if original != null and Entities.PLANTS.has(int(original.spawn_species_id())) else Entities.PLANTS[rng.randi_range(0, Entities.PLANTS.size() - 1)]
			var profile: PlantSpawnProfile = AdventureBattleAdapter.delivery_profile_for(original.plant_spawn_profile.snapshot(), 0) if original != null and original.spawn_species_id() == species and original.plant_spawn_profile != null else Entities.profile_for(species, null, rng)
			var plant: Plant000Base = cell.create_plant(species as CharacterRegistry.PlantType, false, true, false, false, profile, PlantCell.PlacementOrigin.Spawned)
			if plant != null:
				runtime.infect_actor(plant, false)
				return true
	return false
