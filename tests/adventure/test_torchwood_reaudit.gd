## 第二轮专项回归：代伤、实际命中回执、无效化、变形再经过及转职投手。
extends "res://tests/adventure/test_torchwood_promotions.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("torchwood-audit"), "isolated test save"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _redirected_splash()
		await _zero_and_rejected()
		await _disabled_torch()
		await _loki_once()
		await _promoted_melon()
	print("TORCHWOOD_REAUDIT_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _points(target: Character000Base) -> float:
	var effect: AdventureDetonationChargeEffect = target.get_node_or_null("AdventureDetonationChargeEffect")
	return effect._points if effect != null else 0.0

## 直击和两名范围目标经同一护卫承伤；状态仅在真实接收者处登记一次。
func _redirected_splash() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0, 2, ["scorch","detonate"])
	var direct: Zombie000Base = _zombie(NORM, 0, 4)
	var near: Zombie000Base = _zombie(NORM, 0, 4)
	var protector: Zombie000Base = _zombie(CharacterRegistry.ZombieType.Z003Cone, 1, 5)
	await _frames(3)
	var center: Vector2 = direct.hurt_box_component.hurt_box_real.global_position
	near.global_position += center + Vector2(43,0) - near.hurt_box_component.hurt_box_real.global_position
	for member: Zombie000Base in [direct,near]:
		(member.hp_component as HpComponentZombie).damage_transfer.set_source(protector.get_instance_id(),protector,1000.0)
	var protector_before: int = protector.hp_component.get_all_hp()
	_check((direct.hp_component as HpComponentZombie).damage_transfer.select_protector(direct) == protector, "actual protector eligible")
	var bullet: Bullet000NormBase = _shot(FIRE,center + Vector2(-70,0),direct.lane)
	torch.capture_infusion().grant(bullet)
	await _frames(22)
	var loss: int = protector_before - protector.hp_component.get_all_hp()
	_check(loss >= 56,"protector receives direct and splash")
	_check(direct.hp_component.curr_hp == 10000 and near.hp_component.curr_hp == 10000,"original contacts not damaged")
	_check(is_equal_approx(_points(protector), 0.5) and _points(direct) == 0.0 and _points(near) == 0.0,"one detonation point on real recipient")
	_check(protector.has_node("AdventureBurnEffect") and not near.has_node("AdventureBurnEffect"),"burn follows real recipient")
	print("REDIRECT loss=",loss," points=",_points(protector))
	await _remove_shots()
	await _clear()

## 过火附加状态要求实际扣血；免伤与重复回执均不能白送引爆点数。
func _zero_and_rejected() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,2,["scorch","detonate"])
	var target: Zombie000Base = _zombie(NORM,0,5)
	await _frames(3)
	target.hp_component.damage_immune = true
	var bullet: Bullet000NormBase = _shot(GREEN,Vector2(-500,-500),target.lane)
	torch.capture_infusion().grant(bullet)
	bullet.attack_once(target)
	_check(target.hp_component.curr_hp == 10000 and _points(target) == 0.0,"invulnerable hit gives no torchwood charge")
	var empty: Bullet000NormBase = _shot(GREEN,Vector2(-500,-500),target.lane)
	torch.capture_infusion().grant(empty)
	empty.note_torchwood_receipt({})
	empty.note_torchwood_receipt({"recipient":target,"actual_loss":0,"duplicate_hit":true})
	empty.flush_torchwood_receipts()
	_check(_points(target) == 0.0,"no phantom or duplicate receipt status")
	await _remove_shots()
	await _clear()

## 真实无效化封锁期间穿过火炬，既不点燃也不附加转职。解除后恢复。
func _disabled_torch() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,3,["electrocute","venom"])
	await _frames(3)
	AdventurePlantNullification.grant(torch,123456)
	_check(not torch.can_torch_act() and torch.capture_infusion() == null,"nullification disables flame")
	_shot(GREEN,torch.global_position + Vector2(-65,-37.5),torch.lane)
	await _frames(22)
	var bullet: Bullet000NormBase = _find_shot()
	_check(bullet != null and bullet.bullet_type == GREEN and bullet.torchwood_infusion == null,"disabled torch cannot ignite or infuse")
	await _remove_shots()
	AdventurePlantNullification.release(torch,123456,false)
	_check(torch.can_torch_act() and torch.capture_infusion() != null,"nullification release restores flame")
	_shot(GREEN,torch.global_position + Vector2(-65,-37.5),torch.lane)
	await _frames(22)
	bullet = _find_shot()
	_check(bullet != null and bullet.bullet_type == FIRE and bullet.attack_value == 29,"restored torch ignites and buffs")
	await _remove_shots()
	await _clear()

## 第一株洛基产生真火豆，下一株洛基不能重抽，也不能修改来源。
func _loki_once() -> void:
	var first: Plant023TorchWood = _promoted_torch(0,3,["scorch","detonate","shock","loki"])
	var second: Plant023TorchWood = _promoted_torch(0,5,["electrocute","venom","devour","loki"])
	await _frames(3)
	var root: Bullet000NormBase = _shot(GREEN,first.global_position + Vector2(15,-37.5),first.lane)
	var mark: RefCounted = first.capture_infusion()
	root.apply_torchwood_base() # 正式首次接触先兑现基础点火，再注入洛基；强制抽取仅替代随机结果。
	mark.grant(root)
	_check(Loki.morph(root,6),"loki real fire transformation")
	await _frames(3)
	var result: Bullet000NormBase = _find_shot()
	if _check(result != null and result.bullet_type == FIRE,"loki output exists"):
		var initial: int = result.attack_value
		await _frames(38)
		result = _find_shot()
		_check(result != null and result.bullet_type == FIRE and result.attack_value == initial and result.torchwood_infusion == mark,"second loki cannot transform or amplify")
	await _remove_shots()
	await _clear()

## 投掷弹不能通过原生接触或直接授予入口过火；原生西瓜伤害、溅射仍有效。
func _promoted_melon() -> void:
	var torch: Plant023TorchWood = _promoted_torch(0,2,["scorch","detonate"])
	var direct: Zombie000Base = _zombie(NORM,0,5)
	var near: Zombie000Base = _zombie(NORM,0,5)
	await _frames(3)
	var center: Vector2 = direct.hurt_box_component.hurt_box_real.global_position
	near.global_position += center + Vector2(36,0) - near.hurt_box_component.hurt_box_real.global_position
	var melon: Bullet012Melon = Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet012Melon).instantiate()
	melon.configure_promotion(true,false,false,false)
	melon.init_bullet({
		Bullet000NormBase.E_InitParasAttr.Position:_game.bullets.to_local(center),
		Bullet000NormBase.E_InitParasAttr.BulletLane:direct.lane,
		Bullet000NormBase.E_InitParasAttr.EnemyGloPos:center,
		Bullet000NormBase.E_InitParasAttr.Enemy:direct,
	})
	_game.bullets.add_child(melon)
	melon.set_physics_process(false)
	melon.area_2d_attack.set_deferred("monitoring",false)
	var base_damage: int = melon.attack_value # 未过火的真实伤害。
	_check(not melon.can_receive_native_torchwood() and not torch.accepts_projectile(melon)
		and not torch.needs_projectile_contact(melon), "throwing payload rejected by native contact")
	torch.affect_projectile(melon)
	melon.apply_torchwood_base()
	torch.capture_infusion().grant(melon)
	_check(melon.attack_value == base_damage and not melon.torchwood_base_boosted and melon.torchwood_infusion == null,
		"throwing payload rejected by every native grant path")
	await _frames(3)
	melon.attack_once(direct)
	_check(direct.hp_component.curr_hp < 10000 and near.hp_component.curr_hp < 10000,"real promoted melon direct and splash")
	_check(_points(direct) == 0.0 and _points(near) == 0.0,"promoted melon cannot acquire torchwood statuses")
	print("MELON direct=",10000-direct.hp_component.curr_hp," splash=",10000-near.hp_component.curr_hp)
	await _remove_shots()
	await _clear()
