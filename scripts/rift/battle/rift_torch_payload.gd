## 火炬增强只修改已经离手的真实直射主弹。不替换弹种、不复制词条、不增加发射次数。
extends RefCounted
class_name RiftTorchPayload

## [param fraction] 经过火炬的增幅；[param reference] 弹体弱引用；[param shot] 该弹独立运行态快照。
static func augment(fraction: float,reference: WeakRef,shot: Dictionary) -> void:
	var bullet: Bullet000NormBase=reference.get_ref() as Bullet000NormBase
	if not is_instance_valid(bullet) or bullet.is_queued_for_deletion() or bool(shot.get("torch_applied",false)):
		return
	shot["torch_applied"]=true
	bullet.payload_augmentation = Callable() # 一次性经过增强已经兑现，扫掠无需再查询该载荷。
	var factor: float=1.0+fraction
	bullet.scale_projectile_damage(factor)
	bullet.source_damage_multiplier*=factor
	shot.factor=float(shot.factor)*factor
	shot.regular_factor=float(shot.regular_factor)*factor
	if RiftAmmoRules.find(shot.effects,"fire").is_empty():
		shot.effects.append({"kind":"fire"})
	bullet.hit_scope.death_cause=CombatHitScope.DeathCause.FIRE
	bullet.body.modulate*=Color(1.0,0.72,0.43)
	if fraction > 0.0:
		bullet.torchwood_external_boosted = true # 独立基座增强实际兑现后才显示。
		bullet.request_torchwood_heat()
