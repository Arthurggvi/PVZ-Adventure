## 附魔空间事务；复用真实弹体碰撞、范围查询及原生位移，不直接写敌人坐标或扣血。
extends RefCounted
class_name RiftAffixTrajectory

## 本场事件门面。
var _p: RiftAffixProgram

## [param program] 当前战场。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## [param event] 区域反应或状态传播；只走原生受击框范围。
func area(event: Dictionary) -> void:
	var shot: Dictionary=event.shot
	var targets: Array[Character000Base]=_p.targets.nearby(event.point,float(event.radius),int(shot.statuses),event.get("excluded",{}))
	if event.affix_event=="spread":
		var count: int=int(event.count)
		for target: Character000Base in targets:
			if count<=0:
				break
			if _p.hits.apply_portable(target,event.spec,shot):
				count-=1
		return
	var scope: CombatHitScope=CombatHitScope.for_cause(int(event.get("cause",CombatHitScope.DeathCause.NORMAL)) as CombatHitScope.DeathCause)
	scope.hit_tags=CombatHitScope.HitTag.EXPLOSION | CombatHitScope.HitTag.AREA # 与火焰死因独立。
	var source: Dictionary=RiftAmmoImpact.secondary_source(shot)
	for target: Character000Base in targets:
		RiftAmmoImpact.apply_reported(target,int(event.damage),BulletRegistry.AttackMode.Norm,scope,source,_p.receive_hit)
	_p.art.emit_fx("seed",event.point,event.point,float(event.radius))

## [param event] 已冻结聚拢或延续推移，原生免控及位移来源仍然有效。
func displace(event: Dictionary) -> void:
	var target: Zombie000Base=event.target.get_ref() as Zombie000Base
	if is_instance_valid(target) and not target.is_hypno and is_instance_valid(target.move_component):
		target.move_component.apply_forced_displacement(Vector2(float(event.offset),0),0.2)
