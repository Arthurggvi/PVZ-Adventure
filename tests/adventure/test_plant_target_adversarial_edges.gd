extends "res://tests/adventure/test_plant_target_routes.gd"

## 固定敌人的真实发射与伤害回归；不强制攻击或直接扣血。
func _run() -> void:
	seed(20261207)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	for offset: float in [0.0,35.0,-35.0]:
		for facing: float in [-1.0,1.0]:
			await _split(offset,facing)
	await _tracking()
	await _reed_span()
	await _star()
	print("NEW_TARGET_BOUNDARY_RESULT failures=",_failures)
	get_tree().quit(int(_failures>0))

func _split(offset: float, facing: float) -> void:
	var at := Vector2i(0,4)
	var surface: BoardSurface=_pin(at)
	surface.move_to(surface.definition.origin+Vector2(0,offset),0.0)
	var plant: Plant000Base=_plant(29,at)
	if not is_instance_valid(plant):
		_check(false,"split fixture")
		return
	var target: Zombie000Base=_spawn(41,plant.lane,plant.global_position.x+facing*100.0)
	await _steps(10)
	var hp: int=target.hp_component.curr_hp
	var weapon: AttackComponentBulletSplitPea=plant.get_node("AttackComponent")
	var gate: bool=weapon._has_direction_target(0 if facing>0.0 else 1)
	await _steps(300)
	var damage: int=hp-target.hp_component.curr_hp
	print("SPLIT_EDGE offset=",offset," facing=",facing," gate=",gate," damage=",damage)
	_check(gate and damage>0,"split independent actual hit "+str(offset)+" "+str(facing))
	await _clear(plant,[target])

func _tracking() -> void:
	var at:=Vector2i(3,6)
	_pin(at)
	var plant: Plant000Base=_plant(44,at)
	if not is_instance_valid(plant):
		_check(false,"cattail placement rejected")
		return
	var remote: Zombie000Base=_spawn(1,0,plant.global_position.x-180.0)
	await _steps(12)
	var weapon: AttackComponentBulletTrack=plant.get_node("AttackComponent")
	var hp: int=remote.hp_component.curr_hp
	var gate: bool=weapon.is_attack_res
	var lock: bool=weapon.get_enemy()==remote
	await _steps(360)
	print("TRACK_REMOTE gate=",gate," lock=",lock," damage=",hp-remote.hp_component.curr_hp)
	_check(gate and lock and remote.hp_component.curr_hp<hp,"cattail remote rear actual hit")
	await _clear(plant,[remote])

func _reed_span() -> void:
	_pin(Vector2i(0,0))
	var plant: Plant000Base=_plant(50,Vector2i(0,0))
	if not is_instance_valid(plant):
		_check(false,"reed fixture")
		return
	var target: Zombie000Base=_spawn(38,plant.lane+2,plant.global_position.x+250.0)
	await _steps(30)
	var legal: bool=Query.eligible(target,1) and target.covers_attack_lane(plant.lane+1)
	var hp: int=target.hp_component.curr_hp
	var gate: bool=plant._attack.has_target(_game)
	await _steps(240)
	var damage: int=hp-target.hp_component.curr_hp
	var source_lane: int=plant.lane
	await _clear(plant,[])
	var control: Plant000Base=_plant(50,Vector2i(1,0))
	if not is_instance_valid(control):
		_check(false,"reed control fixture")
		await _clear(null,[target])
		return
	var control_lane: int=control.lane
	var hp2: int=target.hp_component.curr_hp
	await _steps(240)
	var control_damage: int=hp2-target.hp_component.curr_hp
	print("REED_SPAN legal=",legal," plant_lane=",source_lane," arbiter_lane=",target.lane," control_lane=",control_lane," gate=",gate," damage=",damage," control_damage=",control_damage," rect=",Query.bounds(target))
	_check(legal and control_damage>0,"reed multirow target actually damageable control")
	_check(not legal or damage>0,"reed first strike covers overlapping adjacent lane")
	await _clear(control,[target])

func _star() -> void:
	var at:=Vector2i(3,6)
	_pin(at)
	var plant: Plant000Base=_plant(30,at,_profile(30,["promotion_starfruit_aim","promotion_starfruit_stellar","promotion_starfruit_comet","promotion_starfruit_celebrity"]))
	if not is_instance_valid(plant):
		_check(false,"star fixture")
		return
	var target: Zombie000Base=_spawn(1,0,plant.global_position.x-150.0)
	await _steps(12)
	var hp: int=target.hp_component.curr_hp
	var weapon: AttackComponentBulletBase=plant.get_node("AttackComponent")
	var gate: bool=weapon.is_attack_res
	await _steps(540)
	print("STAR_REMOTE gate=",gate," damage=",hp-target.hp_component.curr_hp)
	_check(gate and target.hp_component.curr_hp<hp,"star aim stellar remote rear actual hit")
	await _clear(plant,[target])
