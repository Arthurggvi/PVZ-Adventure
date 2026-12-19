## 三线自然齐射的原生配额与移动甲板跨行；禁止手动发射或修改伤害。
extends "res://tests/adventure/test_plant_target_routes.gd"

func _run() -> void:
	seed(20261207)
	if not await _open():
		get_tree().quit(2)
		return
	var key: String=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "flood_move"
	var moved: bool=key.ends_with("_move")
	var at:=Vector2i(0,0)
	var surface: BoardSurface=_pin(at)
	surface.move_to(surface.definition.origin+Vector2(0,35.0),0.0)
	var books: Array[String]=[]
	if key.begins_with("laser"):
		books.assign(["promotion_threepeater_high_energy","promotion_threepeater_assault","promotion_threepeater_siege","promotion_threepeater_lockdown"])
	elif key.begins_with("kinetic"):
		books.assign(["promotion_threepeater_flood","promotion_threepeater_kinetic","promotion_threepeater_siege","promotion_threepeater_finisher"])
	else:
		books.assign(["promotion_threepeater_flood","promotion_threepeater_assault","promotion_threepeater_siege","promotion_threepeater_lockdown"])
	var plant: Plant019ThreePeater=_plant(19,at,_profile(19,books)) as Plant019ThreePeater
	if not is_instance_valid(plant):
		get_tree().quit(2)
		return
	if not key.begins_with("laser"):
		for i: int in 6:
			_check(plant.reinforce(plant._flood_uid),"legal flood reinforcement")
	var weapon: AttackComponentBulletThreePea=plant.attack_component
	var old_lane: int=plant.lane
	var old: Zombie000Base=_spawn(1,old_lane,plant.global_position.x+400.0)
	var fresh: Zombie000Base=_spawn(1,old_lane+2,plant.global_position.x+400.0)
	var emitted: Array[int]=[]
	var observer:=func(child: Node):
		if child is Bullet000NormBase:
			emitted.append(child.lane)
	_game.bullets.child_entered_tree.connect(observer)
	for step: int in 400:
		await _steps(1)
		if weapon._has_pending():
			break
	if not weapon._has_pending():
		_check(false,"natural first volley")
		get_tree().quit(2)
		return
	var expected: int=plant.shots_per_ray()*3
	var first: int=emitted.size()
	var hp: int=fresh.hp_component.curr_hp
	if moved:
		surface.move_to(surface.definition.origin+Vector2(0,81.0),0.12)
	for step: int in 160:
		await _steps(1)
		if not weapon._has_pending():
			break
	var first_total: int=emitted.size()
	var current: int=plant.lane
	if moved:
		_check(current!=old_lane and absi(current-fresh.lane)<=1,"platform moved to new live target range")
		_check(Query.eligible(fresh,1),"new target legally hittable")
	_check(first_total==expected,"natural committed volley emitted all promised pulses")
	_game.bullets.child_entered_tree.disconnect(observer)
	# 保留已发弹体与原生下一轮；证明新位置确实可达，而非测试敌人本身免疫。
	await _steps(420)
	print("VOLLEY_MOVE ",key," expected=",expected," first=",first," total=",first_total," old_lane=",old_lane," new_lane=",current," lanes=",emitted," fresh_damage=",hp-fresh.hp_component.curr_hp)
	_check(not moved or fresh.hp_component.curr_hp<hp,"next live range actual damage")
	print("SPECIAL_VOLLEY_RESULT ",key," failures=",_failures)
	get_tree().quit(int(_failures>0))
