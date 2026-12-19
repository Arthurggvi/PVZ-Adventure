## 投手实际飞行中的目标换行。每个用例独立，只改变真实敌人的行登记和原生位移。
extends "res://tests/adventure/test_plant_target_routes.gd"

func _run() -> void:
	seed(20261207)
	if not await _open():
		get_tree().quit(2)
		return
	var key: String=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "cabbage_move"
	var kind: int=33 if key.begins_with("cabbage") else (35 if key.begins_with("corn") else 40)
	var moving: bool=key.ends_with("_move")
	var at:=Vector2i(0,0)
	_pin(at)
	var plant: Plant000Base=_plant(kind,at)
	if not is_instance_valid(plant):
		get_tree().quit(2)
		return
	var target: Zombie000Base=_spawn(1,plant.lane,plant.global_position.x+350.0)
	var weapon:=plant.get_node("AttackComponent") as AttackComponentBulletPultBase
	var bullet: Bullet000ParabolaBase
	for step: int in 300:
		await _steps(1)
		for child: Node in _game.bullets.get_children():
			if child is Bullet000ParabolaBase and child.target_enemy==target:
				bullet=child
				break
		if is_instance_valid(bullet):
			break
	if not is_instance_valid(bullet):
		_check(false,"natural first toss")
		get_tree().quit(2)
		return
	# 只保留已经自然离手的一颗弹，禁止后来齐射污染。
	weapon.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	var old_lane: int=target.lane
	var initial_x: float=target.global_position.x
	var hp: int=target.hp_component.curr_hp
	if moving:
		target.update_lane()
	var new_lane: int=target.lane
	if moving and new_lane==old_lane:
		_check(false,"native lane change rejected")
		get_tree().quit(2)
		return
	var bullet_lane: int=bullet.lane
	var eligible_without_lane: bool=false
	var rejected_lane: bool=false
	var closest: float=INF
	var trajectory_error: float=INF
	var actual_overlap: bool=false
	var ref: WeakRef=weakref(bullet)
	for step: int in 300:
		await _steps(1)
		if not is_instance_valid(ref.get_ref()):
			break
		var b: Bullet000ParabolaBase=ref.get_ref()
		var center: Vector2=Query.bounds(target).get_center()
		closest=minf(closest,b.global_position.distance_to(center))
		trajectory_error=minf(trajectory_error,b.movement_component.end_global_pos.distance_to(center))
		var shape: CollisionShape2D=b.get_node("Area2DAttack/CollisionShape2D")
		if Routes.intersects(target,shape.global_position,shape.global_position,shape.shape):
			actual_overlap=true
			eligible_without_lane=b._can_attack_character(target,false)
			rejected_lane=not b._can_attack_character(target,true)
	_check(not moving or old_lane!=new_lane,"target changed registered lane")
	var damage: int=hp-target.hp_component.curr_hp
	print("PULT_FLIGHT ",key," old_lane=",old_lane," new_lane=",new_lane," bullet_lane=",bullet_lane," xshift=",target.global_position.x-initial_x," closest=",closest," endpoint_error=",trajectory_error," overlap=",actual_overlap," mask_legal=",eligible_without_lane," lane_rejected=",rejected_lane," damage=",damage)
	_check(Query.eligible(target,1),"target remains damageable")
	var required_direct: int=80 if kind==40 else (40 if kind==33 else 20)
	_check(damage>=required_direct,"committed target actual direct damage "+key)
	print("SPECIAL_FLIGHT_RESULT ",key," failures=",_failures)
	get_tree().quit(int(_failures>0))
