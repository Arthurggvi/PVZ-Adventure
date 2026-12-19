extends MainGameManager

## 熔炉终场完成音乐淡出的轮次，负值表示尚未接过结尾。
var _silent_round: int = -1
## 同一战场节点可续入另一冒险阶段；静音只属于原阶段。
var _silent_phase: StagePhaseDefinition

## [param round_id] 与 [param phase] 来自最后一位兄弟开始终场时的战局。淡出到静音后停止本轮乐曲，
## 让奖杯沿用导演已确认的真实结尾；场景或阶段已经切换时不接管。
func finish_furnace_music(round_id: int, phase: StagePhaseDefinition) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or get_tree().current_scene != self \
			or curr_game_round != round_id or AdventureSession.get_active_phase(game_para) != phase:
		return
	_silent_round = round_id
	_silent_phase = phase
	SoundManager.stop_music()

## 交给现有音频路由拦截本轮 BGM 重启和结算乐。新场景、新轮、新阶段均恢复正常取曲。
func is_battle_music_cut() -> bool:
	return _silent_round == curr_game_round and _silent_phase == AdventureSession.get_active_phase(game_para)

## 正式末波的最后一位兄弟死亡时，存活列表的同步通知早于演出创建。保留已在播放的 Boss 曲，让同一曲目自然淡出。
func refresh_battle_bgm() -> void:
	if is_instance_valid(adventure_runtime) and is_instance_valid(zombie_manager) and zombie_manager.has_pending_boss_defeat_presentation():
		var encounter: AdventureBossEncounter = adventure_runtime.boss_runtime # 卡牌召唤的僵王不占用这个正式遭遇身份。
		if is_instance_valid(encounter) and encounter.active and is_instance_valid(encounter.boss):
			var lead: ZB000Base = encounter.boss # 正式末波的当前领场者，也可能是仍在继续战斗的约翰。
			var actor: StringName = lead.get_script().get_global_name() # 只在有终场退音演出的本关僵王上保留曲目进度。
			var has_ending := actor == &"ZB008John" or (actor == &"ZB009Joe" and bool(lead.get(&"phase_two_authority")))
			if has_ending and FurnaceBossRuntime.ends_battle(self, lead):
				return
	super.refresh_battle_bgm()

## The existing curtain waits for the stage-local shader draw barrier.
func is_visual_ready()->bool:
	if not super.is_visual_ready():return false
	var director:Node=get_node_or_null("FurnaceDirector")
	return not is_instance_valid(director) or director.is_boss_visual_ready()

## 正式熔炉关卡；编辑器直开仅使用隔离的普通阶段预览。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.JOHN_FURNACE)
		if stage != null:
			var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage,phase)
				if game_para != null:
					game_para.look_show_zombie = false
				preview_stage = stage
				preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()
