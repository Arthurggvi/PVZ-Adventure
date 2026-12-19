## 冒险关卡的纯环境配置；波次、Boss、备战、胜负、掉落均不在这里。
## 由兼容层转换为底层 PVZ 引擎的 ResourceLevelData，不读取任何原版关卡规则。
extends Resource
class_name AdventureBattleEnvironment

## 可选种植空间定义；为空时适配原场景布局。
@export var board_definition: BoardDefinition
## 右侧登场缓冲区加速开关，只由本关环境决定。
@export var accelerate_offscreen_zombies: bool = true

@export var scene: MainSceneRegistry.MainScenes = MainSceneRegistry.MainScenes.MainGameFront
@export var background: ConstLevelData.GameBg = ConstLevelData.GameBg.FrontDay
@export var background_texture: Texture2D
## 可选惰性底图路径；已有直接绑定纹理优先。阶段另有底图时无需加载此默认图。
@export_file("*.png", "*.webp", "*.jpg") var background_texture_path: String = ""
## 独立水面视觉预设，空值不创建水面渲染层。
@export var water_surface_profile: WaterSurfaceProfile
## 战场逐行地形；空数组沿用原版场景节点设置，顺序自上而下。
@export var terrain_rows: Array[CharacterRegistry.ZombieRowType] = []
@export var music: ConstLevelData.GameBGM = ConstLevelData.GameBGM.FrontDay
## 可复用的阶段曲目组合，阶段单独指定的曲目仍拥有更高优先级。
@export var battle_music_profile: BattleMusicProfile
## 共享环境只保存原生音乐配置路径，注册表为需要音乐的关卡副本读取。
@export_file("*.tres", "*.res") var battle_music_profile_path: String = ""
@export var fog := false
## 进入战斗时的静态默认天气；阶段关键帧可以在战斗中改变雨势。
@export var rain := false
## 可选镜头后处理预设；空值代表无需镜头湿润特效。
@export var weather_lens_profile: WeatherLensProfile
@export var daytime := true
@export var daytime_sun := true
@export var lawn_mowers := true
@export var zombie_can_reach_home := true
@export var initial_sun: int = 150
@export var zombie_power_multiplier: int = 1
## 主线非首领敌人出生时保留的本体和防具血量比例，作用于等阶结算后的上限。
@export_range(0.01, 1.0, 0.01) var mainline_zombie_health_multiplier: float = 1.0
## 关卡指定的僵王本地出生点，零向量使用默认出场布局。
@export var boss_spawn_position := Vector2.ZERO
@export var shovel_enabled := true
@export var preplanted: Array[PrePlantResource] = []

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if scene == MainSceneRegistry.MainScenes.Null or not MainSceneRegistry.MainScenes.values().has(scene):
		errors.append("冒险战斗场景不存在。")
	if not ConstLevelData.GameBg.values().has(background):
		errors.append("冒险背景类型无效。")
	if background_texture == null and not background_texture_path.is_empty() and not ResourceLoader.exists(background_texture_path,"Texture2D"):
		errors.append("冒险背景纹理路径无效。")
	if not ConstLevelData.GameBGM.values().has(music):
		errors.append("冒险音乐类型无效。")
	if initial_sun < 0:
		errors.append("初始阳光不得为负数。")
	if zombie_power_multiplier < 1:
		errors.append("僵尸战力倍率必须为正整数。")
	if not is_finite(mainline_zombie_health_multiplier) or mainline_zombie_health_multiplier <= 0.0 or mainline_zombie_health_multiplier > 1.0:
		errors.append("主线僵尸血量倍率必须大于 0 且不超过 1。")
	if board_definition != null:
		errors.append_array(board_definition.validate())
		if not terrain_rows.is_empty():
			errors.append("自定义布局不能同时声明旧逐行地形。")
	return errors
