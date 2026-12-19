## 源株依附的目标型动作事务。只在生产窗口武装一份凭证，只在执行窗口兑现。
## 不保存目标；准备不等于索敌、消耗或领取装备。普通关卡不创建此节点。
extends Node
class_name PhaseTargetAction

enum State { EMPTY, PREPARED, EXECUTING }
var state: State = State.EMPTY
var _source: Plant000Base
var _policy: BattlePhasePolicy
var _ticket: int = -1
var _cell: WeakRef
var _ready_check: Callable
var _begin: Callable
var _cancel: Callable
var _cues: Array[Callable] = []
var _used_cues: Dictionary[Callable, bool] = {}
## 空候选不每物理帧重复扫描；进入执行窗口立即重查。
const RETRY_SECONDS: float = 0.05
var _retry_left: float = 0.0
var _tweens: Array[Tween] = []

## 安装原生就绪、执行及取消契约；返回空表示沿用普通战场行为。
static func install(source: Plant000Base, readiness: Callable, begin: Callable, cancel: Callable = Callable()) -> PhaseTargetAction:
	if not is_instance_valid(source.battle_phase_policy):
		return null
	var gate := PhaseTargetAction.new()
	gate.name = &"PhaseTargetAction"
	gate._source = source
	gate._policy = source.battle_phase_policy
	gate._ready_check = readiness
	gate._begin = begin
	gate._cancel = cancel
	source.add_child(gate)
	return gate

func _ready() -> void:
	_policy.permissions_changed.connect(_synchronize)
	_policy.battle_lease.invalidated.connect(_invalidate)
	_source.signal_character_death.connect(_invalidate)

func _source_valid() -> bool:
	return is_instance_valid(_source) and not _source.is_death and not _source.is_queued_for_deletion() \
		and _source.is_inside_tree() and is_instance_valid(_source.plant_cell)

func _valid() -> bool:
	return _source_valid() and is_instance_valid(_policy) and _policy.battle_lease.is_active(_ticket)

func _physics_process(delta: float) -> void:
	if not _source_valid():
		_invalidate()
		return
	if state != State.EMPTY and not _valid():
		_invalidate()
	if state == State.PREPARED and _source.plant_cell != _cell.get_ref():
		finish() # 准备凭证不跨地块迁移。
	if state == State.EMPTY:
		if _policy.allows_unbound_actor_charge(_source) and _ready_check.call():
			_policy.battle_lease.synchronize()
			_ticket = _policy.battle_lease.generation
			if _policy.battle_lease.is_active(_ticket):
				_cell = weakref(_source.plant_cell)
				state = State.PREPARED
		return
	if state == State.PREPARED and _policy.allows_contact_execution(_source) and _ready_check.call():
		_retry_left = maxf(0.0, _retry_left - delta)
		if _retry_left > 0.0:
			return
		_retry_left = RETRY_SECONDS
		state = State.EXECUTING # 在同步伤害和装备回调前占用凭证，禁止重入。
		if not bool(_begin.call()) and state == State.EXECUTING:
			state = State.PREPARED # 无真实目标/未领取成功，凭证不消耗。
	if state == State.EXECUTING and execution_open():
		_flush_cues()

## 只允许已提交的原生动作刻点推进，不改变主动锁敌许可。
func execution_open() -> bool:
	return state == State.EXECUTING and _valid() and _policy.allows_contact_execution(_source)

func holds_animation() -> bool:
	return state == State.EXECUTING and not execution_open()

## 延迟动画方法轨道有可能跨相位边界；保留次序，不吞掉或重复执行刻点。
func admit_cue(cue: Callable) -> bool:
	if _used_cues.has(cue):
		return false
	if execution_open():
		_used_cues[cue] = true
		return true
	if state == State.EXECUTING and _valid() and not _cues.has(cue):
		_cues.append(cue)
	return false

func _flush_cues() -> void:
	while execution_open() and not _cues.is_empty():
		var cue: Callable = _cues.pop_front()
		if cue.is_valid():
			cue.call()

## 真实位移与原生动画共用执行许可；非活动补间不会被重启。
func track_tween(tween: Tween) -> void:
	_tweens.append(tween)
	if not execution_open():
		tween.pause()

func _synchronize() -> void:
	_retry_left = 0.0
	if not _source_valid():
		return
	if state == State.EXECUTING:
		for tween: Tween in _tweens:
			if tween.is_valid():
				if execution_open():
					tween.play()
				else:
					tween.pause()
		_source.refresh_phase_behavior()

## 成功动作结束后才允许下一轮黑白准备；不在胶片连续凭空生产。
func finish() -> void:
	state = State.EMPTY
	_ticket = -1
	_cell = null
	_cues.clear()
	_used_cues.clear()
	_tweens.clear()
	_retry_left = 0.0

func _invalidate() -> void:
	var was_executing: bool = state == State.EXECUTING
	for tween: Tween in _tweens:
		if tween.is_valid():
			tween.kill()
	finish()
	if was_executing and _source_valid() and _cancel.is_valid():
		_cancel.call()
	if _source_valid():
		_source.refresh_phase_behavior()
