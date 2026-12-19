## 独立流血状态：同类续时而不重复叠加，沿用正式持续伤害时钟。
extends AdventurePeriodicDamageEffect

## 单个目标的唯一流血节点。
const NODE_NAME: StringName = &"AdventureBleed"
## 每半秒损失最大本体生命的1%，单跳上限20。
const MAX_TICK: int = 20
const HEALTH_FRACTION: float = 0.01

## 对 [param target] 授予 [param seconds] 秒流血，[param on_kill] 与 [param source] 冻结来源。
static func apply_to(target: Character000Base, seconds: float, on_kill: Callable, source: Dictionary) -> bool:
	return AdventurePeriodicDamageEffect.grant(target, seconds, on_kill, NODE_NAME,
		load("res://scripts/adventure/adventure_bleed_effect.gd"), false, source)

## 流血独立比例；不影响灼烧和中毒的公共基础数值。
func _max_health_fraction() -> float:
	return HEALTH_FRACTION

## 按 [param max_hp] 计算本体损失，保留高生命目标的单跳上限。
func _base_tick_damage(max_hp: int) -> int:
	return mini(MAX_TICK, super(max_hp))

## 流血已附着实际承伤者，后续不再次向护卫转移。
func _tick_allows_zombie_transfer() -> bool:
	return false

## 本体伤口不通过装备防具或临时护甲反复分流。
func _tick_direct_health_loss() -> bool:
	return true
