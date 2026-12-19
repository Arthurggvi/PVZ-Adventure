## 废弃学校正式入口。编辑器直开只使用隔离的普通阶段预览。
extends MainGameManager

## 正式入口沿用 AdventureSession；直开时读取注册编号，不改变玩家进度。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.ABANDONED_SCHOOL) # 关卡配置副本。
		if stage != null:
			var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 编辑器固定普通阶段。
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
				if game_para != null:
					game_para.look_show_zombie = false
				preview_stage = stage
				preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()


## 在首次认领胜利的同一调用栈解除学校独有的全屏遮罩。
func _claim_round_end(is_boss_win: bool, skip_combat_checks: bool) -> bool:
	var accepted: bool = super(is_boss_win, skip_combat_checks)
	if accepted and is_instance_valid($SchoolTemporalController):
		$SchoolTemporalController.suspend_for_round_end()
	return accepted


## [param stream] 为会话选定的战斗曲。仅阶段专属曲使用本场的收音机处理。
func _play_battle_bgm(stream: AudioStream) -> void:
	var phase := AdventureSession.get_active_phase(game_para) # 续战和重开都从原会话读取身份。
	if phase != null and stream != null and stream == phase.battle_music:
		$SchoolTemporalController.play_battle_music(stream)
	else:
		super(stream)
