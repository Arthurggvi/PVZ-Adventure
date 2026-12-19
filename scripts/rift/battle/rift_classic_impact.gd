## 冻结附魔的同击伤害计算。接入实际承伤者路由，不以接触到的护卫替代真正受击者。
extends RefCounted
class_name RiftClassicImpact

## [param primary] 原生主伤，[param bonus] 原生附伤，[param target] 真承伤者，
## [param bullet_ref] 本发实际弹体，[param program] 当前事件门面，[param shot] 冻结来源。
static func adjust(primary: int,bonus: int,target: Character000Base,bullet_ref: WeakRef,program: RiftAffixProgram,shot: Dictionary) -> Vector2i:
	var rules: Dictionary=shot.get("classic_impact",{})
	var bullet: Bullet000NormBase=bullet_ref.get_ref() as Bullet000NormBase
	var damage: int=primary
	if is_instance_valid(bullet) and rules.has("sniper"):
		var distance: float=bullet.global_position.distance_to(bullet.start_world_position)
		damage=roundi(damage*(1.0+floorf(distance/maxf(1.0,float(shot.pitch)))*float(rules.sniper)))
	if is_instance_valid(program) and rules.has("focus") and program.classic.firing.focused(str(shot.get("base_uid","")),target):
		damage=roundi(damage*(1.0+float(rules.focus)))
	var extra: int=int(shot.get("classic_flat",0))
	if rules.has("giant"):
		extra+=roundi(target.hp_component.max_hp*float(rules.giant))
	if is_instance_valid(program):
		extra+=program.hits.reworked.bonus(damage,target,shot)
	return Vector2i(damage,bonus+extra)
