## 震击灼烧的目标自有移速来源；只改变移动，原生灼烧节拍和攻击速度保持。
extends Node
class_name JohnBurnHaste

## 同一僵尸复用一个来源，多次灼烧不能把移速倍率重复相乘。
const NODE_NAME: StringName = &"JohnBurnHaste"
## 当前连续灼烧期间的最高移动倍率，防止重力落地覆盖强化震击。
var _speed: float = 1.0
## 接受过震击灼烧的真实僵尸。
var _target: Zombie000Base
## 原生灼烧状态，结束、净化或死亡时本移速来源同步撤销。
var _burn: AdventurePeriodicDamageEffect
## 本节点的倍率是否已写入原生移动组件。
var _applied: bool = false

## [param target] 必须刚被原生灼烧入口接纳，[param speed] 为移动倍率。返回是否成功关联。
static func grant(target: Zombie000Base, speed: float = 1.6) -> bool:
	var burn: AdventurePeriodicDamageEffect = target.get_node_or_null(NodePath(AdventureBurnEffect.NODE_NAME)) as AdventurePeriodicDamageEffect # 不伪造另一套灼烧。
	if burn == null or not burn.is_effect_active() or not is_instance_valid(target.move_component):
		return false
	var effect: JohnBurnHaste = target.get_node_or_null(NodePath(NODE_NAME)) as JohnBurnHaste # 休眠实例只需重新激活，不新增倍率来源。
	if effect == null:
		effect = JohnBurnHaste.new()
		effect.name = NODE_NAME
		effect._target = target
		target.add_child(effect)
	effect._burn = burn
	effect._speed = maxf(effect._speed, speed) if effect._applied else speed
	effect._resume()
	return true

## 目标死亡与魅惑先撤销加速，原生状态自己处理伤害和火焰视觉。
func _ready() -> void:
	set_physics_process(false)
	_target.signal_character_death.connect(_clear)
	_target.signal_character_be_hypno.connect(_clear)

## 大蒜换行等短暂离树后，只为仍然活跃的原生灼烧恢复自己的移动来源。
func _enter_tree() -> void:
	_resume()

## 开启唯一的移动来源，重复授予不重复相乘。
func _resume() -> void:
	if not is_instance_valid(_burn) or not _burn.is_effect_active() or not is_instance_valid(_target) or _target.is_death:
		return
	_target.move_component.set_move_rate_source(get_instance_id(), _speed)
	_applied = true
	set_physics_process(true)

## [param _delta] 沿用场景暂停；每帧只检查本目标现成状态，不遍历场景树。
func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_burn) or not _burn.is_effect_active() \
			or not is_instance_valid(_target) or _target.is_death or _target.is_hypno:
		_clear()

## 撤销本来源并休眠，保留其他冻结、减速和加速；状态节点随目标一起释放。
func _clear() -> void:
	if _applied and is_instance_valid(_target) and is_instance_valid(_target.move_component):
		_target.move_component.set_move_rate_source(get_instance_id(), 1.0)
	_applied = false
	set_physics_process(false)

## 真正离场和临时换行均先移除倍率，重新入树时由原生状态决定是否恢复。
func _exit_tree() -> void:
	_clear()
