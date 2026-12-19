## 五阶潜水能力的真实入水、攻击及再次下潜回归，不手写受击状态或调用 _process。
extends RefCounted

const S := Zombie000Base.E_BeAttackStatusZombie
const F := Character000Base.E_Influence_Speed_Factor
const A := ComponentNormBase.E_IsEnableFactor

static func _speed(z: Zombie012Snorkle) -> float:
	return float(z.influence_speed_factors.get(F.AdventureTierStance,1.0))

static func verify_dive(host: Node,z: Zombie012Snorkle) -> void:
	var dive: AdventureZombieSnorkelDive
	for child: Node in z.get_children():
		if child is AdventureZombieSnorkelDive:
			dive=child
			break
	# 安装为 deferred；等真实出生完成，而不是对展示体直接安装能力。
	if dive==null:
		await host._frames(4)
		for child: Node in z.get_children():
			if child is AdventureZombieSnorkelDive:
				dive=child
				break
	host.check(dive!=null,"snorkel typed behavior attached to real battle actor")
	if dive==null:
		return
	var hp: HpComponentZombie=z.hp_component as HpComponentZombie
	var submerged: bool=await host._until(func():return z.is_swimming and z.curr_be_attack_status==S.IsDownPool and is_equal_approx(_speed(z),1.5),300)
	host.check(submerged,"fifth snorkel actually submerges with 50 percent extra speed")
	if not submerged:
		return
	var armor: int=hp.bonus_armor
	host.check(await host._until(func():return hp.bonus_armor>=armor+200,90) and hp.bonus_armor==armor+200,"one real underwater second grants 200 armor")
	armor=hp.bonus_armor
	host.check(await host._until(func():return hp.bonus_armor>=armor+200,90) and hp.bonus_armor==armor+200,"next real underwater second grants exactly 200 armor")
	var cell: PlantCell=host._at(z.lane,3)
	var lily: Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P017LilyPad,false,false)
	var nut: Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	host.check(is_instance_valid(lily) and is_instance_valid(nut),"native target and support")
	if not is_instance_valid(lily) or not is_instance_valid(nut):
		return
	nut.hp_component.set_spawn_max_health(15000) # 稳定测试血池；不改游戏数值。
	z.global_position.x=host._at(z.lane,4).get_spawn_global_position().x-42.0
	z.attack_component.enable_component(A.Character)
	var surfaced: bool=await host._until(func():return z.is_attack and z.curr_be_attack_status==S.IsNorm and is_equal_approx(_speed(z),1.0),180)
	host.check(surfaced,"real surface resets underwater speed")
	armor=hp.bonus_armor
	var target_hp: int=nut.hp_component.curr_hp
	await host._frames(90)
	host.check(nut.hp_component.curr_hp<target_hp and z.curr_be_attack_status==S.IsNorm,"surface attack continues dealing damage")
	host.check(hp.bonus_armor==armor,"no shield accrual while surfaced")
	nut.be_shovel_kill()
	lily.be_shovel_kill()
	host.check(await host._until(func():return not z.is_attack and z.curr_be_attack_status==S.IsDownPool and is_equal_approx(_speed(z),1.5),180),"real dive restores tier speed")
	armor=hp.bonus_armor
	host.check(await host._until(func():return hp.bonus_armor>=armor+200,90) and hp.bonus_armor==armor+200,"shield accrual resumes after target disappears")
	z.move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsDisable)
	var before: float=z.global_position.x
	await host._frames(60)
	host.check(before-z.global_position.x>10.0 and z.move_component.is_move,"fifth snorkel resumes real locomotion")
	print("NATIVE_TIER5_DIVE armor=",hp.bonus_armor," displacement=",before-z.global_position.x," speed=",_speed(z))
