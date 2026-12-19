## 冻结原生弹药的生产/消费缓冲。待发弹药只占数据，已飞行弹体由原生命周期暂停。
extends Node

const Art = preload("res://scripts/adventure/abandoned_school/phase_payload_art.gd")
const Compact = preload("res://scripts/adventure/abandoned_school/phase_pea_runtime.gd")
const Param = Bullet000NormBase.E_InitParasAttr
const Plan = preload("res://scripts/battle/plant_attack_plan.gd")
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 有界的每物理步创建预算，防止高转职阵容在断讯结束帧一次实例化数千节点。
const RELEASE_PER_STEP: int = 64
## 目标在场容量：常规齐射不改变；超密度时按可用席位投放，并为本胶片周期预留必要的出膛速率。
const LIVE_TARGET: int = 512

var _game: MainGameManager
var _lease: PhaseBattleLease
var _pending: Array[PhaseAttackPayload] = []
var _art: Art
var compact: Compact
var _serial: int = 0
var _validity_ticket: int = -1
var _validity_callback: Callable
## 已消费的前缀只在队列清空/适度压缩时移除，避免每步复制全部剩余弹药。
var _head: int = 0
var released_count: int = 0
var discarded_count: int = 0

## 画布挂到原生弹体容器，与攻击坐标共用同一变换。
func configure(game: MainGameManager, lease: PhaseBattleLease) -> void:
	_game = game
	_lease = lease
	_lease.invalidated.connect(_discard_pending)
	compact = Compact.new()
	add_child(compact)
	compact.configure(game, lease)
	_art = Art.new()
	_art.name = &"SchoolStoredExposure"
	_art.bind_payloads(_pending)
	var container := game.get_node("%Bullets") as Node2D # 父战场的 @onready 尚未运行。
	container.add_child.call_deferred(_art)

## 原生参数字典只复制一次；不能把真实目标引用存进底片。
func enqueue(scene: PackedScene, parameters: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant], aim: PhaseAttackPayload.Aim, entry_y: float = INF) -> bool:
	_lease.synchronize()
	if scene == null or not _lease.is_active(_lease.generation):
		return false
	_art.prepare(scene)
	if not is_instance_valid(_game.bullets):
		return false
	var payload := PhaseAttackPayload.new()
	payload.scene = scene
	payload.parameters = parameters.duplicate()
	payload.parameters.erase(Param.Enemy)
	payload.parameters.erase(Param.EnemyGloPos)
	payload.aim = aim
	payload.entry_y = entry_y
	payload.serial = _serial
	_serial += 1
	_pending.append(payload)
	_art.added(payload.parameters[Param.BulletLane], _head)
	return true

## Presentation may select a shared print material; combat data stays unchanged.
func set_exposure_material(value: ShaderMaterial) -> void:
	_art.set_exposure_material(value)
	compact.set_exposure_material(value)

func suspend_for_round_end() -> void:
	_discard_pending()
	compact.clear()

func pending_count() -> int:
	return _pending.size() - _head

## 共享租约失效时清除原队列和画布，不复制第二套战场身份。
func _discard_pending() -> void:
	discarded_count += pending_count()
	_pending.clear()
	_head = 0
	if is_instance_valid(_art):
		_art.clear()

## 已释放原生弹通过缓冲宿主核对冻结的代数；回调仍在同一战场拥有。
func _validity(ticket: int) -> bool:
	return _lease.is_active(ticket)

## 只在胶片且物理碰撞已恢复时消费；按原生发射顺序，剩余保留到下个物理步。
func release_step(live_count: int, film_seconds_left: float, game_step_seconds: float) -> void:
	_lease.synchronize()
	var ticket: int = _lease.generation
	if not _lease.is_active(ticket):
		return
	var count: int = release_budget(live_count, pending_count(), film_seconds_left, game_step_seconds)
	if count == 0:
		return
	# 每物理步仅构建一次本场合法候选，批量投手/追踪弹共用。
	var candidates: Array[Character000Base] = []
	var candidates_ready: bool = false
	for i: int in range(count):
		var payload: PhaseAttackPayload = _pending[_head]
		if not candidates_ready and payload.aim != PhaseAttackPayload.Aim.FIXED:
			candidates = _target_candidates()
			candidates_ready = true
		# 先消费 FIFO，再执行可能同步认领结算的原生回调，避免访问已清空队列。
		_art.consumed(payload)
		_pending[_head] = null
		_head += 1
		_release(payload, candidates, ticket)
		if ticket != _lease.generation:
			return
		if not _validity(ticket):
			_lease.synchronize()
			if ticket == _lease.generation:
				_discard_pending()
			return
	if _head == _pending.size():
		_pending.clear()
		_head = 0
	elif _head >= 512 and _head * 2 >= _pending.size():
		_pending.assign(_pending.slice(_head))
		_head = 0

## 在场容量为软目标，不是弹药上限。正常情况下最多64发/步；
## 积压时保留足够的平均释放速率，在自然胶片结束前尽量清空。
## [param game_step_seconds] 为实际单步游戏秒，不能与真实时间的物理频率直接相乘。
static func release_budget(live_count: int, pending: int, film_seconds_left: float, game_step_seconds: float) -> int:
	var slots: int = maxi(0, LIVE_TARGET - live_count)
	var remaining_steps: int = maxi(1, floori(maxf(0.0, film_seconds_left) / maxf(0.000001, game_step_seconds)))
	var required: int = ceili(float(pending) / float(remaining_steps))
	return mini(pending, mini(RELEASE_PER_STEP, maxi(slots, required)))

## 只在批次确实需要选择目标时收集候选，纯直射不扫僵尸。
func _target_candidates() -> Array[Character000Base]:
	return _game.plant_target_query.field(_game)

## 在实际执行窗口用共享资格、受击几何和多行契约锁敌。
func _choose_target(payload: PhaseAttackPayload, candidates: Array[Character000Base]) -> Character000Base:
	var params: Dictionary = payload.parameters # 已冻结的原生弹药。
	var origin: Vector2 = _game.bullets.to_global(params[Param.Position]) # 真实发射点。
	var lane: int = params[Param.BulletLane] # 冻结出手行。
	var states: int = params[Param.CanAttackZombieState] # 实际载荷掩码。
	var best: Character000Base
	var score := Vector2(INF,INF) # 先按载荷优先级再按真实受击横坐标。
	for reference: Variant in candidates:
		if not is_instance_valid(reference) or not Query.eligible(reference,states):
			continue
		var target: Character000Base=reference
		var rect: Rect2=Query.bounds(target)
		var x: float=rect.get_center().x
		var priority: float=0.0
		if payload.aim==PhaseAttackPayload.Aim.LOB:
			if not Plan.lane_accepts(_game,target,lane,origin-Vector2(10.0,0.0),1.0,states):
				continue
			priority=2.0 if target.is_in_group(&"lobber_secondary_targets") else 0.0
		else:
			var close: bool=Plan.lane_accepts(_game,target,lane,origin-Vector2(10.0,0.0),1.0,states,210.0)
			priority=0.0 if close else (1.0 if target is Zombie000Base and target.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsSky else 2.0)
		if priority<score.x or (priority==score.x and x<score.y):
			best=target
			score=Vector2(priority,x)
	return best

## 无有效目标时，投手落在同行末格、追踪弹沿原生无目标弹道运行。
func _fallback_landing(lane: int, origin: Vector2) -> Vector2:
	var cells: Array[PlantCell] = _game.board.row_cells(lane)
	if cells.is_empty():
		return origin + Vector2(160.0, 0.0)
	return cells.back().get_spawn_global_position() + Vector2(0.0, -40.0)

func _release(payload: PhaseAttackPayload, candidates: Array[Character000Base], ticket: int) -> void:
	if not _validity(ticket):
		return
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = payload.parameters
	if params.has(Param.NativeStarPlan):
		params[Param.Direction]=params[Param.NativeStarPlan].direction(_game,int(params[Param.NativeStarRay]))
		params.erase(Param.NativeStarPlan) # 真实弹体不持有本轮目标规划。
		params.erase(Param.NativeStarRay)
	if params.has(Param.NativeCactusHighMouth):
		var high: Vector2=params[Param.NativeCactusHighMouth]
		var axis: Vector2=params[Param.Direction]
		var lane: int=params[Param.BulletLane]
		var sky: int=Zombie000Base.E_BeAttackStatusZombie.IsSky
		var sky_candidates: Array[Character000Base]=_game.plant_target_query.lane_targets(_game,lane,high.x,signf(axis.x),sky,-1.0,true)
		if not sky_candidates.is_empty():
			params[Param.Position]=_game.bullets.to_local(high)
			params[Param.CanAttackZombieState]=sky
		else:
			params[Param.CanAttackZombieState]=Zombie000Base.E_BeAttackStatusZombie.IsNorm
		params.erase(Param.NativeCactusHighMouth)
	if payload.aim != PhaseAttackPayload.Aim.FIXED:
		var target: Character000Base = _choose_target(payload, candidates)
		if target != null:
			params[Param.Enemy] = target
			params[Param.EnemyGloPos] = target.hurt_box_component.global_position
			if payload.aim == PhaseAttackPayload.Aim.LOB and target.lane>=0:
				params[Param.BulletLane] = target.lane
		elif payload.aim == PhaseAttackPayload.Aim.LOB:
			params[Param.EnemyGloPos] = _fallback_landing(params[Param.BulletLane], _game.bullets.to_global(params[Param.Position]))
	# 原生无词条弹也获得跨轮次的来源检查；已有自定义门禁不被覆盖。
	if not params.has(Param.AttackValidity) and params.get(Param.AttackSource) == null:
		if _validity_ticket != ticket:
			_validity_ticket = ticket
			_validity_callback = _validity.bind(ticket)
		params[Param.AttackValidity] = _validity_callback
	# 统一执行路由：简单位姿进入集中后端；复杂能力仍使用原生实例。
	if compact.admit(payload, _validity_callback):
		released_count += 1
		return
	var bullet: Bullet000NormBase = RepeaterProjectileFactory.create(params.get(Param.RepeaterKind, &""), params[Param.RepeaterShot]) if params.get(Param.RepeaterShot) != null else payload.scene.instantiate() as Bullet000NormBase
	if bullet == null:
		push_error("Stored native projectile scene is incompatible")
		return
	bullet.init_bullet(params)
	bullet.school_merge_plain_pea_splats = bullet.bullet_type == BulletRegistry.BulletType.Bullet001Pea
	ProjectileRuntime.attach(_game.bullets, bullet)
	if is_finite(payload.entry_y) and bullet is BulletLinear000Base:
		bullet.change_y(payload.entry_y)
	released_count += 1
