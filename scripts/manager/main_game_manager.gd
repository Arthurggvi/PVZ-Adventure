extends Node2D
class_name MainGameManager

## 当前战斗唯一空间索引，在子管理器 ready 之前完成装配。
var board: BoardRuntime
## 本战场唯一主动索敌索引；不持有跨场景目标。
var plant_target_query := preload("res://scripts/battle/plant_target_query.gd").new()
## 战场私有可选相位协议；普通战场为空。
var battle_phase_policy: BattlePhasePolicy
## 初次展示实体分帧构造期间阻止统一遮幕提前揭开。
var _initializing_visuals := false

## 统一过渡查询首屏构造是否完成；演出时长不计入资源准备。
func is_visual_ready() -> bool:
	return not _initializing_visuals and (game_para == null or game_para.battle_policy == null \
		or game_para.battle_policy.native_entry_visual_ready(self))

## 正式战斗内复用的战外档案头像框。
const ProfileHud = preload("res://scripts/adventure/ui/adventure_profile_hud.gd")
## 角色主动技能共用的切入演出脚本，实战首次成功施放时才创建画布。
const CharacterSkillCutIn = preload("res://scripts/adventure/skills/character_skill_cut_in.gd")
## 手机双指手势仅绑定当前战斗，物理输入先于环境折射与 GUI 处理。
const BattleTouchInput = preload("res://scripts/battle/input/battle_touch_input.gd")
## 本局倍速的 HUD 动效，只读取已确认的快进状态。
const BattleSpeedIndicator = preload("res://scripts/ui/main_game_ui/battle_speed_indicator.gd")
## 战斗快进倍率；物理频率同比提高以维持每步模拟的游戏时长。
const BATTLE_FAST_FORWARD_MULTIPLIER: int = 2
## 首次可操作战斗的技能入口教学，保存和暂停均复用既有服务。
const CharacterSkillGuide = preload("res://scripts/adventure/skills/character_skill_guide.gd")
## 两种战斗外观共用的头像框宽度，单位为 1066×600 战斗画布的逻辑像素。
const BATTLE_PROFILE_WIDTH: float = 168.0
## 桌面技能方框边长，单位为战斗画布逻辑像素。
const BATTLE_SKILL_WIDTH: float = 42.0
## 安卓技能方框的目标边长，图标和触区一起缩放。
const ANDROID_SKILL_WIDTH: float = 84.0
## 侧沿空白不足时优先保留的触区边长，单位为逻辑像素。
const ANDROID_SKILL_MIN_WIDTH: float = 64.0
## 安卓技能之间及与底部状态栏的间距，包含皮肤外框的余量。
const ANDROID_SKILL_GAP: float = 12.0
## 安卓技能离系统安全区边缘的留白，减少误触边缘手势。
const ANDROID_SKILL_MARGIN: float = 16.0
## 战斗画布左侧与顶部的留白。
const BATTLE_HUD_MARGIN: float = 12.0
## 技能方框在头像下方的固定间距。
const BATTLE_SKILL_GAP: float = 5.0
## 头像框右侧与战斗卡栏之间的留白。
const BATTLE_CARD_BAR_GAP: float = 8.0

#region 游戏测试
@export_group("测试相关")
## 游戏时测试方便修改阳光数
@export var test_change_sun_value := 9999:
	set(value):
		test_change_sun_value = value
		EventBus.push_event("test_change_sun_value", [value])

## 所有僵尸死亡
@export var test_death_all_zombie:=false:
	set(value):
		print("设置值")
		EventBus.push_event("test_death_all_zombie")

## 游戏速度
## INFO: 游戏速度超过8会代码执行顺序会有问题，可能会导致一些莫名其妙的bug
@export var test_time_scale:=1:
	set(value):
		test_time_scale = value
		Engine.time_scale = test_time_scale

#endregion
#region 游戏管理器
@onready var manager: Node = %Manager
@onready var card_manager: CardManager = %CardManager
@onready var hand_manager: HandManager = %HandManager
@onready var zombie_manager: ZombieManager = %ZombieManager
## 当前战斗可显式注入位置音效接收器，普通战场继续走原音效池。
@export var world_audio: Node
## 当前战斗可为既有烟尘和碎片提供同一表现层风场。
@export var world_wind: Node
@onready var game_item_manager: GameItemManager = %GameItemManager
@onready var plant_cell_manager: PlantCellManager = %PlantCellManager
@onready var background_manager: BackgroundManager = %BackgroundManager
@onready var day_suns_manager: DaySunsManagner = %DaySunsManager
@onready var drop_item_manager: DropItemManager = %DropItemManager

#endregion

#region UI元素、相机
@onready var camera_2d: MainGameCamera = %Camera2D
@onready var ui_remind_word: UIRemindWord = %UIRemindWord
@onready var level_info: LevelInfo = $CanvasLayerUI/LevelInfo
## 正式战斗中显示当前速度，暂停期间不接收输入。
@onready var _battle_speed_button: Button = %BattleSpeedButton
## 跟随当前战斗倍速开关的无输入提示层。
@onready var _battle_speed_indicator: BattleSpeedIndicator = %BattleSpeedIndicator
## 出战卡栏就绪后，已购买手套的冒险战斗在铲子旁显示此入口。
@onready var battle_glove_button: Button = %BattleGloveButton
## 开启快进前的物理频率；为零时表示当前没有接管引擎速度。
var _normal_physics_ticks: int = 0
## 开启快进前的引擎倍率，保留场景自带调试设置。
var _normal_engine_scale: float = 1.0
## 开启快进前的全局倍率。
var _normal_global_scale: float = 1.0

#endregion

#region 游戏主元素
@onready var canvas_layer_temp: CanvasLayer = %CanvasLayerTemp
@onready var canvas_layer_ui: CanvasLayer = %CanvasLayerUI

## 阳光收集位置,出战卡槽时更新
var marker_2d_sun_target: Marker2D
@onready var marker_2d_sun_target_default: Marker2D = %Marker2DSunTargetDefault

## 场景内独立物件的挂载节点，包括博士释放的冰火球。
@onready var items: Node2D = %Items

## 将子弹\爆炸\阳光
@onready var bullets: Node2D = %Bullets
@onready var bombs: Node2D = %Bombs
## 本局爆炸表现的共享额度，独立于伤害和状态结算。
var blast_fx_budget := BattleBlastFxBudget.new()
@onready var suns: Node2D = %Suns

@onready var coin_bank_label: CoinBankLabel = %CoinBankLabel
## 卡槽
@onready var card_slot_root: CardSlotRoot = %CardSlotRoot
## 僵尸进家panel
@onready var panel_zombie_go_home: Panel = %PanelZombieGoHome
@onready var marker_2d_zombie_go_home: Marker2D = %Marker2DZombieGoHome

## 全局检测组件,用于检测敌人
##TODO:可能会用于检测敌人离开场景后删除
@onready var detect_component_global: DetectComponent = %DetectComponentGlobal

#endregion

#region 锤子进入节点鼠标显示
## 鼠标是否一致显示,当有锤子时
var is_mouse_visibel_on_hammer:bool = false
@onready var node_mouse_appear_have_hammer:Array[Control] = [
	## 卡槽
	%CardSlotRoot,
	## 菜单
	%MainGameMenuButton, %BattlePauseMenu, %Dialog
]

#endregion

#region bgm
## 原生 Boss 注册或延迟入场完毕时通知模式。只在真实战斗和音乐接管期间派发。
signal mode_music_refresh_requested
@export_group("bgm")
## 选卡bgm
var bgm_choose_card: AudioStream
## 关卡配置的原始战斗音乐，用于常规战斗及解除僵王音乐覆盖。
var bgm_main_game: AudioStream
## 存活僵王入场后覆盖原始战斗音乐的曲目，不改变关卡配置。
var bgm_boss: AudioStream
#endregion


#region 主游戏运行阶段
enum E_MainGameProgress{
	NONE,			## 无
	CHOOSE_CARD,	## 选卡界面
	PREPARE,		## 准备阶段(红字)
	MAIN_GAME,		## 游戏阶段
	GAME_OVER,		## 游戏结束阶段
	RE_CHOOSE_CARD,	## 多轮游戏重新选卡阶段
}

## 重新选卡是否暂停
var is_pause_on_re_choose_card:=false
## 正在保存、等待或重选下一轮时为 true，防止计时器与清场奖杯并发推进轮数。
var _round_transition_pending: bool = false
## 本轮已接受胜利或轮间计时请求；在发送事件或等待前置位，正式开战时重置。
var _round_end_claimed: bool = false
## 本轮实际由额外 Boss 条件结束，用于等待演出和跳过剩余自然波次。
var _round_end_by_boss: bool = false
## 冒险本局权威控制器；由主战斗场景持有，不隶属于原版波次系统。
var adventure_runtime: AdventureBattleRuntime
## 跨普通、噩梦、终末阶段唯一的角色主动技能运行时，随战场场景销毁。
var character_skill_runtime: CharacterSkillRuntime
## 仅冒险战斗显示的主动技能按钮，完全从运行时读取状态。
var _character_skill_huds: Array[CharacterSkillHud] = []
## 安卓专用的技能列，战斗弹窗可一次收起全部按钮。
var _android_skill_column: Control
## 附加玩法将工具放在技能列对侧；未装配技能时默认给右手留位。
var mobile_skills_on_right := true
## 窗口、挖孔或技能数量让技能列换边后通知其他战场控件。
signal mobile_skill_side_changed
## 本场战斗唯一的切入画布内容，普通、噩梦、终末阶段复用。
var _character_skill_cut_in: CharacterSkillCutIn
## 仅冒险模式拥有的连续阶段调度器。
var adventure_continuation: AdventureContinuationController
## 正式战斗内左上角的档案头像框；选卡、准备和结算阶段隐藏。
var battle_profile_hud
## 入场时按当前档案的有效徽章决定，并在本战场内由头像和技能按钮共用。
var _battle_hud_skin: ValhallaBattleSkin
## 当前关卡流程阶段；更新时同步通知卡槽与角色行为。
var main_game_progress := E_MainGameProgress.NONE:
	set(value):
		main_game_progress = value
		if value != E_MainGameProgress.MAIN_GAME and is_instance_valid(_character_skill_cut_in):
			_character_skill_cut_in.stop()
		_refresh_battle_profile_hud_visibility()
		_refresh_battle_tools()
		EventBus.push_event("main_game_progress_update", [value])

#endregion

#region 游戏数据
@export_group("地图特殊地形")
## 斜面(屋顶)
@export var main_game_slope:MainGameSlope
## 雪人僵尸逃跑概率(默认不使用该概率,赌狗小游戏使用)
var p_yeti_run :float= -1
#endregion

#region 游戏参数
@export_group("本局游戏参数")
## 正常进入游戏会自动更新对应关卡数据,直接进入该场景会使用该关卡数据,并设置is_test=true
@export var game_para : ResourceLevelData
## 战斗预览使用场景内的固定参数，不写关卡进度；此路径是打完或退出时的返回场景。
@export_file("*.tscn") var preview_return_scene: String = ""
## 可选的连续阶段预览，复用 AdventureSession，不建立独立难度状态。
@export var preview_stage: StageDefinition
## 可选的场景内阶段演出，供续战控制器预检并播放。
@export var phase_presentation: AdventurePhasePresentation
## 可选的奖杯画布，可配置在环境合成层上方。未配置时沿用临时物件层。
@export var trophy_layer: CanvasLayer
## 若为true,选卡无冷却
var is_test := false
## 当前轮次
var curr_game_round = 1:
	set(value):
		curr_game_round = value
		level_info.set_round(curr_game_round)

## 初始化时是否存档
var is_save_game_data_on_init:=false

#endregion

#endregion
func _enter_tree() -> void:
	set_game_para()
	if game_para != null and not is_queued_for_deletion():
		board = BoardSceneAdapter.install(self)

## 进入树时更新游戏参数，子管理器赋值对应的游戏参数
func set_game_para() -> void:
	Global.main_game = self
	if not preview_return_scene.is_empty():
		# 预览独占参数副本，重开时从场景配置重新开始。
		if game_para != null:
			game_para = game_para.duplicate() as ResourceLevelData
		Global.game_para = game_para
		if preview_stage != null:
			AdventureSession.prepare_stage_preview(game_para, preview_stage)
	elif Global.game_para != null:
		game_para = Global.game_para
	else:
		is_test = true
	if game_para == null:
		push_error(
			"主游戏缺少关卡数据 ResourceLevelData：请从选关流程进入，或在编辑器中为该主游戏场景根节点指定「本局游戏参数 / game_para」。"
		)
		queue_free()
		return

func _exit_tree() -> void:
	if game_para != null and game_para.battle_policy != null:
		game_para.battle_policy.release_battle(self)
		if Global.game_para == game_para:
			Global.game_para = null
	## 避免切场景后主游戏节点已释放，Global 仍持有野指针
	if Global.main_game == self:
		_reset_battle_speed()
		if not preview_return_scene.is_empty() and Global.game_para == game_para:
			AdventureSession.release_stage_preview(game_para)
			Global.game_para = null
		Global.main_game = null

func _ready() -> void:
	# 仅英文启动时绑定场景自带的固定文案，原版场景与动态状态保持不变。
	if Global.localization.get_locale() != "zh_CN":
		if get_node_or_null("CanvasLayerCardSlot/CardSlotRoot/BattleBar/BattleTools/BattleGloveButton") != null and get_node("CanvasLayerCardSlot/CardSlotRoot/BattleBar/BattleTools/BattleGloveButton").accessibility_name == "手套":
			get_node("CanvasLayerCardSlot/CardSlotRoot/BattleBar/BattleTools/BattleGloveButton").accessibility_name = Global.localization.revision_text("scene.main.MainGame00Base.CanvasLayerCardSlot.CardSlotRoot.BattleBar.BattleTools.BattleGloveButton.accessibility_name", "手套")
		if get_node_or_null("CanvasLayerUI/All_UI/MainGameMenuButton/Label") != null and get_node("CanvasLayerUI/All_UI/MainGameMenuButton/Label").text == "菜单":
			get_node("CanvasLayerUI/All_UI/MainGameMenuButton/Label").text = Global.localization.revision_text("scene.main.MainGame00Base.CanvasLayerUI.All_UI.MainGameMenuButton.Label.text", "菜单")
	if board == null or not board.configured:
		push_error("战场空间初始化失败，未启动战斗。")
		return
	# 参数资源负责校验与初始化；失败时保持 NONE 阶段，不继续选卡或初始化子管理器。
	if not game_para.init_para():
		return
	BoardSceneAdapter.align_legacy_water_lanes(self)
	# 原版初始化仅保留随机白名单里的预览物种；冒险在这一层恢复完整阶段敌人池。
	# Legacy 不走该分支，仍使用其原有筛选和刷怪规则。
	if AdventureSession.owns_battle(game_para):
		game_para.zombie_refresh_types = AdventureBattleEnvironmentAdapter.preview_zombies(
			AdventureSession.get_active_phase(game_para))
	## 多轮游戏并且有存档
	is_save_game_data_on_init = game_para.game_round != 1 and game_para.save_game_data_main_game != null

	if is_save_game_data_on_init:
		var saved: ResourceSaveGamePlantCellManager = game_para.save_game_data_main_game.plant_cell_manager_data # 空间快照预检。
		if not plant_cell_manager.accepts_save(saved):
			push_error("存档布局不兼容，未恢复任何战斗状态。")
			return
	## 订阅总线事件
	event_bus_subscribe()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_mobile_tools)
		_fit_mobile_tools()
	## 默认禁用全局敌人检测组件(追踪子弹调用, 放置追踪植物时启用,追踪植物死亡时,检测是否关闭)
	detect_component_global.disable_component(ComponentNormBase.E_IsEnableFactor.Global)
	## 正式战斗 HUD：复用战外头像框，选卡阶段不显示。
	if game_para.battle_policy == null or game_para.battle_policy.uses_native_cards():
		_setup_battle_profile_hud()
	else:
		card_slot_root.hide()
	## 主游戏进程
	main_game_progress = E_MainGameProgress.CHOOSE_CARD
	## 正式裂隙已持有模式音乐，跳过原版预热及播放。
	if not SoundManager.owns_rift_music():
		bgm_choose_card = load("res://assets/audio/BGM/choose_card.mp3") as AudioStream
		SoundManager.play_bgm(bgm_choose_card)
	## 连接子节点信号
	signal_connect()
	## 初始化子管理器
	_initializing_visuals = true
	await init_manager()
	if not is_inside_tree():
		return
	coin_bank_label.visible = false
	## 初始化游戏背景音乐
	_init_game_BGM()
	if game_para.battle_policy != null:
		if not game_para.battle_policy.uses_native_combat_flow():
			main_game_progress = E_MainGameProgress.PREPARE
			game_para.battle_policy.prepare_battle(self)
			_initializing_visuals = false
			return
		game_para.battle_policy.prepare_battle(self) # 原生选卡模式保留后续准备流程。

	## 若有存档
	if is_save_game_data_on_init:
		if not load_game_main_game():
			_initializing_visuals = false
			return
		# 存档表示上一轮已经结束，选卡阶段直接恢复过渡，不重新判胜。
		_advance_to_next_round()
		_initializing_visuals = false
	else:

		## 如果有戴夫对话
		if game_para.crazy_dave_dialog:
			_initializing_visuals = false # 对话需要揭幕后才能交互，不等待玩家操作。
			var crazy_dave:CrazyDave = SceneRegistry.CRAZY_DAVE.instantiate()
			crazy_dave.init_dave(game_para.crazy_dave_dialog)
			canvas_layer_ui.add_child(crazy_dave)
			await crazy_dave.signal_dave_leave_end
			crazy_dave.queue_free()

		## 如果看展示僵尸
		if game_para.look_show_zombie:
			## 创建展示僵尸后再开放视觉就绪。
			await zombie_manager.create_prepare_show_zombies()
			if not is_inside_tree():
				return
			_initializing_visuals = false
			if camera_2d.uses_trial_preview_handoff:
				var transition: Node = get_node_or_null("SceneTransition") # 幕布释放当帧接管入场速度。
				if transition != null and transition.busy:
					await transition.revealed
			else:
				await get_tree().create_timer(1.0).timeout
			if not is_inside_tree() or is_queued_for_deletion() or main_game_progress != E_MainGameProgress.CHOOSE_CARD:
				return
			await camera_2d.move_look_zombie()
			if not is_inside_tree() or is_queued_for_deletion() or main_game_progress != E_MainGameProgress.CHOOSE_CARD:
				return
			## 如果可以选卡
			if game_para.can_choosed_card:
				card_manager.card_slot_appear_choose()
			else:
				await get_tree().create_timer(1.0).timeout
				no_choosed_card_start_game()
		else:
			_initializing_visuals = false
			main_game_start()

## 为正式冒险建立唯一角色技能控制器，首槽额外绑定头像和移动端手势。
func _setup_character_skill_runtime() -> void:
	character_skill_runtime = CharacterSkillRuntime.new() # 不挂载在会被续战销毁的阶段运行时下。
	character_skill_runtime.setup(self)
	add_child(character_skill_runtime)
	character_skill_runtime.cast_accepted.connect(_play_character_skill_cut_in)
	character_skill_runtime.borrowed_cast_accepted.connect(_play_borrowed_skill_cut_in)
	if Global.mobile.enabled:
		_setup_android_skill_column()
	var primary: CharacterSkillHud = _add_character_skill_hud(0) # 其他主动首次装配后才创建按钮。
	var avatar: Control = battle_profile_hud.avatar_control() # 头像仍是所有平台的首槽入口。
	primary.bind_avatar(avatar)
	var pointer_idle: Callable # 手机额外等副指与残留释放结束，桌面直接使用引擎输入状态。
	if Global.mobile.touch:
		var touch_input: Node = BattleTouchInput.new() # 与技能运行时共同跨阶段存活，不登记为Autoload。
		touch_input.setup(character_skill_runtime.is_input_enabled, character_skill_runtime.try_activate)
		add_child(touch_input)
		pointer_idle = touch_input.is_pointer_idle
	if game_para.battle_policy == null or game_para.battle_policy.allows_profile_tutorials():
		var skill_guide: CanvasLayer = CharacterSkillGuide.new() # 正式场次才显示、提交首次教学。
		var guide_target: Control = primary if _android_skill_column != null else avatar # 高亮本端主要施放入口。
		skill_guide.setup(self, character_skill_runtime, guide_target, pointer_idle)
		add_child(skill_guide)
	if _android_skill_column == null:
		battle_profile_hud.item_rect_changed.connect(_layout_character_skill_hud)
	_layout_character_skill_hud()

## 在菜单下方的绘制顺序创建安卓技能列，按钮间隙继续交给战场。
func _setup_android_skill_column() -> void:
	_android_skill_column = Control.new()
	_android_skill_column.name = &"AndroidCharacterSkills"
	_android_skill_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer_ui.add_child(_android_skill_column)
	var pause_menu: Control = %BattlePauseMenu # 主界面分组仍优先绘制和接收输入。
	var dialog: Control = %Dialog # 少数原版提示显示期间不会暂停场景树。
	canvas_layer_ui.move_child(_android_skill_column, pause_menu.get_parent().get_index())
	pause_menu.visibility_changed.connect(_refresh_android_skill_visibility)
	dialog.visibility_changed.connect(_refresh_android_skill_visibility)
	# 等锚定在底部的金币栏应用新尺寸后，再换算安卓安全区。
	Global.mobile.layout_changed.connect(_layout_character_skill_hud, CONNECT_DEFERRED)
	_refresh_android_skill_visibility()

## 给已学 [param slot] 安装同一款技能按钮，并返回控件供首槽绑定头像。
func _add_character_skill_hud(slot: int) -> CharacterSkillHud:
	var hud := CharacterSkillHud.new() # 每个控件只订阅自身槽位的状态。
	hud.setup(character_skill_runtime, slot, _battle_hud_skin)
	var parent: Node = _android_skill_column if _android_skill_column != null else canvas_layer_ui # 保留桌面原有层级。
	parent.add_child(hud)
	_character_skill_huds.append(hud)
	return hud

## [param _slot] 的 [param skill] 获准起手后播放切入；有准备动作的技能到接触帧再扣冷却。
func _play_character_skill_cut_in(_slot: int, skill: CharacterSkillDefinition) -> void:
	if %BattlePauseMenu.visible or not CharacterSkillContext.new(self, skill.id).is_active():
		return
	Global.mobile.confirm()
	_show_character_skill_cut_in(skill)

## [param skill] 是原生借用技能资源；[param context] 必须有实际来源并仍在本场。
func _play_borrowed_skill_cut_in(skill: CharacterSkillDefinition, context: CharacterSkillContext) -> void:
	if %BattlePauseMenu.visible or context == null or context.game != self or not context.is_active() or context.skill_id != skill.id:
		return
	Global.mobile.confirm()
	_show_character_skill_cut_in(skill)

## 统一播放 [param skill] 的正式切入，不创建第二套画布或资源缓存。
func _show_character_skill_cut_in(skill: CharacterSkillDefinition) -> void:
	# 仅跳过表现层；技能的提交、效果与冷却不受该偏好影响。
	if Global.config_service.skill_cut_in_disabled:
		return
	if not is_instance_valid(_character_skill_cut_in):
		var overlay := CanvasLayer.new() # 独立于摄像机和关卡灯光，仍随本场景离树。
		overlay.name = "CharacterSkillCutInLayer"
		overlay.layer = CharacterSkillCutIn.CANVAS_LAYER
		add_child(overlay)
		_character_skill_cut_in = CharacterSkillCutIn.new()
		_character_skill_cut_in.theme = battle_profile_hud.theme
		overlay.add_child(_character_skill_cut_in)
		# 菜单允许在少数 Boss 阶段开启而不暂停，此时也需要立即让出屏幕。
		%BattlePauseMenu.visibility_changed.connect(_character_skill_cut_in.stop)
	_character_skill_cut_in.play(skill)

## 只排列已经创建的技能槽。安卓靠视口侧沿，桌面跟随头像下方。
func _layout_character_skill_hud() -> void:
	if not is_instance_valid(battle_profile_hud):
		return
	if is_instance_valid(_android_skill_column):
		_layout_android_skill_column()
		return
	var portrait: Control = battle_profile_hud as Control # 位置跟随档案框实际位置与缩放。
	var anchor: Vector2 = portrait.position + Vector2(0.0, portrait.size.y * portrait.scale.y + BATTLE_SKILL_GAP) # 首槽保留原位置。
	for index: int in _character_skill_huds.size(): # 显示顺序紧凑排列。
		var hud: CharacterSkillHud = _character_skill_huds[index] # 统一显示宽度，保留皮肤原生比例。
		hud.scale = Vector2.ONE * (BATTLE_SKILL_WIDTH / hud.size.x)
		hud.position = anchor + Vector2(index * (BATTLE_SKILL_WIDTH + BATTLE_SKILL_GAP), 0.0)

## 返回棋盘在战斗 HUD 中的占用范围。带外接操作盘的战场可合并其真实投影边界。
func _mobile_play_area() -> Rect2:
	return get_canvas_transform() * BoardQueries.bounds(board.cells())

## 安全区内的技能从下往上排列，首槽贴近拇指，底部始终给金币和进度留空。
func _layout_android_skill_column() -> void:
	var count: int = _character_skill_huds.size() # 仅为已创建的主动槽分配高度。
	if count == 0:
		return
	var bounds: Rect2 = Global.mobile.safe_rect(ANDROID_SKILL_MARGIN) # 与暂停、档案和卡槽使用同一处屏幕换算。
	var bottom: float = minf(bounds.end.y, coin_bank_label.position.y - ANDROID_SKILL_GAP) # 金币栏临时出现时按钮也留在原位。
	var top: float = bounds.position.y + 110.0 # 两侧分别给头像和倍速按钮留空，挖孔在长边时仍能放下三槽。
	var height_fit: float = (bottom - top - (count - 1) * ANDROID_SKILL_GAP) / count # 极小安全区等比缩小按钮。
	var width: float = minf(ANDROID_SKILL_WIDTH * Global.mobile.ui_scale, minf(bounds.size.x, height_fit)) # 所有槽位使用同样的触区。
	if width <= 0.0:
		return
	var lawn: Rect2 = _mobile_play_area() # 不能盖住单元格或关卡自有操作区。
	var right_room: float = bounds.end.x - lawn.end.x - ANDROID_SKILL_GAP # 给最后一列种植格留间距。
	var left_room: float = lawn.position.x - bounds.position.x - ANDROID_SKILL_GAP # 宽棋盘可改用左侧屋前留白。
	var on_right: bool = not Global.mobile.skills_left # 优先使用玩家惯用的一侧。
	if (right_room if on_right else left_room) < width:
		on_right = right_room >= left_room
	if lawn.has_area():
		width = minf(width, maxf(ANDROID_SKILL_MIN_WIDTH, right_room if on_right else left_room))
	var x: float = bounds.end.x - width if on_right else bounds.position.x # 所有技能外框沿同一侧对齐。
	for index: int in count: # 紧凑排列；只学首槽时位置与三槽布局相同。
		var hud: CharacterSkillHud = _character_skill_huds[index] # 同比例缩放图标、冷却数字和原生按钮。
		hud.scale = Vector2.ONE * (width / hud.size.x)
		hud.position = Vector2(x, bottom - width - index * (width + ANDROID_SKILL_GAP))
	if mobile_skills_on_right != on_right:
		mobile_skills_on_right = on_right
		mobile_skill_side_changed.emit()

## 正式战斗中才展示安卓技能列；暂停菜单和普通弹窗立即让出点击区域。
func _refresh_android_skill_visibility() -> void:
	if is_instance_valid(_android_skill_column):
		_android_skill_column.visible = main_game_progress == E_MainGameProgress.MAIN_GAME \
			and not %BattlePauseMenu.is_visible_in_tree() and not %Dialog.is_visible_in_tree()

## 安全区改变后，工具和牌槽按同一个窗口坐标系计算可用宽度。
func _fit_mobile_tools() -> void:
	preload("res://scripts/ui/mobile/mobile_battle.gd").fit_tools(%MainGameMenuButton, _battle_speed_button)
	level_info.fit_mobile(coin_bank_label)
	if is_instance_valid(battle_profile_hud):
		card_slot_root.use_combat_layout(main_game_progress == E_MainGameProgress.MAIN_GAME)

## 按当前档案的有效徽章选择战斗头像框，共用加大的左上战斗布局。
func _setup_battle_profile_hud() -> void:
	battle_profile_hud = ProfileHud.new()
	battle_profile_hud.name = "BattleProfileHud"
	if Global.save_service.is_current_profile_loaded():
		_battle_hud_skin = ValhallaBattleSkin.for_equipment(Global.global_game_state.adventure_state.equipment)
	battle_profile_hud.configure_battle_layout(BATTLE_PROFILE_WIDTH, BATTLE_HUD_MARGIN, _battle_hud_skin)
	var all_ui := canvas_layer_ui.get_node_or_null("All_UI") as Control # 沿用战斗主题作为中文和缺字回退。
	if all_ui != null:
		battle_profile_hud.theme = all_ui.theme # 复用战斗 UI 的中文字体。
	canvas_layer_ui.add_child(battle_profile_hud)
	canvas_layer_ui.move_child(battle_profile_hud, 0) # 位于菜单、对话和红字提示之后。
	card_slot_root.configure_battle_layout(BATTLE_HUD_MARGIN + BATTLE_PROFILE_WIDTH + BATTLE_CARD_BAR_GAP, _battle_speed_button)
	battle_profile_hud.visible = false

## 只在正式战斗阶段显示头像，并为它腾出卡栏左侧空间。
func _refresh_battle_profile_hud_visibility() -> void:
	if is_instance_valid(battle_profile_hud):
		var in_combat: bool = main_game_progress == E_MainGameProgress.MAIN_GAME # 选卡和准备沿用原来的卡栏起点。
		card_slot_root.use_combat_layout(in_combat)
		battle_profile_hud.visible = in_combat
	_refresh_android_skill_visibility()

## 仅当前档案已购买时，允许在其冒险战斗内使用手套。
func has_battle_glove() -> bool:
	if not AdventureCombatAccess.owns_combat(game_para) or Global.global_game_state == null:
		return false
	var state: AdventureState = Global.global_game_state.adventure_state # 解锁状态属于当前玩家档案。
	return state != null and state.shop != null and state.shop.glove_unlocked

## 选卡、结算和轮间过渡隐藏战斗工具，并结束本轮的临时操作。
func _refresh_battle_tools() -> void:
	if not is_instance_valid(_battle_speed_button):
		return
	var in_combat: bool = main_game_progress == E_MainGameProgress.MAIN_GAME # 准备红字结束后才开放操作。
	_battle_speed_button.visible = in_combat and (game_para == null or game_para.battle_policy == null or game_para.battle_policy.allows_battle_speed())
	if not in_combat:
		battle_glove_button.hide()
		hand_manager.cancel_glove()
		_reset_battle_speed()

## 在 GUI 拦截鼠标之前将侧键 [param event] 分发给战斗快捷键，弹窗打开时交由界面处理。
func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not ConfigService.is_tool_shortcut_mouse_button(event.button_index) \
			or not event.is_pressed() or get_tree().current_scene != self \
			or main_game_progress != E_MainGameProgress.MAIN_GAME or get_tree().paused or PVZCheat.is_open():
		return
	if %Dialog.is_visible_in_tree() or %BattlePauseMenu.is_visible_in_tree():
		return
	if card_slot_root.handle_tool_shortcut(event):
		return
	for hud: CharacterSkillHud in _character_skill_huds: # 侧键可绑定任意已装配的技能槽。
		if hud.handle_skill_shortcut(event):
			return
	_handle_battle_speed_shortcut(event)

## 将界面未消耗的键盘事件 [param event] 交给倍速快捷键处理。
func _unhandled_key_input(event: InputEvent) -> void:
	_handle_battle_speed_shortcut(event)

## 在战斗接受 [param event] 触发的倍速切换时消费该输入。
func _handle_battle_speed_shortcut(event: InputEvent) -> void:
	if event.is_action_pressed(ConfigService.BATTLE_SPEED_ACTION, false, true) \
			and not PVZCheat.is_open() and _toggle_battle_speed():
		get_viewport().set_input_as_handled()

## 切换本轮战斗速度并返回是否切换成功；开启快进时同步提高物理频率以保持命中检测精度。
func _toggle_battle_speed() -> bool:
	if game_para != null and game_para.battle_policy != null and not game_para.battle_policy.allows_battle_speed():
		return false
	if main_game_progress != E_MainGameProgress.MAIN_GAME or get_tree().paused \
			or get_tree().current_scene != self:
		_battle_speed_button.set_pressed_no_signal(_normal_physics_ticks > 0)
		return false
	if _normal_physics_ticks > 0:
		SoundManager.play_other_SFX(&"tap")
		_reset_battle_speed()
		return true
	_normal_physics_ticks = Engine.physics_ticks_per_second
	_normal_engine_scale = Engine.time_scale
	_normal_global_scale = Global.time_scale
	Engine.physics_ticks_per_second = _normal_physics_ticks * BATTLE_FAST_FORWARD_MULTIPLIER
	Engine.time_scale = BATTLE_FAST_FORWARD_MULTIPLIER
	Global.time_scale = BATTLE_FAST_FORWARD_MULTIPLIER
	_battle_speed_button.text = "%d×" % BATTLE_FAST_FORWARD_MULTIPLIER
	_battle_speed_button.set_pressed_no_signal(true)
	_battle_speed_indicator.set_active(true)
	SoundManager.play_other_SFX(&"battle_fast_forward")
	return true

## 回收本轮倍率并收起动效，保留退出或重开流程已主动恢复的速度。
func _reset_battle_speed() -> void:
	if _normal_physics_ticks == 0:
		return
	Engine.physics_ticks_per_second = _normal_physics_ticks
	_normal_physics_ticks = 0
	if Engine.time_scale == BATTLE_FAST_FORWARD_MULTIPLIER:
		Engine.time_scale = _normal_engine_scale
	if Global.time_scale == BATTLE_FAST_FORWARD_MULTIPLIER:
		Global.time_scale = _normal_global_scale
	if is_instance_valid(_battle_speed_button):
		_battle_speed_button.text = "1×"
		_battle_speed_button.set_pressed_no_signal(false)
	if is_instance_valid(_battle_speed_indicator):
		_battle_speed_indicator.set_active(false)

## 主游戏管理器事件总线订阅
func event_bus_subscribe():
	## 手持锤子时，修改鼠标离开ui是否显示鼠标
	EventBus.subscribe("change_is_mouse_visibel_on_hammer", change_is_mouse_visibel_on_hammer)
	## 僵尸进家
	EventBus.subscribe("zombie_go_home", on_zombie_go_home)
	# 独立模式仅复用进家等共享事件，不接收旧卡槽、奖杯与轮间推进。
	if game_para.battle_policy == null:
		EventBus.subscribe("create_trophy", create_trophy)
		EventBus.subscribe("win_main_game", win_main_game)
		EventBus.subscribe("card_slot_norm_start_game", choosed_card_start_game)
		EventBus.subscribe("start_next_round_game", start_next_round_game)
	elif game_para.battle_policy.uses_native_combat_flow():
		EventBus.subscribe("card_slot_norm_start_game", choosed_card_start_game)
	## 更新阳光收集位置
	EventBus.subscribe("update_marker_2d_sun_target", update_marker_2d_sun_target)


## 更新阳光收集位置
func update_marker_2d_sun_target(new_marker_2d_sun_target:Marker2D):
	marker_2d_sun_target = new_marker_2d_sun_target

#region 游戏关卡初始化
## 初始化管理器；等待选卡候选分帧构造完成后再启动依赖卡槽的子管理器。
func init_manager():
	if game_para.battle_policy == null or game_para.battle_policy.uses_native_cards():
		await card_manager.init_manager()
	if not is_inside_tree():
		return
	plant_cell_manager.init_manager()
	game_item_manager.init_manager()
	hand_manager.init_manager()
	zombie_manager.init_manager()
	if AdventureCombatAccess.owns_combat(game_para):
		var phase: StagePhaseDefinition = AdventureCombatAccess.phase_for(game_para)
		if phase != null:
			adventure_runtime = AdventureBattleRuntime.new()
			adventure_runtime.setup(zombie_manager.zombie_wave_manager, zombie_manager, phase)
			add_child(adventure_runtime)
			if AdventureSession.owns_battle(game_para):
				adventure_continuation = AdventureContinuationController.new() # 仅主线续战。
				adventure_continuation.setup(self)
				add_child(adventure_continuation)
			_setup_character_skill_runtime() # 与阶段事件平级持有，阶段交接不得释放冷却。
	background_manager.init_manager()
	drop_item_manager.init_manager()
	day_suns_manager.init_manager()
	print("info:管理器初始化完成")

## 信号连接
func signal_connect():
	zombie_manager.signal_living_bosses_changed.connect(refresh_battle_bgm)
	if game_para.is_hammer:
		for ui_node:Control in node_mouse_appear_have_hammer:
			ui_node.mouse_entered.connect(mouse_appear_have_hammer)
			ui_node.mouse_exited.connect(mouse_disappear_have_hammer)

## 加载关卡配置的普通与 Boss 音乐；已配专属曲目时不额外加载原版音乐。
func _init_game_BGM():
	if SoundManager.owns_rift_music(): return
	var music: BattleMusicProfile = game_para.battle_music_profile # 只随本关卡加载的可选曲目组合。
	bgm_main_game = music.normal_music if music != null else null
	bgm_boss = music.boss_music if music != null else null
	if bgm_main_game == null:
		bgm_main_game = load(ConstLevelData.GameBGMMap[game_para.game_BGM]) as AudioStream
	if bgm_boss == null:
		bgm_boss = load(ConstLevelData.GameBGMMap[ConstLevelData.GameBGM.Boss]) as AudioStream


## 正式战斗时按当前阶段和存活僵王选择音乐；僵王离场后恢复本阶段曲目。
## 所有存活僵王都在等待入场音乐提示时，先停掉当前曲目，音效继续播放。
## 单轮僵王死亡获胜先进入结算，因此保留僵王音乐，不在结算阶段恢复原曲。
## 相同曲目继续播放，选卡、结算或场景卸载时不覆盖其他界面的音乐。
func refresh_battle_bgm() -> void:
	if not is_inside_tree() or is_queued_for_deletion() \
		or get_tree().current_scene != self or main_game_progress != E_MainGameProgress.MAIN_GAME:
		return
	if SoundManager.owns_rift_music():
		mode_music_refresh_requested.emit()
		return
	var living_bosses: Array[ZB000Base] = zombie_manager.get_living_bosses() # 死亡演出中的僵王不进入存活快照。
	var has_boss: bool = not living_bosses.is_empty() # 决定读取当前阶段的战斗曲还是 Boss 曲。
	if has_boss and not living_bosses.any(func(boss: ZB000Base) -> bool: return boss.is_boss_music_ready()):
		SoundManager.bgm_play.stop()
		return
	var battle_bgm: AudioStream = bgm_boss if has_boss else bgm_main_game # 原版及未配置阶段曲目时的默认音乐。
	var phase: StagePhaseDefinition = AdventureSession.get_active_phase(game_para) # 续战和重开均读取会话的当前阶段。
	if game_para.battle_music_profile != null:
		var kind: StagePhaseDefinition.Kind = phase.kind if phase != null else StagePhaseDefinition.Kind.NORMAL # 阶段身份统一读取 Session。
		var profile_music: AudioStream = game_para.battle_music_profile.resolve(kind, has_boss) # Boss 退场时按实际阶段恢复。
		if profile_music != null:
			battle_bgm = profile_music
	if phase != null:
		var phase_music: AudioStream = phase.boss_music if has_boss else phase.battle_music # 当前战况对应的阶段曲目。
		if phase_music != null:
			battle_bgm = phase_music
	_play_battle_bgm(battle_bgm)


## 播放战况选定的 [param stream]。具有专属实时渲染的战场可覆盖此入口。
func _play_battle_bgm(stream: AudioStream) -> void:
	SoundManager.play_bgm_if_changed(stream)


## 不用选择卡片进行的流程
func no_choosed_card_start_game():
	await get_tree().create_timer(2.0).timeout
	## 相机移动回游戏场景
	await camera_2d.move_back_ori()
	main_game_start()
#endregion

#region 多轮游戏下一轮
## 末波计时器请求进入下一轮；末轮不占用结算状态，也不通过计时器创建奖杯。
func start_next_round_game() -> void:
	if curr_game_round == game_para.game_round:
		return
	if not try_claim_round_end():
		return
	_advance_to_next_round()


## 执行已确认的轮间过渡，也供选卡阶段恢复轮末存档；正式开战后解除过渡锁定。
func _advance_to_next_round() -> void:
	## 多轮游戏僵尸管理器计时器触发时，判断是否为最后一轮
	if curr_game_round == game_para.game_round or _round_transition_pending \
		or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false):
		return
	_round_transition_pending = true
	print("-----------------开始下一轮游戏---------------")
	print("下一轮次：", curr_game_round + 1)
	## 等待3秒后进行下一轮
	await get_tree().create_timer(3).timeout
	# 轮间等待仍允许进房失败；旧协程不能继续推进轮数或重新写入已删除的存档。
	if not is_inside_tree() or is_queued_for_deletion() \
		or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false):
		return
	# 暂停选卡与清场前保存，将等待期间成功召唤的僵王和血量变化一并纳入快照。
	save_game_main_game()
	## 播放选卡bgm
	if game_para.look_show_zombie:
		## 重新选卡阶段暂停游戏
		start_pause_on_re_choose_card_progress()
		print("----------------播放选卡bgm", bgm_choose_card)
		SoundManager.play_bgm(bgm_choose_card)
	curr_game_round += 1
	main_game_progress = E_MainGameProgress.RE_CHOOSE_CARD
	## 暂停天降阳光
	if game_para.is_day_sun:
		day_suns_manager.pause_day_sun()
	## 更新卡槽数据
	card_manager.start_next_game_card_manager_update()
	## 更新背景,浓雾回退
	background_manager.start_next_game_background_manager_update()
	coin_bank_label.visible = false
	## 更新僵尸管理器
	zombie_manager.start_next_game_zombie_mananger_update(_round_end_by_boss)
	## 更新植物格子数据，（创建罐子） 清除植物数据需要等待两帧
	await plant_cell_manager.start_next_game_plant_cell_manager_update()
	game_item_manager.start_next_game_game_item_manager_update()

	## 如果看展示僵尸
	if game_para.look_show_zombie:
		## 创建展示僵尸，等待一秒移动相机
		await zombie_manager.create_prepare_show_zombies()
		if not is_inside_tree():
			return
		await get_tree().create_timer(1.0).timeout
		await camera_2d.move_look_zombie()
		## 如果可以选卡
		if game_para.can_choosed_card:
			card_manager.card_slot_appear_choose()
		else:
			await get_tree().create_timer(1.0).timeout
			no_choosed_card_start_game()
	else:
		main_game_start()


## 下轮选卡时暂停游戏
func start_pause_on_re_choose_card_progress():
	is_pause_on_re_choose_card = true
	## 设置相机可以移动
	camera_2d.process_mode = Node.PROCESS_MODE_ALWAYS
	card_slot_root.process_mode = Node.PROCESS_MODE_ALWAYS
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.ReChooseCard)

## 下轮选卡结束时取消暂停游戏
func end_pause_on_re_choose_card_progress():
	is_pause_on_re_choose_card = false
	## 设置相机可以移动
	camera_2d.process_mode = Node.PROCESS_MODE_INHERIT
	card_slot_root.process_mode = Node.PROCESS_MODE_INHERIT
	TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.ReChooseCard)

#endregion

## 选择卡片完成
func choosed_card_start_game():
	print("选卡完成")
	## 主游戏进程阶段
	main_game_progress = E_MainGameProgress.PREPARE
	## 隐藏待选卡槽
	await card_manager.card_slot_disappear_choose()
	## 相机移动回游戏场景
	await camera_2d.move_back_ori()
	if game_para.battle_policy != null and main_game_progress != E_MainGameProgress.PREPARE:
		return # 已放弃的独立挑战不能被迟到的备战协程重新开启。
	main_game_start()

## 选卡结束，恢复主游戏；浓雾自行决定继续三叶草等待或正常入场。
func main_game_start():
	if game_para.battle_policy != null and not game_para.battle_policy.uses_native_combat_flow():
		return # 非原生选卡模式只接受自己的正式开始请求。
	if is_pause_on_re_choose_card:
		end_pause_on_re_choose_card_progress()
	print("主游戏开始")
	## 主游戏进程阶段
	main_game_progress = E_MainGameProgress.PREPARE
	if game_para.is_fog:
		background_manager.fog.start_round()

	## 删除展示僵尸
	if game_para.look_show_zombie:
		zombie_manager.delete_prepare_show_zombies()

	## 开始天降阳光
	if game_para.is_day_sun:
		day_suns_manager.start_day_sun()
	print("生成墓碑", game_para.init_tombstone_num)
	## 生成墓碑
	if game_para.init_tombstone_num > 0:
		plant_cell_manager.create_tombstone(game_para.init_tombstone_num)

	## 普通开局保留红字，连续战斗直接恢复原生交战状态。
	var show_opening: bool = game_para.battle_policy == null or game_para.battle_policy.shows_native_opening_warning()
	# 自带倒数的演出只替代入场红字。种植、首波保护和正常开战时序仍从这里统一开始。
	if show_opening and (not is_instance_valid(phase_presentation) or not phase_presentation.take_count_in()):
		if is_instance_valid(character_skill_runtime):
			character_skill_runtime.prepare_loadout()
		await get_tree().create_timer(1.0).timeout
		await ui_remind_word.ready_set_plant()
	if not is_inside_tree() or is_queued_for_deletion() or main_game_progress != E_MainGameProgress.PREPARE:
		return # 原场景已退出或本次备战已被取消。
	# 先清除上一轮结算记录，再通知战斗阶段，避免同步事件看到旧轮锁定。
	_round_end_claimed = false
	_round_end_by_boss = false
	_round_transition_pending = false
	main_game_progress = E_MainGameProgress.MAIN_GAME
	if game_para.battle_policy != null:
		game_para.battle_policy.native_battle_started(self) # 可种植起点统一通知模式。
	if main_game_progress != E_MainGameProgress.MAIN_GAME:
		return
	var ready_skills: bool = game_para.battle_policy != null and game_para.battle_policy.native_skills_ready_on_start() # 独立初始冷却策略。
	if is_instance_valid(character_skill_runtime) and character_skill_runtime.bind_loadout(
			AdventureSession.character_skill_loadout_for(game_para), ready_skills):
		for slot: int in range(1, CharacterSkillRoster.ACTIVE_COUNT): # 续战沿用已经存在的按钮和独立计时。
			if character_skill_runtime.definition(slot) != null:
				_add_character_skill_hud(slot)
		_layout_character_skill_hud()
	# 僵王只有在正式战斗阶段才能恢复；先恢复实例与血量，再启用出战卡片。
	zombie_manager.restore_saved_bosses()
	card_manager.card_slot_update_main_game()

	# 初代节奏从可种植时起算首波保护，音乐延迟不计入保护时间。
	var classic_spawn_timing: bool = zombie_manager.zombie_wave_manager.uses_classic_spawn_timing()
	if classic_spawn_timing:
		zombie_manager.start_game()
	elif not show_opening:
		refresh_battle_bgm()
		zombie_manager.start_game()
		return

	# 本次延迟所属轮次，防止旧轮协程重新播放音乐或启动下一轮刷怪。
	var start_round: int = curr_game_round
	# 红字结束后一秒按当前存活僵王选择音乐，不能覆盖读档或卡牌入场已切换的僵王曲目。
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree() or is_queued_for_deletion() or get_tree().current_scene != self \
		or main_game_progress != E_MainGameProgress.MAIN_GAME or curr_game_round != start_round:
		return
	refresh_battle_bgm()

	if not classic_spawn_timing:
		zombie_manager.start_game()


## 本局是否可直接写入冒险或原版档案奖励；独立模式通过自己的最终事务发放。
func allows_profile_battle_rewards() -> bool:
	return game_para == null or game_para.battle_policy == null or game_para.battle_policy.allows_profile_rewards()

## 独立模式已完成部署后开始正式战斗；不启动原生卡槽或自然刷怪。
func start_mode_battle() -> bool:
	if game_para.battle_policy == null or main_game_progress != E_MainGameProgress.PREPARE:
		return false
	_round_end_claimed = false
	_round_end_by_boss = false
	_round_transition_pending = false
	main_game_progress = E_MainGameProgress.MAIN_GAME
	refresh_battle_bgm()
	return true

## [param victory] 为模式申请的结果；正式战斗仅可接受一次，先锁定再通知策略。
func finish_mode_battle(victory: bool) -> bool:
	if game_para.battle_policy == null or main_game_progress != E_MainGameProgress.MAIN_GAME or _round_end_claimed:
		return false
	if victory and not game_para.battle_policy.can_accept_victory(self):
		return false
	_round_end_claimed = true
	main_game_progress = E_MainGameProgress.GAME_OVER
	zombie_manager.zombie_wave_manager.stop_wave_refresh()
	game_para.battle_policy.finish_battle(self, victory)
	return true

#region 游戏结束
## 修改僵尸位置
func change_zombie_position(zombie:Zombie000Base):
	## 要删除碰撞器，不然会闪退(这里好像是因为暂停的时候会重复循环执行一些代码，不清楚为什么)
	zombie.hurt_box_component.free()
	zombie.get_parent().remove_child(zombie)
	panel_zombie_go_home.add_child(zombie)
	zombie.position = marker_2d_zombie_go_home.position
	if game_para.game_BG == ConstLevelData.GameBg.Roof:
		roof_zombie_go_home(zombie)


func roof_zombie_go_home(zombie:Zombie000Base):
	print("禁用僵尸移动组件")
	zombie.move_component.disable_component(ComponentNormBase.E_IsEnableFactor.GameMode)
	await get_tree().create_timer(3).timeout
	var tween = zombie.create_tween()
	tween.tween_property(zombie, "position:y", 300, 10.0).as_relative()



## [param zombie] 已被原生家门判定接纳；先锁定失败，再等待关卡自己的表现。
## 模式策略继续持有自己的结算，普通战斗同一轮只接受一次失守。
func on_zombie_go_home(zombie: Zombie000Base) -> void:
	if game_para.battle_policy != null:
		game_para.battle_policy.request_breach(self)
		return
	if main_game_progress != E_MainGameProgress.MAIN_GAME:
		return
	# 轮末过渡等待期间仍可失守；锁住后续胜利请求，不拒绝先前已认领的轮末失败。
	_round_end_claimed = true
	re_main_game()
	main_game_progress = E_MainGameProgress.GAME_OVER
	card_slot_root.visible = false
	if AdventureSession.owns_battle(game_para):
		AdventureSession.battle_failed = true

	# 表现可以在暂停期间推进，伤害、出生与植物操作仍由 GameOver 冻结。
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.GameOver)
	if game_para.is_hammer:
		game_item_manager.gim_other.hammer.set_is_used(false)
	await _play_breach_presentation(zombie)
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	# 关卡只接管演出；失败回图和预览退出仍由唯一的通用路径负责。
	if AdventureSession.owns_battle(game_para) or not preview_return_scene.is_empty():
		await get_tree().create_timer(1.5).timeout
		if is_inside_tree() and get_tree().current_scene == self:
			if not preview_return_scene.is_empty():
				leave_battle_preview()
			else:
				AdventureSession.finish_defeat()


## 默认庭院失守演出。[param zombie] 使用既有进屋展示；专属场景可覆写本方法。
## 此方法仅负责画面与声音，不写胜负、奖励或冒险流程。
func _play_breach_presentation(zombie: Zombie000Base) -> void:
	camera_2d.process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("change_zombie_position", zombie)
	await get_tree().create_timer(1).timeout
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	camera_2d.move_to(Vector2(-200, 0), 2)
	SoundManager.play_other_SFX("losemusic")
	await get_tree().create_timer(3).timeout
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	SoundManager.play_other_SFX("scream")
	ui_remind_word.zombie_won_word_appear()


#region 奖杯
## 接受本轮第一次结束请求，成功返回 true；只在正式战斗且未失败、未过渡时接受。
## [param is_boss_win] 表示实际由额外 Boss 条件结束，不表示关卡是否启用了该选项。
func try_claim_round_end(is_boss_win: bool = false) -> bool:
	return _claim_round_end(is_boss_win, false)

## [param is_boss_win] 记录胜利来源；仅修改器入口可用 [param skip_combat_checks] 跳过清场检查。
func _claim_round_end(is_boss_win: bool, skip_combat_checks: bool) -> bool:
	if game_para.battle_policy != null:
		return false # 自定义模式只使用 finish_mode_battle 结算锁。
	if not is_inside_tree() or is_queued_for_deletion() \
		or main_game_progress != E_MainGameProgress.MAIN_GAME \
		or _round_end_claimed or _round_transition_pending \
		or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false):
		return false
	if not is_boss_win and not skip_combat_checks and is_instance_valid(zombie_manager) \
			and zombie_manager.has_pending_boss_defeat_presentation():
		return false
	if not skip_combat_checks and AdventureSession.owns_battle(game_para) and not AdventureSession.can_accept_victory():
		return false
	_round_end_claimed = true
	_round_end_by_boss = is_boss_win
	return true


## 只在修改器打开时接受一键通关，仍占用本局唯一的胜利结算入口。
func request_cheat_victory() -> bool:
	if game_para.battle_policy != null:
		return false # 独立模式结算不走原版作弊奖励路径。
	if not PVZCheat.is_open() or not _claim_round_end(false, true):
		return false
	main_game_progress = E_MainGameProgress.GAME_OVER
	zombie_manager.zombie_wave_manager.stop_wave_refresh()
	if AdventureSession.owns_battle(game_para):
		# 结算写盘失败时保留现有重试入口，等待期间停止战场动作。
		TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)
		_settle_cheat_adventure_victory()
	else:
		SoundManager.play_other_SFX(&"winmusic")
		win_main_game()
	return true


## 结束当前冒险阶段；正式奖励保存成功后直接返回地图。
func _settle_cheat_adventure_victory() -> void:
	if not is_inside_tree() or get_tree().current_scene != self or not AdventureSession.owns_battle(game_para):
		return
	if not AdventureSession.settle_victory(true):
		AdventureSession.prompt_victory_retry(_settle_cheat_adventure_victory)
		return
	if AdventureSession.challenge_state in [AdventureSession.ChallengeState.NORMAL_COMPLETE, AdventureSession.ChallengeState.NIGHTMARE_COMPLETE]:
		AdventureSession.complete_checkpoint_challenge()
	# 同一战场从普通续战时，先前已生成的钱堆也须在一键通关离场前结清。
	drop_item_manager.finish_victory_collection()
	SoundManager.play_other_SFX(&"winmusic")
	AdventureSession.finish_victory()


## 统一处理冒险事件请求的 [param result]；失败终止当前阶段并进入冒险败退流程。
func request_adventure_event_result(result: int) -> void:
	if not AdventureSession.owns_battle(game_para) or main_game_progress != E_MainGameProgress.MAIN_GAME:
		return
	if result == StageEventDefinition.BattleResult.DEFEAT:
		main_game_progress = E_MainGameProgress.GAME_OVER
		zombie_manager.zombie_wave_manager.stop_wave_refresh()
		AdventureSession.finish_defeat()

## 普通胜利请求共用一次性结算入口；[param glo_pos] 为奖杯生成的世界坐标。
## 清场、罐子和脑子条件始终有效，与额外 Boss 胜利选项独立。
func create_trophy(glo_pos: Vector2) -> void:
	if is_instance_valid(character_skill_runtime) and character_skill_runtime.is_resolving_cast():
		create_trophy.call_deferred(glo_pos) # 末击可同步报胜，先结算这次施放触发的被动。
		return
	if game_para.battle_policy != null:
		finish_mode_battle(true)
		return
	if is_instance_valid(zombie_manager) and zombie_manager.defer_trophy_for_boss_defeat_presentation(glo_pos):
		return
	if not try_claim_round_end():
		return
	# 普通和带终末入口的噩梦先结算，再决定是否继续同一战场。
	if AdventureSession.owns_battle(game_para) and (AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NORMAL \
			or (AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE \
				and (not AdventureSession.active_stage.terminal_key_id.is_empty() or AdventureSession.is_stage_preview))):
		adventure_continuation.complete_checkpoint(glo_pos)
	else:
		_finish_round_victory(glo_pos)


## [param glo_pos] 为最后一只 Boss 请求的奖杯世界坐标；完成已接受的 Boss 胜利。
## 动画和直接消失由僵王管理器保证只请求一次，此处不重新接受胜利条件。
func complete_boss_victory(glo_pos: Vector2) -> void:
	if not is_inside_tree() or is_queued_for_deletion() \
		or not _round_end_claimed or not _round_end_by_boss or _round_transition_pending \
		or main_game_progress != E_MainGameProgress.GAME_OVER \
		or TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false):
		return
	_finish_round_victory(glo_pos)


## 完成已接受的胜利，非末轮直接过渡，末轮生成奖杯；[param glo_pos] 为世界坐标。
func _finish_round_victory(glo_pos: Vector2) -> void:
	print("胜利条件达成，创建奖杯")
	## 如果不是最后一轮游戏，触发下一轮
	if curr_game_round != game_para.game_round:
		_advance_to_next_round()
		return


	print("=======================游戏结束，您获胜了=======================")
	var is_adventure: bool = AdventureSession.owns_battle(game_para) # 冒险需要先保存奖励，再播放结算演出。
	if is_adventure and not AdventureSession.settle_victory():
		main_game_progress = E_MainGameProgress.GAME_OVER
		zombie_manager.zombie_wave_manager.stop_wave_refresh()
		AdventureSession.prompt_victory_retry(_finish_round_victory.bind(glo_pos))
		return
	main_game_progress = E_MainGameProgress.GAME_OVER
	if is_adventure:
		# 续战检查点已演出本阶段的钱币，其余阶段在奖杯入场前演出。
		if not AdventureSession.is_stage_preview and (AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.TERMINAL \
				or (AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE \
					and AdventureSession.active_stage.terminal_key_id.is_empty())):
			var presentation: Tween = drop_item_manager.spawn_first_clear_coins(AdventureSession.active_phase) # 首通钱币落稳后再生成奖杯。
			if presentation != null:
				# 终末允许带着剩余援军结算，演出期间停住战场。
				TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)
				await presentation.finished
				TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.AdventureContinue)
				if not is_inside_tree() or is_queued_for_deletion():
					return
		drop_item_manager.spawn_victory_display_items(AdventureSession.take_victory_display_items(), glo_pos)
	if is_instance_valid(character_skill_runtime):
		character_skill_runtime.present_victory_easter_egg()
	var trophy := SceneRegistry.TROPHY.instantiate() as Node2D # 本轮唯一奖杯，由已接受的胜利请求创建。
	# 场景指定常亮画布时优先使用，位置仍按战场坐标设置。
	var trophy_parent: CanvasLayer = trophy_layer if is_instance_valid(trophy_layer) else canvas_layer_temp
	trophy_parent.add_child(trophy)
	trophy.global_position = glo_pos
	if trophy.global_position.x >= 750:
		# 右侧奖杯向场内抛出的水平偏移。
		var x_diff = trophy.global_position.x - 700
		throw_to(trophy, trophy.position - Vector2(x_diff + randf_range(-50,50), 0))
	elif trophy.global_position.x <= 50:
		# 左侧奖杯向场内抛出的水平偏移。
		var x_diff = trophy.global_position.x - 100
		throw_to(trophy, trophy.position - Vector2(x_diff + randf_range(-50,50), 0))

	else:
		throw_to(trophy, trophy.position - Vector2(randf_range(-50,50), 0))

## 奖杯抛出
func throw_to(node:Node2D, target_pos: Vector2, duration: float = 1.0):
	var start_pos = node.position
	var peak_pos = start_pos.lerp(target_pos, 0.5)
	peak_pos.y -= 50  # 向上抛

	var tween = create_tween()
	tween.tween_property(node, "position:x", target_pos.x, duration).set_trans(Tween.TRANS_LINEAR)

	tween.parallel().tween_property(node, "position:y", peak_pos.y, duration / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "position:y", target_pos.y, duration / 2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN).set_delay(duration / 2)

#endregion


## 当前关卡完成；奖杯点击的延迟回调在失败后到达时不能再登记通关。
func win_main_game():
	if game_para.battle_policy != null:
		return # 旧奖杯回调不能写入独立模式的档案。
	# 奖杯按钮等待期间仍可能进房失败，必须在清除暂停因素前拒绝晚到回调。
	if TreePauseManager.curr_pause_factor.get(TreePauseManager.E_PauseFactor.GameOver, false):
		return
	if not preview_return_scene.is_empty():
		leave_battle_preview()
		return
	# 冒险只接受本战斗已判定的末轮奖杯结算，绕开原版关卡存档。
	if AdventureSession.owns_battle(game_para):
		if _round_end_claimed and main_game_progress == E_MainGameProgress.GAME_OVER \
			and curr_game_round == game_para.game_round:
			AdventureSession.finish_victory()
		return

	## 游戏暂停因素、游戏速度
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	Global.time_scale = 1.0
	Engine.time_scale = Global.time_scale

	update_level_state_data_success()
	## 多轮游戏，重置主游戏数据
	if game_para.game_round != 1:
		re_main_game()
	get_tree().change_scene_to_file(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu])

## [param restart] 为 true 时重新进入同一预览，默认返回地图。
## 统一切场接受目标后才释放暂停，加载失败时当前预览仍可操作。
func leave_battle_preview(restart: bool = false) -> void:
	var target: String = scene_file_path if restart else preview_return_scene # 本次切换的预览或地图。
	if not $SceneTransition.change_scene(target, TreePauseManager.end_tree_pause_clear_all_pause_factors):
		push_warning("预览场景切换请求未被接受：" + target)

#endregion


#region 锤子鼠标交互
## 锤子鼠标进入后，显示鼠标
func mouse_appear_have_hammer():
	if main_game_progress == E_MainGameProgress.MAIN_GAME:
		## 如果有锤子
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

## 有锤子时连接该信号
func mouse_disappear_have_hammer():
	## 如果有锤子不显示鼠标（非重新开始、离开游戏）
	if not is_mouse_visibel_on_hammer and main_game_progress == E_MainGameProgress.MAIN_GAME:
		## 如果有锤子
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

## 点击重新开始或主菜单时，修改值，可以一直显示鼠标
func change_is_mouse_visibel_on_hammer(value:bool):
	if game_para.is_hammer:
		is_mouse_visibel_on_hammer = value

#endregion

#region 存档
## 读档系统只能从空白场景读档

## 保存轮末快照；实际由 Boss 提前结束的自然波次按已完成本轮保存，续关不补旧波。
func save_game_main_game():
	if Global.save_service == null or not Global.save_service.is_current_profile_loaded():
		return # 轮间侧文件也必须属于已取得写权限的当前档案。
	# 本轮结束后的快照，加载时直接进入下一轮。
	var save_game_data_main_game:ResourceSaveGameMainGame = ResourceSaveGameMainGame.new()
	save_game_data_main_game.curr_game_round = curr_game_round
	## 植物数据
	save_game_data_main_game.plant_cell_manager_data = plant_cell_manager.get_save_game_data_plant_cell_manager()
	## 僵尸, gema_para 自动更新该值
	save_game_data_main_game.curr_max_wave = zombie_manager.zombie_wave_manager.max_wave
	save_game_data_main_game.curr_wave = zombie_manager.zombie_wave_manager.curr_wave
	if _round_end_by_boss and game_para.monster_mode == ConstLevelData.E_MonsterMode.Norm:
		# 只标准化实际 Boss 胜利的快照，不依据配置或死亡统计推断结束原因。
		save_game_data_main_game.curr_wave = save_game_data_main_game.curr_max_wave - 1
	## 天降阳光
	save_game_data_main_game.day_sun_curr_sun_sum_value = day_suns_manager.curr_sun_sum_value
	## 植物卡槽数据
	save_game_data_main_game.card_manager_data = card_manager.get_save_game_data_card_manager()
	## 小推车数据
	save_game_data_main_game.lawn_mover_manager_data = game_item_manager.gim_lawn_mover.get_save_game_data_lawn_mover_manager()
	# 僵王管理器保留存活实例与整局统计；读档后的待恢复数据也由其统一保存。
	save_game_data_main_game.boss_manager_data = zombie_manager.get_save_game_data_bosses()

	# 当前关卡轮间快照的保存路径。
	var path = game_para.get_save_game_path()
	# 资源保存结果，失败时保留错误码供诊断。
	var err = ResourceSaver.save(save_game_data_main_game, path)
	if err != OK:
		push_error("关卡数据存档失败:%s, 错误代码 %d" % [path, err])
	else:
		print("关卡数据存档成功：", path)
		update_level_state_data_multi_round_data(true)


## 重置当前主游戏 多轮关卡存档,多轮关卡数据
func re_main_game():
	if game_para.battle_policy != null:
		return
	# 冒险和战斗预览不访问原版轮间存档。
	if AdventureSession.owns_battle(game_para) or not preview_return_scene.is_empty():
		return
	## 删除存档(若有存档会删除,没有就跳过)
	game_para.delete_game_data()
	## 更新当前关卡数据
	update_level_state_data_multi_round_data(false)


## 读档
func load_game_main_game() -> bool:
	if game_para.save_game_data_main_game != null:
		curr_game_round = game_para.save_game_data_main_game.curr_game_round
		var save_game_data_main_game:ResourceSaveGameMainGame = game_para.save_game_data_main_game
		## 罐子模式
		if game_para.is_pot_mode:
			if game_para.is_save_plant_on_pot_mode:
				if not plant_cell_manager.load_game_data_plant_cell_manager(save_game_data_main_game.plant_cell_manager_data):
					return false
			elif not board.restore_state(save_game_data_main_game.plant_cell_manager_data.board_state):
				return false
		else:
			if not plant_cell_manager.load_game_data_plant_cell_manager(save_game_data_main_game.plant_cell_manager_data):
				return false
		## 天降阳光
		day_suns_manager.curr_sun_sum_value = save_game_data_main_game.day_sun_curr_sun_sum_value
		## 植物卡槽数据
		card_manager.load_game_data_card_manager(save_game_data_main_game.card_manager_data)
		# 选卡和准备阶段只缓存僵王数据，正式进入 MAIN_GAME 后再恢复角色实例。
		zombie_manager.load_game_data_bosses(save_game_data_main_game.boss_manager_data)
	return true

#endregion
#region 更新全局关卡数据
## 更新当前关卡数据 (完成)
func update_level_state_data_success():
	## 更新全局关卡数据
	var curr_level_state_data:Dictionary = Global.global_game_state.curr_all_level_state_data.get(game_para.save_game_name, {})
	curr_level_state_data["IsSuccess"] = true
	Global.global_game_state.curr_all_level_state_data[game_para.save_game_name] = curr_level_state_data
	Global.save_service.save_now()

## 更新当前关卡数据 (多轮游戏)
func update_level_state_data_multi_round_data(is_have_multi_round_data:=true):
	## 更新全局关卡数据
	var curr_level_state_data:Dictionary = Global.global_game_state.curr_all_level_state_data.get(game_para.save_game_name, {})
	curr_level_state_data["IsHaveMultiRoundSaveGameData"] = is_have_multi_round_data
	curr_level_state_data["CurrGameRound"] = curr_game_round
	Global.global_game_state.curr_all_level_state_data[game_para.save_game_name] = curr_level_state_data
	Global.save_service.save_now()
#endregion
