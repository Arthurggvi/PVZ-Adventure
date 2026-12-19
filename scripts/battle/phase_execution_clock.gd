## 已承诺攻击的执行时钟：节点、动画、绑定补间及跨帧工作统一暂停。
extends RefCounted
class_name PhaseExecutionClock

var _participants := PhaseParticipantRegistry.new()
var _original_modes: Dictionary[int, Node.ProcessMode] = {}

func configure(host: Node) -> void:
	_participants.configure(host)
	_participants.participant_departed.connect(_restore_departed)

## [param effect] 已归属战场；不能登记普通待机、僵尸攻击或环境节点。
func register(effect: Node, suspended: bool) -> void:
	if not is_instance_valid(effect) or effect.is_queued_for_deletion():
		return
	var identity: int = effect.get_instance_id()
	if _participants.add(effect):
		_original_modes[identity] = effect.process_mode
	_sync_node(effect, suspended)

func _restore_departed(identity: int, node: Node) -> void:
	if _original_modes.has(identity) and is_instance_valid(node) and not node.is_queued_for_deletion():
		node.process_mode = _original_modes[identity]
	_original_modes.erase(identity)

func synchronize(suspended: bool) -> void:
	for node: Node in _participants.living_nodes():
		_sync_node(node, suspended)

func _sync_node(node: Node, suspended: bool) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED if suspended else _original_modes[node.get_instance_id()]


## 普通关卡不引入额外等待；相位战场的跨帧工作只在执行窗口恢复。
static func wait_open(host: Node, shot: RepeaterShotContext) -> bool:
	while is_instance_valid(host) and host.is_inside_tree() and shot.is_active():
		if not host.get_tree().paused and BattlePhasePolicy.execution_open(shot.game):
			return true
		await host.get_tree().physics_frame
	return false

## 普通定时保持原实现；相位参与者使用继承处理模式的物理 Timer，冻结剩余时间。
static func wait_seconds(host: Node, shot: RepeaterShotContext, seconds: float) -> void:
	if not is_instance_valid(shot.game.battle_phase_policy):
		await host.get_tree().create_timer(seconds, false, true).timeout
		return
	var timer := Timer.new()
	timer.one_shot = true
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	host.add_child(timer)
	timer.start(seconds)
	await timer.timeout
	timer.queue_free()
