## 战场私有相位协议；普通关卡不安装策略，维持原生行为。
extends Node
class_name BattlePhasePolicy

## 逻辑相位与物理执行窗口变化均通过此通知重查缓存；不依赖碰撞区恰好发出进入事件。
signal permissions_changed
## Presentation consumes registration and phase truth without owning combat entities.
signal actor_registered(actor: Character000Base)
signal projectile_registered(bullet: Bullet000NormBase)

## Optional phase surface channels; -1 leaves nonparticipating structures unchanged.
func mist_surface_channel(_actor: Character000Base) -> int:
	return -1

func mist_surface_targets() -> Vector2:
	return Vector2.ZERO
## 目标动作、投射物、非投射物共用当前战局租约。
var battle_lease := PhaseBattleLease.new()

## 登记已经就绪的本场真实角色。
func register_actor(_actor: Character000Base) -> void:
	pass

## 登记已经就绪的本场真实弹体。
func register_projectile(_bullet: Bullet000NormBase) -> void:
	pass

## 是否允许角色开始或提交攻击。
func allows_actor_attack(_actor: Character000Base) -> bool:
	return true

## 主动索敌是与攻击生产不同的权限；无目标生产不得暗中建立真实锁定。
func allows_actor_aim(actor: Character000Base) -> bool:
	return allows_actor_attack(actor)

## 已武装接触载荷的执行许可；不开放角色主动索敌。
func allows_contact_execution(plant: Plant000Base) -> bool:
	return allows_actor_attack(plant)

## 是否允许角色被索敌及承受战斗伤害。
func allows_actor_hit(_actor: Character000Base) -> bool:
	return true

## 原生攻击组件是否可以无目标生产待释放载荷。
func allows_unbound_charge(_attack: AttackComponentBase) -> bool:
	return false

## 可选的原生弹药数据缓冲；返回 false 时沿用原生发射。
func store_native_projectile(_scene: PackedScene, _params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant], _aim: PhaseAttackPayload.Aim, _entry_y: float = INF) -> bool:
	return false

## 已离手的植物攻击是否可以实际执行；正常关卡始终允许。
func allows_attack_execution() -> bool:
	return true

## 非投射攻击允许无目标生产的明确许可。
func allows_unbound_actor_charge(_plant: Plant000Base) -> bool:
	return false

## 独立灰烬、持续场等的已承诺载荷。
func store_committed_attack(_task: PhaseCombatTask) -> bool:
	return false

## 已开始执行的同轮后续载荷，延迟只消费实际执行秒数。
func schedule_committed_followup(_task: PhaseCombatTask,_delay: float) -> bool:
	return false

## 可选的集中双发尾迹及晨星派生执行能力；普通地图保持原生。
func uses_shared_repeater_trails() -> bool:
	return false

func submit_repeater_star(_data: RefCounted) -> bool:
	return false

func set_repeater_exposure_material(_material: ShaderMaterial) -> void:
	pass

## 已经释放的视觉时钟与伤害推进采用同一执行窗口。
func register_execution_participant(_effect: Node) -> void:
	pass

## 既有原生执行器共用查询，不把相位暂停误判为战局失效。
static func execution_open(game: MainGameManager) -> bool:
	return is_instance_valid(game) and (not is_instance_valid(game.battle_phase_policy) or game.battle_phase_policy.allows_attack_execution())

## 相位对迷雾自主移动的独立乘数，不进入角色永久状态。
func mist_move_multiplier(_zombie: Zombie000Base) -> float:
	return 1.0

## 是否由相位接管僵尸的自主直行。
func uses_mist_motion(_zombie: Zombie000Base) -> bool:
	return false

## 迷雾直行后检查独立的进家边界。
func report_mist_step(_zombie: Zombie000Base) -> void:
	pass
