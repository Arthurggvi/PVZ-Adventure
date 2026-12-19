## 临时友军的出生后战斗时钟：受暂停和阶段门禁控制，不消耗动作速度。
## 只走实体非击杀退场，正常死亡、变形及换场不会再次触发到期表现。
extends Node

const NODE_NAME: StringName = &"AdventureAllyLifetime"
var _battle: RepeaterShotContext
var _remaining: float
var _on_expired: Callable

## [param seconds] 为真实入场后的存续时间；独立于原召唤者生命周期。
static func install(ally: Zombie000Base, battle: RepeaterShotContext, seconds: float,
		on_expired: Callable = Callable()) -> void:
	if not is_instance_valid(ally) or not ally.is_hypno or not is_finite(seconds) or seconds <= 0.0:
		return
	assert(not ally.has_node(NodePath(NODE_NAME)))
	var lifetime = load("res://scripts/adventure/research/adventure_ally_lifetime.gd").new()
	lifetime.name = NODE_NAME
	lifetime._battle = battle
	lifetime._remaining = seconds
	lifetime._on_expired = on_expired
	ally.add_child(lifetime)

func remaining_seconds() -> float:
	return maxf(0.0,_remaining)

func _physics_process(delta: float) -> void:
	var ally := get_parent() as Zombie000Base
	if not is_instance_valid(ally) or ally.is_death or ally.is_queued_for_deletion():
		queue_free()
		return
	if _battle == null or not _battle.is_same_battle():
		ally.retiring_from_battle = true
		ally.queue_free()
		return
	if not BattlePhasePolicy.execution_open(_battle.game):
		return
	_remaining -= delta
	if _remaining > 0.000001:
		return
	# 先使实体失去受击/出手资格，再发送一次性消散表现。
	# 原生 tree_exiting 注销友军，未产生虚假死亡、掉落或亡语。
	set_physics_process(false)
	ally.retiring_from_battle = true
	var callback: Callable = _on_expired
	_on_expired = Callable()
	if callback.is_valid():
		callback.call(ally)
	ally.queue_free()
