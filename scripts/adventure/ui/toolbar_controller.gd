## 工具栏宿主与统一模态窗口管理；业务状态始终来自当前玩家档案。
extends "res://scripts/adventure/ui/toolbar_routes.gd"

## 工具栏纯表现及按钮交互。
const View = "res://scripts/adventure/ui/toolbar_view.gd"
## 皮卡打开的家居百货，只在请求统一模态时准备其脚本和图集。
const FURNITURE_MARKET := "res://scripts/home/ui/home_market_window.gd"
## 只有支持工具栏的场景读取图鉴首阅身份，启动期无需准备图鉴目录。
const ALMANAC_READ_INDEX := "res://scripts/adventure/ui/almanac_read_index.gd"
## 首关后教学编排使用独立表现层，不占用任务或研究服务职责。
const Onboarding = "res://scripts/adventure/ui/quest_onboarding.gd"
## 教学层随当前宿主销毁表现，业务节点随档案保存。
var _onboarding: CanvasLayer
## 识别档案对象替换，及时释放旧档案的模态窗口和教学引用。
var _bound_state: AdventureState
## 已按需读取的纯身份查询脚本，跨场景复用同一脚本资源。
var _almanac_read_index: Script
## 地图导航窗口及切场编排。
const MapNavigation = "res://scripts/adventure/ui/map_navigation.gd"
## 只有显式加入该组的场景显示工具栏。
const HOST_GROUP := &"adventure_toolbar_surface"
## 当前场景身份，用于切场时释放表现引用。
var _host_scene: Node
## 导航控制节点，不持有玩家资产。
var _navigation: Node

## 仅地图宿主构造真实目标卡。
var _goal: Control
## 档案或任务变化只标记失效，合并同一提交触发的多条通知。
var _goal_dirty := true

func _ready() -> void:
	layer = 50 # 高于普通地图、低于 SceneTransition 的 100 层遮幕。
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bootstrap 不具备工具栏宿主资格，当前只注册业务回调，不创建 HUD 或窗口。
	get_tree().scene_changed.connect(_on_scene_changed)
	Global.user_manager.signal_users_update.connect(_refresh)
	Global.quests_changed.connect(_refresh)
	Global.player_changed.connect(_invalidate_goal)
	register_feature("map", Features.can_open_map, Callable(self,"_open_map"))
	register_feature("daily_trial", _can_open_daily_trial, _open_daily_trial)
	register_feature("home", _can_open_home, _open_home)
	register_feature("furniture_market", _can_open_home, _open_furniture_market)
	_register_windows()
	_on_scene_changed()

## 唯一表现层创建入口，只在有效游戏宿主上构造工具栏、导航与教学。
func _ensure_presenter() -> void:
	if is_instance_valid(_view):
		return
	_view = (load(View) as Script).new() as AdventureToolbarView
	_view.name = "ToolbarView"
	add_child(_view)
	_view.feature_pressed.connect(_on_feature_pressed)
	_navigation = (load(MapNavigation) as Script).new()
	_navigation.name = "MapNavigation"
	add_child(_navigation)
	_navigation.navigation_state_changed.connect(_sync_input)
	_onboarding = (load(Onboarding) as Script).new()
	_onboarding.toolbar = self
	add_child(_onboarding)

## [param _delta] 为帧间隔，档案切换期间没有状态时也继续更新工具栏。
func _process(_delta: float) -> void:
	_sync_profile_context()
	# 先检查宿主是否有更上层的对话框，避免加载完成的窗口抢走键盘焦点。
	_sync_input()
	_poll_modal_loading()
	if is_instance_valid(_goal):
		var show_goal := _host_allowed and is_instance_valid(_host_scene) and _goal_host(_host_scene) and not scene_entries_blocked()
		if show_goal:
			var transition := _host_scene.get_node_or_null("SceneTransition")
			show_goal = transition == null or not transition.busy
		if show_goal and _goal_dirty:
			_goal_dirty = false
			_goal.refresh(_bound_state, _host_scene.scene_file_path)
		_goal.allow_input(show_goal and not (Global.mobile.enabled and _view.expanded)) # 展开的工具栏拥有整个底栏。
	if _host_allowed and is_instance_valid(_view) and _view._available.get("inventory", false) != _can_open_inventory():
		_refresh()

## 手机返回键 [param event] 只收回当前可操作的工具栏，模态或航海图开启时由其自身处理。
func _input(event: InputEvent) -> void:
	if Global.mobile.enabled and event.is_action_pressed("ui_cancel") and _interactive and not is_instance_valid(_modal) \
			and is_instance_valid(_view) and _view.is_visible_in_tree() and _view.expanded:
		_view._toggle()
		get_viewport().set_input_as_handled()

## 请求 [param feature_id] 前先接纳真实档案，避免下帧把新档案的请求当作旧窗口撤销。
func request_feature(feature_id: String) -> bool:
	_sync_profile_context()
	_sync_input()
	if is_instance_valid(_onboarding) and _onboarding.blocks_scene_entries():
		return false
	return super.request_feature(feature_id)

## 原生档案选择可以在同一输入帧更新状态；公开入口和逐帧检查共用此同步边界。
func _sync_profile_context() -> void:
	var current: AdventureState = Global.global_game_state.adventure_state if Global.global_game_state != null else null # 当前权威档案对象。
	if current != _bound_state:
		if _bound_state != null:
			_bound_state.almanac_unread_changed.disconnect(_refresh_almanac_attention)
		_bound_state = current
		if _bound_state != null:
			# 发卡事务可能回滚，延后到提交结束再读取最终的发现记录。
			_bound_state.almanac_unread_changed.connect(_refresh_almanac_attention, CONNECT_DEFERRED)
		_apply_host_scene(get_tree().current_scene)

func _sync_input() -> void:
	var allowed: bool = _host_allowed and is_instance_valid(_host_scene) and not get_tree().paused \
		and is_instance_valid(_navigation) and not _navigation.is_open()
	if allowed and _host_scene.has_method("is_adventure_toolbar_blocked"):
		allowed = not bool(_host_scene.call("is_adventure_toolbar_blocked"))
	if allowed and is_instance_valid(_onboarding) and _onboarding.owns_input():
		allowed = false
	if allowed == _interactive:
		return
	_interactive = allowed
	if is_instance_valid(_view):
		_view.set_interaction_enabled(allowed)
	if is_instance_valid(_onboarding):
		_onboarding.notify_context()

## SceneTree.scene_changed 参数随入口不同；延迟读取权威 current_scene。
func _on_scene_changed(_signal_scene: Node = null) -> void:
	_sync_scene_from_tree.call_deferred()

func _sync_scene_from_tree() -> void:
	_apply_host_scene(get_tree().current_scene)

func _apply_host_scene(scene: Node) -> void:
	_cancel_modal_loading()
	if is_instance_valid(_onboarding):
		_onboarding.reset(scene)
	close_map_navigation()
	if is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null
	_modal_feature = ""
	_host_scene = scene
	_host_allowed = is_instance_valid(scene) and scene.is_in_group(HOST_GROUP)
	if _host_allowed:
		_ensure_presenter()
		_view.modulate.a = 1.0
		if _goal_host(scene) and not is_instance_valid(_goal):
			_goal = (load("res://scripts/adventure/ui/quest_goal_hud.gd") as Script).new()
			add_child(_goal)
			move_child(_goal, 0)
		_view.reset_for_scene()
		_view.show()
	visible = _host_allowed
	_sync_input()
	_refresh()

## 海滨港口与岛屿工具栏共用地图导航门面。
func open_map_navigation() -> bool:
	return request_feature("map")

## [param scene] 已被正式切场接纳；在揭幕期间恢复 [param destination_id] 的航海图。
func restore_map_navigation(scene: Node, destination_id: String) -> void:
	if is_instance_valid(scene) and scene == get_tree().current_scene and scene == _host_scene \
			and _host_allowed and Features.can_open_map() and is_instance_valid(_navigation):
		_navigation.open_from(scene, destination_id)

## 宿主退出或变更时撤销地区选择及其加载，释放导航输入。
func close_map_navigation() -> void:
	if is_instance_valid(_navigation):
		_navigation.close()

## 家园只从正式海滨主城的既有房屋入口进入。
func _can_open_home() -> bool:
	return is_instance_valid(_host_scene) and _host_scene.scene_file_path == RiftModeAccess.TOWN and Features.can_open_home()

## 仅真实点击时加载家园导航脚本，启动不引用三维场景。
func _open_home() -> bool:
	var transition: Node = _host_scene.get_node_or_null("SceneTransition") # 复用主城唯一切场器。
	var entry: Script = load("res://scripts/home/home_entry.gd") # 按需加载纯导航协议。
	return entry.open_home(transition)

## 家居百货和家园接受同一主城宿主与档案校验。
func _open_furniture_market() -> void:
	_toggle_modal("furniture_market", FURNITURE_MARKET)

## 告示栏只由正式海滨主城提供，试炼资格与大厅使用同一查询。
func _can_open_daily_trial() -> bool:
	return is_instance_valid(_host_scene) and _host_scene.scene_file_path == RiftModeAccess.TOWN \
		and Features.can_open_daily_trial()

## 复用主城自身的切场器，按需进入已有试炼大厅。
func _open_daily_trial() -> bool:
	var transition: Node = _host_scene.get_node_or_null("SceneTransition") # 统一遮幕和资源准备由宿主持有。
	if transition == null or transition.busy:
		return false
	var travel: Script = load("res://scripts/daily_trial/ui/daily_trial_travel.gd") # 只在真实告示栏入口准备读取画面。
	var permit: RefCounted = (load("res://scripts/adventure/tutorial/journey_route_permit.gd") as Script).new(_host_scene)
	return transition.change_scene(Features.DAILY_TRIAL_LOBBY, Callable(), travel.notice_resources(), 0.0, true,
		travel.between(travel.TOWN, travel.HALL), permit.guard_for(Features.DAILY_TRIAL_LOBBY))

## [param host] 为当前告示栏场景，[param presence] 只影响工具栏贴边图标的可见量。
func set_notice_foreground(host: Node, presence: float) -> void:
	if host == _host_scene and is_instance_valid(_view):
		_view.modulate.a = presence

## 门面校验后的既有地图导航动作。
func _open_map() -> bool:
	if not _host_allowed or not is_instance_valid(_host_scene):
		return false
	var preferred: String = _onboarding.preferred_destination() if is_instance_valid(_onboarding) else "" # 剧情推荐仍允许改选任何已开放目的地。
	return _navigation.open_from(_host_scene, preferred)

func _refresh() -> void:
	_invalidate_goal()
	if not is_instance_valid(_view):
		return
	var enabled: Dictionary = {}
	for id: String in _hooks:
		var entry: Dictionary = _hooks[id]
		if entry.unlock.is_valid() and entry.open.is_valid():
			enabled[id] = entry.unlock.call() == true
	_view.refresh(enabled)
	_view.set_feature_attention("quests", _host_allowed and _can_open_quests() and AdventureQuestService.has_claimable(Global.global_game_state.adventure_state))
	_refresh_almanac_attention()

## 在绑定档案、发现或首阅变化时更新图鉴提醒，读取当前档案的实际开放和领取状态。
func _refresh_almanac_attention() -> void:
	if not is_instance_valid(_view):
		return
	if not _host_allowed or not _can_open_inventory():
		_view.set_feature_attention("almanac", false)
		return
	if _almanac_read_index == null:
		_almanac_read_index = load(ALMANAC_READ_INDEX)
	_view.set_feature_attention("almanac", _almanac_read_index.has_unread(Global.global_game_state.adventure_state))

## 为教学提供已校验的当前上下文；背包等其他模态存在时不抢占输入。
func guide_context() -> Dictionary:
	return {"ready": not _modal_loading and _host_allowed and _interactive and _can_open_inventory() and (not is_instance_valid(_modal) or _modal_feature in ["quests", "research", "library", "player"]),
		"state": Global.global_game_state.adventure_state if _can_open_inventory() else null,
		"quests": modal_for("quests"), "research": modal_for("research"), "library": modal_for("library"), "player": modal_for("player")}

## 展开并定位 [param feature_id] 的真实按钮；不绕过正常功能入口。
func guide_feature(feature_id: String) -> Control:
	return _view.guide_feature(feature_id)

## 戴夫和研究室教学开始前关闭任务窗口；领奖表现期间调用方等待其结束。
func close_quests_for_guide() -> void:
	var quests: Control = modal_for("quests") # 教学只能关闭自身需要交接的任务窗口。
	if quests != null:
		quests.request_close()

## 教学遮罩不属于普通模态窗口，但不能透传到背景建筑。
func scene_entries_blocked() -> bool:
	return super.scene_entries_blocked() or (is_instance_valid(_onboarding) and _onboarding.blocks_scene_entries())

## 导航许可只读取剧情实际借用的输入权，不读取导航或普通窗口自己的锁。
func story_input_owned() -> bool:
	return is_instance_valid(_onboarding) and _onboarding.owns_input()

## 手机场景可避让底部任务页签。只查询已有控件，不为无任务的宿主加载目标卡。
func mobile_goal_rect() -> Rect2:
	if Global.mobile.enabled and is_instance_valid(_goal) and _goal.is_visible_in_tree():
		return _goal.tab_rect()
	return Rect2()

## 目标卡仅在三种真实地图宿主出现。
func _goal_host(scene: Node) -> bool:
	return scene.scene_file_path in [AdventureSession.MAP_SCENE, "res://scenes/adventure/wonderland_map.tscn", RiftModeAccess.TOWN]

## 标记目标卡下次可见时读取档案。
func _invalidate_goal() -> void:
	_goal_dirty = true

## [param destination] 只定位；返回值代表请求已接纳。
func navigate_quest(destination: Dictionary) -> bool:
	_sync_profile_context()
	_sync_input()
	if is_instance_valid(_onboarding) and _onboarding.blocks_scene_entries():
		return false
	return _quest_router().navigate(destination)

## [param lesson_id] 为空时打开手册目录，单条重看不修改任何业务奖励。
func open_guide(lesson_id: String = "") -> void:
	if _host_allowed:
		_ensure_presenter()
	if is_instance_valid(_onboarding):
		_onboarding.open_guide(lesson_id)
