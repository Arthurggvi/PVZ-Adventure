## 布阵与一次性灰烬部署的统一事务；真实占用仍由 PlantPlacement/PlantCell 所有。
extends RefCounted
class_name RiftFormationDeployment

## 本场宿主。
var _game: MainGameManager
## 纯数据构筑账本。
var _build: RiftBuildState
## 本场词条及派生事件执行器。
var _effects: RiftCombatEffects

## [param game]、[param build]、[param effects] 均属于同一战斗。
func _init(game: MainGameManager, build: RiftBuildState, effects: RiftCombatEffects) -> void:
	_game = game
	_build = build
	_effects = effects

## [param uid] 独立卡牌，[param cell] 目标格；只准备单格且前五列真实植物。
func prepare(uid: String, cell: PlantCell) -> RiftCombatPlacement:
	return RiftCombatPlacement.prepare(_effects.program,uid,cell)

## 备战阵容只要求原生槽位及承托几何，不创建战斗实体。
func quote(uid: String, cell: PlantCell) -> RiftCombatPlacement:
	return RiftCombatPlacement.quote(_effects.program,uid,cell)

## 全阵容先树外准备，再同步提交；提交失败撤销本批，禁止撤销引爆和亡语。
func commit_formation() -> bool:
	_effects.program.classic.roster.prepare() # 冻结开战继承候选，再准备真实出生配方。
	var plans: Array[RiftCombatPlacement] = [] # 预检不创建任何正式战斗角色。
	# 遍历冻结前阵容中的独立基座。
	for uid: String in _build.formation():
		# 本株预检通过的部署计划。
		var plan: RiftCombatPlacement = prepare(uid, _game.board.cell_by_id(_build.cell_for(uid)))
		if plan == null:
			_effects.program.classic.roster.cancel()
			return false
		plans.append(plan)
	var committed: Array[Plant000Base] = [] # 只撤销此次已提交的真实实体。
	# 同批逐个提交原生计划。
	for plan: RiftCombatPlacement in plans:
		# 已经真实占格的植物。
		var plant: Plant000Base = plan.commit()
		if plant == null:
			_rollback(committed,plans)
			for item: RiftCombatPlacement in plans:
				item.rollback_support()
			_effects.program.classic.roster.cancel()
			return false
		committed.append(plant)
	if not _effects.program.classic.roster.ready_to_start() or not _game.start_mode_battle():
		_rollback(committed,plans)
		for item: RiftCombatPlacement in plans:
			item.rollback_support()
		_effects.program.classic.roster.cancel()
		return false
	_build.frozen_capacity_bonus = _build.effective_capacity() - _build.capacity_limit
	_effects.program.classic.roster.start() # 真实开战后同步献祭，先于首次物理步。
	return true

## [param uid] 未使用灰烬卡，[param cell] 真实空格；扣本场容量与原生占格共同成功。
func cast_ash(uid: String, cell: PlantCell) -> bool:
	if not RiftShotEmitter.is_battle_active(_game) or not bool(_build.base_definition(uid).get("ash", false)) or not _build.cell_for(uid).is_empty():
		return false
	var plan: RiftCombatPlacement = prepare(uid, cell) # 真实地形及占用预检。
	if plan == null or not _build.try_reserve_cast(uid, cell.cell_id):
		return false
	if plan.commit() == null:
		_build.try_deploy(uid, &"") # 仅失败的预留回滚，不退回已使用灰烬卡。
		return false
	return true

## [param plants] 同步提交失败的实体；不发布死亡词条或原生灰烬引爆。
func _rollback(plants: Array[Plant000Base],plans: Array[RiftCombatPlacement]) -> void:
	# 仅撤销本批已提交的真实身份及对应派生登记；原生占格随死亡同步释放。
	for index: int in range(plants.size()-1,-1,-1):
		var plant: Plant000Base=plants[index]
		_effects.program.unregister_prepared(plant,plans[index]._uid)
		if not is_instance_valid(plant):
			continue
		plant.is_can_death_language=false
		plant.death_recording_enabled=false
		plant.character_death_disappear()
