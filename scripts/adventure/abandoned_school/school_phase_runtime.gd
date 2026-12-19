## 双相的唯一战斗权威；走片导演不再持有稳定态时钟。
extends BattlePhasePolicy

enum Phase { MONOCHROME, FILM }

signal transition_requested(into_film: bool)
signal phase_changed(phase: Phase)

## 已经正式提交的相位。
var phase: Phase = Phase.MONOCHROME
## 稳定态剩余游戏秒；走片期间不消耗。
var remaining: float = 10.0
## 一次切换事务；禁止连续请求翻转或刷新。
var transitioning: bool = false
## 单调提交代数，供验收和晚到回调核对。
var generation: int = 0
## 本场唯一宿主及稳定态配置。
var _game: MainGameManager
var _mono_seconds: float = 10.0
var _film_seconds: float = 8.0
var _target: Phase = Phase.MONOCHROME
var _committed: bool = false
## 真实角色和弹体按实例登记；离树时撤销，不做全场逐帧扫描。
var _actors := PhaseParticipantRegistry.new()
var _projectiles := PhaseParticipantRegistry.new()
## 等原生物理区域的延迟更新完成后再释放弹体。
var _release_steps: int = 0
## 迷雾移动独立降低20%，不写入僵尸永久移速。
const MIST_MOVE_RATE: float = 0.8
const PayloadBuffer = preload("res://scripts/adventure/abandoned_school/phase_projectile_buffer.gd")
var payload_buffer: PayloadBuffer
const StarRuntime = preload("res://scripts/adventure/abandoned_school/phase_star_runtime.gd")
var star_runtime: StarRuntime
const CombatQueue = preload("res://scripts/adventure/abandoned_school/phase_combat_queue.gd")
var combat_queue: CombatQueue
var _execution_clock := PhaseExecutionClock.new()

## 场景准备阶段配置；所有时长为游戏秒。
func configure(game: MainGameManager, mono_seconds: float, film_seconds: float) -> void:
	_game = game
	_actors.configure(game)
	_projectiles.configure(game)
	_execution_clock.configure(game)
	_mono_seconds = maxf(0.1, mono_seconds)
	_film_seconds = maxf(0.1, film_seconds)
	remaining = _mono_seconds
	battle_lease.configure(game)
	payload_buffer = PayloadBuffer.new()
	add_child(payload_buffer)
	payload_buffer.configure(game, battle_lease)
	star_runtime = StarRuntime.new()
	add_child(star_runtime)
	star_runtime.configure(game,battle_lease)
	combat_queue = CombatQueue.new()
	add_child(combat_queue)
	combat_queue.configure(battle_lease)

## 选卡、结算、暂停或退场均不推进周期。
func is_running() -> bool:
	return is_instance_valid(_game) and _game.is_inside_tree() and not _game.is_queued_for_deletion() \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and not _game._round_end_claimed and not _game.get_tree().paused

## 由战场导演的物理步推进，不创建第二个计时器。
func advance(delta: float) -> void:
	battle_lease.synchronize()
	if not is_running():
		return
	if _release_steps > 0:
		_release_steps -= 1
		if _release_steps == 0 and phase == Phase.FILM:
			_sync_projectiles(false)
			payload_buffer.compact.set_frozen(false)
			star_runtime.set_frozen(false)
			_execution_clock.synchronize(false)
			permissions_changed.emit()
	if allows_attack_execution():
		combat_queue.release_step(delta)
		if is_running():
			payload_buffer.compact.advance(delta)
		if is_running():
			star_runtime.advance(delta)
		if is_running():
			payload_buffer.release_step(_projectiles.count()+star_runtime.count()+payload_buffer.compact.native_budget_count(), _film_seconds if transitioning else remaining, delta)
	if not is_running() or transitioning:
		return
	remaining = maxf(0.0, remaining - maxf(0.0, delta))
	if remaining <= 0.0:
		request_switch()

## 自然到期与真实铲除共用入口。
func request_switch() -> bool:
	if not is_running() or transitioning:
		return false
	_target = Phase.FILM if phase == Phase.MONOCHROME else Phase.MONOCHROME
	transitioning = true
	_committed = false
	transition_requested.emit(_target == Phase.FILM)
	return true

## 原有断讯帧提交；逻辑许可先更新，然后同步原生组件。
func commit(into_film: bool) -> bool:
	if not is_running() or not transitioning or _committed or into_film != (_target == Phase.FILM):
		return false
	phase = _target
	_committed = true
	generation += 1
	if phase == Phase.MONOCHROME:
		_release_steps = 0
		_sync_projectiles(true)
		payload_buffer.compact.set_frozen(true)
		star_runtime.set_frozen(true)
		_execution_clock.synchronize(true)
	else:
		_release_steps = 2
	for node: Node in _actors.living_nodes():
		var actor := node as Character000Base
		if not actor.is_death:
			_sync_actor(actor)
	permissions_changed.emit()
	phase_changed.emit(phase)
	return true

## 走片完整结束后开始新的稳定态时钟。
func settle() -> void:
	if not transitioning or not _committed:
		return
	transitioning = false
	remaining = _film_seconds if phase == Phase.FILM else _mono_seconds

## 取消未完成的切换事务，保留最后一次已提交的战斗相位。
func cancel_transition() -> void:
	payload_buffer.suspend_for_round_end()
	star_runtime.clear()
	var trails: Node = _game.bullets.get_node_or_null("RepeaterSharedTrails") if is_instance_valid(_game) and is_instance_valid(_game.bullets) else null
	if is_instance_valid(trails):
		trails.clear()
	if transitioning:
		remaining = _film_seconds if phase == Phase.FILM else _mono_seconds
	transitioning = false
	_committed = false
	_target = phase

func register_execution_participant(effect: Node) -> void:
	_execution_clock.register(effect, not allows_attack_execution())

func allows_attack_execution() -> bool:
	return phase == Phase.FILM and _release_steps == 0 and is_running()

func allows_unbound_actor_charge(plant: Plant000Base) -> bool:
	return phase == Phase.MONOCHROME and is_running() and not plant.is_death

func store_committed_attack(task: PhaseCombatTask) -> bool:
	return is_running() and not allows_attack_execution() and combat_queue.enqueue(task)

func schedule_committed_followup(task: PhaseCombatTask,delay: float) -> bool:
	return is_running() and combat_queue.enqueue_followup(task,delay)

func mist_surface_channel(actor: Character000Base) -> int:
	if actor is Plant000Base:
		return 0
	return 1 if actor is Zombie000Base or actor is ZB000Base else -1

func mist_surface_targets() -> Vector2:
	return Vector2(1, 0) if phase == Phase.FILM else Vector2(0, 1)

func allows_actor_attack(actor: Character000Base) -> bool:
	if actor is Plant000Base:
		return phase == Phase.MONOCHROME
	if actor is Zombie000Base or actor is ZB000Base:
		return phase == Phase.FILM
	return true

## 植物在黑白可无目标生产，在胶片既不能生产也不能主动锁敌。
func allows_actor_aim(actor: Character000Base) -> bool:
	return not actor is Plant000Base and allows_actor_attack(actor)

func allows_contact_execution(plant: Plant000Base) -> bool:
	return allows_attack_execution() and not plant.is_death and not plant.is_queued_for_deletion()

func allows_actor_hit(actor: Character000Base) -> bool:
	return not (actor is Zombie000Base or actor is ZB000Base) or phase == Phase.FILM

## 无目标生产由攻击组件的载荷契约显式决定。
func allows_unbound_charge(attack: AttackComponentBase) -> bool:
	return phase == Phase.MONOCHROME and attack.owner is Plant000Base \
		and attack.supports_unbound_phase_charge()

## 只在黑白态收取数据；胶片或结算不吞掉原生发射。
func store_native_projectile(scene: PackedScene, params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant], aim: PhaseAttackPayload.Aim, entry_y: float = INF) -> bool:
	return phase == Phase.MONOCHROME and is_running() and payload_buffer.enqueue(scene, params, aim, entry_y)

func mist_move_multiplier(zombie: Zombie000Base) -> float:
	return MIST_MOVE_RATE if uses_mist_motion(zombie) else 1.0

func uses_mist_motion(zombie: Zombie000Base) -> bool:
	return phase == Phase.MONOCHROME and is_running() and not zombie.is_death \
		and not zombie.is_hypno and not zombie.retiring_from_battle

func report_mist_step(zombie: Zombie000Base) -> void:
	if uses_mist_motion(zombie) and is_instance_valid(_game.background_manager):
		_game.background_manager.home.check_phase_breach(zombie)

func register_actor(actor: Character000Base) -> void:
	if _actors.add(actor):
		_sync_actor(actor)
		actor_registered.emit(actor)

## 使用独立原因位，保持睡眠、冻结、死亡等条件。
func _sync_actor(actor: Character000Base) -> void:
	var allow_attack: bool = allows_actor_attack(actor) # 生产/攻击许可。
	var factor := ComponentNormBase.E_IsEnableFactor.BattlePhase # 独立原因。
	if actor is Zombie000Base or actor is ZB000Base:
		if is_instance_valid(actor.hurt_box_component):
			actor.hurt_box_component.change_is_enabling(allows_actor_hit(actor), factor)
	actor.refresh_phase_behavior()
	for child: Node in actor.get_children():
		if child is AttackComponentBase:
			child.change_is_enabling(allow_attack, factor)
			child.refresh_phase_permissions()
		elif child is DetectComponent:
			child.refresh_phase_detection()

func register_projectile(bullet: Bullet000NormBase) -> void:
	if bullet.bullet_camp != CharacterRegistry.CharacterType.Plant:
		return
	if _projectiles.add(bullet):
		bullet.set_phase_suspended(not allows_attack_execution())
		projectile_registered.emit(bullet)

func _sync_projectiles(suspended: bool) -> void:
	for node: Node in _projectiles.living_nodes():
		(node as Bullet000NormBase).set_phase_suspended(suspended)

## 学校专用共享双发尾迹能力。
func uses_shared_repeater_trails() -> bool:
	return true

## 派生星弹使用同一学校战场租约和执行窗口。
func submit_repeater_star(data: RefCounted) -> bool:
	return star_runtime.submit(data)

func set_repeater_exposure_material(value: ShaderMaterial) -> void:
	star_runtime.set_exposure_material(value)
