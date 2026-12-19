## 僵尸岛的六个主线关卡与背景共享 1920×1080 等比坐标系。
extends Control

## 固定设计尺寸，不随窗口改变节点的归一化中心。
const DESIGN_SIZE := Vector2(1920, 1080)
## 仅为移动端准备的岛屿两侧海岸，与关卡母图使用同一个缩放原点。
const OCEAN := "res://assets/adventure/zombie_island/map/mobile_ocean.res"
## 较高的折叠屏和横屏平板使用另一对上下画带。
const VERTICAL := "res://assets/adventure/zombie_island/map/mobile_vertical.res"
## 共享海滨场景的图集拼接，地图不需要城镇的受光计算。
const Sides := preload("res://scripts/ui/mobile/panorama_sides.gd")
## 固定画布的左右外海，不拦截关卡按钮。
var _ocean: Sides
## 地图素材根路径。
const ASSET_ROOT := "res://assets/adventure/zombie_island/"
## 正式地图默认使用的净空背景；创建首帧时只读取最终选择的那张。
const CLEAN_BACKGROUND := "res://assets/adventure/environment_fx/v1/sky_cleanup_v1/backgrounds/zombie_island_sky_clean_1920x1080.png"
## 地图节点实现。
const StageButton = preload("res://scripts/adventure/island_stage_button.gd")
## 引导实现。
const Intro = preload("res://scripts/adventure/island_intro.gd")
## UI 构造工具。
const UI = preload("res://scripts/adventure/island_ui.gd")
## 与主菜单共用左上角档案头像框。
const ProfileHud = preload("res://scripts/adventure/ui/adventure_profile_hud.gd")
## 悬停预览面板，挂在画布上随地图一起缩放。
const PreviewPanel = preload("res://scripts/adventure/ui/stage_preview_panel.gd")
## 预览视图模型，把已解析关卡投影成纯展示字典。
const PreviewData = preload("res://scripts/adventure/ui/stage_preview_data.gd")
## 复用的环境场景，位于背景与关卡按钮之间。
const ENVIRONMENT = preload("res://scenes/environment/zombie_island_fx.tscn")
## 环境组件提供配置中的动态资源路径，不在地图重建第二份美术清单。
const EnvironmentResources = preload("res://scripts/environment/environment_layer.gd")
## 总环境开关，关闭后停止内部动画与气泡。
@export var environment_fx_enabled := true:
	set(value):
		environment_fx_enabled = value
		if is_node_ready() and is_instance_valid(environment):
			_apply_environment()
## 去云候选可随时回退到原背景；回退同时停云，保留其他效果。
@export var use_clean_sky := true:
	set(value):
		use_clean_sky = value
		if is_node_ready() and is_instance_valid(environment):
			_apply_environment()
## 与设计画布共享坐标的环境节点。
var environment: Node2D
## 背景节点引用，方便Inspector开关实时回退。
var background: TextureRect
## 背景、按钮和引导共同挂载的设计画布。
var canvas: Control
## 悬停关卡的敌人与掉落预览，随地图画布缩放。
var preview: Control
## 已解析的关卡配置，首次悬停时读取；解析结果已深拷贝，不污染共享资源。
var _stage_definitions: Dictionary = {}
## 以正式编号索引当前地图节点，存档解锁后原位刷新。
var _stage_buttons: Dictionary[int, StageButton] = {}
## Android 已打开情报的关卡编号，0 表示当前没有触摸选择。
var _touch_preview_stage := 0

## 声明地图首屏动态依赖，供统一过渡在入树前后台准备；不构造地图或更改存档。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths := PackedStringArray([CLEAN_BACKGROUND, "res://assets/fonts/方正少儿_GBK.ttf",
		"res://data/PVZ_theme.tres", "res://assets/adventure/audio/mus_town.wav"]) # 共用主题与城镇音乐。
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSET_ROOT + "layout.json")) # 轻量地图布局。
	if Global.mobile.enabled:
		paths.append(OCEAN)
		paths.append(VERTICAL)
	for stage: Dictionary in layout.get("stages", []): # 六个按钮的实际纹理路径。
		paths.append(ASSET_ROOT + str(stage.button))
	var environment_state: SceneState = ENVIRONMENT.get_state() # 从既有场景读取环境配置地址。
	for index: int in environment_state.get_node_property_count(0):
		if environment_state.get_node_property_name(0, index) == &"configuration":
			paths.append_array(EnvironmentResources.resource_paths(str(environment_state.get_node_property_value(0, index))))
	if AdventureSession.progress != null and not AdventureSession.progress.intro_completed:
		paths.append(SceneRegistry.PATHS[&"CRAZY_DAVE"])
		var references: Array[ResourceCardReference] = [ # 新手对话只展示两张赠卡。
			ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P001PeaShooterSingle),
			ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P002SunFlower)]
		paths.append_array(AllCards.get_resource_paths(references))
	return paths
## [param covered] 仅在世界海图完全盖住本地图时隐藏背景与环境；切场遮幕仍独立可见。
func set_navigation_background_covered(covered: bool) -> void:
	if is_instance_valid(canvas):
		canvas.visible = not covered

## 首次引导完成后才开放工具栏。
func is_adventure_toolbar_blocked() -> bool:
	return is_instance_valid(canvas) and canvas.has_node("Intro")

## [param stage_id] 是正式关卡身份；任务前往只定位按钮，开战仍由玩家确认。
func focus_stage(stage_id: String) -> bool:
	if not is_node_ready() or is_adventure_toolbar_blocked() or $SceneTransition.busy or AdventureToolbar.scene_entries_blocked():
		return false
	for number: int in _stage_buttons:
		if str(AdventureStageRegistry.stage_id(number)) != stage_id or not AdventureSession.is_unlocked(number):
			continue
		var button: StageButton = _stage_buttons[number] # 复用实际节点和原生焦点框。
		button.grab_focus()
		button.title_label.add_theme_color_override("font_color", Color.YELLOW)
		if not button.focus_exited.is_connected(button._update_title_highlight):
			button.focus_exited.connect(button._update_title_highlight, CONNECT_ONE_SHOT)
		return button.has_focus()
	return false

## 岛屿在两轴均有扩景。进入前恢复真实窗口大小，战斗仍使用固定棋盘。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 读取素材布局，建立独立显示层并恢复首次引导。
func _ready() -> void:
	# 编辑器直接运行地图也不得绕过原生档案入口。
	if AdventureSession.progress == null:
		get_tree().change_scene_to_file.call_deferred(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu])
		return
	AdventureSession.adventure_active = true
	SoundManager.play_town_bgm()
	theme = UI.make_theme()
	canvas = Control.new()
	canvas.name = "MapCanvas"
	canvas.size = DESIGN_SIZE
	add_child(canvas)
	set_process(Global.mobile.enabled)
	if Global.mobile.enabled:
		canvas.gui_input.connect(_on_map_background_input)
	# 背景纹理与节点都在同一设计空间，由外层等比缩放。
	background = TextureRect.new()
	background.texture = load(CLEAN_BACKGROUND if use_clean_sky else ASSET_ROOT + "map/zombie_island_background_1920x1080.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	background.size = DESIGN_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(background)
	if Global.mobile.enabled:
		_ocean = Sides.new()
		_ocean.configure(DESIGN_SIZE, load(OCEAN) as Texture2D, 450.0, Vector2(282, 561), 1.33)
		_ocean.configure_height(load(VERTICAL) as Texture2D, 271.0, Vector2(259, 391))
		var coast := ShaderMaterial.new() # 边带与已有围栏、天际和岩石衔接，环境层仍在它上方。
		coast.shader = preload("res://shaders/adventure/island_sides.gdshader")
		# 环境配置已随地图加载这张云图，平板上还可看到城堡上方的云顶。
		coast.set_shader_parameter("distant_cloud", load("res://assets/adventure/environment_fx/v1/zombie_island/clouds/cool_cloud_02.png"))
		_ocean.material = coast
		canvas.add_child(_ocean)
		gui_input.connect(_on_map_background_input)
		Global.mobile.input_interrupted.connect(_cancel_touch_preview)
	environment = ENVIRONMENT.instantiate()
	canvas.add_child(environment)
	_apply_environment()
	# 只读取布局配置，不改动原 PNG，也不画节点路线。
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSET_ROOT + "layout.json"))
	var label_offsets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/adventure/island_label_offsets.json")) # 六个按钮共享一份标签布局。
	preview = PreviewPanel.new() # 建按钮期间只持有引用，面板最后加入以覆盖节点。
	for stage: Dictionary in layout.stages: # 六个关卡共用同一实现。
		var node := StageButton.new() # 独立贴图按钮与动态文字层。
		node.name = "Stage%d" % stage.id
		canvas.add_child(node)
		var stage_id: int = int(stage.id) # 地图节点与正式入场使用同一编号。
		_stage_buttons[stage_id] = node
		var cleared: bool = _is_stage_cleared(stage_id) # 安卓已通关节点首次轻触展示情报。
		var action: Callable = _select_stage.bind(stage_id) # 首次挑战不要求额外确认。
		if Global.mobile.enabled and cleared:
			action = _on_touch_stage_pressed.bind(stage, node)
		node.configure(stage, AdventureSession.is_unlocked(stage_id), cleared, action, label_offsets)
		if not Global.mobile.enabled:
			node.mouse_entered.connect(_hover_stage.bind(stage, node))
			node.mouse_exited.connect(preview.release_hover)
	preview.name = "StagePreview"
	canvas.add_child(preview)
	AdventureSession.stage_access_changed.connect(_refresh_stage_access)
	var profile_hud := ProfileHud.new() # 直接贴在视口左上角，返回按钮随头像框定位。
	profile_hud.configure_map_presentation()
	add_child(profile_hud)
	profile_hud.add_action("返回主菜单", _return_menu)
	resized.connect(_fit_canvas)
	_fit_canvas()
	if AdventureSession.progress.started and not AdventureSession.progress.intro_completed:
		var intro := Intro.new() # 首次未完成的引导覆盖层。
		intro.name = "Intro"
		profile_hud.hide()
		intro.tree_exited.connect(profile_hud.show)
		canvas.add_child(intro)

## 画布一起缩放并居中，手机的海岸只延伸到原画之外。
func _fit_canvas() -> void:
	var factor := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y) # 统一缩放比例。
	canvas.scale = Vector2.ONE * factor
	canvas.position = (size - DESIGN_SIZE * factor) / 2
	if _ocean != null and factor > 0.0:
		_ocean.fit(canvas.position / factor)
	if _touch_preview_stage != 0:
		_cancel_touch_preview()

## 在同一1920×1080空间中替换候选引用，不改变地图、按钮或存档状态。
func _apply_environment() -> void:
	background.texture = load(CLEAN_BACKGROUND if use_clean_sky else ASSET_ROOT + "map/zombie_island_background_1920x1080.png")
	if is_instance_valid(_ocean):
		(_ocean.material as ShaderMaterial).set_shader_parameter("island", background.texture)
		# 原浮云遮罩在城堡前和树梢处有两条直边。按原图像素在边界内淡出，保留建筑和枯枝的遮挡。
		for effect in environment.effects: # 仅处理本岛移动的天际云层。
			if effect.settings.get("cloud", false) and effect.material is ShaderMaterial:
				effect.material.set_shader_parameter("cloud_bounds", Vector2(1351, 217))
	environment.set_flags(environment_fx_enabled, use_clean_sky)

## 单一关卡入口；解锁与入场条件由按钮状态和会话入口判定。
func _select_stage(stage_id: int) -> void:
	if AdventureSession.is_unlocked(stage_id):
		if _touch_preview_stage != 0:
			_cancel_touch_preview()
		AdventureSession.enter_stage(stage_id, StagePhaseDefinition.Kind.NORMAL, $SceneTransition)

## 读取当前存档的关卡开放状态，复用已创建的地图节点。
func _refresh_stage_access() -> void:
	_cancel_touch_preview()
	for stage_id: int in _stage_buttons: # 解锁与还原均通过正式目录重算。
		_stage_buttons[stage_id].set_unlocked(AdventureSession.is_unlocked(stage_id))

## 查询 [param stage_id] 的普通阶段通关事实，供地图情报展示使用。
func _is_stage_cleared(stage_id: int) -> bool:
	return AdventureStageCatalog.is_cleared(Global.global_game_state.adventure_state,
		AdventureStageRegistry.stage_id(stage_id), StagePhaseDefinition.Kind.NORMAL)

## [param stage] 通关后首次轻触查看情报，[param node] 提供情报锚点。
func _on_touch_stage_pressed(stage: Dictionary, node: StageButton) -> void:
	if $SceneTransition.busy or AdventureToolbar.scene_entries_blocked():
		return
	var stage_id: int = int(stage.id) # 使用既有地图编号保持入场校验。
	if _touch_preview_stage == stage_id or _stage_definition(stage_id) == null:
		_select_stage(stage_id)
		return
	_touch_preview_stage = stage_id
	_hover_stage(stage, node)

## 点击地图空白位置，或出现工具栏模态和切场时，释放已预览的选择。
func _cancel_touch_preview() -> void:
	_touch_preview_stage = 0
	preview.cancel()

## [param event] 来自地图画布的背景，不会接管关卡按钮和顶层窗口的输入。
func _on_map_background_input(event: InputEvent) -> void:
	if _touch_preview_stage != 0 and event is InputEventScreenTouch and event.pressed:
		_cancel_touch_preview()

## [param _delta] 不用于计时；只检查触摸预览是否被阻塞。
func _process(_delta: float) -> void:
	if _touch_preview_stage != 0 and ($SceneTransition.busy or AdventureToolbar.scene_entries_blocked()):
		_cancel_touch_preview()

## 为已开放的 [param stage] 在 [param node] 旁展示情报；触摸和悬停共用同一数据。
func _hover_stage(stage: Dictionary, node: StageButton) -> void:
	if not node.is_unlocked:
		return
	var stage_id: int = int(stage.id) # 取当前存档的通关事实，强制解锁只影响入口。
	var cleared: bool = _is_stage_cleared(stage_id) # 通关后才显示敌人和掉落资料。
	var definition: StageDefinition = _stage_definition(stage_id) if cleared else null # 未通关时只需问号小框。
	var data: Dictionary = PreviewData.build(definition, str(stage.name), cleared) # 桌面悬停和触摸共用情报模型。
	preview.request(data, Rect2(node.position, node.size))

## 首次悬停才解析关卡；失败结果同样缓存，避免每次悬停重复读盘与重复报错。
func _stage_definition(stage_number: int) -> StageDefinition:
	if not _stage_definitions.has(stage_number):
		_stage_definitions[stage_number] = AdventureStageCatalog.load_stage(stage_number)
	return _stage_definitions[stage_number]

## [param event] 未被现有窗口处理时，安卓返回先收起情报，再执行地图的返回动作。
func _unhandled_key_input(event: InputEvent) -> void:
	if not Global.mobile.enabled or not event.is_action_pressed(&"ui_cancel") \
			or is_adventure_toolbar_blocked() or $SceneTransition.busy or AdventureToolbar.scene_entries_blocked():
		return
	if _touch_preview_stage != 0:
		_cancel_touch_preview()
		get_viewport().set_input_as_handled()
	elif _return_menu():
		get_viewport().set_input_as_handled()

## 经复用遮幕返回原有菜单，返回请求是否被接纳。
func _return_menu() -> bool:
	if is_adventure_toolbar_blocked() or AdventureToolbar.scene_entries_blocked():
		return false
	return $SceneTransition.change_scene(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu])
