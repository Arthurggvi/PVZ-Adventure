extends Node
## 轻量豌豆与狂战士仙人掌的原生战斗回归；仅在隔离存档运行。
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Touch=preload("res://tests/rift/thorns_preparation_audit_cases.gd")
var fails:=0
var shots:=0
func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func check(ok:bool,label:String)->bool:
	if ok: print("PASS ",label)
	else: fails+=1; printerr("FAIL ",label)
	return ok
func _run()->void:
	if not check(OS.get_user_data_dir().contains("rift-berserker-audit"),"isolated profile"):
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var catalog:RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var build:=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=100
	build.event_battle={"seconds":1.5}
	var ids:Array[String]=[]
	for q:int in range(4):
		var entry:Dictionary={"kind":"base","definition":"cactus","stars":0,"affix_limit":5,"affixes":[{"id":"classic_berserker","quality":q}],"score":RiftRarity.score(int(catalog.bases.cactus.intrinsic_score),2,5),"slot_count":2,"fire_strategy":"serial"}
		var uid:String=build.inventory.grant_frozen(entry)
		if not check(not uid.is_empty(),"grant cactus quality "+str(q)):
			get_tree().quit(2); return
		build.initialize_slots(uid)
		ids.append(uid)
	var plain:String=Fixture.card(build,"base","cactus",[],2)
	ids.append(plain)
	# Screenshot regression: equipped single-slot thorns cactus.
	var thorn_entry: Dictionary={"kind":"base","definition":"cactus","stars":0,"affix_limit":1,"affixes":[{"id":"classic_thorns","quality":0}],"score":RiftRarity.instance_score(catalog.bases.cactus,1,1),"slot_count":1,"fire_strategy":"serial"}
	var thorn: String=build.inventory.grant_frozen(thorn_entry)
	build.initialize_slots(thorn)
	check(not thorn.is_empty() and RiftRarity.tier(int(thorn_entry.score))==1,"screenshot rare single slot cactus")
	ids.append(thorn)
	var ammo_ids:Array[String]=[]
	for i:int in range(ids.size()): ammo_ids.append(Fixture.card(build,"projectile","ice_pea" if ids[i]==thorn else "pea"))
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.berserker.cactus"
	encounter.auto_lily=true
	encounter.enemies=[{"species":1,"lane":0,"offset":0,"time":40.0,"tier":"base","affixes":[]}]
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level:ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var policy:=RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy=policy
	Global.game_para=level
	if not check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")==OK,"native battle"):
		get_tree().quit(2); return
	var deadline:int=Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var rt:RiftBattleRuntime=policy._runtime
	if not check(is_instance_valid(rt) and rt._prepared,"prepared"):
		get_tree().quit(2); return
	var old:RiftBattleView=rt._panel
	var hud:=RiftBattleHud.new()
	rt._game.canvas_layer_ui.add_child(hud)
	hud.setup(build)
	hud.equip_requested.connect(rt._equip)
	rt._panel=hud
	rt._preview._panel=hud
	hud.bind_battle(rt._port)
	hud.refresh("",false)
	old.queue_free()
	await get_tree().process_frame
	var program:RiftAffixProgram=rt._effects.program
	var board:BoardRuntime=rt._game.board
	for i:int in range(ids.size()):
		var cell:PlantCell=board.cell_at(Vector2i(i,1))
		if ids[i]==thorn:
			check(build.try_equip(ids[i],0,ammo_ids[i]),"equip ice before thorn placement")
		var drop:Dictionary=Touch.touch(hud,ids[i],cell)
		check(drop.get("started",false) and drop.get("placed",false) and not drop.get("drag_left",true),"touch placement "+str(i))
		await get_tree().process_frame
		check(program.plants.is_empty(),"static prep "+str(i))
		check(rt._preview._markers.has(ids[i]),"visible marker "+str(i))
		var ammo:String=ammo_ids[i]
		check(ids[i]==thorn or build.try_equip(ids[i],0,ammo),"equip "+str(i))
	check(rt._port.recall(ids[0]),"recall")
	check(rt._port.deploy(ids[0],board.cell_at(Vector2i(0,2))),"redeploy")
	rt._start()
	if not check(rt._is_fighting(),"fight started"):
		get_tree().quit(2); return
	var manager:ZombieManager=rt._game.zombie_manager
	rt._effects._event_perks.advance(8.0)
	var first_target:Zombie000Base
	for i:int in range(ids.size()):
		var plant:Plant000Base=program.living(ids[i])
		if not check(plant is Plant027Cactus,"live cactus "+str(i)): continue
		var actor:RiftClassicActor=program.classic.actors.get(ids[i])
		check(is_zero_approx(actor.damage_bonus()),"full hp bonus "+str(i))
		var spawn:PlantCell=board.cell_at(Vector2i(i,5))
		var zombie:Zombie000Base=manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[i],{Zombie000Base.E_ZInitAttr.Lane:i,Zombie000Base.E_ZInitAttr.CurrZombieRowType:spawn.get_spawn_terrain_type(),Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false},spawn.get_spawn_global_position())
		if not check(is_instance_valid(zombie),"zombie "+str(i)): continue
		zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		await get_tree().physics_frame
		await get_tree().physics_frame
		check(zombie.can_receive_control_effects() and is_zero_approx(zombie.action_rate()),"late spawn frozen "+str(i)+" rate="+str(zombie.action_rate()))
		if i==0: first_target=zombie
		var hp:HpComponent=plant.hp_component
		if ids[i]==thorn:
			check(hp is HpComponentPlant and hp.reflects_damage and is_equal_approx(hp.reflect_damage_fraction,0.25),"thorn cactus actual 25 percent reflection")
		plant.be_hit_from(maxi(1,hp.max_hp/2),zombie,BulletRegistry.AttackMode.Norm)
		var expected:float=floorf(hp.missing_health_percent()/5.0)*(float(i+1)*0.01 if i<4 else 0.0)
		check(is_equal_approx(actor.damage_bonus(),expected),"injury bonus "+str(i)+" actual="+str(actor.damage_bonus())+" expected="+str(expected))
		hp.heal(hp.max_hp)
		check(is_zero_approx(actor.damage_bonus()),"healing resets bonus "+str(i))
		var weapon:AttackComponentBulletBase=actor.attack()
		check(is_instance_valid(weapon) and weapon.cadence is RiftFireScheduler,"native scheduler "+str(i))
	rt._effects._event_perks.advance(2.0)
	for zombie:Zombie000Base in manager.all_zombies_1d:
		check(is_equal_approx(zombie.action_rate(),1.0),"stasis released")
	rt._game.bullets.child_entered_tree.connect(func(n:Node): if n is Bullet000NormBase: shots+=1)
	for i:int in range(360):
		await get_tree().physics_frame
	check(shots>0,"real projectiles emitted "+str(shots))
	if is_instance_valid(first_target):
		await _flight_modes(rt._game,program.living(ids[0]),first_target)
	else: check(false,"flight target survived")
	print("RIFT_NATIVE_REGRESSIONS_RESULT failures=",fails)
	rt._game.queue_free()
	for i:int in 5: await get_tree().process_frame
	get_tree().quit(int(fails>0))


## 验证无移动子树的轻量弹体支持所有弹道绑定形式；运行于真实战斗场景。
func _flight_modes(game:MainGameManager,plant:Plant000Base,zombie:Zombie000Base)->void:
	var scene:PackedScene=load("res://scenes/bullet/bullet_001_pea.tscn")
	var weapon:AttackComponentBulletBase=plant.get_node("AttackComponent")
	var origin:Vector2=weapon.markers_2d_bullet[0].global_position
	var paras:Dictionary=weapon.get_bullet_paras(origin,Vector2.RIGHT)
	paras[Bullet000NormBase.E_InitParasAttr.Enemy]=zombie
	paras[Bullet000NormBase.E_InitParasAttr.EnemyGloPos]=zombie.global_position
	var names:Array[String]=["direct","lob","tracking","stationary","return"]
	var projectiles:Array[Bullet000NormBase]=[]
	for mode:String in names:
		var bullet:Bullet000NormBase=scene.instantiate()
		check(bullet.get_node_or_null("MovementComponent")==null,"node-free source "+mode)
		var tracking:WeakRef=weakref(zombie) if mode=="tracking" else null
		var stationary:float=0.5 if mode=="stationary" else 0.0
		var distance:float=35.0 if mode=="return" else 0.0
		var ok:bool=BulletFlightBinding.install(bullet,game,mode=="lob",paras,tracking,stationary,distance)
		if not check(ok,"flight admission "+mode):
			bullet.free()
			continue
		var motion:Node=bullet.get_node_or_null("BoundFlightMovement")
		match mode:
			"direct": check(bullet.flight_binding==null and motion==null,"direct preserves node-free path")
			"lob": check(motion is BulletMovementParabola,"lob uses native parabola")
			"tracking": check(motion is BulletMovementTrack,"tracking uses native tracking")
			_: check(motion is BulletMovementLinear,"special linear movement "+mode)
		bullet.is_can_up=false
		bullet.init_bullet(paras)
		game.bullets.add_child(bullet)
		projectiles.append(bullet)
	# 捕获同一战斗时钟下的运动与驻留行为，不只验证离树构造。
	if projectiles.size()==names.size():
		var starts:Array[Vector2]=[]
		for bullet:Bullet000NormBase in projectiles: starts.append(bullet.global_position)
		for i:int in 5: await get_tree().physics_frame
		for i:int in projectiles.size():
			var bullet:Bullet000NormBase=projectiles[i]
			check(is_instance_valid(bullet) and (bullet.global_position.is_equal_approx(starts[i]) if names[i]=="stationary" else bullet.global_position.distance_to(starts[i])>0.1),"live movement "+names[i])
		for i:int in 40: await get_tree().physics_frame
		check(not is_instance_valid(projectiles[3]),"stationary retires")
		check(not is_instance_valid(projectiles[4]),"return retires")
	for bullet:Bullet000NormBase in projectiles:
		if is_instance_valid(bullet): bullet.queue_free()
	var invalid:Bullet000NormBase=scene.instantiate()
	check(not BulletFlightBinding.install(invalid,game,true,{}),"invalid lob rejected")
	invalid.free()
