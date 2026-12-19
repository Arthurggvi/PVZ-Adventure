## TMC-507 单株纯数据快照；不保留实体、贴图或动画节点引用。
extends RefCounted
class_name ClockmakerPlantState

## 恢复前优先沿用原活体，死者只在真正施放时构造。
var identity: int
## 稳定地块及真实覆盖范围。
var cell_id: StringName
var footprint: Array[StringName] = []
## 原物种、模仿者与伴生占位。
var species: int
var slot: int
var companion: bool
var imitater: bool
## 已冻结的出战卡配方，不复制背包或读档。
var profile: PlantSpawnProfile
## 现有物种存档协议与真实生命、护甲状态。
var saved: Dictionary
var max_health: int
var armor: int
## 原生攻击/生产时钟及特殊物种的少量动作字段。
var clocks: Dictionary = {}
var special: Dictionary = {}

## 捕获 [param plant] 和已缓存的原生 [param paths]，不递归扫描场景。
static func capture(plant: Plant000Base, paths: Array[NodePath]) -> ClockmakerPlantState:
	var result := ClockmakerPlantState.new()
	result.identity = plant.get_instance_id()
	result.cell_id = plant.plant_cell.cell_id
	result.species = plant.spawn_species_id()
	result.imitater = plant is Plant999Imitater
	result.profile = plant.plant_spawn_profile
	result.saved = plant.gat_save_game_data_plant()
	result.max_health = plant.hp_component.max_hp
	var health: HpComponentPlant = plant.hp_component as HpComponentPlant
	result.armor = health.bonus_armor if health != null else 0
	for key: int in plant.plant_cell.plant_in_cell:
		if plant.plant_cell.plant_in_cell[key] == plant:
			result.slot = key
			break
	result.companion = plant.plant_cell._companion_plants.get(int(plant.plant_type)) == plant
	if result.companion:
		result.slot = CharacterRegistry.PlacePlantInCell.Norm
	for cell: PlantCell in plant.battle_placement_cells:
		result.footprint.append(cell.cell_id)
	for path: NodePath in paths:
		var timer: Timer = plant.get_node_or_null(path) as Timer
		if is_instance_valid(timer):
			result.clocks[path] = _timer_state(timer)
	if plant is Plant007Chomper:
		result.special["chewing"] = plant.is_chewing
	elif plant is Plant048CobCannon:
		result.special["cob_ready"] = plant.is_bullet
		result.special["cob_charge"] = plant.is_charge
		result.special["cob_timer"] = _timer_state(plant.charge_cd_timer)
	var producer: CreateSunComponent = CreateSunComponent.for_plant(plant)
	if producer != null:
		result.special["production_growth"] = producer._production_growth_bonus
	return result

## 只记录原生植物自有的计时器；排除后附状态、特效及其他角色的时钟。
static func timer_paths(plant: Plant000Base) -> Array[NodePath]:
	var paths: Array[NodePath] = []
	for node: Node in plant.find_children("*", "Timer", true, false):
		if node.owner != plant:
			continue
		if node is SpeedTimer and (node.get_parent() is AttackComponentBulletBase or node.get_parent() is CreateSunComponent or node.get_parent() is MagnetComponent or node == plant.get_node_or_null("ChewTimer")):
			paths.append(plant.get_path_to(node))
	return paths

## [param timer] 的正常速度剩余量；不保存历史动画帧。
static func _timer_state(timer: Timer) -> Vector3:
	if not is_instance_valid(timer):
		return Vector3.ZERO
	if timer is SpeedTimer:
		return Vector3(timer.get_base_time_left(), timer.base_wait_time, 1.0 if timer.manual_paused else 0.0)
	return Vector3(timer.time_left, timer.wait_time, 1.0 if timer.paused else 0.0)

## 攻击时钟由当前战场的索敌与行动许可决定是否运行；历史只提供冷却进度。
## [param attack] 为原生攻击组件，[param timer] 为其主攻击时钟，[param state] 为历史基础秒数。
static func _restore_attack_timer(attack: AttackComponentBulletBase, timer: SpeedTimer, state: Vector3) -> void:
	# 回溯只恢复植物，僵尸及当前战场相位不回溯。显式复核当前目标，
	# 不能等待索敌组件在目标身份未变时重新发出开火信号。
	var gate: DetectComponent = attack.attack_gate_detector() # 包括使用共享全屏检测的追踪武器。
	if is_instance_valid(gate) and attack.is_enabling:
		var target_available: bool = gate.judge_is_have_enemy() # 复用当前原生查询，不恢复历史目标引用。
		if attack.is_attack_factors.get(AttackComponentBase.E_IsAttackFactors.RayEnemy, false) != target_available:
			attack.update_is_attack_factors(target_available, AttackComponentBase.E_IsAttackFactors.RayEnemy)
		else:
			attack.refresh_phase_permissions()
	else:
		attack.refresh_phase_permissions()
	# 历史空闲不能关闭当前有效的攻击；历史正在攻击也不能重新开启当前被禁止的攻击。
	# 一次性计时与配方调度器具有独立相位/请求状态，不能单独覆写其原生时钟。
	if timer.is_stopped() or state.x <= 0.0 or timer.one_shot or attack.cadence != null:
		return
	var period: float = timer.base_wait_time # 当前技能、配方、持续攻击所确定的完整基础周期。
	timer.start_scaled(clampf(state.x, 0.001, period))
	timer.base_wait_time = period
	# 保留当前手动暂停、冻结、相位暂停及攻速来源，不恢复历史的许可状态。

## 复用当前攻速、冻结与正常周期；攻击时钟必须经由原生攻击许可恢复。
static func _restore_timer(timer: Timer, state: Vector3) -> void:
	if not is_instance_valid(timer) or state.y <= 0.0:
		return
	var attack: AttackComponentBulletBase = timer.get_parent() as AttackComponentBulletBase # 原生攻击时钟的所有者。
	if attack != null and timer == attack.bullet_attack_cd_timer:
		_restore_attack_timer(attack, attack.bullet_attack_cd_timer, state)
		return
	if state.x <= 0.0:
		timer.stop()
		return
	if timer is SpeedTimer:
		timer.start_scaled(maxf(0.001,state.x))
		timer.base_wait_time = state.y
		timer.manual_paused = state.z > 0.0
	else:
		var period: float = timer.wait_time
		timer.start(maxf(0.001,state.x))
		timer.wait_time = period
		timer.paused = state.z > 0.0

## [param plant] 是否仍为历史原株、原占位及相同物种阶段，允许仅恢复血量而非重建。
func keeps(plant: Plant000Base) -> bool:
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion() or plant.spawn_species_id() != species or plant.plant_cell.cell_id != cell_id:
		return false
	if plant.battle_placement_cells.size() != footprint.size() or (plant is Plant999Imitater) != imitater:
		return false
	for cell: PlantCell in plant.battle_placement_cells:
		if not footprint.has(cell.cell_id):
			return false
	var current: Dictionary = plant.gat_save_game_data_plant()
	for key: Variant in current:
		if key != "curr_hp" and current[key] != saved.get(key):
			return false
	for key: Variant in saved:
		if key != "curr_hp" and saved[key] != current.get(key):
			return false
	return true

## [param board] 上预构造需复生或重建的单株。当前地形/结构不得被回溯覆盖。
func prepare(board: BoardRuntime) -> PlantPlacement:
	var cell: PlantCell = board.cell_by_id(cell_id)
	if not is_instance_valid(cell) or cell.has_planting_block():
		return null
	var plan: PlantPlacement = PlantPlacement.prepare(cell, species as CharacterRegistry.PlantType,
		imitater, false, bool(saved.get("is_imitater_material",false)),false,profile,PlantCell.PlacementOrigin.SaveRestore)
	if plan == null or not plan.prepare_saved_state(saved) or plan.footprint.size() != footprint.size():
		return null
	for target: PlantCell in plan.footprint:
		if not footprint.has(target.cell_id) or is_instance_valid(target.crater) or is_instance_valid(target.pot) or is_instance_valid(target.tombstone) != plan.condition.requires_tombstone:
			return null
	plan.slot = slot as CharacterRegistry.PlacePlantInCell
	plan.restored_companion = companion
	# 生命阈值和最大生命来自同一历史状态，而非当前配方重新推算。
	var hp: HpComponent = plan.plant.get_node("HpComponent") as HpComponent
	if hp.max_hp != max_health:
		var stages: HpStageChangeComponent = plan.plant.get_node_or_null("HpStageChangeComponent") as HpStageChangeComponent
		if stages != null:
			stages.set_spawn_max_health(max_health)
		else:
			hp.set_spawn_max_health(max_health)
	return plan

## [param plant] 已经完成原生占位及配方恢复；只恢复历史可序列化战斗数据。
func apply(plant: Plant000Base) -> void:
	var health: HpComponentPlant = plant.hp_component as HpComponentPlant
	plant.hp_component.max_hp = max_health
	plant.hp_component.curr_hp = int(saved["curr_hp"])
	plant.hp_component.signal_hp_loss.emit(plant.hp_component.curr_hp,false)
	if health != null and health.bonus_armor != armor:
		health.bonus_armor = armor
		health.bonus_armor_changed.emit(armor)
		health._update_armor_label()
	for path: NodePath in clocks:
		_restore_timer(plant.get_node_or_null(path) as Timer, clocks[path])
	if plant is Plant007Chomper:
		plant.is_bite = false
		plant.is_chewing = bool(special.get("chewing",false))
	elif plant is Plant048CobCannon:
		plant.is_attack = false
		plant.is_bullet = bool(special.get("cob_ready",true))
		plant.is_charge = bool(special.get("cob_charge",false))
		_restore_timer(plant.charge_cd_timer, special.get("cob_timer",Vector3.ZERO))
	var producer: CreateSunComponent = CreateSunComponent.for_plant(plant)
	if producer != null:
		producer._production_growth_bonus = int(special.get("production_growth",0))
