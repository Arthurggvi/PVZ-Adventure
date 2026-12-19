## 四技能验收共用真实熔炉与隔离档案；不修改正式波次、存档或战斗数值。
extends RefCounted

## [param host] 提供场景树；[param low]、[param nightmare] 选择现有画质与关卡模式。
## 返回正常选卡并进入主战斗的正式熔炉，验收只暂停继续出怪。
static func open(host: Node, low: bool, nightmare: bool) -> MainGameManager:
	assert(OS.get_user_data_dir().contains("furnace-review"), "Independent review user directory required")
	Global.save_service.stop_autosave()
	var username := "john-four-%s" % Time.get_ticks_usec() # 每次验收独立档案。
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	Global.config_service.optional_rendering_disabled = low
	var state: AdventureState = Global.global_game_state.adventure_state # 当前隔离冒险存档。
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state, &"wonderland.frozen_tundra", StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = [] # 使用新档案已有的合法卡牌。
	for snapshot: Dictionary in Global.adventure_inventory.list_cards(): # 每张已有卡牌的快照。
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	var index := AdventureStageRegistry.JOHN_FURNACE # 正式熔炉场景注册号。
	var stage: StageDefinition = AdventureStageCatalog.load_stage(index) # 正式关卡定义。
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE if nightmare else StagePhaseDefinition.Kind.NORMAL) # 沿用正式阶段配置。
	assert(AdventureSession._start_battle_attempt(index, stage, phase))
	while not is_instance_valid(Global.main_game):
		await host.get_tree().process_frame
	var battle: MainGameManager = Global.main_game # 正式战斗控制器。
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await host.get_tree().process_frame
	var chooser: CardSlotNorm = battle.card_manager.card_slot_norm # 通过现有选卡流程入场。
	for uid: String in state.selected_card_uids: # 本次选中的卡牌实例标识。
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid) # 对应候选控件。
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await host.get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	battle.zombie_manager.zombie_wave_manager.suspend_advancement(&"john_four_acceptance")
	battle.day_suns_manager.pause_day_sun()
	assert(battle.board.extent == Vector2i(4, 11))
	var species: Array[CharacterRegistry.PlantType] = [CharacterRegistry.PlantType.P001PeaShooterSingle, CharacterRegistry.PlantType.P001PeaShooterSingle, CharacterRegistry.PlantType.P004WallNut, CharacterRegistry.PlantType.P001PeaShooterSingle] # 实景演员检验共同光照，完整四招录制期间不堆积无关阳光掉落。
	for row: int in range(4): # 棋盘有效行。
		for col: int in [1, 3]: # 前场保留足够空间看清弹幕。
			var cell: PlantCell = battle.board.cell_at(Vector2i(row, col)) # 正式种植格。
			assert(is_instance_valid(cell.create_plant(species[row], false, false)))
	await host.get_tree().create_timer(0.35).timeout
	return battle

## [param host] 提供等待帧；[param battle] 为验收场景。先停声部，再让原生退出回收临时总线。
## 只在角色显存统计完成后执行，避免进程退出时音频混音线程仍持有循环流。
static func close(host: Node, battle: MainGameManager) -> void:
	battle.process_mode = Node.PROCESS_MODE_DISABLED
	SoundManager.stop_music()
	SoundManager.bgm_play.stream = null
	SoundManager.stop_rain_SFX()
	_quiet_audio(battle)
	_quiet_audio(SoundManager.sfx_all)
	for frame: int in range(16): # 等待音频服务器接纳停止与流释放。
		await host.get_tree().process_frame
	battle.queue_free()
	for frame: int in range(16): # 场景私有总线和环境增益按正式退出路径撤销。
		await host.get_tree().process_frame

## [param node] 的音频子树只在验收结束后停止；不改玩家混音设置或正式音频组件。
static func _quiet_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.call(&"stop")
		node.set(&"stream", null)
	for child: Node in node.get_children(): # 遍历本场已存在的播放器，不创建新的音频池。
		_quiet_audio(child)

## [param battle] 为已就绪熔炉。返回使用角色注册表生成、保持原地面锚点的约翰。
static func spawn_john(battle: MainGameManager) -> Node2D:
	var scene: PackedScene = Global.character_registry.get_zombie_boss_info(CharacterRegistry.ZombieBossType.ZB008John, CharacterRegistry.ZombieBossInfoAttribute.BossScenes) # 正式注册场景。
	assert(scene != null)
	var john: Node2D = scene.instantiate() # 本次验收唯一的约翰实例。
	var feet: Vector2 = battle.board.cell_at(Vector2i(3, 8)).get_spawn_global_position() # 原验收相同的落脚点。
	battle.zombie_manager.zombie_boss_root.add_child(john)
	john.global_position = feet
	john.z_index = 15
	return john

## [param battle]、[param feet] 将妇人一阶段的原生待机视觉放到同一地面；只用于独立尺寸画面。
## 不创建她的战斗 AI，不参与正常技能录制的显存统计。
static func comparison(battle: MainGameManager, feet: Vector2) -> Node2D:
	var scene: PackedScene = load("res://scenes/character/zombie_boss/cailleach_visual.tscn") # 使用正式原画和待机动画。
	var visual: Node2D = scene.instantiate() # 与正式一阶段相同的视觉节点。
	visual.scale = Vector2.ONE * 0.8
	battle.zombie_manager.zombie_boss_root.add_child(visual)
	visual.global_position = feet + Vector2(-345.0, 0.0)
	visual.z_index = 15
	return visual
