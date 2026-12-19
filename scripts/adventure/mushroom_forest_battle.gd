## 蘑菇森林正式入口。编辑器直开只使用隔离的普通阶段预览。
extends MainGameManager

## 正式入口沿用 AdventureSession；直开时读取注册编号，不改变玩家进度。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.MUSHROOM_FOREST) # 关卡配置副本。
		if stage != null:
			var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 编辑器固定普通阶段。
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
				if game_para != null:
					game_para.look_show_zombie = false
				preview_stage = stage
				preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()
