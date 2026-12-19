## 真实乱流场景验证十本多弹槽附魔；固定敌人位置仅为测量，不替换任何实际发射或扣血。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var rt: RiftBattleRuntime
var build: RiftBuildState
var roles: Dictionary={}
var samples: Dictionary={}
var failures: int=0
var passed: int=0
var death_hits: Array[int]=[]

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool,label: String) -> bool:
	if ok:
		passed+=1
		print("MAG NATIVE PASS ",label)
	else:
		failures+=1
		printerr("MAG NATIVE FAIL ",label)
	return ok

func _run() -> void:
	if not check(OS.get_user_data_dir().to_lower().contains("rift-magazine"),"isolated profile"):
		get_tree().quit(2); return
	if not check(Global.start_profile_services(),"profile services"):
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var user: String="mag-native-%s"%Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(),"profile initialized"):
		get_tree().quit(2); return
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	build=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=200
	var specs: Array=[
		["full","pea_dual",["magazine_full"],["fire_pea","ice_pea","electric","explosive"]],
		["spray","pea",["magazine_spray"],["fire_pea","ice_pea","electric","explosive"]],
		["heavy","pea_dual",["magazine_heavy","magazine_same"],["","fire_pea","fire_pea","ice_pea"]],
		["side","pea",["magazine_side"],["fire_pea","ice_pea","electric","explosive"]],
		["passive","pea",["magazine_speed","magazine_max","magazine_mix","magazine_discount","magazine_death"],["fire_pea","ice_pea","electric","explosive"]]]
	for spec: Array in specs:
		var uid: String=Fixture.card(build,"base",spec[1],spec[2],4)
		if not check(not uid.is_empty(),"grant "+str(spec[0])):
			get_tree().quit(2); return
		roles[uid]=spec[0]
		samples[spec[0]]=[]
		for slot: int in spec[3].size():
			if str(spec[3][slot]).is_empty():
				continue
			var ammo: String=Fixture.card(build,"projectile",spec[3][slot])
			if not check(build.try_equip(uid,slot,ammo),"equip "+str(spec[0])+":"+str(slot)):
				get_tree().quit(2); return
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.native.magazine"
	for lane: int in 5:
		encounter.enemies.append({"species":1,"lane":lane,"offset":-2,"time":0.1,"tier":"base","affixes":[]})
	encounter.enemies.append({"species":1,"lane":0,"offset":0,"time":30.0,"tier":"base","affixes":[]})
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var policy:=RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy=policy
	Global.game_para=level
	if not check(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")==OK,"native lawn"):
		get_tree().quit(2); return
	var deadline: int=Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	rt=policy._runtime
	if not check(is_instance_valid(rt) and rt._prepared,"native prepared"):
		get_tree().quit(2); return
	var lane: int=0
	for uid: String in roles:
		check(rt._port.deploy(uid,rt._game.board.cell_at(Vector2i(lane,1))),"deployed "+str(roles[uid]))
		lane+=1
	rt._game.zombie_manager.signal_zombie_created.connect(_hold)
	rt._game.bullets.child_entered_tree.connect(_shot)
	rt._start()
	if not check(rt._is_fighting(),"native fighting"):
		get_tree().quit(2); return
	var passive: String=str(roles.find_key("passive"))
	var weapon: AttackComponentBulletBase=rt._effects.program.classic.actors[passive].attack()
	check(is_equal_approx(weapon._attack_rate_multiplier,1.6),"live pressure +60 percent")
	for step: int in 480:
		await get_tree().physics_frame
		if rt._finished:
			break
	_validate_shots()
	var old: String=build.sockets(passive)[3]
	check(build.try_equip(passive,3,"") and is_equal_approx(weapon._attack_rate_multiplier,1.4),"live unequip pressure +40 percent")
	check(build.try_equip(passive,3,old) and is_equal_approx(weapon._attack_rate_multiplier,1.6),"live reequip")
	await _test_death(passive)
	print("RIFT_MAG_NATIVE_RESULT passed=",passed," failed=",failures)
	get_tree().quit(int(failures>0))

func _hold(z: Zombie000Base) -> void:
	if not is_instance_valid(z) or z.is_death:
		return
	z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
	z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	z.hp_component.max_hp=100000
	z.hp_component.curr_hp=100000

func _shot(node: Node) -> void:
	if not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if not value is Dictionary or not roles.has(value.get("base_uid","")):
				continue
			var p: Dictionary=value.parameters
			samples[roles[value.base_uid]].append({"source":int(value.source),"uid":str(value.ammo_uid),"slot":int(value.get("socket_index",-1)),"factor":float(value.regular_factor),"angle":(p[Bullet000NormBase.E_InitParasAttr.Direction] as Vector2).angle(),"lane":int(p.get(Bullet000NormBase.E_InitParasAttr.BulletLane,-1)),"time":rt._effects.program.timeline.elapsed})
			return

func _validate_shots() -> void:
	var roots: Dictionary={}
	var children: Dictionary={}
	for role: String in samples:
		roots[role]=[]
		children[role]=[]
		for shot: Dictionary in samples[role]:
			(roots[role] if shot.source==RiftShotEmitter.Source.ROOT else children[role]).append(shot)
	var full: Array=roots.full
	var ok: bool=full.size()>=12 and full.size()%4==0
	for i: int in range(0,full.size()-3,4):
		var group: Array=full.slice(i,i+4)
		var slots: Array=group.map(func(s: Dictionary):return s.slot)
		ok=ok and slots==[0,1,2,3] and absf(group[0].time-group[3].time)<0.001
		if i>=4:
			ok=ok and absf(float(full[i].time-full[i-4].time)-2.0)<0.20
	print("FULL_GROUP_TIMES ",full.map(func(item: Dictionary):return item.time))
	check(ok,"full fires exactly four roots per two-second group")
	var spray: Array=children.spray
	var spray_ok: bool=roots.spray.size()>0 and spray.size()>=3 and spray.size()<=roots.spray.size()*3
	for item: Dictionary in spray:
		spray_ok=spray_ok and absf(item.angle)<=PI/6+0.001 and is_equal_approx(item.factor,0.5)
	check(spray_ok,"spray fan and half damage; bounded extra count")
	var heavy_ok: bool=not roots.heavy.is_empty()
	for item: Dictionary in roots.heavy:
		heavy_ok=heavy_ok and item.slot==1 and is_equal_approx(item.factor,2.05)
	check(heavy_ok,"heavy first real slot, +80% and same +25%")
	var side_ok: bool=children.side.size()>=2 and children.side.size()<=roots.side.size()*2
	for item: Dictionary in children.side:
		side_ok=side_ok and item.lane in [2,4] and is_equal_approx(item.factor,1.0)
	check(side_ok,"side real neighboring lanes, no recursion")
	var passive_ok: bool=not roots.passive.is_empty()
	for item: Dictionary in roots.passive:
		passive_ok=passive_ok and is_equal_approx(item.factor,2.2)
	check(passive_ok,"full house and mixed damage on actual shots")
	for role: String in samples:
		print("MAG SAMPLE ",role," roots=",roots[role].size()," children=",children[role].size()," first=",roots[role].slice(0,4))

func _test_death(uid: String) -> void:
	var plant: Plant000Base=rt._effects.program.living(uid)
	var manager: ZombieManager=rt._game.zombie_manager
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(4,2))
	var z: Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[4],{Zombie000Base.E_ZInitAttr.Lane:4,Zombie000Base.E_ZInitAttr.CurrZombieRowType:cell.get_spawn_terrain_type(),Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false},cell.get_spawn_global_position())
	if not check(is_instance_valid(z),"real death target"):
		return
	_hold(z)
	z.hp_component.combat_damage_resolved.connect(func(loss: int,_cause: int,tags: int):if (tags&CombatHitScope.HitTag.EXPLOSION)!=0: death_hits.append(loss))
	for i: int in 3:
		await get_tree().physics_frame
	plant.hp_component.Hp_loss_death(false)
	for i: int in 3:
		await get_tree().physics_frame
	print("MAG DEATH ",death_hits)
	check(death_hits.count(120)>=1 and death_hits.count(60)>=2 and death_hits.count(105)>=1,"four real death blasts by base ammo damage")
