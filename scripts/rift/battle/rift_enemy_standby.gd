## 正式备战的原生敌人待命边界。实际角色只创建、入树和登记一次。
extends RefCounted
class_name RiftEnemyStandby

## 等阶行为使用同一个开战边界，只有应用了等阶机制的实际实例订阅。
signal activated
## 可原位起步的普通根；原生空降、推冰、冲撞及专属开场仍在导演时钟触发。
const WALK_INS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 11, 20, 22, 25, 27, 31]
## 实例标记只在本场待命期间存在，阻止出生词条提前执行。
const WAITING: StringName = &"rift_waiting_for_start"

## 将 [param entry] 和 [param plan] 按 [param game] 的真实地形提交，使用 [param bind_root] 的冻结规则。
## 返回已登记的原生本体，预检或创建失败时返回 null。
func place(game: MainGameManager, entry: Dictionary, plan: Dictionary, bind_root: Callable) -> Zombie000Base:
	var manager: ZombieManager = game.zombie_manager # 同一原生登记簿持有待命和战斗实例。
	var species: CharacterRegistry.ZombieType = int(entry.species) as CharacterRegistry.ZombieType
	var lane: int = int(entry.lane) # 已冻结的真实攻防行。
	var shared: bool = species == CharacterRegistry.ZombieType.Z039CannonTurret and bool(entry.get("fixed_lane", false))
	if not manager.can_spawn_zombie_in_lane(species, lane, shared):
		return null
	var row: ZombieRow = manager.all_zombie_rows[lane] # 原生行基线在 ready_norm 内只补一次坡度。
	var point: Vector2 = plan.point # 已前移到棋盘内的冻结脚点保持原样。
	if int(plan.column) >= game.board.extent.y:
		var cells: Array[PlantCell] = game.board.row_cells(lane) # 用所在行实际最后一格，兼容缺格和六路水面。
		if cells.is_empty():
			return null
		point = cells.back().get_spawn_global_position()
	var parameters: Dictionary = plan.initial_parameters.duplicate(true) # 包含实际火箭防具及定点运输舰选项。
	parameters.merge({Zombie000Base.E_ZInitAttr.CharacterInitType:Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane:lane, Zombie000Base.E_ZInitAttr.CurrWave:-1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false}, true)
	var tier: StringName = StringName(entry.get("tier", "base")) # 与原技能创建入口同一出生修饰。
	return manager.create_norm_zombie(species, row, parameters,
		Vector2(point.x, row.zombie_create_position.global_position.y), _hold.bind(bind_root),
		AdventureZombieTierBinding.new(tier), null, null, shared)

## [param actor] 仍在树外。先冻结本体与继承处理模式的子节点，再绑定 [param bind_root] 的出生信息。
func _hold(actor: Zombie000Base, bind_root: Callable) -> void:
	var tier: AdventureZombieTierBehavior = actor.get_node_or_null("AdventureTierBehavior") as AdventureZombieTierBehavior
	if tier != null:
		tier.activation_gate = activated
	actor.set_meta(WAITING, actor.process_mode)
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	bind_root.call(actor)

## 玩家成功提交阵容后，解冻 [param waiting] 中仍有效的待命本体弱引用，并启动 [param effects] 内的出生词条。
func activate(effects: RiftCombatEffects, waiting: Array) -> void:
	for reference: WeakRef in waiting: # 沿用导演的预置顺序。
		var actor: Zombie000Base = reference.get_ref() as Zombie000Base # 直接离场或已销毁者不会复生。
		if not is_instance_valid(actor) or not actor.has_meta(WAITING):
			continue
		var previous: Node.ProcessMode = int(actor.get_meta(WAITING)) as Node.ProcessMode # 恢复原处理策略。
		actor.remove_meta(WAITING)
		actor.process_mode = previous
		effects.enemy.activate_staged(actor)
	activated.emit()
