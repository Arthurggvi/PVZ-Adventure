## Formal stage acceptance, no manual phase assignment. All HP, drains,
## summons and combat actions are delivered through registered native objects.
extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
var game:MainGameManager
var joe:ZB000Base
var john:ZB000Base
var capture:Capture
var _frozen:Dictionary={}
var _complete:Array[StringName]=[]
var _failed:Array[StringName]=[]
func _ready()->void:
	get_tree().current_scene=null;process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func wait(seconds:float)->void:await get_tree().create_timer(seconds).timeout
func _process(_delta:float)->void:
	if not is_instance_valid(game):return
	for z:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		var id:int=z.get_instance_id()
		if _frozen.has(id):continue
		_frozen[id]=true
		if is_instance_valid(z.move_component):z.move_component.set_move_rate_source(get_instance_id(),0.)
		if is_instance_valid(z.attack_component):z.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
func _plants()->void:
	for row:int in range(4):
		for col:int in [1,3,5,7,8]:
			var cell:PlantCell=game.board.cell_at(Vector2i(row,col))
			if cell==null or not cell.living_plants().is_empty():continue
			var plant:Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P024TallNut,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			if is_instance_valid(plant):
				var attack:AttackComponentBase=plant.get_node_or_null("AttackComponent") as AttackComponentBase
				if attack!=null:attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
func _run_action(action:StringName)->bool:
	# 狂暴首招已自动起手时，等待同一次电压动作的完成信号。
	if joe.get("presentation").get("action") != action and not joe.play_action(action):return false
	capture.mark(&"native_action",action)
	var deadline:int=Time.get_ticks_msec()+45000
	while not _complete.has(action) and not _failed.has(action) and Time.get_ticks_msec()<deadline:
		if not is_instance_valid(joe) or joe.is_death or not game.zombie_manager.is_game_running():return false
		await get_tree().process_frame
	return _complete.has(action)
func _run()->void:
	get_tree().create_timer(195.,true,false,true).timeout.connect(func():push_error("JOE_INSTALL_TIMEOUT");get_tree().quit(2))
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	var manager:ZombieManager=game.zombie_manager
	john=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	joe=manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(john) and is_instance_valid(joe))
	john.place_boss_at_spawn(manager,john.get_default_boss_spawn_position(manager,1))
	joe.place_boss_at_spawn(manager,joe.get_default_boss_spawn_position(manager,2))
	john.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	joe.get_node("FurnaceBossRuntime").call("suspend_for_phase")
	var support:Node=manager.get_node_or_null("FurnaceBossReinforcements")
	if support!=null:support.set_process(false)
	var p:Node2D=joe.get("presentation")
	p.action_finished.connect(func(a:StringName):_complete.append(a);print("JOE_INSTALL_NATIVE_FINISHED ",a))
	p.action_failed.connect(func(a:StringName):_failed.append(a);push_error("JOE_INSTALL_NATIVE_FAILED "+String(a)))
	await wait(1.)
	# 在空格补入能承受接管电击的目标。
	_plants()
	game.card_manager.card_slot_battle.sun_value=5000
	joe.hp_component.apply_unblocked_loss(int(joe.hp_component.get_all_hp()*.60),BulletRegistry.AttackMode.Norm,false,false)
	assert(joe.boss_phase==1 and not bool(joe.get("phase_two_authority")))
	var hp:int=joe.hp_component.curr_hp
	john.hp_component.apply_unblocked_loss(int(john.hp_component.get_all_hp()*.85),BulletRegistry.AttackMode.Norm,false,false)
	await wait(.8)
	print("JOE_INSTALL_HALF_HP_NOT_TRIGGERED hp=",hp)
	capture=Capture.new();add_child(capture)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	if not await capture.begin(arg("--capture-sync="),"joe_authority_production",30.,170.):get_tree().quit(1);return
	await wait(.65)
	capture.mark(&"john_native_death")
	var id:int=john.get_instance_id()
	john.hp_component.Hp_loss_death(false)
	var c:Node=joe.get_node("JoePhaseTwo")
	assert(john.is_death and bool(c.get("transitioning")))
	await wait(2.)
	assert(is_instance_id_valid(id) and not is_instance_valid(c.get("_cine")))
	var deadline:int=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		var cine:Node=c.get("_cine") as Node
		if is_instance_valid(cine) and bool(cine.get("active")):
			assert(not is_instance_id_valid(id))
			capture.mark(&"joe_takeover_start")
			break
		await get_tree().process_frame
	assert(not is_instance_id_valid(id))
	while bool(c.get("transitioning")) and Time.get_ticks_msec()<deadline:await get_tree().process_frame
	assert(bool(joe.get("phase_two_authority")) and joe.boss_phase==2 and not bool(c.get("transitioning")))
	assert(joe.hp_component.curr_hp==hp)
	var service:Node=game.get_node("FurnaceDirector/JoeEmergencyAuthority")
	assert(is_instance_valid(service))
	capture.mark(&"native_phase2_active")
	_plants() # 首招在 1.5 秒后自动触发，先补足折射目标。
	var start: int = game.card_manager.card_slot_battle.sun_value # 记录三个被动扣款周期的起始余额。
	await wait(3.2)
	var now:int=game.card_manager.card_slot_battle.sun_value
	assert(start-now==120 and int(service.get("drain_ticks"))==3)
	print("JOE_INSTALL_PASSIVE_PROOF balance_loss=",start-now," ticks=",service.get("drain_ticks"))
	assert(await _run_action(&"voltage"))
	var report:Dictionary=joe.get("_combat").combat_report()
	assert(not report.voltage_hits.is_empty())
	print("JOE_INSTALL_VOLTAGE_PROOF ",JSON.stringify(report.voltage_hits))
	_plants()
	assert(await _run_action(&"boundary"))
	report=joe.get("_combat").combat_report()
	assert(is_equal_approx(float(report.boundary.get("multiplier",-1.)),.2))
	print("JOE_INSTALL_BOUNDARY_PROOF ",JSON.stringify(report.boundary))
	assert(await _run_action(&"summon"))
	report=joe.get("_combat").combat_report()
	assert(int(report.summon.landed)==4)
	print("JOE_INSTALL_NATIVE_SUMMON_PROOF ",JSON.stringify(report.summon))
	_plants()
	game.card_manager.card_slot_battle.sun_value=5000
	assert(await _run_action(&"stellar"))
	report=joe.get("_combat").combat_report()
	assert(int(report.stellar.drain_ticks)==20 and int(report.stellar.balance_stolen)==1000)
	print("JOE_INSTALL_STELLAR_PROOF ",JSON.stringify(report.stellar))
	var saved:Dictionary=joe.call("phase_state_for_save")
	assert(bool(saved.get("authority",false)) and float(saved.get("clock",0.))>41.)
	print("JOE_INSTALL_SAVE_PROOF ",JSON.stringify(saved))
	print("JOE_AUTHORITY_INSTALL_COMPLETE hp=",joe.hp_component.curr_hp," skills=",_complete," passive=",service.get("drain_total"))
	if not await capture.finish(20.):get_tree().quit(1);return
	await Stage.close(self,game);get_tree().quit(0)

