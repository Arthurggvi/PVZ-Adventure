## 第三轮隔离验收：真实输入分发、会话异常边界、房间批量出生与资源开销。
extends Node
const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
const Admission=preload("res://scripts/rift/battle/rift_formation_admission.gd")
const Art=preload("res://scripts/rift/battle/rift_formation_art.gd")
var failures: int=0
var passes: int=0

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func check(ok: bool,label: String) -> void:
	if ok: passes+=1; print("PASS ",label)
	else: failures+=1; printerr("FAIL ",label)

func _frames(n: int=3) -> void:
	for i: int in n: await get_tree().process_frame

func _screen(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5)

## 物理窗口坐标输入经过 Input.parse_input_event，允许引擎根据项目设置自行模拟鼠标。
func _touch(view: Viewport,index: int,at: Vector2,pressed: bool,canceled: bool=false) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=view.get_final_transform()*at
	e.pressed=pressed
	e.canceled=canceled
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _move(view: Viewport,index: int,from: Vector2,to: Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=view.get_final_transform()*to
	e.relative=view.get_final_transform().basis_xform(to-from)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _metrics() -> Dictionary:
	return {"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}

func _run() -> void:
	if not OS.get_user_data_dir().contains("rift-thorns-prep-test-third"):
		get_tree().quit(2); return
	Global.save_service.stop_autosave()
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var build:=RiftBuildState.new(catalog,false,7)
	build.capacity_limit=100
	var thorn: String=Fixture.card(build,"base","wallnut",["classic_thorns"])
	var plain: String=Fixture.card(build,"base","wallnut")
	var ice: String=Fixture.card(build,"base","ice")
	var pea: String=Fixture.card(build,"base","pea",[],2)
	Fixture.card(build,"projectile","pea")
	var encounter:=RiftEncounterDefinition.new()
	encounter.encounter_id=&"test.third.audit"
	encounter.auto_lily=true
	encounter.enemies=[{"species":1,"lane":0,"offset":0,"time":40.0,"tier":"base","affixes":[]}]
	encounter=encounter.freeze(7,catalog.enemy_threat,catalog.enemy_affixes)
	var level: ResourceLevelData=load("res://resources/level_date_resource/mode_adventure/adventure_03_pool.tres").duplicate(true)
	level.look_show_zombie=false
	level.can_choosed_card=false
	level.monster_mode=ConstLevelData.E_MonsterMode.Null
	level.is_day_sun=false
	var policy:=RiftBattlePolicy.new(build,encounter,null)
	level.battle_policy=policy
	Global.game_para=level
	if get_tree().change_scene_to_file("res://scenes/main/MainGame02Back.tscn")!=OK: get_tree().quit(2); return
	var deadline: int=Time.get_ticks_msec()+30000
	while (not is_instance_valid(policy._runtime) or not policy._runtime._entry_ready) and Time.get_ticks_msec()<deadline: await get_tree().process_frame
	var rt: RiftBattleRuntime=policy._runtime
	if not is_instance_valid(rt) or not rt._prepared: get_tree().quit(2); return
	var old: RiftBattleView=rt._panel
	var hud:=RiftBattleHud.new()
	rt._game.canvas_layer_ui.add_child(hud)
	hud.setup(build)
	rt._panel=hud
	rt._preview._panel=hud
	hud.bind_battle(rt._port)
	hud.refresh("",false)
	old.queue_free()
	var transition: Node=rt._game.get_node_or_null("SceneTransition")
	while is_instance_valid(transition) and transition.busy and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	check(rt._game.is_visual_ready() and (transition==null or not transition.busy),"entry and reveal complete before input")
	await _frames(5)
	var view: Viewport=hud.get_viewport()
	var cell: PlantCell=rt._game.board.cell_at(Vector2i(0,1))
	var target: Vector2=rt._port.cell_center(cell.cell_id)
	var token: RiftBattleToken=hud._header.roster.token_for(thorn)
	var token2: RiftBattleToken=hud._header.roster.token_for(plain)
	print("INPUT_DEFAULT ",Input.emulate_mouse_from_touch," setting=",ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true)," viewport=",view.get_visible_rect()," transform=",view.get_final_transform())
	var prior: bool=Input.emulate_mouse_from_touch
	var modes: Array[bool] = [prior,not prior]
	if OS.get_cmdline_user_args().has("--raw-only"): modes = [false]
	if OS.get_cmdline_user_args().has("--emulated-only"): modes = [true]
	for emulate: bool in modes:
		Input.emulate_mouse_from_touch=emulate
		token=hud._header.roster.token_for(thorn)
		token2=hud._header.roster.token_for(plain)
		var source: Vector2=_screen(token)
		var second: Vector2=_screen(token2)
		_touch(view,0,source,true)
		await _frames(1)
		var captured: bool=token._holding
		print("FIRST_PRESS ",JSON.stringify({"emulation":emulate,"touch":token._touch,"holding":token._holding,"claimed":hud._touch_session.blocked_for(token2),"second_touch_before":token2._touch,"second_holding_before":token2._holding}))
		_touch(view,1,second,true)
		await _frames(1)
		var exclusive: bool=token2._touch<0 and not token2._holding
		print("SECOND_PRESS ",JSON.stringify({"emulation":emulate,"touch":token2._touch,"holding":token2._holding,"claimed":hud._touch_session.blocked_for(token2),"primary_touch":token._touch}))
		_touch(view,1,second,false)
		await _frames(1)
		print("SECOND_RELEASE ",JSON.stringify({"emulation":emulate,"selected":hud._uid,"secondary_holding":token2._holding}))
		_move(view,0,source,target)
		await _frames(2)
		var active: bool=hud._touch_session.active()
		var native: bool=view.gui_is_dragging()
		_touch(view,0,target,false)
		await _frames(5)
		var placed: bool=build.cell_for(thorn)==cell.cell_id
		print("DISPATCH ",JSON.stringify({"emulation":emulate,"captured":captured,"exclusive":exclusive,"raw_drag":active,"native_drag":native,"placed":placed,"left_drag":view.gui_is_dragging(),"left_raw":hud._touch_session.active()}))
		check(captured and placed and not view.gui_is_dragging() and not hud._touch_session.active(),"full engine dispatch "+str(emulate))
		check(exclusive,"second touch excluded "+str(emulate))
		if view.gui_is_dragging(): view.gui_cancel_drag()
		hud._touch_session.cancel()
		hud._pointer.cancel_gesture()
		if not build.cell_for(thorn).is_empty(): rt._port.recall(thorn)
		await _frames(6)
	Input.emulate_mouse_from_touch=prior
	# 预热重复物种与所有32种定义；比较当前同步路径的实际 CPU/节点变化。
	var large:=RiftBuildState.new(catalog,false,9)
	for id: String in catalog.bases:
		var n: int=RiftBaseTraits.MIN_SLOTS if RiftBaseTraits.shoots(catalog.bases[id]) else 0
		Fixture.card(large,"base",id,[],n)
	for i: int in 100: Fixture.card(large,"base","wallnut",["classic_thorns"])
	var program: RiftAffixProgram=rt._effects.program
	var original: RiftBuildState=program.build
	var original_loadouts: RiftBattleLoadouts=program.loadouts
	program.build=large
	program.loadouts=RiftBattleLoadouts.new(large)
	await _frames(5)
	var base: Dictionary=_metrics()
	var t: int=Time.get_ticks_usec()
	var issue: String=Admission.validate(rt._deployment,large,rt._game.board)
	var admission_us: int=Time.get_ticks_usec()-t
	var after_admission: Dictionary=_metrics()
	var cache=Art.new()
	var warmed: bool=cache.begin_warm(rt._game,large,true)
	var art_us: int=0
	var peak_us: int=0
	var slices: int=0
	var peak_nodes: int=0
	var peak_bytes: int=0
	var status: int=0 if warmed else -1
	while status==0:
		await _frames(1)
		t=Time.get_ticks_usec()
		status=cache.step()
		var elapsed: int=Time.get_ticks_usec()-t
		art_us+=elapsed
		peak_us=maxi(peak_us,elapsed)
		slices+=1
		var sample: Dictionary=_metrics()
		peak_nodes=maxi(peak_nodes,sample.nodes)
		peak_bytes=maxi(peak_bytes,sample.static_bytes)
	warmed=status==1
	var art_count: int=cache._templates.size()
	var immediate: Dictionary=_metrics()
	await _frames(3)
	var settled: Dictionary=_metrics()
	cache.clear()
	await _frames(3)
	print("PREWARM ",JSON.stringify({"inventory":large.base_ids().size(),"species":art_count,"admission_us":admission_us,"art_us":art_us,"peak_slice_us":peak_us,"slices":slices,"peak_nodes":peak_nodes,"peak_bytes":peak_bytes,"before":base,"after_admission":after_admission,"immediate":immediate,"settled":settled,"released":_metrics(),"issue":issue}))
	check(issue.is_empty() and warmed,"large inventory admission and art")
	program.build=original
	program.loadouts=original_loadouts
	# 故障注入：第一株提交的原生创建信号使第二株在同批内失去格子资格。
	var wet: PlantCell=rt._game.board.cell_at(Vector2i(2,1))
	var dry: PlantCell=rt._game.board.cell_at(Vector2i(0,2))
	check(rt._port.deploy(thorn,wet) and rt._port.deploy(plain,dry),"rollback fixture deployed")
	var formation: Dictionary=build.formation()
	var interrupt: Callable=func(_cell: PlantCell,_species: int): dry.set_planting_block(&"audit_interrupt",true)
	wet.signal_plant_create.connect(interrupt,CONNECT_ONE_SHOT)
	rt._start()
	var empty: bool=program.living(thorn)==null and program.living(plain)==null and wet.living_plants(true).is_empty() and dry.living_plants(true).is_empty()
	print("ROLLBACK ",JSON.stringify({"prepared":rt._prepared,"fighting":rt._is_fighting(),"formation_preserved":build.formation()==formation,"live_empty":empty,"actor_keys":program.classic.actors.keys(),"plant_keys":program.plants.keys(),"sun":program.earned_sun}))
	check(rt._prepared and not rt._is_fighting() and build.formation()==formation and empty and program.earned_sun==0 and program.plants.is_empty() and program.classic.actors.is_empty(),"partial commit rollback")
	dry.set_planting_block(&"audit_interrupt",false)
	await _frames(4)
	rt._start()
	check(rt._is_fighting() and program.living(thorn)!=null and program.living(plain)!=null and is_instance_valid(wet.get_support_plant()),"retry after rollback")
	rt._game.queue_free()
	await _frames(5)
	print("THIRD_AUDIT passes=",passes," failures=",failures)
	get_tree().quit(int(failures>0))
