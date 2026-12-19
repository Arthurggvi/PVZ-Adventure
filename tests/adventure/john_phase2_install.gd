extends Node
const Stage=preload("res://tests/adventure/joe_acceptance_stage.gd")
const Capture=preload("res://tests/adventure/furnace_capture_audio.gd")
var game:MainGameManager
var john:ZB000Base
var joe:ZB000Base
var capture:Capture
var _completed:Array[StringName]=[]
var _failed:Array[StringName]=[]
var _frozen:Dictionary={}
var _fan_targets_added:bool=false
func _ready()->void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()
func arg(prefix:String)->String:
	for a:String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):return a.trim_prefix(prefix)
	return ""
func _process(_delta:float)->void:
	if not is_instance_valid(game) or not game.zombie_manager.is_game_running():return
	# Isolation only: native reinforcement spawn and hit processing remain live.
	for zombie:Zombie000Base in game.zombie_manager.all_zombies_1d:
		if not is_instance_valid(zombie) or zombie.is_death:continue
		var id:int=zombie.get_instance_id()
		if not _frozen.has(id):
			_frozen[id]=true
			if is_instance_valid(zombie.move_component):zombie.move_component.set_move_rate_source(get_instance_id(),0.0)
	if is_instance_valid(john):
		var c:Node=john.get_node_or_null("JohnPhaseTwo/JohnPhaseTwoCinematic")
		if not _fan_targets_added and is_instance_valid(c) and float(c.get("t"))>=38.5:
			_fan_targets_added=true;_plant_fixture()
			print("INSTALL_FAN_REAL_TARGETS_READY")
func _wait(seconds:float)->void:
	await get_tree().create_timer(seconds).timeout
func _plant_fixture()->void:
	for row:int in range(4):
		for col:int in [0,2,4,6,8,9]:
			var cell:PlantCell=game.board.cell_at(Vector2i(row,col))
			if cell==null or not cell.living_plants().is_empty():continue
			var plant:Plant000Base=cell.create_plant(CharacterRegistry.PlantType.P001PeaShooterSingle,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)
			if is_instance_valid(plant):
				var attack:AttackComponentBase=plant.get_node_or_null("AttackComponent") as AttackComponentBase
				if attack!=null:attack.disable_component(ComponentNormBase.E_IsEnableFactor.InitType)
func _wait_action(action:StringName)->bool:
	if not john.play_action(action):return false
	capture.mark(&"native_skill_requested",action)
	var deadline:int=Time.get_ticks_msec()+50000
	while not _completed.has(action) and not _failed.has(action) and Time.get_ticks_msec()<deadline:
		if not is_instance_valid(john) or not is_instance_valid(game) or not game.zombie_manager.is_game_running():return false
		await get_tree().process_frame
	return _completed.has(action)
func _run()->void:
	game=await Stage.open(self,false,true,false)
	assert(is_instance_valid(game))
	john=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB008John)
	joe=game.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe)
	assert(is_instance_valid(john) and is_instance_valid(joe))
	var controller:Node=john.get_node("JohnPhaseTwo")
	var presentation:Node=john.get("presentation")
	presentation.action_finished.connect(func(action:StringName):_completed.append(action);print("INSTALL_NATIVE_ACTION_FINISHED ",action))
	presentation.action_failed.connect(func(action:StringName):_failed.append(action);push_error("INSTALL_NATIVE_ACTION_FAILED "+String(action)))
	await _wait(.9)
	_plant_fixture()
	joe.hp_component.apply_unblocked_loss(int(joe.hp_component.get_all_hp()*.85),BulletRegistry.AttackMode.Norm,false,false)
	await _wait(.8)
	assert(not john.get("phase_two_overloaded"))
	print("INSTALL_NATIVE_BOSSES john=",john.get_instance_id()," joe=",joe.get_instance_id()," lanes=",john.lane,",",joe.lane)
	print("CINEMATIC_BGM ",SoundManager.bgm_play.stream.resource_path)
	capture=Capture.new();add_child(capture)
	if not await capture.begin(arg("--capture-sync="),"john_phase2_production",30.,150.):get_tree().quit(1);return
	await _wait(.6)
	capture.mark(&"joe_hp_death")
	joe.hp_component.Hp_loss_death(false)
	assert(joe.is_death)
	var deadline:int=Time.get_ticks_msec()+90000
	while not (bool(controller.get("committed")) and not bool(controller.get("transitioning"))) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	assert(bool(controller.get("committed")) and not bool(controller.get("transitioning")))
	assert(john.lane==2 and bool(john.get("phase_two_overloaded")))
	assert(game.has_node("FurnaceDirector/JohnPhase2Collapse"))
	print("INSTALL_PHASE2_ACTIVE lane=",john.lane," hp=",john.hp_component.curr_hp)
	capture.mark(&"native_phase2_active")
	await _wait(1.0) # 在狂暴自动过载起手前接入原有的手动技能顺序。
	_plant_fixture()
	assert(await _wait_action(&"stomp"))
	assert(john.lane==2)
	_plant_fixture()
	assert(await _wait_action(&"earthbreaker"))
	_plant_fixture()
	assert(await _wait_action(&"barrage"))
	await _wait(.5)
	print("INSTALL_PHASE_STATE ",JSON.stringify(john.call("phase_state_for_save")))
	print("JOHN_PHASE2_INSTALL_COMPLETE lane=",john.lane," native=",_completed)
	if not await capture.finish(20.):get_tree().quit(1);return
	await Stage.close(self,game)
	get_tree().quit(0)
