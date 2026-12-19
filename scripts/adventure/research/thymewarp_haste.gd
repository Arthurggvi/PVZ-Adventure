## 「加速！」的单株时钟。重复施放刷新这一来源，其他行动、无敌和攻速来源各自保留。
extends Node2D

## 同株共享一个时钟，植物历史只读取剩余进度。
const KEY := ^"ThymeWarpHaste"
## 限定本次战场、轮次和阶段。
var _battle: RepeaterShotContext
## 原始目标，死亡后不会把状态移交给下一株。
var _plant: Plant000Base
## 依次保存总秒数、初始倍率、无敌秒数和已流逝战斗秒数。
var _state := Vector4.ZERO
## 只在无敌边界改变原生来源，避免重复刷新受击材质。
var _protected := false

## 给 [param plant] 施加 [param battle] 中的 [param effect]，计时使用战斗秒，不受自身加速影响。
static func grant(plant: Plant000Base, battle: RepeaterShotContext, effect: Dictionary) -> void:
	restore(plant, battle, Vector4(effect.seconds, effect.rate, effect.immunity, 0.0))

## [param plant] 的快照只含标量。未激活时全零，也用于撤回五秒内新获得的加速。
static func capture(plant: Plant000Base) -> Vector4:
	var node := plant.get_node_or_null(KEY) # 已过期的节点不会进入历史。
	return node._state if is_instance_valid(node) and not node.is_queued_for_deletion() else Vector4.ZERO

## 用 [param battle] 的时钟为 [param plant] 恢复 [param state]，复生后按原进度继续，绝不重新赠送完整时长。
static func restore(plant: Plant000Base, battle: RepeaterShotContext, state: Vector4) -> void:
	var node := plant.get_node_or_null(KEY) # 当前植株原有的加速来源。
	if state.x <= state.w:
		if is_instance_valid(node):
			node._finish()
		return
	if node == null:
		node = new()
		node.name = &"ThymeWarpHaste"
		node.process_mode = Node.PROCESS_MODE_PAUSABLE
		node.z_index = 3
		node._plant = plant
		plant.add_child(node)
	node._battle = battle
	node._state = state
	node._publish()

## 临时换格离树时会先撤销来源，重新入树立刻续接剩余时长，避免出现一帧保护空档。
func _enter_tree() -> void:
	if _state.x > _state.w and _battle != null and _battle.is_active() and not _plant.is_death:
		_publish()

## [param delta] 为一次物理步经过的战斗秒。转场时立即撤回，不给续战保留加速。
func _physics_process(delta: float) -> void:
	if not _battle.is_active() or _plant.is_death or _plant.is_queued_for_deletion():
		_finish()
		return
	if not BattlePhasePolicy.execution_open(_battle.game):
		return
	_state.w += delta
	if _state.w >= _state.x:
		_finish()
		return
	_publish()

## 线性衰减行动速率，由角色统一分发至动画、攻击、生产和专属动作计时。
func _publish() -> void:
	_plant.set_action_speedup(get_instance_id(), lerpf(_state.y, 1.0, _state.w / _state.x))
	if _protected != (_state.w < _state.z):
		_protected = _state.w < _state.z
		_plant.hp_component.set_immunity_source(get_instance_id(), _protected)
	queue_redraw()

## 脚下按剩余时间收回的表盘。最初三秒的金色内圈与本来源无敌同步。
func _draw() -> void:
	var left := 1.0 - _state.w / _state.x # 末帧逐渐隐去。
	var hand := _state.w * TAU - PI * 0.5 # 每战斗秒转动一圈。
	draw_set_transform(Vector2(0, -3), 0, Vector2(1.0, 0.42))
	draw_arc(Vector2.ZERO, 29.0, -PI * 0.5, TAU * left - PI * 0.5, 44, Color(0.4, 1.0, 0.85, minf(0.9, left * 4.0)), 2.5, true)
	draw_line(Vector2.from_angle(hand) * 19.0, Vector2.from_angle(hand) * 32.0, Color(0.85, 1, 0.8, minf(1.0, left * 4.0)), 3.0, true)
	if _protected:
		draw_arc(Vector2.ZERO, 24.0, 0, TAU, 40, Color("ffde82"), 2.0, true)

## 同帧重新授予时允许新时钟使用原路径。真正释放前已移除所有倍率。
func _finish() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_inside_tree():
		get_parent().remove_child(self)

## 自然结束、提前回溯和战场卸载共用撤销逻辑。
func _exit_tree() -> void:
	if is_instance_valid(_plant):
		_plant.set_action_speedup(get_instance_id(), 1.0)
		if _protected and is_instance_valid(_plant.hp_component):
			_plant.hp_component.set_immunity_source(get_instance_id(), false)
		_protected = false
