## 单个真实巨人的入场约束；只暂管天空阶段，触地后立即恢复原生战斗控制。
extends RefCounted

## 原生完整idle剪辑，天空期间沿用相同姿态而不触发攻击方法轨道。
const IDLE: StringName = &"Zombie_gargantuar_idle"
## 已由ZombieManager登记的真实角色，落地后不随召唤容器销毁。
var actor: Zombie000Base
## 是否已向原生战斗控制交还。
var landed: bool = false
## 本次临时冻结前的根处理模式。
var _process_before: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
## 原生状态机及入场前的启用状态。
var _tree: AnimationTree
## 状态机启用状态只恢复本次暂存的值。
var _tree_active: bool = true
## 天空阶段的原生姿态采样器。
var _player: AnimationPlayer
## 原角色身体，承重变形不改变战斗根或碰撞尺寸。
var _body: Node2D
## 身体初始缩放，落地承重结束后恢复。
var _body_scale: Vector2 = Vector2.ONE
## 身体初始旋转，不覆盖其他原生角色根朝向。
var _body_rotation: float = 0.0
## 被本次Prepare原因暂停的组件及其旧原因值。
var _components: Array[Dictionary] = []
## 真实Area的入场前检测状态；不改碰撞层、阵营或尺寸。
var _areas: Array[Dictionary] = []
## 承重收势结束后不再写身体变换。
var _settled: bool = false

## 传给原生出生函数的树外[param zombie]初始化器；不改HP、等阶、登记或属性结算。
func before_tree(zombie: Zombie000Base) -> void:
	actor = zombie
	_process_before = actor.process_mode
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	actor.hide()

## 在原生完整ready和登记完成的同一调用栈执行；[param index]只决定天空idle错拍。
func freeze_ready(index: int) -> bool:
	if not is_instance_valid(actor) or not actor.is_node_ready():
		return false
	_tree = actor.get_node_or_null("AnimationTree") as AnimationTree
	_player = actor.get_node_or_null("AnimationPlayer") as AnimationPlayer
	_body = actor.body
	if _tree == null or _player == null or _body == null or not _player.has_animation(IDLE):
		return false
	_tree_active = _tree.active
	_tree.active = false
	_body_scale = _body.scale
	_body_rotation = _body.rotation
	for child: Node in actor.find_children("*", "Area2D", true, false): # 保存已由原生ready确定的监测状态。
		var area: Area2D = child as Area2D # 天空期真实碰撞同时关闭。
		_areas.append({"ref": weakref(area), "monitoring": area.monitoring, "monitorable": area.monitorable})
		area.monitoring = false
		area.monitorable = false
	for component: ComponentNormBase in [actor.attack_component, actor.move_component, actor.hurt_box_component]: # 只占用本次准备原因。
		if component == null:
			continue
		var enabled: bool = bool(component.is_enable_factors.get(ComponentNormBase.E_IsEnableFactor.Prepare, true)) # 保留原有同原因状态。
		_components.append({"ref": weakref(component), "enabled": enabled})
		component.disable_component(ComponentNormBase.E_IsEnableFactor.Prepare)
	actor.is_idle = true
	_player.play(IDLE)
	_player.pause()
	_player.seek(float(index) * 0.13, true)
	return true

## [param age]为距触地时刻的秒数；[param point]取共享脚点，[param top]取当前可视域顶部。
func sample(age: float, point: Vector2, top: float) -> void:
	if not is_instance_valid(actor) or actor.is_death or actor.is_queued_for_deletion():
		return
	if not landed:
		var progress: float = clampf(1.0 + age / 0.72, 0.0, 1.0) # 原入场自由落体时段。
		var height: float = maxf(360.0, point.y - top + 250.0) # 从视野外开始，人物身高不参与场景缩放。
		actor.visible = age >= -0.72
		actor.global_position = point - Vector2(0.0, height * (1.0 - progress * progress))
	if landed and not _settled:
		var pressure: float = 1.7 * (1.0 - exp(-maxf(0.0, age) * 35.0)) * exp(-maxf(0.0, age) * 5.2) # 原落地承重包络。
		_body.scale = _body_scale * Vector2(1.0 + pressure * 0.055, 1.0 - pressure * 0.17)
		_body.rotation = _body_rotation - 0.025 * pressure
		if age >= 1.1:
			_restore_body()
			_settled = true

## [param point]为同一真实脚点；只在对应落地cue调用一次，不再创建节点或读取资源。
func land(point: Vector2) -> void:
	if landed or not is_instance_valid(actor) or actor.is_death or actor.is_queued_for_deletion():
		return
	landed = true
	actor.global_position = point
	actor.show()
	actor.is_idle = false
	_player.stop(true)
	_tree.active = _tree_active
	actor.process_mode = _process_before
	for record: Dictionary in _components: # 撤销自己的Prepare原因，其他禁用原因继续生效。
		var component: ComponentNormBase = record.ref.get_ref() as ComponentNormBase # 原组件可先于演员消失。
		if is_instance_valid(component):
			component.change_is_enabling(bool(record.enabled), ComponentNormBase.E_IsEnableFactor.Prepare)
	for record: Dictionary in _areas: # 在原组件的延迟enable之后恢复原生监测资格。
		var area: Area2D = record.ref.get_ref() as Area2D # 不假造新碰撞框。
		if not is_instance_valid(area):
			continue
		var allowed: bool = _area_components_enabled(area) # 仍被睡眠、死亡等原因禁用的组件不恢复碰撞。
		area.set_deferred("monitoring", bool(record.monitoring) and allowed)
		area.set_deferred("monitorable", bool(record.monitorable) and allowed)
	if is_instance_valid(actor.move_component):
		actor.move_component.update_previous_ground_global_x()
	_components.clear()
	_areas.clear()

## [param area]的父组件仍可能受其他原因禁用；只恢复当前真实允许的碰撞。
func _area_components_enabled(area: Area2D) -> bool:
	var node: Node = area.get_parent() # 沿同一演员内部追溯所属组件。
	while node != null and node != actor:
		if node is ComponentNormBase and not (node as ComponentNormBase).is_enabling:
			return false
		node = node.get_parent()
	return true

## 仅撤回仍由入场控制器写入的承重姿态；死亡后的原生尸体不再覆盖。
func _restore_body() -> void:
	if is_instance_valid(actor) and not actor.is_death and is_instance_valid(_body):
		_body.scale = _body_scale
		_body.rotation = _body_rotation

## 取消时回收尚未触地的真演员；已触地者继续由Manager负责战斗和离场。
func release() -> void:
	if is_instance_valid(actor):
		if not landed:
			actor.queue_free()
		else:
			_restore_body()
	actor = null
	_tree = null
	_player = null
	_body = null
	_components.clear()
	_areas.clear()
