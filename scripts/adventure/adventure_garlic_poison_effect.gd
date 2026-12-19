## 独立蒜毒：共享持续伤害生命周期，每个真实敌人只有一个1秒时钟。
extends AdventurePeriodicDamageEffect


## 与普通中毒、灼烧及玉米中毒完全独立的状态节点。
const NODE_NAME: StringName = &"AdventureGarlicPoisonEffect"
## 每层每跳直接流失的最大本体生命比例。
const FRACTION_PER_STACK: float = 0.02
## 独立绿色乘色；不改写冰冻等状态的通道。
const GARLIC_TINT: Color = Color(0.47,1.0,0.48)
## 本战局累计蒜毒层数，不因重施或来源死亡清空。
var _stacks: int = 0

## [param target] 为实际僵尸，[param stacks] 是本次新增层数，[param on_kill] 接受本状态的实际击杀。
## 首次施加一秒后跳伤，后续叠加不立即结算、不重启时钟。
static func apply_to(target: Character000Base, stacks: int, on_kill: Callable = Callable()) -> bool:
	if stacks<=0 or not is_instance_valid(target) or not (target is Zombie000Base or target is ZB000Base):
		return false
	if target is Zombie000Base and target.retiring_from_battle:
		return false
	if not AdventurePeriodicDamageEffect.grant(target,0.0,on_kill,NODE_NAME,load("res://scripts/adventure/adventure_garlic_poison_effect.gd") as GDScript,true):
		return false
	var effect:Node=target.get_node_or_null(NodePath(NODE_NAME)) # 同一目标唯一的独立状态。
	if effect==null:
		return false
	effect._stacks+=stacks
	effect._set_tint(true)
	return true

## [param target] 的当前有效蒜毒层数；休眠、失效或未施加均返回0。
static func active_stacks(target: Character000Base) -> int:
	if not is_instance_valid(target):
		return 0
	var effect:Node=target.get_node_or_null(NodePath(NODE_NAME)) # 不生成新节点。
	return effect._stacks if effect!=null and effect.is_effect_active() and effect._battle_active() else 0

## 使用整秒独立节拍，不改变普通毒和火焰的0.5秒节拍。
func _tick_seconds() -> float:
	return 1.0

## [param max_hp] 是本体最大生命；按总层数一次取整，不将多层拆为多个受击。
func _base_tick_damage(max_hp: int) -> int:
	return roundi(float(max_hp)*FRACTION_PER_STACK*float(_stacks))

## 明确本体流失沿用项目现有直扣血语义，保留无敌及特殊阶段门槛。
func _tick_direct_health_loss() -> bool:
	return true

## 已附着的蒜毒不能被护卫代承。
func _tick_allows_zombie_transfer() -> bool:
	return false

## [param enabled] 只修改蒜毒本身的绿色颜色因素。
func _set_tint(enabled: bool) -> void:
	if is_instance_valid(_target) and is_instance_valid(_target.body):
		_target.body.set_other_color(BodyCharacter.E_ChangeColors.GarlicPoison,GARLIC_TINT if enabled else Color.WHITE)

## 公共周期状态的死亡、魅惑、跨战局清理都会调用本钩子。
func _on_effect_cleared() -> void:
	_stacks=0
	_set_tint(false)
