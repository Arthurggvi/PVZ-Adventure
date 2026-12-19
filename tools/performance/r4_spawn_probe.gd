## R4 真实地图进战、首波原生出生、额外冷物种及全部合图完成的匹配对照。
extends Node

const PREFIX := "res://resources/adventure/baked_zombie_appearance/"
var _report: Dictionary = {}

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r4-spawn-probe"))
	assert(DisplayServer.get_name() != "headless")
	Global.save_service.stop_autosave()
	seed(20261202)
	var username := "r4-spawn"
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	Global.global_game_state.adventure_state.tutorial_steps["character_skill_desktop"] = true
	Global.global_game_state.adventure_state.tutorial_steps["character_skill_mobile"] = true
	assert(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK)
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	var started: int = Time.get_ticks_usec()
	assert(AdventureSession.enter_stage(1,StagePhaseDefinition.Kind.NORMAL,get_tree().current_scene.get_node("SceneTransition")))
	var expected: String = Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.MainGameFront]
	assert(await _wait_scene(expected))
	_report["entry_ms"] = float(Time.get_ticks_usec()-started)/1000.0
	var game: MainGameManager = Global.main_game
	var manager: ZombieManager = game.zombie_manager
	var scheduler: ZombieUpdateScheduler = manager.periodic_updates
	var warm: Array = _baked_leases()
	_report["prepared"] = warm
	_report["revealed_video_bytes"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	_report["reveal_atlas"] = scheduler.atlas_usage()
	var deadline: int = Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and (game.main_game_progress!=MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.card_slot_norm.card_slot_candidate.is_content_ready()):
		await get_tree().process_frame
	assert(game.main_game_progress==MainGameManager.E_MainGameProgress.CHOOSE_CARD)
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	chooser._on_re_card_button_pressed()
	await get_tree().create_timer(0.5).timeout
	chooser._on_texture_button_pressed()
	deadline = Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	assert(game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME)
	# Same source scene readiness for both variants. Measure real native factory and visual work separately.
	_report["spawns"] = []
	for pair: Array in [[1,&"base"],[6,&"elite"],[8,&"elite"],[23,&"elite"],[1001,&"elite"]]:
		var species: int = pair[0]
		var tier: StringName = pair[1]
		var scene: PackedScene = Global.character_registry.get_zombie_info(species,CharacterRegistry.ZombieInfoAttribute.ZombieScenes)
		var key: String = "%s:%s" % [scene.resource_path,tier]
		assert(not manager._appearances.has(key),"cold key "+key)
		var row: ZombieRow = manager.all_zombie_rows[2]
		started = Time.get_ticks_usec()
		var actor: Zombie000Base = manager.create_norm_zombie(species,row,{
			Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
			Zombie000Base.E_ZInitAttr.Lane:2,Zombie000Base.E_ZInitAttr.CurrWave:-1,
			Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh:false},
			Vector2(850,row.zombie_create_position.global_position.y),Callable(),AdventureZombieTierBinding.new(tier))
		var elapsed: float = float(Time.get_ticks_usec()-started)/1000.0
		assert(is_instance_valid(actor) and actor.adventure_tier_id==tier)
		assert(manager._appearances.has(key))
		var usage: Dictionary = scheduler.atlas_usage()
		_report.spawns.append({"species":species,"tier":str(tier),"spawn_ms":elapsed,"pending":usage.pending,"charged_bytes":usage.charged_bytes})
		if species==1 and not warm.is_empty():
			assert(not _baked_leases().has(PREFIX+"1_base.res") and usage.pending==0,"consume prepared pack")
		if species!=1:
			assert(not ResourceLoader.has_cached(PREFIX+"%d_%s.res"%[species,tier]),"unprepared spawn must not cold-read baked pack")
		# Remove the actual test actor after its original appearance and lifecycle were established.
		actor.queue_free()
		await get_tree().process_frame
	var drain_started: int = Time.get_ticks_usec()
	var frames: int = 0
	deadline = Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline and int(scheduler.atlas_usage().pending)>0:
		await get_tree().process_frame
		frames+=1
	assert(int(scheduler.atlas_usage().pending)==0)
	_report["atlas_drain_frames"] = frames
	_report["atlas_drain_ms"] = float(Time.get_ticks_usec()-drain_started)/1000.0
	_report["after_atlas"] = scheduler.atlas_usage()
	_report["after_video_bytes"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var menu: Control = game.get_node("CanvasLayerUI/All_UI/BattlePauseMenu")
	menu._set_menu_open(true)
	await get_tree().create_timer(1.2,true,false,true).timeout
	menu.return_main_menu()
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	assert(_baked_leases().is_empty())
	for i: int in 30:
		await get_tree().process_frame
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size()==1)
	var file: FileAccess = FileAccess.open(args[0],FileAccess.WRITE)
	assert(file!=null)
	file.store_string(JSON.stringify(_report));file.close()
	print("R4_SPAWN_PROBE_PASS ",JSON.stringify(_report))
	get_tree().quit(0)

func _baked_leases() -> Array:
	var result: Array = []
	for path: String in Global.character_registry._battle_scope._resources:
		if path.begins_with(PREFIX):
			result.append(path)
	return result

func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path==path and not scene.get_node("SceneTransition").busy:
			return true
		await get_tree().process_frame
	return false
