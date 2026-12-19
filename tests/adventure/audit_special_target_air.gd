## 花园飞艇真实攻击：特殊跨行能力、出生接触及移动甲板对照。
extends "res://tests/adventure/test_plant_target_routes.gd"

func _run() -> void:
	seed(20261207)
	if not await _open():
		get_tree().quit(2)
		return
	var key: String=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "electric_arc"
	if key.begins_with("electric"):
		await _electric(key)
	elif key.begins_with("three"):
		await _three(key)
	else:
		await _pult(key)
	print("SPECIAL_AIR_RESULT ",key," failures=",_failures)
	get_tree().quit(int(_failures>0))

func _electric(key: String) -> void:
	var at:=Vector2i(0,4) if key in ["electric_birth","electric_rear_arc"] else Vector2i(0,0)
	var surface: BoardSurface=_pin(at)
	var profile: PlantSpawnProfile=null
	if key in ["electric_spread","electric_spread_remote"]:
		profile=_profile(52,["promotion_electric_pea_static_cling","promotion_electric_pea_spread","promotion_electric_pea_overload"])
	if key=="electric_arcjump":
		profile=_profile(52,["promotion_electric_pea_static_cling","promotion_electric_pea_arc_jump"])
	if key=="electric_moving":
		surface.move_to(surface.definition.origin+Vector2(0,35.0),0.0)
	var plant: Plant052ElectricPeashooter=_plant(52,at,profile) as Plant052ElectricPeashooter
	if not _check_e(is_instance_valid(plant),"electric birth"):
		return
	var row: int=plant.lane
	var x: float=plant.global_position.x
	var target: Zombie000Base
	match key:
		"electric_spread": target=_spawn(1,row+1,x+380.0)
		"electric_arcjump": target=_spawn(1,row+1,x+145.0)
		"electric_arc": target=_spawn(1,row+1,x+145.0)
		"electric_birth": target=_spawn(1,row,x-100.0)
		"electric_rear_arc": target=_spawn(1,row,x-65.0)
		"electric_spread_remote": target=_spawn(1,row+2,x+680.0)
		"electric_moving": target=_spawn(41,row,x+420.0)
		_: target=_spawn(1,row,x+300.0)
	await _steps(12)
	if not _check_e(is_instance_valid(target),"target survived fixture"):
		return
	if key=="electric_birth":
		target.global_position.x+=plant._launch.global_position.x-8.0-Query.bounds(target).end.x
		await _steps(6)
	var detector: DetectComponent=plant.get_node("DetectComponent")
	var gate: bool=plant.has_attack_target()
	if not _check_e(is_instance_valid(target),"target valid at observation"):
		return
	var hp: int=target.hp_component.curr_hp
	var shots: Array[int]=[0]
	var observer:=func(child: Node):
		if child is ElectricPeaProjectile and not child.is_child_ball:
			shots[0]+=1
	_game.bullets.child_entered_tree.connect(observer)
	await _steps(480)
	var native_damage: int=hp-target.hp_component.curr_hp
	var native_shots: int=shots[0]
	# 对照只解除起手范围限制，保持真实电球方向、放电、命中及技能数值。
	detector.configure_active_scope(DetectComponent.ActiveQuery.Scope.FIELD)
	var hp2: int=target.hp_component.curr_hp
	await _steps(480)
	var control_damage: int=hp2-target.hp_component.curr_hp
	_game.bullets.child_entered_tree.disconnect(observer)
	print("ELECTRIC_EDGE ",key," lane=",plant.lane," target_lane=",target.lane," mouth=",plant._launch.global_position," rect=",Query.bounds(target)," gate=",gate," shots=",native_shots," native_damage=",native_damage," control_shots=",shots[0]-native_shots," control_damage=",control_damage)
	_check(Query.eligible(target,1),"valid target")
	_check(gate and native_shots>0 and native_damage>0,"reachable payload not gated "+key)
	if key in ["electric_normal","electric_moving"]:
		_check(native_damage>0,"ordinary same-row actual hit")
	await _clear(plant,[target])

func _check_e(ok: bool,label: String) -> bool:
	_check(ok,label)
	return ok

func _three(key: String) -> void:
	var at:=Vector2i(0,0)
	var surface: BoardSurface=_pin(at)
	var profile: PlantSpawnProfile=null
	if key=="three_kinetic":
		profile=_profile(19,["promotion_threepeater_flood","promotion_threepeater_kinetic","promotion_threepeater_siege","promotion_threepeater_finisher"])
	elif key=="three_laser":
		profile=_profile(19,["promotion_threepeater_high_energy","promotion_threepeater_assault","promotion_threepeater_siege","promotion_threepeater_lockdown"])
	surface.move_to(surface.definition.origin+Vector2(0,35.0),0.0)
	var plant: Plant000Base=_plant(19,at,profile)
	if not _check_e(is_instance_valid(plant),"three birth"):
		return
	var weapon: AttackComponentBulletThreePea=plant.get_node("AttackComponent")
	var row: int=plant.lane
	var target: Zombie000Base=_spawn(41,row+1,plant.global_position.x+30.0)
	await _steps(10)
	var hp: int=target.hp_component.curr_hp
	var gate: bool=weapon.is_attack_res
	await _steps(540)
	print("THREE_CLOSE ",key," gate=",gate," row=",plant.lane," near=",hp-target.hp_component.curr_hp," muzzle=",weapon.markers_2d_bullet[0].global_position," rect=",Query.bounds(target))
	_check(target.hp_component.curr_hp<hp,"neighbor near natural damage")
	_check(gate,"neighbor close gate")
	target.queue_free()
	await _steps(12)
	var far: Zombie000Base=_spawn(41,row+1,plant.global_position.x+420.0)
	await _steps(12)
	var hp2: int=far.hp_component.curr_hp
	await _steps(480)
	print("THREE_FAR ",key," damage=",hp2-far.hp_component.curr_hp)
	_check(far.hp_component.curr_hp<hp2,"neighbor far isolated damage")
	await _clear(plant,[far])

func _pult(key: String) -> void:
	var cases: Dictionary={
		"cabbage":[33,[]],
		"cabbage_split":[33,["promotion_cabbage_triple","promotion_cabbage_split","promotion_cabbage_again","promotion_cabbage_black"]],
		"corn_butter":[35,["promotion_corn_slippery","promotion_corn_butter_day","promotion_corn_gambler","promotion_corn_genetic"]],
		"corn_air":[35,["promotion_corn_popcap","promotion_corn_airraid","promotion_corn_poison","promotion_corn_green"]],
		"melon_scatter":[40,["promotion_melon_scatter","promotion_melon_shatter","promotion_melon_burst","promotion_melon_kratos"]]
	}
	var cfg: Array=cases[key]
	var at:=Vector2i(0,0)
	var surface: BoardSurface=_pin(at)
	surface.move_to(surface.definition.origin+Vector2(0,35.0),0.0)
	var books: Array[String]=[]
	books.assign(cfg[1])
	var plant: Plant000Base=_plant(int(cfg[0]),at,_profile(int(cfg[0]),books) if not books.is_empty() else null)
	if not _check_e(is_instance_valid(plant),"pult birth"):
		return
	var weapon: AttackComponentBulletPultBase=plant.get_node("AttackComponent")
	var row: int=plant.lane+(0 if key=="cabbage" else 1)
	if key=="corn_air":
		row=3
	var target_x: float=plant.global_position.x+140.0
	if key=="corn_air":
		var cell: PlantCell=_game.board.cell_at(Vector2i(3,16))
		target_x=cell.get_spawn_global_position().x
	var target: Zombie000Base=_spawn(41,row,target_x)
	await _steps(12)
	var hp: int=target.hp_component.curr_hp
	var gate: bool=weapon.is_attack_res
	var shots: Array[int]=[0]
	weapon.signal_shoot_bullet.connect(func():shots[0]+=1)
	await _steps(540)
	print("PULT_EDGE ",key," source_lane=",plant.lane," target_lane=",target.lane," gate=",gate," shots=",shots[0]," damage=",hp-target.hp_component.curr_hp)
	_check(Query.eligible(target,1),"valid pult target")
	_check(gate and target.hp_component.curr_hp<hp,"reachable pult actual damage")
	await _clear(plant,[target])
