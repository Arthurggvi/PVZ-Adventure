extends Node

const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var build: RiftBuildState
var rt: RiftBattleRuntime
var failures: int=0
var checked_pairs: int=0
var valid_pairs: int=0
var births: int=0
var shots: int=0
var accepted_shots: int=0
var natural: Dictionary={}
var uid_by_base: Dictionary={}
var ammo_ids: Dictionary={}
var direct_phase: bool=false
var birth_book_coverage: Dictionary={}

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool,label: String) -> bool:
	if not ok:
		failures+=1
		print("INTEGRATED FAIL ",label)
	return ok

func card(kind: String,id: String,slots: int,mode: String,books: Array) -> String:
	var table: Dictionary=build.catalog.bases if kind=="base" else build.catalog.projectiles
	var entry: Dictionary={"kind":kind,"definition":id,"stars":0,"affix_limit":5,"affixes":books,"score":RiftRarity.instance_score(table[id],slots,5)}
	if kind=="base":
		entry["slot_count"]=slots
		entry["fire_strategy"]=mode
	var uid: String=build.inventory.grant_frozen(entry)
	if kind=="base" and not uid.is_empty():
		build.initialize_slots(uid)
	return uid

func _records(ids: Array) -> Array:
	var result: Array=[]
	for id: String in ids:
		result.append({"id":id,"quality":0})
	return result

func _pairs(catalog: RiftAffixCatalog) -> void:
	var ids: Array[String]=catalog.player_book_ids()
	for target: String in ["base","projectile"]:
		var books: Array=[]
		for id: String in ids:
			var d: Dictionary=catalog.definitions[id]
			if target in d.targets:
				books.append({"id":id,"quality":d.qualities.size()-1})
		for slots: int in ([0,1,2,3,4] if target=="base" else [0]):
			for mode: String in (RiftFireStrategy.IDS if target=="base" else ["serial"]):
				for i: int in books.size():
					for j: int in range(i+1,books.size()):
						var a: Variant=catalog.resolve([books[i],books[j]],target,slots,mode)
						var b: Variant=catalog.resolve([books[j],books[i]],target,slots,mode)
						checked_pairs+=1
						if a!=null:
							valid_pairs+=1
						if not check((a==null)==(b==null),"pair order "+str([target,slots,mode,books[i],books[j]])):
							continue
						if a!=null:
							var aa: Dictionary=RiftAffixCatalog.effect_map(a)
							var bb: Dictionary=RiftAffixCatalog.effect_map(b)
							check(aa==bb,"pair effect order "+str([target,slots,mode,books[i],books[j],aa,bb]))
	print("PAIR_RESULT checked=",checked_pairs," valid=",valid_pairs," failed=",failures)

func _capacity(catalog: RiftBuildCatalog) -> void:
	var b: String=card("base","pea",4,"serial",_records(["magazine_discount"]))
	var compound: String=RiftEventComposite.identity(_records(["classic_heavy","freeze_hit","classic_crit"]))
	var p: String=card("projectile","cob_cannon",0,"serial",[{"id":compound,"quality":0}])
	if not check(not b.is_empty() and not p.is_empty(),"valid composite fixture"):
		return
	var marked: bool=build.inventory.apply_event_mods(b,{"socket_affixes":{"0":{"id":"classic_heavy","quality":0}}})
	var equipped: bool=build.try_equip(b,0,p)
	if check(marked and equipped,"composite+slot mark accepted by inventory and equip"):
		var loadouts:=RiftBattleLoadouts.new(build)
		var actual: Array=loadouts.projectile_at(b,0,p).affixes
		var raw: Array=[]
		for r: Dictionary in actual:
			raw.append({"id":r.id,"quality":r.quality})
		var cost: int=build.inventory.socket_capacity(b,0,p)
		print("COMPOSITE_MARK records=",raw," own_cost=",build.inventory.capacity(p)," socket_cost=",cost," damage_multiplier=",RiftAffixCatalog.multiply_effect(actual,"damage_multiplier"))
		check(catalog.affix_catalog.resolve(raw,"projectile",0,"serial")!=null,"effective projectile affixes violate catalog identity rule")
	var other: String=card("base","pea",1,"serial",[])
	check(not build.try_equip(other,1,p),"out of range socket rejected")
	print("CAPACITY_RESULT failures=",failures)

func _run() -> void:
	if not OS.get_user_data_dir().to_lower().contains("rift-integrated-audit"):
		get_tree().quit(2); return
	if not Global.start_profile_services():
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var user: String="integrated-%s"%Time.get_ticks_usec()
	if not Global.user_manager.add_user(user).is_empty() or not Global.user_manager.set_current_user(user) or not Global.reload_session_for_current_user():
		get_tree().quit(2); return
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	build=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=1000
	print("CATALOG bases=",catalog.bases.size()," ammo=",catalog.projectiles.size()," books=",catalog.affix_catalog.player_book_ids().size())
	_pairs(catalog.affix_catalog)
	_capacity(catalog)
	for id: String in catalog.projectiles:
		var uid: String=card("projectile",id,0,"serial",_records(["freeze_hit","classic_twin","classic_crit","haunt","recursion"]))
		if check(not uid.is_empty(),"ammo grant "+id):
			ammo_ids[id]=uid
	var index: int=0
	for id: String in catalog.bases:
		var shooting: bool=RiftBaseTraits.shoots(catalog.bases[id])
		var books: Array=_records(["classic_berserker","classic_sturdy","revive","classic_thorns","scavenger"])
		var slots: int=0
		var mode: String="serial"
		if shooting:
			slots=4
			mode=RiftFireStrategy.IDS[index%3]
			books=_records(["classic_berserker","after_sound","death_spray","magazine_side","classic_breed"])
			if id in ["cactus","lob_probe","cattail","corn_pult"]:
				books=_records(["classic_berserker","after_sound","death_spray","magazine_side","revive"])
			if id=="split_pea":
				books=_records(["after_sound","cycle","classic_berserker","classic_multi","classic_breed"])
				mode="serial"
			index+=1
		var uid: String=card("base",id,slots,mode,books)
		if check(not uid.is_empty(),"base grant "+id):
			uid_by_base[id]=uid
		if shooting and not uid.is_empty():
			for slot: int in slots:
				var ammo: String=Fixture.card(build,"projectile",["pea","explosive","cob_cannon","star"][slot],["freeze_hit","haunt","classic_twin","recursion","classic_crit"])
				check(build.try_equip(uid,slot,ammo),"equip "+id+":"+str(slot))
			natural[uid]={"root":0,"affix":0}
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.integrated.payload"
	for lane: int in 5:
		encounter.enemies.append({"species":1,"lane":lane,"offset":-2,"time":0.1,"tier":"base","affixes":[]})
	encounter.enemies.append({"species":1,"lane":0,"offset":0,"time":180.0,"tier":"base","affixes":[]})
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_01_day.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var policy:=RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy=policy
	Global.game_para=level
	if get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn")!=OK:
		get_tree().quit(2); return
	var deadline: int=Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	rt=policy._runtime
	if not check(is_instance_valid(rt) and rt._prepared,"native prepared"):
		get_tree().quit(2); return
	await _births(catalog)
	index=0
	for id: String in uid_by_base:
		if not RiftBaseTraits.shoots(catalog.bases[id]):
			continue
		var uid: String=uid_by_base[id]
		check(rt._port.deploy(uid,rt._game.board.cell_at(Vector2i(index%5,index/5))),"deploy "+id)
		index+=1
	rt._game.zombie_manager.signal_zombie_created.connect(_hold)
	rt._game.bullets.child_entered_tree.connect(_observe)
	rt._start()
	if not check(rt._is_fighting(),"native fighting"):
		get_tree().quit(2); return
	for frame: int in 600:
		await get_tree().physics_frame
		if rt._finished:
			break
	for id: String in uid_by_base:
		if not RiftBaseTraits.shoots(catalog.bases[id]):
			continue
		var uid: String=uid_by_base[id]
		print("NATURAL ",id," ",natural[uid])
		if int(natural[uid].root)==0:
			print("NATURAL UNSAMPLED ",id," target geometry not guaranteed")
	var split_uid: String=uid_by_base.get("split_pea","")
	if not split_uid.is_empty():
		var p: RiftAffixProgram=rt._effects.program
		print("SPLIT GROUP count=",p.fire.counts.get(split_uid,0)," last=",p.fire.last_volley.has(split_uid)," pending=",p.fire._groups.get(split_uid))
		check(int(p.fire.counts.get(split_uid,0))>0,"split pea actually fired")
	direct_phase=true
	await _matrix(catalog)
	await _death_stress()
	print("INTEGRATED_RESULT pairs=",checked_pairs," valid_pairs=",valid_pairs," birth_preflights=",births," birth_affixes=",birth_book_coverage.size()," payload_attempts=",shots," payload_accepted=",accepted_shots," failures=",failures)
	get_tree().quit(int(failures>0))

func _births(catalog: RiftBuildCatalog) -> void:
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(2,4))
	for id: String in catalog.bases:
		if not uid_by_base.has(id):
			continue
		var shooting: bool=RiftBaseTraits.shoots(catalog.bases[id])
		for slots: int in ([1,2,3,4] if shooting else [0]):
			for mode: String in (RiftFireStrategy.IDS if shooting else ["serial"]):
				var books: Array=_birth_books(catalog.affix_catalog,slots,mode,births)
				var uid: String=card("base",id,slots,mode,books)
				if not check(not uid.is_empty(),"birth grant "+id):
					continue
				var plan: RiftCombatPlacement=RiftCombatPlacement.prepare(rt._effects.program,uid,cell)
				births+=1
				check(plan!=null,"off-tree birth "+str([id,slots,mode]))
				plan=null
				build.consume_base(uid)
		await get_tree().process_frame

func _hold(z: Zombie000Base) -> void:
	if is_instance_valid(z) and not z.is_death:
		z.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
		z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		z.hp_component.max_hp=1000000
		z.hp_component.curr_hp=1000000

func _observe(node: Node) -> void:
	if direct_phase or not node is Bullet000NormBase:
		return
	for link: Dictionary in node.combat_hit_resolved.get_connections():
		for value: Variant in (link.callable as Callable).get_bound_arguments():
			if value is Dictionary and natural.has(value.get("base_uid","")):
				var result: Dictionary=natural[value.base_uid]
				if int(value.source)==RiftShotEmitter.Source.ROOT:
					result.root+=1
				elif int(value.source)==RiftShotEmitter.Source.AFFIX:
					result.affix+=1
				return

func _matrix(catalog: RiftBuildCatalog) -> void:
	var program: RiftAffixProgram=rt._effects.program
	for id: String in uid_by_base:
		if not RiftBaseTraits.shoots(catalog.bases[id]):
			continue
		var uid: String=uid_by_base[id]
		var actor: RiftClassicActor=program.classic.actors.get(uid)
		if not check(actor!=null and actor.living()!=null,"matrix actor "+id):
			continue
		var plant: Plant000Base=actor.living()
		var attack: AttackComponentBulletBase=actor.attack()
		var target: Character000Base=null
		for zombie: Zombie000Base in rt._game.zombie_manager.all_zombies_1d:
			if is_instance_valid(zombie) and not zombie.is_death and zombie.lane==plant.lane:
				target=zombie; break
		if not check(is_instance_valid(target),"matrix target "+id):
			continue
		var base: Dictionary=program.base_snapshot(uid)
		for ammo_id: String in ammo_ids:
			var ammo: Dictionary=program.loadouts.projectile(ammo_ids[ammo_id])
			var origin: Vector2=attack.markers_2d_bullet[0].global_position
			var lob: RiftLobPresentation=RiftLobPresentation.for_attack(attack)
			if lob!=null:
				origin=lob.release_origin()
			var params: Dictionary=attack.get_unaligned_bullet_paras(origin,Vector2.RIGHT)
			params[Bullet000NormBase.E_InitParasAttr.Enemy]=target
			params[Bullet000NormBase.E_InitParasAttr.EnemyGloPos]=target.hurt_box_component.global_position
			var shot: Dictionary=RiftShotEmitter.capture(params,ammo,rt._game.board.local_pitch(plant.plant_cell).x,base,1.0,RiftShotEmitter.Source.ROOT,plant)
			program.fire.prepare_root(shot,uid,ammo,base,0)
			if base.get("topology","")=="tracking":
				shot["track_target"]=weakref(target)
			elif base.get("topology","")=="returning":
				shot["return_distance"]=300.0
			shots+=1
			if RiftShotEmitter.spawn(rt._game,shot,rt._effects.on_hit,program):
				accepted_shots+=1
			else:
				check(false,"native payload "+id+"/"+ammo_id)
		for frame: int in 30:
			await get_tree().physics_frame
		print("PAYLOAD_GROUP ",id," accepted=",accepted_shots," attempted=",shots)
	for frame: int in 240:
		await get_tree().physics_frame

func _birth_books(catalog: RiftAffixCatalog,slots: int,mode: String,index: int) -> Array:
	var books: Array=[{"id":"classic_berserker","quality":index%4}]
	var all: Array[String]=catalog.player_book_ids()
	var start: int=posmod(index*37,all.size())
	for offset: int in all.size():
		var id: String=all[(start+offset)%all.size()]
		var trial: Array=books.duplicate()
		trial.append({"id":id,"quality":catalog.quality_count(id)-1})
		if catalog.resolve(trial,"base",slots,mode)!=null:
			books=trial
		if books.size()==5:
			break
	for book: Dictionary in books:
		birth_book_coverage[book.id]=true
	return books

func _death_stress() -> void:
	var program: RiftAffixProgram=rt._effects.program
	var tracked: Dictionary={}
	for id: String in ["cactus","lob_probe","cattail","corn_pult"]:
		var uid: String=uid_by_base.get(id,"")
		var plant: Plant000Base=program.living(uid)
		if check(is_instance_valid(plant),"death fixture "+id):
			tracked[uid]=plant.get_instance_id()
			plant.hp_component.Hp_loss_death(false)
	for step: int in 300:
		await get_tree().physics_frame
	var restored: int=0
	for uid: String in tracked:
		var plant: Plant000Base=program.living(uid)
		if check(is_instance_valid(plant) and plant.get_instance_id()!=tracked[uid],"revive new native entity "+uid):
			restored+=1
	print("DEATH_STRESS restored=",restored," attempted=",tracked.size()," pending=",rt._effects._pending.size()," bullets=",rt._game.bullets.get_child_count())
	var battle: MainGameManager=rt._game
	battle.process_mode=Node.PROCESS_MODE_DISABLED
	get_tree().current_scene=null
	battle.queue_free()
	for frame: int in 12:
		await get_tree().process_frame
	check(not is_instance_valid(battle),"native battle teardown")
