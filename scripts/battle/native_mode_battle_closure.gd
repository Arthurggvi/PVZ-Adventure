## 战果锁定后一次性冻结普通交战实体；死亡 Boss 和环境演出继续原生处理。
extends RefCounted
class_name NativeModeBattleClosure

## [param game] 为刚结束的真实战场。只冻结仍存活的交战实体，不清场、不触发死亡或掉落。
static func freeze_combat(game: MainGameManager) -> void:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	# 普通敌人停在结果锁定时的位置；保留死亡 Boss 的独立演出节点。
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d:
		if is_instance_valid(zombie) and not zombie.is_death:
			zombie.process_mode = Node.PROCESS_MODE_DISABLED
	# 每个地块只读取其真实植物，不依赖场景节点名或重复维护棋盘。
	for row: Array in game.plant_cell_manager.all_plant_cells:
		for cell: PlantCell in row:
			for plant: Plant000Base in cell.living_plants(true):
				if is_instance_valid(plant):
					plant.process_mode = Node.PROCESS_MODE_DISABLED
	# 已生成弹体原地停止，结果界面出现后由场景统一释放。
	if is_instance_valid(game.bullets):
		game.bullets.process_mode = Node.PROCESS_MODE_DISABLED
