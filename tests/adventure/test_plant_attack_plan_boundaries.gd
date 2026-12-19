## 动态甲板的攻击计划边界：三线各弹种、已承诺的蒲公英攻击及真实螺旋回收。
extends "res://tests/adventure/test_plant_target_routes.gd"

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	for mode: int in range(3):
		await _rail(mode,65.0)
		await _rail(mode,220.0)
	await _dandelion_move()
	await _spiral()
	print("ATTACK_PLAN_BOUNDARY_RESULT failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

## 所有弹种都在真实移动甲板上攻击邻行近/远目标；禁止直接调用发射或伤害函数。
func _rail(mode: int, distance: float) -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	surface.move_to(surface.definition.origin+Vector2(0,35),0.0)
	var profile: PlantSpawnProfile
	if mode==1:
		profile=_profile(19,["promotion_threepeater_flood","promotion_threepeater_kinetic"])
	elif mode==2:
		profile=_profile(19,["promotion_threepeater_high_energy"])
	var plant: Plant000Base = _plant(19,Vector2i(0,0),profile)
	if not is_instance_valid(plant):
		_check(false,"rail fixture "+str(mode))
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	var target: Zombie000Base = _spawn(41,plant.lane+1,plant.global_position.x+distance)
	var hp: int = target.hp_component.curr_hp
	await _steps(180)
	print("RAIL_BOUNDARY mode=",mode," distance=",distance," damage=",hp-target.hp_component.curr_hp)
	_check(weapon.is_attack_res and target.hp_component.curr_hp<hp,"actual rail mode="+str(mode)+" distance="+str(distance))
	await _clear(plant,[target])

func _dandelion_move() -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	var plant: Plant000Base = _plant(54,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"dandelion fixture")
		return
	var old: Zombie000Base = _spawn(1,plant.lane,plant.global_position.x+250.0)
	for step: int in 180:
		await get_tree().physics_frame
		if plant._volleys_left>0:
			break
	_check(plant._volleys_left>0,"dandelion committed windup")
	var initial_lane: int = plant.lane
	surface.move_to(surface.definition.origin+Vector2(0,162.0),0.0)
	old.queue_free()
	var fresh: Zombie000Base = _spawn(1,plant.lane,plant.global_position.x+250.0)
	var fired: Array[int] = []
	var observe := func(child: Node) -> void:
		if child is DandelionSeed:
			fired.append(child.lane)
	_game.bullets.child_entered_tree.connect(observe)
	for step: int in 120:
		await get_tree().physics_frame
		if not fired.is_empty() or plant._volleys_left==0:
			break
	_game.bullets.child_entered_tree.disconnect(observe)
	_check(plant.lane!=initial_lane and fired.has(plant.lane),"committed seed reselects new projected lane")
	await _clear(plant,[fresh])

func _spiral() -> void:
	var surface: BoardSurface = _pin(Vector2i(0,0))
	var plant: Plant000Base = _plant(51,Vector2i(0,0),_profile(51,[
		"promotion_bloomerang_crescent","promotion_bloomerang_slice",
		"promotion_bloomerang_storm_blade","promotion_bloomerang_spiral"]))
	if not is_instance_valid(plant):
		_check(false,"spiral fixture")
		return
	var target: Zombie000Base = _spawn(41,plant.lane,plant.global_position.x+180.0)
	var root: Bullet017Boomerang
	for step: int in 360:
		await get_tree().physics_frame
		for child: Node in _game.bullets.get_children():
			if child is Bullet017Boomerang and child._shot.allow_echo:
				root=child
				break
		if is_instance_valid(root):
			break
	_check(is_instance_valid(root),"spiral root actual release")
	if not is_instance_valid(root):
		await _clear(plant,[target])
		return
	var echoes: Array[float] = []
	var observe := func(child: Node) -> void:
		if child is Bullet017Boomerang and not child._shot.allow_echo and not child._shot.is_split:
			echoes.append(child._shot.base_multiplier)
	_game.bullets.child_entered_tree.connect(observe)
	var root_ref: WeakRef=weakref(root)
	surface.move_to(surface.definition.origin+Vector2(0,81.0),0.4)
	for step: int in 900:
		await get_tree().physics_frame
		if not is_instance_valid(root_ref.get_ref()):
			break
	_game.bullets.child_entered_tree.disconnect(observe)
	_check(echoes.size()==1 and is_equal_approx(echoes[0],0.4),"moving root catches and produces exactly one 40% echo")
	await _clear(plant,[target])
