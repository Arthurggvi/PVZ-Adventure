## 恶地只负责环境。正式入场由 AdventureSession 提供战斗规则。
extends MainGameManager

const ART_ROOT := "res://assets/adventure/wonderland/battle/badlands/"
const ENV_PATH := "res://resources/adventure/stages/environments/wonderland_badlands.tres"

## 独立编辑器预览不写入关卡进度；不借用其他关卡的出怪或掉落。
func set_game_para() -> void:
	var environment := load(ENV_PATH) as AdventureBattleEnvironment
	if environment == null:
		push_error("Badlands: missing environment.")
		queue_free()
		return
	# 仅在本场景实际实例化时加载美术；未安装资源时拒绝错误的原版贴图回退。
	var paths := [environment.background_texture_path, ART_ROOT + "skybox.webp", ART_ROOT + "foreground.webp"]
	for path: String in paths:
		if not ResourceLoader.exists(path, "Texture2D"):
			push_error("Badlands: missing texture " + path)
			queue_free()
			return
	var board_texture := load(paths[0]) as Texture2D
	var sky := load(paths[1]) as Texture2D
	var foreground := load(paths[2]) as Texture2D
	if board_texture == null or sky == null or foreground == null:
		push_error("Badlands: invalid environment textures.")
		queue_free()
		return
	$CanvasLayerBG/BoardArt.texture = board_texture
	$CanvasLayerSky/Skybox.texture = sky
	$CanvasLayerFG/ForegroundRim.texture = foreground
	if Global.game_para == null and game_para == null:
		game_para = AdventureBattleEnvironmentAdapter.project_environment(environment)
		if game_para == null:
			queue_free()
			return
		# 环境预览仅验证种植、遮挡与相机；正式波次留待关卡配置阶段。
		game_para.look_show_zombie = false
		game_para.monster_mode = ConstLevelData.E_MonsterMode.Null
		preview_return_scene = "res://scenes/adventure/wonderland_map.tscn"
	super()
