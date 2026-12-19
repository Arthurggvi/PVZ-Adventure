## 玉米中毒共用目标自己的每秒节拍，粒弹命中只叠层。
extends AdventurePeriodicDamageEffect

## 同一目标的独立状态，原版中毒和灼烧仍可共存。
const NODE_NAME: StringName = &"CornPoison"
## 紫罗兰色滤镜，与原有受击、冰冻通道叠乘。
const TINT := Color(1.03, 0.52, 1.08, 1.0)
## 每点生命用 1000 个伤害单位记账，保留不足一点的毒伤。
const DAMAGE_UNITS_PER_HP: int = 10000
## 每层每秒为每点最大本体生命累积5个伤害单位，即0.05%。
const DAMAGE_UNITS_PER_STACK: int = 5
## 玉米中毒最多五层，总计每秒消耗0.25%本体生命。
const MAX_STACKS: int = 5
## 当前有效命中层数。
var stacks: int = 0
## 上一次结算后不足 1 点的基础伤害，以万分之一生命点为单位。
var _damage_remainder: int = 0

## 为 [param target] 增加一层，使用 [param source] 的实际击杀归属。
static func add_hit(target: Character000Base, source: RepeaterShotContext) -> void:
	if not is_instance_valid(target) or target.is_death:
		return
	var active: Variant = target.get_node_or_null(NodePath(NODE_NAME)) # 已在本轮激活的对象直接加一。
	if is_instance_valid(active) and active.is_effect_active() and active._battle_context_active():
		active.stacks = mini(MAX_STACKS, active.stacks + 1)
		if not active._on_kill.is_valid() or active._source_id != source.source_id:
			active._source_id = source.source_id
			active._on_kill = func(casualty: Character000Base) -> void: source.on_kill(casualty)
		return
	var script: GDScript = load("res://scripts/adventure/research/corn_poison.gd") # 前几次命中才需要公共状态构造。
	if AdventurePeriodicDamageEffect.grant(target, 0.0,
			func(casualty: Character000Base) -> void: source.on_kill(casualty), NODE_NAME, script, true):
		active = target.get_node(NodePath(NODE_NAME))
		active._source_id = source.source_id
		active.stacks = 1

## 连续命中同一来源无需每层重新绑定奖励回调。
var _source_id: int = 0

## 活跃期间每个整游戏秒结算一次。
func _tick_seconds() -> float:
	return 1.0

## 每次到点后重新等待一个游戏秒；跨过多个到期点也只在当前物理步结算一次。
func _deal_tick() -> void:
	_until_tick = _tick_seconds()
	super()

## 以 [param max_hp] 和所有有效层数计算本次整数基础伤害，余数留给后续节拍。
func _base_tick_damage(max_hp: int) -> int:
	var accumulated: int = _damage_remainder + max_hp * stacks * DAMAGE_UNITS_PER_STACK # 合并本跳各层和上次的余量。
	@warning_ignore("integer_division")
	var damage: int = accumulated / DAMAGE_UNITS_PER_HP # 只结算已经凑整的部分。
	_damage_remainder = accumulated % DAMAGE_UNITS_PER_HP
	return damage

## 玉米中毒消耗本体生命，仍使用正式受伤及免疫入口。
func _tick_attack_mode() -> BulletRegistry.AttackMode:
	return BulletRegistry.AttackMode.Real

## 粒弹命中时已确定中毒者。跳伤留在该目标身上，避免护卫同秒替多名中毒者受击。
func _tick_allows_zombie_transfer() -> bool:
	return false

## 第一层进入时着色，后续只更新整数层数。
func _on_effect_started() -> void:
	_target.body.set_other_color(BodyCharacter.E_ChangeColors.CornPoison, TINT)

## 状态失效时清除紫色通道、层数和伤害余量。
func _on_effect_cleared() -> void:
	stacks = 0
	_source_id = 0
	_damage_remainder = 0
	if is_instance_valid(_target) and is_instance_valid(_target.body):
		_target.body.set_other_color(BodyCharacter.E_ChangeColors.CornPoison, Color.WHITE)
