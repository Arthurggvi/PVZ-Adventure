## 已离手相位攻击的晚到敌人与源株退场回归；禁止强制发射或直接扣血。
extends "res://tests/adventure/audit_special_target_school.gd"

## [param key] 对应原生合法链，不需要先有可索敌角色。
func _case(key: String) -> Array:
	match key:
		"star": return [30,["promotion_starfruit_aim","promotion_starfruit_stellar","promotion_starfruit_comet","promotion_starfruit_celebrity"],2,5,2,2,1]
		"cactus": return [27,["promotion_cactus_pierce","promotion_cactus_shock","promotion_cactus_flood","promotion_cactus_scatter"],2,1,2,7,1]
		"cactus_guided": return [27,["promotion_cactus_guided","promotion_cactus_shock","promotion_cactus_flood","promotion_cactus_burst"],2,1,5,7,17]
		"cactus_native_sky": return [27,[],2,1,2,7,17]
		"cactus_sky": return [27,["promotion_cactus_pierce","promotion_cactus_shock","promotion_cactus_flood","promotion_cactus_scatter"],2,1,2,7,17]
		"poseidon": return [11,["promotion_fume_day_patience","promotion_fume_surge","promotion_fume_hell_touch","promotion_fume_poseidon"],2,1,2,3,1]
		"boomerang": return [51,["promotion_bloomerang_crescent","promotion_bloomerang_slice","promotion_bloomerang_storm_blade","promotion_bloomerang_spiral"],2,1,2,7,1]
		"dandelion": return [54,["promotion_dandelion_all_wind","promotion_dandelion_spring","promotion_dandelion_lantern","promotion_dandelion_skyline"],2,1,5,7,1]
	return []

func _run() -> void:
	seed(20261207)
	if not OS.get_user_data_dir().contains("school_phase_20261205"):
		get_tree().quit(2)
		return
	if not Global.start_profile_services():
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String="phase-lifetime-"+str(Time.get_ticks_usec())
	if not (Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user()):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(2)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"phase_lifetime")
	_runtime.remaining=60.0
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var key: String=args[0] if not args.is_empty() else "dandelion"
	var remove_source: bool=args.has("remove")
	var cfg: Array=_case(key)
	if cfg.is_empty():
		get_tree().quit(2)
		return
	var profile: PlantSpawnProfile=_profile(int(cfg[0]),cfg[1])
	var cell: PlantCell=_game.board.cell_at(Vector2i(int(cfg[2]),int(cfg[3])))
	var plant: Plant000Base=cell.create_plant(int(cfg[0]),false,false,false,false,profile,PlantCell.PlacementOrigin.LevelSetup)
	if not _check(is_instance_valid(plant),"source deployed"):
		get_tree().quit(2)
		return
	var emitted: Array[int]=[0,0,0,0]
	var observed:=func(child: Node):
		if child is Bullet000NormBase:
			emitted[0]+=1
			if child is DandelionSeed:
				emitted[1]+=1
				if child._locked_id!=0:
					emitted[2]+=1
			if child is Bullet017Boomerang and not child._shot.allow_echo and not child._shot.is_split:
				emitted[3]+=1
	_game.bullets.child_entered_tree.connect(observed)
	await _frames(480)
	var queued: int=_runtime.combat_queue.pending_count()+_runtime.payload_buffer.pending_count()
	_check(queued>0,"empty mist produced real credentials")
	_check(emitted[0]==0,"empty mist allocates no native projectile nodes")
	if remove_source:
		plant.character_death()
		await _frames(12)
		_check(not is_instance_valid(plant) or plant.is_death,"source retired after natural release")
		_check(_runtime.combat_queue.pending_count()+_runtime.payload_buffer.pending_count()>=queued,"source retirement does not discard committed attack")
	var enemy: Zombie000Base=_fixed_enemy(int(cfg[4]),int(cfg[5]),int(cfg[6]))
	await _frames(10)
	_check(not enemy.phase_allows_hit(),"late enemy has mist immunity")
	var hp: int=enemy.hp_component.get_all_hp()
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.FILM):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	var first_hit: int=-1
	var closest: float=INF
	var first_id: int=0
	var initial_seed: int=0
	for step: int in range(540):
		await _frames(1)
		if enemy.hp_component.get_all_hp()<hp and first_hit<0:
			first_hit=step
		if key=="dandelion":
			for bullet: Node in _game.bullets.get_children():
				if bullet is DandelionSeed and not bullet._child:
					if first_id==0:
						first_id=bullet.get_instance_id()
						initial_seed=bullet._locked_id
					closest=minf(closest,bullet.global_position.distance_to(Query.bounds(enemy).get_center()))
	if int(cfg[6])==17:
		_check(enemy is Zombie017Balloon and enemy.is_pop,"actual original balloon armor was popped")
	else:
		_check(Query.eligible(enemy,1),"late enemy remains legally hittable")
	_check(first_hit>=0,"committed late-target actual damage")
	_check(_runtime.combat_queue.pending_count()+_runtime.payload_buffer.pending_count()==0,"execution drains all committed tasks")
	if key=="dandelion":
		_check(initial_seed==enemy.get_instance_id() and emitted[2]>0,"late target acquired only during actual release")
	if key=="boomerang" and not remove_source:
		_check(emitted[3]>0,"real catch yields at least one nonrecursive echo")
	_runtime.request_switch()
	if not await _wait_settle(Runtime.Phase.MONOCHROME):
		get_tree().quit(2)
		return
	_runtime.remaining=60.0
	var frozen_hp: int=enemy.hp_component.get_all_hp()
	await _frames(90)
	_check(enemy.hp_component.get_all_hp()==frozen_hp,"no residual damage in mist")
	print("PHASE_LIFETIME_RESULT ",key," remove=",remove_source," queued=",queued," emitted=",emitted," first_hit_frame=",first_hit," damage=",hp-frozen_hp," locked_id=",initial_seed," closest=",closest," failures=",_failures)
	get_tree().quit(int(_failures>0))
