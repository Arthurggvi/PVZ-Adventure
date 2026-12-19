## 冻土正式入口。编辑器直开只使用隔离的普通阶段预览。
extends MainGameManager

## 本战场交给公共播放器的最后一首战斗曲，用于精确回收该次播放。
var _owned_battle_music: AudioStream

## 正式入口沿用 AdventureSession；直开时读取注册编号，不改变玩家进度。
func set_game_para() -> void:
	if Global.game_para == null and game_para == null:
		var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.FROZEN_TUNDRA) # 关卡配置副本。
		if stage != null:
			var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 编辑器固定普通阶段。
			if phase != null:
				game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
				if game_para != null:
					game_para.look_show_zombie = false
				preview_stage = stage
				preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()


## 通过公共入口播放 [param stream]，仅记录已由播放器接纳的曲目。
func _play_battle_bgm(stream: AudioStream) -> void:
	super(stream)
	if SoundManager.bgm_play.stream == stream:
		_owned_battle_music = stream


## 进入末轮奖杯结算时先收住战斗曲。[param glo_pos] 是奖杯生成位置。
func _finish_round_victory(glo_pos: Vector2) -> void:
	if curr_game_round == game_para.game_round:
		_release_battle_music()
	super(glo_pos)


## [param zombie] 触发败退结算，交由原演出播放失败提示音。
func on_zombie_go_home(zombie: Zombie000Base) -> void:
	_release_battle_music()
	super(zombie)


## 离场释放本战场的音乐，再归还主游戏资源。
func _exit_tree() -> void:
	_release_battle_music()
	super()


## 只回收仍在公共播放器上的本场曲目，兼容切场时已经接管播放的界面。
func _release_battle_music() -> void:
	var player: AudioStreamPlayer = SoundManager.bgm_play # 共用战斗播放器，可能已切换到目标场景曲目。
	if _owned_battle_music != null and is_instance_valid(player) and player.stream == _owned_battle_music:
		player.stop()
		player.stream = null
	_owned_battle_music = null
