extends BombComponentBase
class_name BombComponentNorm
## 普通炸弹使用爆炸组件

## 爆炸表现，与伤害筛选独立触发。
@onready var bomb_effect: BombEffectBase = $BombEffect
## 冒险技能的可选结算入口；回调明确返回 false 时交还原版范围与伤害。
var damage_resolver: Callable
## 自带转职执行器的物种可提供已离手、独立于本株的冻结结算。
var phase_resolver_factory: Callable

func capture_phase_blast() -> PhaseBlastTask:
	var task: PhaseBlastTask = PhaseBlastTask.capture(self, bomb_effect)
	if phase_resolver_factory.is_valid():
		return task if phase_resolver_factory.call(task) else null
	if damage_resolver.is_valid():
		var resolver_node := damage_resolver.get_object() as Node
		if not is_instance_valid(resolver_node) or not task.game.bombs.is_ancestor_of(resolver_node):
			return null # 不将依赖母株的未知回调伪装成独立载荷。
		task.resolver = damage_resolver
		task.executor = resolver_node
	return task

## 爆炸特效
func _start_bomb_fx():
	bomb_effect.activate_bomb_effect()

## 将原版区域交给通用植物爆炸结算，转职可接管几何范围和后续效果。
func _bomb_all_enemy():
	if damage_resolver.is_valid():
		var handled: Variant = damage_resolver.call() # 已接管的旧回调仍可不返回值。
		if not handled is bool or handled:
			return
	var projectile: Bullet000Base = owner as Bullet000Base # 投射爆炸与植物引信共用真实生命路由。
	var context: PlantAttackContext = projectile.attack_context if projectile != null else ((owner as Plant000Base).capture_attack_context() if owner is Plant000Base else null)
	CombatExplosion.resolve_plant_blast(area_2d_bomb.get_overlapping_areas(), owner.lane,
		bomb_lane, can_attack_zombie_status, resolved_damage(), is_cherry_bomb, context, boss_blast_damage_cap(), true,
		Callable(), true, projectile, area_2d_bomb.global_position, null,
		int(owner.plant_type) if owner is Plant000Base and is_cherry_bomb else 0)
