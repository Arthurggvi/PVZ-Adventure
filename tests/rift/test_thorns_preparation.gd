## 使用隔离的原生泳池战场回归备战几何、附魔及真实部署。
extends Node

const Fixture = preload("res://tests/rift/event_rework_fixture.gd")
var failures: int = 0
var passes: int = 0

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if ok:
		passes += 1
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
	return ok

func _finish() -> void:
	print("RIFT_PREP_RESULT passes=", passes, " failures=", failures)
	get_tree().quit(int(failures > 0))

func _run() -> void:
	if not check(OS.get_user_data_dir().contains("rift-thorns-prep-test"), "isolated profile"):
		_finish()
		return
	Global.save_service.stop_autosave()
	var catalog: RiftBuildCatalog = load("res://resources/rift/build/prototype_catalog.tres")
	var build := RiftBuildState.new(catalog, false, 7)
	build.capacity_limit = 80
	var plain: String = Fixture.card(build, "base", "wallnut")
	var thorn: String = Fixture.card(build, "base", "wallnut", ["classic_thorns"])
	var water_nut: String = Fixture.card(build, "base", "wallnut", ["classic_thorns"])
	var ice_uid: String = Fixture.card(build,"base","ice")
	var shooter: String = Fixture.card(build,"base","pea",[],2)
	var ammo: String = Fixture.card(build,"projectile","pea")
	if not check(not plain.is_empty() and not thorn.is_empty() and not water_nut.is_empty() and not ice_uid.is_empty() and not shooter.is_empty() and not ammo.is_empty(), "native card definitions"):
		_finish()
		return
	var encounter := RiftEncounterDefinition.new()
	encounter.encounter_id = &"test.thorns.preparation"
	encounter.auto_lily = true
	encounter.enemies = [{"species":1,"lane":0,"offset":0,"time":2.0,"tier":"base","affixes":[]}]
	encounter = encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level: ResourceLevelData = load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	var policy := RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy = policy
	Global.game_para = level
	if not check(get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")==OK,"native pool scene opens"):
		_finish()
		return
	var deadline: int = Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var rt: RiftBattleRuntime = policy._runtime
	if not check(is_instance_valid(rt) and rt._prepared and rt.accepts_assembly(),"native preparation ready"):
		_finish()
		return
	var board: BoardRuntime = rt._game.board
	var a: PlantCell = board.cell_at(Vector2i(0,0))
	var b: PlantCell = board.cell_at(Vector2i(0,1))
	var c: PlantCell = board.cell_at(Vector2i(0,2))
	var pool: PlantCell = board.cell_at(Vector2i(2,1))
	var program: RiftAffixProgram = rt._effects.program
	var quote: RiftCombatPlacement = rt._deployment.quote(thorn,a)
	if not check(quote!=null and quote._core.plant==null and not quote._core.can_commit() and quote.commit()==null,"geometry quote owns no actor and cannot commit"):
		_finish()
		return
	var wet: RiftCombatPlacement = rt._deployment.quote(water_nut,pool)
	if not check(wet!=null and wet._support!=null and wet._support.plant==null and wet._core.plant==null,"water quote creates no actors"):
		_finish()
		return
	var actual: RiftCombatPlacement = rt._deployment.prepare(water_nut,pool)
	check(actual!=null and actual._support!=null and wet.support_offset()==(actual._support.plant as Plant000DownBase).plant_up_position,"native lily offset agrees with quote")
	actual=null
	wet=null
	quote=null
	var audit: Script = preload("res://tests/rift/thorns_preparation_audit_cases.gd")
	var matrix: Dictionary = audit.geometry(rt,a,pool)
	print("GEOMETRY_MATRIX ",JSON.stringify(matrix))
	check(matrix.rejected.is_empty() and matrix.mismatches.is_empty(),"all catalog geometry agrees with native preparation")
	var before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var safe: bool = true
	for i: int in range(120):
		var plan: RiftCombatPlacement = rt._deployment.quote(thorn,a if i%2==0 else b)
		safe = safe and plan!=null and plan._core.plant==null
		safe = safe and bool(rt._port.preview_placement(thorn,a).allowed)
	check(safe and program.plants.is_empty(),"120 hover cycles never materialize plant")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==before,"hover leaves no orphan nodes")
	# 同一个原生运行时挂载发行版 HUD；不依赖档案写入许可。
	var old_panel: RiftBattleView = rt._panel
	var hud := RiftBattleHud.new()
	rt._game.canvas_layer_ui.add_child(hud)
	hud.setup(build)
	hud.equip_requested.connect(rt._equip)
	rt._panel = hud
	rt._preview._panel = hud
	hud.bind_battle(rt._port)
	hud.refresh("",false)
	old_panel.queue_free()
	await get_tree().process_frame
	# 独立触屏桥覆盖取消与有效释放，随后恢复原测试阵容。
	var touch_cancel: Dictionary = audit.touch(hud,thorn,b,true,plain)
	print("TOUCH_CANCEL ",JSON.stringify(touch_cancel))
	await get_tree().process_frame
	await get_tree().process_frame
	var touch_drop: Dictionary = audit.touch(hud,thorn,b)
	print("TOUCH_DROP ",JSON.stringify(touch_drop))
	check(touch_cancel.get("started",false) and not touch_cancel.get("placed",true) and not touch_cancel.get("drag_left",true),"raw touch cancellation")
	check(touch_drop.get("started",false) and touch_drop.get("placed",false) and not touch_drop.get("drag_left",true),"raw touch release through direct session")
	check(touch_cancel.get("exclusive",false) and touch_drop.get("press_released",false) and not touch_drop.get("native_drag",true) and not touch_drop.get("point_meta",true),"one touch owner without synthetic mouse")
	if not build.cell_for(thorn).is_empty(): rt._port.recall(thorn)
	await get_tree().process_frame
	await get_tree().process_frame
	check(rt._port.deploy(plain,a),"plain wallnut deploy")
	check(not rt._port.deploy(thorn,a),"occupied formation rejected")
	# 以实际 HUD 拖放入口执行荆棘坚果部署，覆盖界面回调与牌列重排。
	var payload: Dictionary = {"rift_scope":hud._pointer.scope,"kind":"base","uid":thorn}
	var point: Vector2 = rt._port.cell_center(b.cell_id)
	var local: Vector2 = hud._pointer.get_global_transform_with_canvas().affine_inverse()*point
	check(hud._pointer._can_drop_data(local,payload),"production HUD accepts thorn drop")
	hud._pointer._drop_data(local,payload)
	check(build.cell_for(thorn)==b.cell_id,"production HUD thorn wallnut deploy")
	check(audit.board_drag(hud,b,c) and build.cell_for(thorn)==c.cell_id,"board touch moves original plant and releases capture")
	check(rt._port.deploy(thorn,b),"restore thorn position")
	hud._quick.select_base(shooter)
	hud._quick._present(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var equip: Dictionary = audit.raw_drag(hud,hud._quick.ammunition.token_for(ammo),audit.center(hud._quick.slots[0]))
	check(equip.get("started",false) and build.sockets(shooter)[0]==ammo,"raw touch equip commits actual socket")
	await get_tree().process_frame
	await get_tree().process_frame
	check(not hud._quick.ammunition._held,"ammo rail released after touch drag")
	var transfer: Dictionary = audit.raw_drag(hud,hud._quick.slots[0],audit.center(hud._quick.slots[1]))
	check(transfer.get("started",false) and build.sockets(shooter)[0].is_empty() and build.sockets(shooter)[1]==ammo,"raw slot-to-slot transfer")
	await get_tree().process_frame
	var unload: Dictionary = audit.raw_drag(hud,hud._quick.slots[1],audit.center(hud._quick._unload))
	check(unload.get("started",false) and build.sockets(shooter)[1].is_empty(),"raw touch unload")
	hud._quick.dismiss()
	hud._quick.hide()
	var templates: Dictionary = rt._preview._art._templates.duplicate()
	var repeated: bool = true
	for i: int in range(24):
		repeated = rt._port.deploy(thorn,c) and repeated
		repeated = rt._port.recall(thorn) and repeated
		repeated = rt._port.deploy(thorn,b) and repeated
		await get_tree().process_frame
	check(repeated and program.plants.is_empty(),"24 move recall redeploy cycles remain static")
	check(rt._port.deploy(water_nut,pool),"water thorn wallnut deploy")
	await get_tree().process_frame
	check(rt._preview._markers.size()==3 and program.plants.is_empty(),"three static formation markers only")
	check(templates.size()==4 and rt._preview._art._templates==templates,"prewarmed shared templates reused across deployment")
	rt._start()
	if not check(rt._is_fighting(),"real formation starts"):
		_finish()
		return
	check(rt._preview._art._templates.is_empty(),"preparation templates released on battle start")
	var normal: Plant000Base = program.living(plain)
	var spiked: Plant000Base = program.living(thorn)
	var water: Plant000Base = program.living(water_nut)
	check(is_instance_valid(normal) and is_instance_valid(spiked) and is_instance_valid(water),"three living actors registered")
	if is_instance_valid(normal) and is_instance_valid(spiked) and is_instance_valid(water):
		var hp: HpComponentPlant = spiked.hp_component as HpComponentPlant
		check(not (normal.hp_component as HpComponentPlant).reflects_damage and hp.reflects_damage and is_equal_approx(hp.reflect_damage_fraction,0.25),"thorns preserves actual 25 percent reflection")
		check(is_instance_valid(pool.get_support_plant()) and (water.hp_component as HpComponentPlant).reflects_damage,"lily support and water thorns committed")
		# 从原生工厂生成攻击者，直接执行原生命中，不用假造反伤结果。
		var manager: ZombieManager = rt._game.zombie_manager
		var spawn: PlantCell = board.cell_at(Vector2i(0,5))
		var zombie: Zombie000Base = manager.create_norm_zombie(CharacterRegistry.ZombieType.Z001Norm,manager.all_zombie_rows[0],{Zombie000Base.E_ZInitAttr.Lane:0,Zombie000Base.E_ZInitAttr.CurrZombieRowType:spawn.get_spawn_terrain_type(),Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false},spawn.get_spawn_global_position())
		if check(is_instance_valid(zombie),"native attacker spawned"):
			zombie.move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsDisable)
			var plant_before: int = hp.curr_hp
			var zombie_before: int = zombie.hp_component.curr_hp
			spiked.be_hit_from(100,zombie,BulletRegistry.AttackMode.Norm)
			check(plant_before-hp.curr_hp==100 and zombie_before-zombie.hp_component.curr_hp==25,"real attack returns 25 damage")
			var frozen: Dictionary = await audit.ice(rt,ice_uid,zombie)
			print("RIFT_ICE ",JSON.stringify(frozen))
			check(frozen.get("placed",false) and absf(float(frozen.get("freeze",0.0))-4.0)<0.1 and int(frozen.get("damage",0))==20,"real ash ice freezes target for four seconds")
	rt._game.queue_free()
	for i: int in range(5):
		await get_tree().process_frame
	_finish()
