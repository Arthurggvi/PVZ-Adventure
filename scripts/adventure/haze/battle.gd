## 阴霾战役。海图选卡和 F6 预演在同一时刻交接给原生战斗。
extends MainGameManager

## 关卡局部类型引用。
const Front := preload("res://scripts/adventure/haze/front.gd")
## 阵地镜头和按本局释放的战场事件。
@onready var night := $Night as Front

## F6 走正式资源和编队，使用临时卡组，退出不写档。
func set_game_para() -> void:
	if game_para == null and Global.game_para == null:
		var stage := AdventureStageRegistry.resolve(AdventureStageRegistry.HAZE) # 本次预演的独立配置。
		var phase := AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 初次交战。
		game_para = AdventureBattleEnvironmentAdapter.build(stage, phase)
		if game_para != null:
			game_para.look_show_zombie = false
			game_para.can_choosed_card = false
			for plant: int in [2, 9, 8, 4, 11, 26, 28, 3]: # 经济、快补、拦截和驱雾。
				game_para.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant,plant))
			preview_return_scene = stage.return_scene
			preview_stage = stage
	super()

## 背景与角色回调跟随已经配置好的棋盘。
func _ready() -> void:
	if board != null and board.configured:
		# 本关只有一个原生基型，选卡展示由八个岗位的战斗骨架承担。
		zombie_manager.zombie_show_in_start.default_show_zombie_num_range = Vector2i.ZERO
		night.install(self)
	await super()

## 终止默认选卡曲。独立播放头在过场与首波之间不重启。
func _init_game_BGM() -> void:
	SoundManager.bgm_play.stop()

## 避免普通选卡和续战提示打断正在播放的段落。
func is_battle_music_cut() -> bool:
	return true

## 正常波次和关卡结算的 [param _stream] 请求不影响本局独立播放头。
func _play_battle_bgm(_stream: AudioStream) -> void:
	pass

## 镜头归位之前不启动种植冷却、索敌、波次与计时器。
func main_game_start() -> void:
	if not night.started:
		main_game_progress = E_MainGameProgress.PREPARE
		var cover := get_node_or_null(^"SceneTransition") # 等待原生遮幕完全揭开。
		if cover != null and cover.busy:
			await cover.revealed
		if not is_inside_tree() or is_queued_for_deletion():
			return
		night.open()
		await night.handoff
	if is_inside_tree() and not is_queued_for_deletion():
		super()
