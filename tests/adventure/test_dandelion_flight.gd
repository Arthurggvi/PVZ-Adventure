## 专项实战：使用真实碰撞帧验证索敌、穿透、分裂与状态。
extends "res://tests/adventure/test_dandelion_promotions.gd"

func _run() -> void:
	if not _check(OS.get_user_data_dir().contains("dandelion-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	if await _open_board():
		await _air_and_empty()
		await _pierce()
		await _split_actual()
		await _wind_interrupt()
		await _edges()
	print("DANDELION_FLIGHT_RESULT=", "PASS" if _failures == 0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _air_and_empty() -> void:
	var normal: PlantScript = _dandelion(2,2,0,1)
	normal.set_physics_process(false)
	var air: Zombie000Base = _enemy(0,4,true)
	var behind: Zombie000Base = _enemy(2,0)
	await _frames(8)
	_check(normal._rules.select(normal,_game,normal._launch).is_empty(),"no ground or behind target")
	await _clear()
	var plant: PlantScript = _dandelion(2,2,1,1)
	var balloon: Zombie000Base = _enemy(0,4,true)
	await _frames(8)
	var targets: Array[Dictionary] = plant._rules.select(plant,_game,plant._launch)
	_check(targets.size()==1 and targets[0].id==balloon.get_instance_id(),"remote airborne lock")
	_check(await _until(func()->bool:return balloon.hp_component.curr_hp<10000,720),"actual air collision")
	await _clear()
	plant = _dandelion(2,2,0,1)
	plant.set_physics_process(false)
	var only: Zombie000Base = _enemy(2,4)
	await _frames(8)
	targets = plant._rules.select(plant,_game,plant._launch)
	_check(targets.size()==1 and targets[0].id==only.get_instance_id(),"one enemy does not double lock")
	await _clear()

func _pierce() -> void:
	var plant: PlantScript = _dandelion(2,0,10)
	plant.set_physics_process(false)
	var enemies: Array[Zombie000Base] = []
	for col: int in range(2,9):
		enemies.append(_enemy(2,col))
	await _frames(8)
	var shot: RepeaterShotContext = RepeaterShotContext.from_plant(plant)
	plant._emit_seed(shot,2,plant.battle_damage(50),false)
	var bullet: DandelionSeed = _seeds()[0]
	var hits: Array[int] = []
	bullet.combat_hit_resolved.connect(func(_receipt: Dictionary,_point: Vector2,id: int)->void:hits.append(id))
	var flight_ref: WeakRef = weakref(bullet) # 检查销毁时不捕获已释放的节点。
	await _until(func()->bool:return flight_ref.get_ref()==null,1500)
	var ids: Dictionary = {}
	for id: int in hits:
		ids[id]=true
	_check(hits.size()==6 and ids.size()==6,"six actual contacts with no duplicate, got "+str(hits.size()))
	_check(enemies[0].is_stunned() or enemies[5].hp_component.curr_hp<10000,"dust real hits")
	print("DANDELION_REAL_PIERCE=",hits.size())
	await _clear()

func _split_actual() -> void:
	var plant: PlantScript = _dandelion(2,2,4)
	plant.set_physics_process(false)
	var primary: Zombie000Base = _enemy(2,4)
	var upper: Zombie000Base = _enemy(1,6)
	var lower: Zombie000Base = _enemy(3,6)
	await _frames(8)
	var emitted: Array[int] = []
	var listen := func(node: Node)->void:
		if node is DandelionSeed and node._child:
			emitted.append(node.lane)
	_game.bullets.child_entered_tree.connect(listen)
	plant._emit_seed(RepeaterShotContext.from_plant(plant),2,plant.battle_damage(50),false,primary.get_instance_id())
	_check(await _until(func()->bool:return upper.hp_component.curr_hp<10000 and lower.hp_component.curr_hp<10000,1200),"split children physically hit both rows")
	_check(emitted.size()==2 and emitted.has(1) and emitted.has(3),"no recursion")
	_check(primary.get_node_or_null(^"AdventureBurnEffect")!=null or primary.hp_component.curr_hp<10000,"actual primary burn damage")
	_game.bullets.child_entered_tree.disconnect(listen)
	print("DANDELION_REAL_SPLIT=",emitted)
	await _clear()

func _wind_interrupt() -> void:
	var plant: PlantScript = _dandelion(0,2,0)
	plant.set_physics_process(false)
	var enemy: Zombie000Base = _enemy(0,5)
	await _frames(8)
	plant._cooldown=0.0
	plant.set_physics_process(true)
	await _frames(10)
	_check(plant._volleys_left==4,"pending natural volley")
	_check(plant.start_blover_seed_burst(_game),"wind interrupts pending volley")
	await _frames(60)
	_check(plant._volleys_left==0,"wind cancels pending volleys")
	_check(_seeds().size()==12,"wind launches 12 during interrupt")
	var remaining: float = plant._wind._remaining
	get_tree().paused=true
	await _frames(60)
	_check(is_equal_approx(remaining,plant._wind._remaining),"pause does not advance regrow")
	get_tree().paused=false
	plant.be_shovel_kill()
	await _frames(5)
	_check(not is_instance_valid(plant) or plant.is_death,"mother leaves")
	_check(not _seeds().is_empty(),"launched seeds survive mother removal")
	await _clear()

func _edges() -> void:
	var plant: PlantScript = _dandelion(0,2,12)
	plant.set_physics_process(false)
	var primary: Zombie000Base = _enemy(0,4)
	var adjacent: Zombie000Base = _enemy(1,5)
	primary.curr_be_attack_status=Zombie000Base.E_BeAttackStatusZombie.IsJump
	await _frames(8)
	var candidates: Array[Dictionary] = plant._rules.select(plant,_game,plant._launch)
	_check(candidates.any(func(entry: Dictionary)->bool:return entry.id==primary.get_instance_id()),"jumping target uses plant status mask")
	var bullet: DandelionSeed = _fire_at(plant,primary)
	var damage: int = bullet.attack_value
	bullet.attack_once(primary)
	var after: int = primary.hp_component.curr_hp
	bullet.attack_once(primary)
	_check(primary.hp_component.curr_hp==after and bullet.curr_attack_num==1,"duplicate direct hit rejected")
	_check(primary.is_stunned(),"dust applies actual stun immediately")
	_check(primary.get_node_or_null(^"AdventureBurnEffect")!=null,"spring applies burn")
	await _frames(2)
	var children: Array[DandelionSeed] = _seeds().filter(func(item: DandelionSeed)->bool:return item._child)
	_check(children.size()==1 and children[0].lane==1,"edge split only one valid row")
	for child: DandelionSeed in children:
		_check(child.attack_value==roundi(damage*0.5),"edge half damage")
	_game.zombie_manager.all_zombie_rows[1].is_falling=true
	await _frames(4)
	_check(_seeds().all(func(item: DandelionSeed)->bool:return item.lane!=1),"closed lane retires existing seeds")
	_game.zombie_manager.all_zombie_rows[1].is_falling=false
	await _clear()
	plant=_dandelion(2,2,0,1)
	plant.set_physics_process(false)
	var doomed: Zombie000Base = _enemy(2,5)
	await _frames(8)
	plant._emit_seed(RepeaterShotContext.from_plant(plant),2,plant.battle_damage(50),false,doomed.get_instance_id())
	bullet=_seeds()[0]
	doomed.retire_from_battle()
	await _frames(5)
	_check(is_instance_valid(bullet) and bullet._locked_id==0,"dead lock safely falls back")
	await _clear()
	print("DANDELION_EDGES_DONE")
