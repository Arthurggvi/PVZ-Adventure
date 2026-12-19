## 三种吞噬目标使用相同的预检、身份锁定和完成协议。
extends RefCounted

const LOCK := &"grave_buster_target_owner"
const Slot := CharacterRegistry.PlacePlantInCell
const Species := CharacterRegistry.PlantType

static func _unclaimed(target: Node) -> bool:
	return not target.has_meta(LOCK) or not is_instance_id_valid(int(target.get_meta(LOCK)))

static func _alive(target: Character000Base) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_death \
		and not target.is_queued_for_deletion() and is_instance_valid(target.hp_component)

## 墓碑优先，其余目标按照实际格子的归属解析，不以屏幕像素估计列号。
static func select(cell: PlantCell, rules: Dictionary) -> Node:
	if not is_instance_valid(cell) or not cell.is_terrain_planting_allowed():
		return null
	if is_instance_valid(cell.tombstone):
		return cell.tombstone if cell.tombstone.can_be_eaten_by_grave_buster() else null
	if not cell.can_common_plant:
		return null
	if rules.has("grave_recycle"):
		for slot: int in [Slot.Norm, Slot.Shell, Slot.Down, Slot.Float]:
			var plant := cell.plant_in_cell.get(slot) as Plant000Base
			if _alive(plant) and plant.plant_cell == cell and not plant.is_hypno \
					and plant.spawn_species_id() not in [Species.P012GraveBuster, Species.P036CoffeeBean, Species.P999Imitater] \
					and not plant is Plant999Imitater and _unclaimed(plant):
				return plant
	if rules.has("grave_cleanup") and cell.board != null:
		var game: MainGameManager = Global.main_game
		if not is_instance_valid(game) or not game.is_ancestor_of(cell):
			return null
		var best: Zombie000Base
		var nearest: float = INF
		for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d:
			if not valid_zombie(zombie, cell) or not _unclaimed(zombie):
				continue
			var distance: float = absf(zombie.global_position.x - cell.get_spawn_global_position().x)
			if distance < nearest:
				best = zombie
				nearest = distance
		return best
	return null

static func valid_zombie(zombie: Zombie000Base, cell: PlantCell) -> bool:
	return _alive(zombie) and not zombie.is_hypno and not zombie.hp_component.is_damage_immune() \
		and zombie.hp_component.get_all_hp() < 500 \
		and zombie.hp_component.get_all_hp() > 0 and zombie.lane == cell.combat_lane \
		and cell.board != null and cell.board.cell_at_ground_point(zombie.global_position, zombie.lane) == cell

## [param eater] 尝试取得 [param target] 的吞噬归属。对活体独立申请 [param seconds] 秒停步，返回是否取得归属。
static func claim(target: Node, eater: Plant000Base, seconds: float) -> bool:
	if not is_instance_valid(target):
		return false
	if target is TombStone:
		return target.claim_grave_buster(eater)
	if not _unclaimed(target):
		return false
	target.set_meta(LOCK, eater.get_instance_id())
	# 只暂停本次抓住的僵尸；释放时不会清除其他来源的控制。
	if target is Zombie000Base:
		target.apply_action_stop(eater.get_instance_id(), seconds)
	return true

static func owns(target: Node, eater: Plant000Base) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	if target is TombStone:
		return target.owns_grave_buster(eater) and eater.plant_cell.tombstone == target
	if int(target.get_meta(LOCK, 0)) != eater.get_instance_id():
		return false
	if target is Plant000Base:
		return _alive(target) and target.plant_cell == eater.plant_cell and not target.is_hypno \
			and eater.plant_cell.plant_entities().has(target)
	if target is Zombie000Base:
		return valid_zombie(target, eater.plant_cell)
	return false

static func release(target: Node, eater: Plant000Base) -> void:
	if not is_instance_valid(target):
		return
	if target is TombStone:
		target.release_grave_buster(eater)
		return
	if int(target.get_meta(LOCK, 0)) != eater.get_instance_id():
		return
	target.remove_meta(LOCK)
	if target is Zombie000Base:
		target.release_action_stop(eater.get_instance_id())

## 回收使用目标自身冻结配方的费用，不借用玩家另一张同物种卡。
static func refund(target: Plant000Base) -> int:
	var species: CharacterRegistry.PlantType = target.spawn_species_id() as CharacterRegistry.PlantType
	var sun: int = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.SunCost)
	var cooldown: float = Global.character_registry.get_plant_info(species, CharacterRegistry.PlantInfoAttribute.CoolTime)
	if target.plant_spawn_profile != null:
		sun = int(target.plant_spawn_profile.card_stats(sun, cooldown).get("sun_cost", sun))
	return maxi(0, sun) * 2
