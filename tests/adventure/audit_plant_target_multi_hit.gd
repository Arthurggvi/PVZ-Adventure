## 动态甲板专项：转职的多目标与多发契约，不使用直接伤害或手动发射。
extends "res://tests/adventure/test_plant_target_routes.gd"

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	await _surge(false)
	await _surge(true)
	await _shotgun()
	print("MULTI_HIT_AUDIT_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

## 同排两只固定火箭小鬼，前者用于真实瞄准，后者验证整行攻击。
func _surge(moving: bool) -> void:
	var surface: BoardSurface=_pin(Vector2i(0,0))
	surface.move_to(surface.definition.origin+Vector2(0,35.0 if moving else 0.0),0.0)
	var plant: Plant000Base=_plant(11,Vector2i(0,0),_profile(11,["promotion_fume_day_patience","promotion_fume_surge"]))
	if not is_instance_valid(plant):
		_check(false,"fume surge fixture")
		return
	var weapon:=plant.get_node("AttackComponent") as AttackComponentBulletBase
	var near: Zombie000Base=_spawn(41,plant.lane,plant.global_position.x+100.0)
	var far: Zombie000Base=_spawn(41,plant.lane,plant.global_position.x+620.0)
	await _steps(10)
	var first: int=near.hp_component.curr_hp
	var second: int=far.hp_component.curr_hp
	var origin: Vector2=weapon.markers_2d_bullet[0].global_position
	var params: Dictionary=weapon.get_bullet_paras(origin,Vector2.RIGHT)
	var shots: Array[int]=[0]
	weapon.signal_shoot_bullet.connect(func():shots[0]+=1)
	await _steps(360)
	var near_damage: int=first-near.hp_component.curr_hp
	var far_damage: int=second-far.hp_component.curr_hp
	print("SURGE_MULTI moving=",moving," muzzle=",origin," near=",Query.bounds(near)," far=",Query.bounds(far)," direction=",params[Bullet000NormBase.E_InitParasAttr.Direction]," shots=",shots[0]," near_damage=",near_damage," far_damage=",far_damage)
	_check(near_damage>0 and far_damage>0,"surge reaches both same-row targets moving="+str(moving))
	await _clear(plant,[near,far])

## 孢涌真实攻击信号后的逐发实例数量；每个攻击周期独立结算并记录伤害。
func _shotgun() -> void:
	var surface: BoardSurface=_pin(Vector2i(0,0))
	surface.move_to(surface.definition.origin+Vector2(0,35.0),0.0)
	var plant: Plant000Base=_plant(9,Vector2i(0,0),_profile(9,[
		"promotion_puff_day_patience","promotion_puff_gift","promotion_puff_spore_surge"]))
	if not is_instance_valid(plant):
		_check(false,"puff shotgun fixture")
		return
	var weapon:=plant.get_node("AttackComponent") as AttackComponentBulletBase
	var target: Zombie000Base=_spawn(41,plant.lane,plant.global_position.x+65.0)
	await _steps(10)
	var counts: Array[int]=[]
	var shot_counts: Array[int]=[0]
	var directions: Array[Vector2]=[]
	var hp: Array[int]=[target.hp_component.curr_hp]
	var observed: Array[Dictionary]=[]
	var on_bullet:=func(bullet: Node):
		if bullet is Bullet000NormBase:
			shot_counts[0]+=1
			directions.append(bullet.direction)
	var on_shot:=func():
		if shot_counts[0]>0:
			observed.append({"pellets":shot_counts[0],"damage":hp[0]-target.hp_component.curr_hp,"directions":directions.duplicate()})
		shot_counts[0]=0
		directions.clear()
		hp[0]=target.hp_component.curr_hp
	weapon.signal_shoot_bullet.connect(on_shot)
	_game.bullets.child_entered_tree.connect(on_bullet)
	await _steps(840)
	_game.bullets.child_entered_tree.disconnect(on_bullet)
	weapon.signal_shoot_bullet.disconnect(on_shot)
	var three: int=0
	var four: int=0
	var three_zero: int=0
	var four_zero: int=0
	for row: Dictionary in observed:
		if int(row.pellets)==3:
			three+=1
			three_zero+=int(row.damage==0)
		elif int(row.pellets)==4:
			four+=1
			four_zero+=int(row.damage==0)
	print("SHOTGUN_MULTI origin=",weapon.markers_2d_bullet[0].global_position," target=",Query.bounds(target)," 3rounds=",three," 3zero=",three_zero," 4rounds=",four," 4zero=",four_zero," data=",observed)
	_check(three>0 and four>0,"both natural pellet counts exercised")
	_check(three_zero==0 and four_zero==0,"every close legal scatter volley delivers damage")
	await _clear(plant,[target])
