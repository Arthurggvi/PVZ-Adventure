## 目标持有的抗火寒冷；两种期限独立于原生冰和火焰解除。
extends Node
class_name AdventureDeepCold

## 同一角色只有一份深寒；多个来源只续时。
const STATUS_NAME: StringName = &"AdventureDeepCold"
## 本状态所属战局；母株离场后控制仍继续。
var _battle: RepeaterShotContext
## 深寒作用的普通僵尸。
var _target: Zombie000Base
## 最近施加者原生允许的僵尸受击状态位。
var _statuses: int
## 剩余抗火减速秒数。
var _slow: float = 0.0
## 剩余抗火冻结秒数。
var _freeze: float = 0.0

## 同一次深寒写入的两个独立期限。未生效的通道为零，不能用减速成功推断冻结成功。
class Result:
	## 本次实际写入的减速剩余秒数。
	var slow: float = 0.0
	## 本次实际写入的完全冻结剩余秒数。
	var freeze: float = 0.0

## 向 [param battle] 中处于 [param statuses] 受击层的 [param target] 提交深寒。
## [param slow_seconds] 和 [param freeze_seconds] 是同时起算的原始秒数。
## [param require_extension] 要求减速超过已有完全冻结窗口。返回是否实际写入任一通道。
static func apply_to(target: Zombie000Base, battle: RepeaterShotContext,
		slow_seconds: float, freeze_seconds: float, statuses: int, require_extension: bool = false) -> bool:
	var result: Result = resolve(target, battle, slow_seconds, freeze_seconds, statuses, require_extension) # 旧调用方只关心是否生效。
	return result.slow > 0.0 or result.freeze > 0.0

## 为 [param battle] 中的 [param target] 同时请求 [param slow_seconds] 秒减速和 [param freeze_seconds] 秒冻结。
## [param statuses] 限制受击层；[param require_extension] 要求减速延长可见控制。
## 返回各通道写入的期限，供命中附伤及技能时长读取，不重复查询韧性或回读状态。
static func resolve(target: Zombie000Base, battle: RepeaterShotContext,
		slow_seconds: float, freeze_seconds: float, statuses: int, require_extension: bool = false) -> Result:
	var result := Result.new() # 被拒绝的通道保持零。
	if not Character000Base.ControlSettlement.eligible(target) or target.is_hypno or battle == null or not battle.is_active() \
			or not battle.game.is_ancestor_of(target) or not target.can_receive_cold() \
			or not is_finite(slow_seconds) or slow_seconds <= 0.0 or not is_finite(freeze_seconds) \
			or (target.curr_be_attack_status & statuses) == 0 or not target.hurt_box_component.is_enabling:
		return result
	var status := target.get_node_or_null(NodePath(STATUS_NAME)) as AdventureDeepCold # 先清旧战局，再合并本次时长。
	if status != null and not status._battle.is_same_battle():
		status.clear()
	var previous: float = status._freeze if status != null else 0.0 # 已折算的冻结余量。
	var previous_slow: float = status._slow if status != null else 0.0 # 减速独立计时。
	var extension: float = CharacterSkillRuntime.cold_duration_for(target) # 每个实际寒冷阶段各延长一次。
	var slow: float = slow_seconds + extension # 与冻结同时起算。
	if freeze_seconds > 0.0 and target.can_cold_freeze():
		if slow_seconds > freeze_seconds:
			slow += extension
		result.freeze = Character000Base.ControlSettlement.hard(target, freeze_seconds + extension, previous)
	if not require_extension or slow > previous or result.freeze > 0.0:
		result.slow = Character000Base.ControlSettlement.soft(target, slow, previous_slow)
	_commit(target, status, battle, statuses, result)
	return result

## 将 [param result] 中实际接纳的通道一次写到 [param target] 的 [param status]。
## [param battle] 和 [param statuses] 决定生命周期。新命中与快照还原共同使用，拒绝时不创建节点。
static func _commit(target: Zombie000Base, status: AdventureDeepCold, battle: RepeaterShotContext,
		statuses: int, result: Result) -> void:
	if result.slow <= 0.0 and result.freeze <= 0.0:
		return
	if status == null:
		status = _attach(target)
	status._battle = battle
	status._statuses = statuses
	if result.slow > 0.0:
		status._slow = result.slow
	if result.freeze > 0.0:
		status._freeze = result.freeze
	target.on_cold_control()
	status._sync()
	status.set_physics_process(true)

## 为 [param target] 附加本角色的状态节点；冷却和来源随节点形成独立生命周期。
static func _attach(target: Zombie000Base) -> AdventureDeepCold:
	var status := AdventureDeepCold.new() # 新角色使用自己的控制节点和时钟。
	status.name = STATUS_NAME
	status._target = target
	target.add_child(status)
	return status

## 保存 [param source] 尚在作用的深寒秒数，保留结算状态位及来源战场。
static func capture(source: Zombie000Base) -> Dictionary:
	var status := source.get_node_or_null(NodePath(STATUS_NAME)) as AdventureDeepCold
	if status == null or (status._slow <= 0.0 and status._freeze <= 0.0):
		return {}
	return {"battle": status._battle, "statuses": status._statuses, "slow": status._slow, "freeze": status._freeze}

## 在 [param target] 独立还原 [param state]，扣除排队所用的 [param elapsed] 秒。
static func restore(target: Zombie000Base, state: Dictionary, elapsed: float) -> void:
	if state.is_empty() or not Character000Base.ControlSettlement.eligible(target) or not target.can_receive_cold():
		return
	var status := target.get_node_or_null(NodePath(STATUS_NAME)) as AdventureDeepCold # 还原时也以目标自身时钟为准。
	var result := Result.new() # 快照余量不重复享受技能延长或受到静态韧性缩时。
	result.slow = Character000Base.ControlSettlement.soft(target, float(state["slow"]) - elapsed,
		status._slow if status != null else 0.0)
	if target.can_cold_freeze():
		result.freeze = Character000Base.ControlSettlement.hard(target, float(state["freeze"]) - elapsed,
			status._freeze if status != null else 0.0, Character000Base.ControlSettlement.Stack.RESTORE)
	_commit(target, status, state["battle"], state["statuses"], result)

## 死亡和魅惑同步撤销控制；菜单暂停由场景树负责。
func _ready() -> void:
	set_physics_process(false)
	_target.signal_character_death.connect(clear)
	_target.signal_character_be_hypno.connect(clear)

## [param delta] 为有效战斗秒；只有控制状态发生改变时更新角色输出。
func _physics_process(delta: float) -> void:
	if _battle.is_active() and is_instance_valid(_target) and not _target.phase_allows_hit():
		return # 相位免伤不清除既有深寒。
	if not _battle.is_active() or not _target.can_receive_cold() \
			or not _target.can_receive_negative_effects() or _target.is_queued_for_deletion() \
			or _target.character_init_type != Character000Base.E_CharacterInitType.IsNorm \
			or not _target.hurt_box_component.is_enabling or (_target.curr_be_attack_status & _statuses) == 0:
		clear()
		return
	var was_frozen: bool = _freeze > 0.0 # 本来源退出时核对是否真正解冻。
	var was_slowed: bool = _slow > 0.0 # 时钟越过零才更新乘色和速度。
	_freeze = maxf(0.0, _freeze - delta) if _target.can_cold_freeze() else 0.0
	_slow = maxf(0.0, _slow - delta)
	if was_frozen != (_freeze > 0.0) or was_slowed != (_slow > 0.0):
		_sync()
		if was_frozen and _freeze == 0.0:
			_target.notify_cold_thaw()
		if _slow == 0.0 and _freeze == 0.0:
			set_physics_process(false)

## 普通换行短暂离树时保留状态，真正离场才释放。
func _exit_tree() -> void:
	if is_instance_valid(_target) and not _target.is_changing_lane:
		clear()

## 阶段结束或角色失效时撤销本状态的全部输出。
func clear() -> void:
	_slow = 0.0
	_freeze = 0.0
	set_physics_process(false)
	if is_instance_valid(_target):
		_sync()

## 把当前独立寒冷控制写入原生速度合成器和身体滤镜。
func _sync() -> void:
	_set_factor(Character000Base.E_Influence_Speed_Factor.DeepColdSlow, 0.5 if _slow > 0.0 else 1.0)
	_set_factor(Character000Base.E_Influence_Speed_Factor.DeepColdFreeze, 0.0 if _freeze > 0.0 else 1.0)
	if is_instance_valid(_target.body):
		_target.body.set_other_color(BodyCharacter.E_ChangeColors.DeepCold,
			Color(0.37, 0.66, 1.0) if _slow > 0.0 or _freeze > 0.0 else Color.WHITE)

## 为 [param factor] 写入有变化的 [param value]，避免重复刷新动画和移动。
func _set_factor(factor: Character000Base.E_Influence_Speed_Factor, value: float) -> void:
	if _target.influence_speed_factors.get(factor, 1.0) != value:
		_target.update_speed_factor(value, factor)
