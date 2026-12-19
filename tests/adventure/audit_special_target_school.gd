## 学校独立物种攻击凭证审计：黑白生产、胶片实伤、重复切换。
extends "res://tests/adventure/test_school_dual_phase.gd"

const Query = preload("res://scripts/battle/plant_target_query.gd")

## 测试卡使用正式合法链；不手动调用攻击或扣血。
func _profile(kind: int, books: Array) -> PlantSpawnProfile:
	if books.is_empty():
		return null
	var card := PlantCardInstance.new()
	card.uid = "PC000052"
	card.plant_type = kind
	card.stars = 10
	for index: int in books.size():
		card.set_promotion(index+1,str(books[index]))
	if not AdventurePromotionCatalog.is_valid_chain(card):
		_check(false,"invalid promotion chain")
		return null
	return PlantSpawnProfile.create(card.to_dict(), AdventureResearchBattleEffects.new())

func _fixed_enemy(row: int, col: int, species: int=1) -> Zombie000Base:
	var cell: PlantCell=_game.board.cell_at(Vector2i(row,col))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(species,row,cell.get_spawn_global_position().x)
	zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	zombie.hp_component.max_hp=100000
	zombie.hp_component.curr_hp=100000
	return zombie

func _run() -> void:
	seed(20261207)
	if not OS.get_user_data_dir().contains("school_phase_20261205"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="special-target-"+str(Time.get_ticks_usec())
	if not (Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user()):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(2)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"special_target")
	_runtime.remaining=60.0
	var cases: Dictionary={
		"star_base":[30,[],[2]],
		"star_front":[30,["promotion_starfruit_lurk","promotion_starfruit_pierce"],[2]],
		"star_native_front":[30,[],[2]],
		"star_aim":[30,["promotion_starfruit_aim","promotion_starfruit_stellar","promotion_starfruit_comet","promotion_starfruit_celebrity"],[2]],
		"cactus_base":[27,[],[2]],
		"cactus_promoted":[27,["promotion_cactus_pierce","promotion_cactus_shock","promotion_cactus_flood","promotion_cactus_scatter"],[2]],
		"fume_base":[11,[],[2]],
		"fume_poseidon":[11,["promotion_fume_day_patience","promotion_fume_surge","promotion_fume_hell_touch","promotion_fume_poseidon"],[2]],
		"bloomerang_base":[51,[],[2]],
		"bloomerang_promoted":[51,["promotion_bloomerang_crescent","promotion_bloomerang_slice","promotion_bloomerang_storm_blade","promotion_bloomerang_spiral"],[2]],
		"dandelion_base":[54,[],[2]],
		"dandelion_global":[54,["promotion_dandelion_all_wind","promotion_dandelion_spring","promotion_dandelion_lantern","promotion_dandelion_skyline"],[5]],
		"snapdragon":[55,["promotion_snapdragon_blaze","promotion_snapdragon_ruin","promotion_snapdragon_execute","promotion_snapdragon_hades"],[3]],
		"puff_base":[9,[],[2]],
		"puff_promoted":[9,["promotion_puff_day_patience","promotion_puff_nozzle","promotion_puff_spore_surge","promotion_puff_collective"],[2]],
		"cabbage":[33,[],[2]],
		"cabbage_arbiter_same":[33,[],[2]],
		"cabbage_arbiter_span":[33,[],[3]],
		"corn_arbiter_span":[35,[],[3]],
		"melon_arbiter_span":[40,[],[3]],
		"cabbage_gold":[33,["promotion_cabbage_gold"],[2]],
		"cabbage_split":[33,["promotion_cabbage_triple","promotion_cabbage_split","promotion_cabbage_again","promotion_cabbage_black"],[3]],
		"corn":[35,[],[2]],
		"corn_butter":[35,["promotion_corn_slippery","promotion_corn_butter_day","promotion_corn_gambler","promotion_corn_genetic"],[3]],
		"corn_air":[35,["promotion_corn_popcap","promotion_corn_airraid","promotion_corn_poison","promotion_corn_green"],[5]],
		"melon":[40,[],[2]],
		"melon_scatter":[40,["promotion_melon_scatter","promotion_melon_shatter","promotion_melon_burst","promotion_melon_kratos"],[1,2,3]],
		"three":[19,[],[1,2,3]],
		"three_flood":[19,["promotion_threepeater_flood","promotion_threepeater_assault","promotion_threepeater_siege","promotion_threepeater_lockdown"],[1,2,3]],
		"three_laser":[19,["promotion_threepeater_high_energy","promotion_threepeater_assault","promotion_threepeater_siege","promotion_threepeater_lockdown"],[1,2,3]],
		"three_kinetic":[19,["promotion_threepeater_flood","promotion_threepeater_kinetic","promotion_threepeater_siege","promotion_threepeater_finisher"],[1,2,3]],
		"electric":[52,[],[2]],
		"electric_spread":[52,["promotion_electric_pea_static_cling","promotion_electric_pea_spread","promotion_electric_pea_pulse_split","promotion_electric_pea_matrix"],[1,2,3]]
	}
	var key: String=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "cabbage"
	if not cases.has(key):
		get_tree().quit(2)
		return
	var cfg: Array=cases[key]
	var profile: PlantSpawnProfile=_profile(int(cfg[0]),cfg[1])
	if not cfg[1].is_empty() and profile==null:
		get_tree().quit(2)
		return
	var plant: Plant000Base=_game.board.cell_at(Vector2i(2,5 if key in ["star_base","star_aim"] else 1)).create_plant(int(cfg[0]),false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(plant),"birth "+key):
		get_tree().quit(2)
		return
	var targets: Array[Zombie000Base]=[]
	for row: int in cfg[2]:
		targets.append(_fixed_enemy(row,2 if key in ["star_base","star_aim"] else (3 if key.ends_with("_near") or key.begins_with("fume_") or key.begins_with("puff_") or key=="snapdragon" else 7),38 if key.contains("arbiter") else 1))
	if key.contains("arbiter"):
		_check(targets[0].covers_attack_lane(plant.lane),"multirow hurt contract includes source lane")
	var counts: Array[int]=[0,0,0] # 原生节点、电球及独立种子的胶片起手证据。
	var film_seed_starts: Array[int]=[0] # 蒲公英源株在禁止生产期新起手的次数。
	var monitor_dandelion: bool=key.begins_with("dandelion_")
	var lock_counts: Array[int]=[0,0]
	_game.bullets.child_entered_tree.connect(func(child: Node):
		if child is Bullet000NormBase:
			counts[0]+=1
			if child is Bullet000ParabolaBase:
				lock_counts[0]+=1
				if is_instance_valid(child.target_enemy) and targets.has(child.target_enemy):
					lock_counts[1]+=1
		elif child is ElectricPeaProjectile: counts[1]+=1
	)
	var attack:=plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	var unbound: bool=attack.supports_unbound_phase_charge() if attack!=null else true
	await _frames(480)
	var pending: int=_runtime.payload_buffer.pending_count()
	var tasks: int=_runtime.combat_queue.pending_count()
	var hp: Array[int]=[]
	for target: Zombie000Base in targets:
		hp.append(target.hp_component.curr_hp)
		_check(target.hp_component.curr_hp==100000,"no mist damage")
	print("SCHOOL_CHARGE ",key," unbound=",unbound," pending=",pending," tasks=",tasks," native_nodes=",counts[0]," electric_nodes=",counts[1])
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.FILM):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	if monitor_dandelion:
		var previous: int=plant._volleys_left
		for step: int in range(480):
			await _frames(1)
			if is_instance_valid(plant):
				if previous==0 and plant._volleys_left>0 and not plant.phase_allows_attack():
					film_seed_starts[0]+=1
				previous=plant._volleys_left
		print("SCHOOL_DANDELION_GATE ",key," forbidden_windups=",film_seed_starts[0]," film_nodes=",counts[0])
		_check(film_seed_starts[0]==0,"no new windup in execution-only phase")
	else:
		await _frames(240)
	var damage1: Array[int]=[]
	for i: int in targets.size():
		damage1.append(hp[i]-targets[i].hp_component.curr_hp)
	# 第二个黑白/胶片周期，排除一轮随机或动作尚未完成。
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.MONOCHROME):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	await _frames(480)
	for target: Zombie000Base in targets:
		_check(not target.phase_allows_hit(),"mist gate after switch")
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.FILM):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	await _frames(300)
	if key.contains("arbiter"):
		_check(lock_counts[0]>0 and lock_counts[1]==lock_counts[0],"all released lob locks use actual hurt span")
		_check(damage1[0]>0,"first film actual damage")
	if key in ["star_aim","star_front","cactus_promoted","cactus_base","fume_poseidon","bloomerang_base","bloomerang_promoted","dandelion_base","dandelion_global","three_laser","three_kinetic"]:
		_check(pending+tasks>0,"black produced queued payloads")
		_check(counts[0]>0 or key=="fume_poseidon","stored projectile credentials actually materialized")
		_check(damage1[0]>0,"first full film window actual damage")
	var damage: Array[int]=[]
	for i: int in targets.size():
		var target: Zombie000Base=targets[i]
		var loss: int=hp[i]-target.hp_component.curr_hp
		damage.append(loss)
		_check(Query.eligible(target,1) and loss>0,key+" legal row="+str(target.lane))
	print("SPECIAL_SCHOOL_RESULT ",key," damage1=",damage1," total=",damage," native_nodes=",counts[0]," electric_nodes=",counts[1]," lob_locks=",lock_counts," failures=",_failures)
	get_tree().quit(int(_failures>0))
