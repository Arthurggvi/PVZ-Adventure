## Ground-spike branch matrix and interaction boundaries in the real lawn.
extends "res://tests/adventure/test_spike_promotions.gd"

func _run()->void:
	if not _check(OS.get_user_data_dir().contains("spike-audit"),"isolated user directory"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_book_catalog()
	if await _open_board():
		await _all_routes()
		await _crowd_edges()
		await _vehicle_bonus()
		await _will_boundaries()
		await _crown_boundaries()
		await _native_compatibility()
	print("SPIKE_BOUNDARY_RESULT=", "PASS" if _failures==0 else "FAIL"," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

func _all_routes()->void:
	var cell: PlantCell=_at(1,4)
	for route: int in range(16):
		var suffixes: Array[String]=[]
		for tier: int in range(4):
			suffixes.append(SUFFIXES[tier][(route>>tier)&1])
		var plant: Plant022Caltrop=await _promoted(cell,suffixes)
		if plant==null:
			await _clear()
			continue
		plant.get_node("AnimationTree").active=false
		var a: Zombie000Base=_enemy(NORM,cell,10000)
		var b: Zombie000Base=_enemy(NORM,cell,10000)
		a.hp_component.curr_hp=8000
		b.hp_component.curr_hp=8000
		await _frames(5)
		var frost: bool=suffixes[1]=="frost"
		var earth: bool=suffixes[3]=="earth"
		var execution: bool=suffixes[2]=="execution"
		var expected: int=(plant.battle_damage(20)+(20 if frost else 0))*(3 if earth else 1)+(100 if execution else 0)
		plant._attack_once()
		_check(a.hp_component.curr_hp==8000-expected and b.hp_component.curr_hp==8000-expected,"matrix hit "+str(route))
		_check(AdventureFreezeChargeEffect.active_points(a)==(1.0 if frost else 0.0),"matrix freeze "+str(route))
		var base_rate: float=plant.speed_factor_product()/plant.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.InitRandomSpeed,1.0)
		_check(is_equal_approx(base_rate,2.0 if suffixes[0]=="thorn_road" else 1.0),"matrix rate "+str(route))
		plant.be_flattened_from_enemy(null)
		if suffixes[0]=="crown":
			_check(not plant.is_death and plant.hp_component.curr_hp==plant.hp_component.max_hp-floori(plant.hp_component.max_hp*0.4),"matrix crown "+str(route))
		elif suffixes[3]=="will":
			_check(not plant.is_death and plant.hp_component.curr_hp==1,"matrix will "+str(route))
		else:
			_check(plant.is_death,"matrix native crush "+str(route))
		await _clear()
	print("SPIKE_MATRIX_ROUTES=16")

func _crowd_edges()->void:
	var cell: PlantCell=_at(1,4)
	for count: int in [0,1,4,5,6,12]:
		var plant: Plant022Caltrop=await _promoted(cell,["thorn_road","frost","execution","earth"])
		if plant==null:
			continue
		plant.get_node("AnimationTree").active=false
		var enemies: Array[Zombie000Base]=[]
		for i: int in range(count):
			enemies.append(_enemy(NORM,cell,10000))
		var off_row: Zombie000Base=_enemy(NORM,_at(2,4),10000)
		await _frames(5)
		plant._attack_once()
		var expected: int=(plant.battle_damage(20)+20)*(1+mini(5,count))
		for enemy: Zombie000Base in enemies:
			_check(enemy.hp_component.curr_hp==10000-expected,"crowd cap "+str(count))
		_check(off_row.hp_component.curr_hp==10000,"off row not included")
		await _clear()

func _vehicle_bonus()->void:
	for kind: int in [ICE,CAT]:
		var cell: PlantCell=_at(1,4)
		var plant: Plant022Caltrop=await _promoted(cell,["crown","frost","execution","earth"])
		if plant==null:
			continue
		plant.get_node("AnimationTree").active=false
		var car: Zombie000Base=_enemy(kind,cell,4000)
		car.hp_component.curr_hp=1850
		var regular: Zombie000Base=_enemy(NORM,cell,10000)
		await _frames(5)
		plant._attack_once()
		_check(car.is_death and car.get("is_caltrop")==true,"bonus lethal is one flat-tire hit "+str(kind))
		_check(regular.hp_component.curr_hp<10000,"simultaneous regular hit")
		var hp: int=plant.hp_component.curr_hp
		plant._attack_once()
		_check(plant.hp_component.curr_hp==hp,"corpse does not consume crown twice")
		await _frames(180)
		_check(not is_instance_valid(car),"vehicle debris released "+str(kind))
		await _clear()

func _will_boundaries()->void:
	var plant: Plant022Caltrop=await _promoted(_at(1,4),["thorn_road","frost","execution","will"])
	if plant==null:
		return
	plant.be_attacked_bullet(99999)
	_check(plant.hp_component.curr_hp==1 and not plant.is_death,"locked 1 hp")
	AdventurePlantNullification.grant(plant,908721)
	await _frames(300)
	_check(is_instance_valid(plant) and not plant.is_death,"alive after 5s even nullified")
	get_tree().paused=true
	await _frames(180)
	_check(is_instance_valid(plant) and not plant.is_death,"pause does not consume will")
	get_tree().paused=false
	await _frames(330)
	_check(not is_instance_valid(plant) or plant.is_death,"nullification cannot indefinitely extend will")
	await _clear()
	plant=await _promoted(_at(1,4),["crown","long_road","voltage","will"])
	if plant!=null:
		plant.be_attacked_bullet(99999)
		plant.be_shovel_kill()
		_check(plant.is_death,"shovel cleanup bypasses will")
	await _clear()

func _crown_boundaries()->void:
	var plant: Plant022Caltrop=await _promoted(_at(1,4),["crown"])
	if plant==null:
		return
	var maximum: int=plant.hp_component.max_hp
	var damage: int=floori(maximum*0.4)
	plant.be_hit_from(10,null,BulletRegistry.AttackMode.Norm,true,false,CombatHitScope.PlantImpact.CRUSH)
	_check(plant.hp_component.curr_hp==maximum-10,"weak crush not amplified")
	plant.be_hit_from(5000,null,BulletRegistry.AttackMode.Norm,true,false,CombatHitScope.PlantImpact.CRUSH)
	_check(plant.hp_component.curr_hp==maximum-10-damage,"finite crush capped")
	plant.be_attacked_bullet(30)
	_check(plant.hp_component.curr_hp==maximum-10-damage-30,"ordinary damage unchanged")
	await _clear()

func _native_compatibility()->void:
	# The card object retains its test profile between uses: restore the actual native path.
	for card: Card in _game.card_manager.card_slot_battle.curr_cards:
		if card.card_reference.content_id==SPIKE:
			card.plant_spawn_profile=null
	await _pulse_test(false)
	await _pulse_test(true)
