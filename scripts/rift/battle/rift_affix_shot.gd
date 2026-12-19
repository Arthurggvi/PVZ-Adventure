## 统一附魔派生快照，复用 RiftShotEmitter；派生保留固有效果，但不重放基座主弹计数或首发。
extends RefCounted
class_name RiftAffixShot

## [param shot] 冻结母弹。保留原抛射坐标而不保留可能已释放的瞄准实体。
static func replay(shot: Dictionary) -> Dictionary:
	var child: Dictionary = clean(shot) # 完整重放保留基座原发射几何；重新瞄准的派生才清除此数据。
	RiftShotGeometry.copy_release(child,shot)
	return child

## [param shot] 母弹；返回没有主弹执行门闩与特权的独立派生。
static func clean(shot: Dictionary) -> Dictionary:
	var child: Dictionary = RiftShotEmitter.effect_snapshot(shot) # 不保存旧目标强引用。
	child.factor = float(shot.regular_factor)
	child.source = RiftShotEmitter.Source.AFFIX
	child.excluded = []
	# 只保留固有弹药与明确允许继承的命中数值；派生不会重新激活这些指令。
	RiftShotGeometry.clear_route(child)
	for key: String in ["program","spent","bounce_left","home_target","blank_payload","extra_split","stationary_seconds","kill_status","trigger_shot","trigger_ammo"]:
		child.erase(key)
	return child

## [param shot] 母弹，[param game] 当前场景，[param point] 世界出生点，[param heading] 世界方向，[param factor] 普通伤害比例。
static func derive(shot: Dictionary, game: MainGameManager, point: Vector2, heading: Vector2, factor: float = 1.0) -> Dictionary:
	var child: Dictionary = clean(shot)
	child.parameters[Bullet000NormBase.E_InitParasAttr.Position] = game.bullets.to_local(point)
	child.parameters[Bullet000NormBase.E_InitParasAttr.Direction] = game.bullets.global_transform.basis_xform_inv(heading).normalized()
	child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
	child.lobbed = false
	child.damage_mode = int(shot.ammo_damage_mode)
	child.factor = float(shot.regular_factor) * factor
	child.regular_factor = child.factor
	return child

## [param child] 派生，[param game] 战场，[param point] 实际起点，[param target] 真实受击者，[param arc] 是否沿原生抛物线飞行。
static func aim(child: Dictionary, game: MainGameManager, point: Vector2, target: Character000Base, arc: bool) -> void:
	var at: Vector2 = target.hurt_box_component.global_position # 真实受击中心。
	var heading: Vector2 = (at-point).normalized()
	child.parameters[Bullet000NormBase.E_InitParasAttr.Direction] = game.bullets.global_transform.basis_xform_inv(heading)
	child.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane] = target.lane
	child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
	child.range_px = maxf(point.distance_to(at)+float(child.pitch),float(child.range_px))
	child.pierce = false
	child.lobbed = arc
	if arc:
		child.parameters[Bullet000NormBase.E_InitParasAttr.Enemy] = target
		child.parameters[Bullet000NormBase.E_InitParasAttr.EnemyGloPos] = at
	else:
		child["track_target"] = weakref(target)

## [param shot] 单发快照，[param key] 仅执行一次的机制身份。
static func once(shot: Dictionary, key: String) -> bool:
	if not shot.has("spent"):
		shot["spent"] = {}
	if shot.spent.has(key):
		return false
	shot.spent[key] = true
	return true

## [param shot] 当前弹药，[param spec] 可直接移植的固有效果。按身份合并，避免复制自己已有机制。
static func add_payload_effect(shot: Dictionary, spec: Dictionary) -> void:
	if not spec.is_empty() and RiftAmmoRules.find(shot.effects,str(spec.kind)).is_empty():
		shot.effects.append(spec.duplicate(true))

## [param effects] 已冻结固有效果；只返回不需要独立碰撞组件或额外来源的可移植机制。
static func portable_effect(effects: Array) -> Dictionary:
	for spec: Dictionary in effects: # 取定义顺序中的第一项可移植机制。
		if str(spec.kind) in ["slow","fire","butter","chain","slime","parasite","sunder","seed","leech","push"]:
			return spec.duplicate(true)
	return {}
