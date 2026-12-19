extends "res://tests/adventure/test_plant_target_routes.gd"

## 炮口出生碰撞真实回归，绝对不可达、动画变化和实际命中分别验证。
func _run() -> void:
	seed(20261207)
	if not await _open():
		get_tree().quit(2)
		return
	_game._toggle_battle_speed()
	for species: int in [8,9]:
		for offset: float in [-2.0,-8.0,-14.0,-20.0]:
			await _contact_edge(species,offset)
	print("CONTACT_EDGE_RESULT failures=",_failures)
	get_tree().quit(int(_failures>0))

func _contact_edge(species: int,offset: float) -> void:
	_pin(Vector2i(0,4))
	var plant: Plant000Base=_plant(species,Vector2i(0,4))
	if not is_instance_valid(plant):
		_check(false,"fixture")
		return
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.set_awake_source(get_instance_id(),true)
	var weapon: AttackComponentBulletBase=plant.get_node("AttackComponent")
	var target: Zombie000Base=_spawn(1,plant.lane,plant.global_position.x-100.0)
	await _steps(12)
	var muzzle: Vector2=weapon.markers_2d_bullet[0].global_position
	target.global_position.x+=muzzle.x+offset-Query.bounds(target).end.x
	await _steps(20)
	var native_gate: bool=weapon.is_attack_res
	var hp: int=target.hp_component.curr_hp
	await _steps(180)
	var damage: int=hp-target.hp_component.curr_hp
	weapon.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.FIELD)
	var hp2: int=target.hp_component.curr_hp
	await _steps(180)
	var control_damage: int=hp2-target.hp_component.curr_hp
	print("CONTACT_EDGE species=",species," offset=",offset," native_gate=",native_gate," damage=",damage," control=",hp2-target.hp_component.curr_hp," muzzle=",muzzle," target=",Query.bounds(target))
	# 实际边缘触发与绝对不可达区都必须通过；过渡带以真实对照伤害判断。
	_check((damage>0 and native_gate) if offset == -2.0 else ((not native_gate and damage==0) if offset<=-14.0 else (control_damage==0 or damage>0)),
		"birth contact species="+str(species)+" offset="+str(offset))
	await _clear(plant,[target])
