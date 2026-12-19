## 家园的独立房间观察、家具编辑及已有主城往返入口。
extends Node3D

## 家园沿用 Camera3D 的高度锁定，让相机和投影拾取共同使用实际屏幕宽度。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 初次观察使用陈设的正面机位。
const ROOM_YAWS := {&"living_wing": .59, &"bedroom": .43, &"bathroom": .57, &"attic": -.46}
## 两间房之间的短距离运镜时长与模型交接点。
const TRAVEL_TIME := .82
const HANDOFF := .48
## 可点击家具的媒体由实际家园场景持有，商品预览不创建播放器。
const FurnitureMedia = preload("res://scripts/home/world/home_furniture_media.gd")
## 家具制作侧栏按首次选择惰性构建物品列表。
const WorkshopPanel = preload("res://scripts/home/ui/home_workshop_panel.gd")
## 家园顶栏的购买与进场入口，实战脚本只在请求进入时加载。
const RangeGate = preload("res://scripts/home/range/range_gate.gd")
## 正式家园中只装配这一名漫步园丁。
const Resident = preload("res://scripts/home/character/home_resident.gd")
## 生产家具在家园近景中可以交给园丁执行的动作。
const ResidentFurniture = preload("res://scripts/home/world/home_resident_furniture.gd")
## 指令栏的操作名及就位后的主动结束方式。
const ACTION_LABELS := {&"sit": ["请园丁坐下", "让园丁起身"], &"lie": ["请园丁躺下", "叫园丁起床"],
		&"water": ["请园丁浇水", "收起水壶"], &"pat": ["请园丁拍一拍", "收手"], &"watch": ["请园丁观看", "结束观看"]}

## 当前场景更新的主档事务门面。
var _repository: HomeRepository
## 当前档案的靶场按钮和首次购买确认框。
var _range_gate: RangeGate
## 本次进入家园时的媒体会话。
var _media: FurnitureMedia
## 总览的点按动作在真实房间交接完成后才开始。
var _pending_motion: HomeInteractable
## 首屏交给共享切场器之前的完成状态。
var _visual_ready := false
## 档案暂不可用时显示的提示。
var _profile_message := ""
## 仅由本场景拥有的三维画质预算，退出自动归还视口配置。
const RenderBudget := preload("res://scripts/home/world/home_render_budget.gd")
## 已显示与下一次要显示的房间，空身份对应一楼总览。
var _view_room: StringName
var _pending_room: StringName
## 请求在换房之后进入近景的家具。
var _pending_focus: HomeInteractable
var _view_focus: HomeInteractable
## 后台资源完成后，在运镜中段开通新房间。
var _install_at_handoff := false
## 扩建卡、工地与倒计时只在家园存活。
var _expansion: HomeExpansionFlow
var _expansion_panel: HomeExpansionPanel
## 单盆种植沿用正式家具及同一侧边界的相机占位。
var _planting: HomePlantingFlow
var _expansion_inset := 0.0
var _planting_inset := 0.0
## 三种制作家具共享一个侧栏，各自保留独立计时。
var _workshop: WorkshopPanel
## 侧栏当前为摄影机让出的宽度，单位为逻辑像素。
var _workshop_inset := 0.0
## 沿真实空间锚点运镜与两端独立模型的短暂淡化。
var _switch: Tween
var _room_blend: HomeSurfaceFade
var _guides: HomeRoomGuides
var _handed_off := false
## 快速重选时保留当前画面的强度。
var _start_room_alpha := 1.0
var _room_alpha := 1.0
var _start_guide_alpha := 0.0
var _guide_alpha := 0.0
## 只在本次家园场景中保留的家具物理会话。
var _playing: HomeFurniturePlay
## 园丁与当前世界共存，编辑和空间交接由同一个家园入口暂停。
var _resident: Resident
## 跟随时优先保留一楼总览；从单间出发时则逐间跟着园丁切换。
var _follow_overview := false
## 上次跟拍采用的胸部位置，过滤待机呼吸的毫米级抖动。
var _follow_anchor := Vector3.INF
## 墙体遮挡按包围盒覆盖的距离更新；镜头逐步追人时无需反复重建整屋采样。
var _follow_cutaway := Vector3.INF

## 唯一手势与镜头。
@onready var _input_router: HomeInput = $HomeInput
@onready var _camera: HomeCamera = $CameraRig
## 装配、局部平面与场景切换。
@onready var _world: HomeStarterWorld = $World
@onready var _coastal_backdrop: Node3D = $CoastalBackdrop
@onready var _transition: Node = $SceneTransition
## 房间图标及当前观察提示。
@onready var _title: Label = $UI/Root/Footer/Labels/Title
@onready var _status: Label = $UI/Root/Footer/Labels/Status
@onready var _lamp_switch: Button = $UI/Root/Footer/Labels/LampSwitch
## 有可指派动作时显示；观察花盆打开种植面板时也能点到。
@onready var _resident_actions: HBoxContainer = $UI/Root/ResidentActions
## 顶栏开关控制本次进家的园丁显示与休眠状态。
@onready var _resident_visibility: Button = $UI/Root/ResidentVisibility
@onready var _selector: HomeRoomSelector = $UI/Root/RoomSelector
## 左侧装修抽屉与当前编辑会话。
@onready var _editor: HomeDecorEditor = $DecorEditor
@onready var _drawer: HomeEditorDrawer = $UI/Root/DecorDrawer
@onready var _edit_button: Button = $UI/Root/Decor
## 有家具偏离布置时出现的小型归位键。
@onready var _reset_button: HomeResetRoomButton = $UI/Root/ResetRoom
## 只呈现抓取及归位的提示，不参与点击。
@onready var _play_cue: HomePlayCue = $UI/Root/PlayCue

## 首次切场只预备已开放的房间，未购区域不进入初始资源批次。
static func get_initial_resource_paths() -> PackedStringArray:
	var repository := HomeRepository.current_profile() # 这里仅读取已载入的档案。
	var snapshot := repository.view() if repository != null else {} # 已解锁房间与结构一起准备。
	var paths := HomeStarterWorld.module_paths(snapshot.get("unlocked", []))
	paths.append_array(HomeStarterWorld.structure_paths(snapshot.get("furniture", [])))
	paths.append(HomeStarterWorld.INITIAL_ATLAS)
	return paths

## 进入时沿用原主档入口，立即准备室内总览。
func _ready() -> void:
	$UI/Root/Back.text = Global.localization.text("home.navigation.back", "返回主城")
	_edit_button.text = Global.localization.text("home.navigation.edit", "家具编辑")
	_title.text = Global.localization.text("home.navigation.overview", "海滨家园")
	_lamp_switch.text = Global.localization.text("home.navigation.lamp_off", "关灯")
	_media = FurnitureMedia.new()
	add_child(_media)
	_input_router.rig = _camera
	_input_router.transition = _transition
	_input_router.editor = _editor
	_input_router.object_selected.connect(_on_selected)
	_input_router.grab_hint.connect(_play_cue.set_grab)
	_playing = HomeFurniturePlay.new()
	_playing.name = &"FurniturePlay"
	add_child(_playing)
	_playing.configure(_world, _camera.camera)
	_playing.changed.connect(_refresh_reset_button)
	_playing.changed.connect(_on_play_changed)
	_input_router.playing = _playing
	_reset_button.pressed.connect(_reset_visible_furniture)
	_lamp_switch.pressed.connect(_toggle_lamp)
	_camera.pose_changed.connect(_world.update_cutaway)
	_camera.pose_changed.connect(_input_router.track_camera)
	$UI/Root/Back.pressed.connect(_return_to_town)
	_selector.room_requested.connect(_on_room_requested)
	_world.modules_prepared.connect(_on_modules_prepared)
	_transition.transition_failed.connect(_on_return_failed)
	_transition.revealed.connect(_on_modules_prepared)
	var render_budget := RenderBudget.new() # 家园内独占视口租约，桌面保持原画质。
	render_budget.name = &"RenderBudget"
	add_child(render_budget)
	render_budget.acquire(get_viewport(), _can_sample_render_budget, OS.has_feature("mobile"))
	if AdventureToolbarFeatures.can_open_home():
		_repository = HomeRepository.current_profile()
		if _repository == null or not _repository.prepare_opening():
			_profile_message = Global.localization.revision_text("ui.home.home_root._ready", "存档或时钟不可用")
			_repository = null # 预览不得提交装修、种植或消费。
	else:
		_profile_message = Global.localization.revision_text("ui.home.home_root._ready", "未加载档案 · 仅预览")
	if _repository != null:
		_world.sync_unlocked(_repository.view().get("unlocked", []), true)
	_build_expansion()
	var hud: Array[Control] = [$UI/Root/Back, _edit_button, _reset_button, _resident_visibility,
			_selector, _lamp_switch, _resident_actions] # 两种手势都不穿过界面。
	_editor.configure(_world, _camera, _drawer, _repository, hud)
	_build_planting()
	_workshop = WorkshopPanel.new()
	_workshop.name = &"WorkshopPanel"
	$UI/Root.add_child(_workshop)
	_workshop.inset_changed.connect(_apply_workshop_inset)
	_workshop.configure(_repository, _world)
	_range_gate = RangeGate.new()
	_range_gate.name = &"RangeGate"
	_range_gate.setup($UI/Root, _repository)
	_range_gate.enter_requested.connect(_enter_range)
	_reset_button.position.x = _range_gate.entry.get_rect().end.x + 9.0
	_resident = Resident.new()
	_resident.name = &"Gardener"
	_world.add_child(_resident)
	_resident.configure(_world, _media, _planting)
	_resident_visibility.toggled.connect(_set_resident_hidden)
	_playing.watch_resident(_resident)
	_input_router.resident_gesture = HomeInput.ResidentGesture.new(_resident, _world, _camera.camera)
	_input_router.resident_selected.connect(_toggle_follow)
	_resident.room_changed.connect(_follow_room_changed)
	_resident.furniture_changed.connect(_resident_activity_changed)
	set_process(false)
	for kind: StringName in ACTION_LABELS: # 同一排按钮在不同家具间复用，电视能分别选择观看或拍打。
		var button := Button.new() # 沿用家园的按钮皮肤，保留手柄焦点和触摸控件大小。
		button.name = kind
		button.custom_minimum_size.y = 40.0
		button.pressed.connect(_ask_resident.bind(kind))
		_resident_actions.add_child(button)
	_editor.extra_hud = _side_panels_cover
	_editor.close_requested.connect(_close_editor)
	_edit_button.disabled = not _editor.available()
	_edit_button.pressed.connect(_toggle_editor)
	_guides = HomeRoomGuides.new()
	_guides.name = &"RoomGuides"
	add_child(_guides)
	_aim(&"", null)
	_show_room(&"", null)
	_camera.settle()
	_set_resident_hidden(_resident_visibility.button_pressed)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_phone)
		_fit_phone()
	_visual_ready = true

## 组装家园自己的扩建界面、场地和状态联动。
func _build_expansion() -> void:
	_expansion_panel = HomeExpansionPanel.new()
	_expansion_panel.name = &"ExpansionPanel"
	$UI/Root.add_child(_expansion_panel)
	_expansion_panel.inset_changed.connect(_apply_expansion_inset)
	_expansion_panel.active_requested.connect(_on_room_requested)
	var site := HomeConstructionSite.new() # 工地和完工动效保持在真实房屋坐标。
	site.name = &"ConstructionSite"
	add_child(site)
	_expansion = HomeExpansionFlow.new()
	_expansion.name = &"Expansion"
	add_child(_expansion)
	_expansion.configure(_repository, _world, _selector, _expansion_panel, site)
	_expansion.site_changed.connect(_reframe_overview)

## [param width] 为扩建卡的实时占位。暂收底栏，让工地和已有房间的底缘都露出。
func _apply_expansion_inset(width: float) -> void:
	_expansion_inset = width
	_apply_right_inset()

## 家园内按需显示 [param width] 的单盆占位，动画期间仍可随平台视口伸缩。
func _apply_planting_inset(width: float) -> void:
	_planting_inset = width
	_apply_right_inset()

## 工作台的实际占位 [param width] 也参与镜头与底栏避让。
func _apply_workshop_inset(width: float) -> void:
	_workshop_inset = width
	_apply_right_inset()

## 多种操作切换时只使用最宽的侧栏占位。
func _apply_right_inset() -> void:
	var width := maxf(_workshop_inset, maxf(_expansion_inset, _planting_inset)) # 淡出交叠时使用较宽的实际占位。
	_camera.set_right_width(width)
	var footer: Control = $UI/Root/Footer # 收起扩建卡时恢复原轮廓和操作提示。
	footer.modulate.a = 1.0 - smoothstep(0.0, 115.0, width)
	footer.visible = not _editor.active and footer.modulate.a > .001

## 将种植面板挂到家园实际画布，由种植控制器订阅档案。
func _build_planting() -> void:
	var panel := HomePlantingPanel.new() # 单盆状态在盆被点击时才呈现。
	panel.name = &"PlantingPanel"
	$UI/Root.add_child(panel)
	panel.inset_changed.connect(_apply_planting_inset)
	_planting = HomePlantingFlow.new()
	_planting.name = &"Planting"
	add_child(_planting)
	_planting.configure(_repository, _world, panel, _camera.camera)
	_input_router.planting = _planting
	_planting.watering_failed.connect(func(message: String): _status.text = message)
	if _repository != null and _profile_message.is_empty():
		var guide: Node = (load("res://scripts/home/ui/home_opening_guide.gd") as Script).new() # 只有当前家园装配种植教程。
		$UI/Root.add_child(guide)
		guide.configure(_repository, _editor, _drawer, panel, _edit_button, $UI/Root/Back)

## [param screen] 是否被家园侧栏、靶场入口或购买遮罩覆盖。
func _side_panels_cover(screen: Vector2) -> bool:
	if _range_gate.visible or (_range_gate.entry.visible and _range_gate.entry.get_global_rect().has_point(screen)):
		return true
	return _expansion_panel.covers(screen) or _planting.covers(screen) or _workshop.covers(screen)

## 切场器查询首屏是否已经布置。
func is_visual_ready() -> bool:
	return _visual_ready

## [param hidden] 为真时让园丁休眠，并退出以该模型为目标的跟拍或抓取。
func _set_resident_hidden(hidden: bool) -> void:
	if hidden and _input_router.resident_gesture.carrying:
		_input_router.cancel()
	_resident.set_model_visible(not hidden)
	_resident_visibility.tooltip_text = Global.localization.text("home.navigation.show_resident", "显示园丁") if hidden \
		else Global.localization.text("home.navigation.hide_resident", "隐藏园丁")
	_resident_visibility.accessibility_name = _resident_visibility.tooltip_text
	_refresh_resident_actions()
	if hidden and _camera.mode == HomeCamera.Mode.FOLLOW:
		_request_room(_view_room)
	else:
		_show_help()

## 点一下可见园丁建立跟拍，再点一次回到当前房间的观察机位。
func _toggle_follow() -> void:
	if _transition.busy or _switch != null or _editor.active or not _resident.is_model_visible():
		return
	if _camera.mode == HomeCamera.Mode.FOLLOW:
		_request_room(_view_room)
		return
	_expansion.dismiss()
	_dismiss_furniture()
	_follow_overview = _view_room.is_empty()
	_selector.select_room(_view_room)
	_show_room(_view_room, null)
	_follow_anchor = Vector3.INF
	_follow_cutaway = Vector3.INF
	_camera.follow(_resident.chest_position())
	_update_follow()
	set_process(true)
	_show_help()

## 胸部相对地坪的运动驱动现有轨道镜头，搬动时机位固定，便于准确放下。
func _process(_delta: float) -> void:
	if _camera.mode != HomeCamera.Mode.FOLLOW:
		set_process(false)
	elif not _input_router.resident_gesture.carrying:
		_update_follow()

## 园丁静止时保留稳定构图；走路、倒地时用同一个三维锚点更新镜头与墙体遮挡。
func _update_follow() -> void:
	var point := _resident.chest_position() # 物理失衡时取实际躯干，起身后跟回骨架。
	if _follow_anchor.is_finite() and _follow_anchor.distance_squared_to(point) < .000225:
		return
	_follow_anchor = point
	_camera.recenter_focus(point)
	if not _follow_cutaway.is_finite() or _follow_cutaway.distance_squared_to(point) >= .0144:
		_follow_cutaway = point
		_world.inspect_object(point, AABB(point - Vector3(.31, .56, .30), Vector3(.62, 1.13, .60)))

## [param id] 是园丁真正踏入的房间，跟拍过门时延续当前角度、距离与步伐。
func _follow_room_changed(id: StringName) -> void:
	if _camera.mode != HomeCamera.Mode.FOLLOW or _switch != null:
		return
	var upper := id == &"attic" # 上楼后选取射线和可见对象随所在楼层切换。
	var view := &"" if _follow_overview and not upper else id # 楼上独立观察，一楼可保留总览。
	_camera.upstairs = upper
	if view != _view_room:
		_selector.select_room(view)
		_show_room(view, null)
	_follow_anchor = Vector3.INF
	_follow_cutaway = Vector3.INF
	_update_follow()

## 同时收起互斥的花盆与工作台面板，保留已提交的生产进度。
func _dismiss_furniture() -> void:
	_planting.dismiss()
	_workshop.dismiss()

## 将实际近景 [param piece] 交给物件对应的操作面板，空选择会收起面板。
func _inspect_furniture(piece: HomeInteractable) -> void:
	_planting.inspect(piece)
	_workshop.inspect(piece)

## [param object] 进入物件所属房间的近景。
func _on_selected(object: HomeInteractable) -> void:
	if is_instance_valid(object):
		var assigning := _camera.mode == HomeCamera.Mode.FOLLOW and not ResidentFurniture.actions(object).is_empty() # 跟拍时选家具，先让玩家指定园丁的动作。
		_request_room(object.room_id, object)
		if assigning:
			_pending_motion = null
		elif _switch != null:
			_pending_motion = object
		else:
			_present_motion(object)
	else:
		_dismiss_furniture()

## [param object] 的点按动作在已有家具布置上检查安全行程。
func _present_motion(object: HomeInteractable) -> void:
	_world.furnishings.prepare_motion(object)
	_media.tap(object)

## 选中家具的近景在园丁到场时纳入整个人和接触面，仍可以手动环绕、推拉。
func _resident_activity_changed() -> void:
	_refresh_resident_actions()
	if _camera.mode != HomeCamera.Mode.FOCUS or _world.travelling or _editor.active \
			or not is_instance_valid(_view_focus) or not _world.furnishings.contains(_view_focus):
		return
	var bounds := _resident.furniture_frame(_view_focus) # 座垫和鞋、手壶和作物、观看者和屏幕同时入镜。
	if bounds.has_volume():
		_camera.recenter_focus(bounds.get_center())
		_world.inspect_object(bounds.get_center(), bounds)
	else:
		_camera.recenter_focus(_planting.focus_position(_view_focus))
		_detail_cutaway(_view_focus)

## 只给实际选中的摆件显示对应动作。正在路上、坐好和躺好分别有合适的停止操作。
func _refresh_resident_actions() -> void:
	var ready: bool = is_instance_valid(_resident) and not _resident.is_model_hidden() and is_instance_valid(_view_focus) and _world.furnishings.contains(_view_focus) \
			and not _editor.active and not _world.travelling and not _transition.busy and not _view_focus.get_parent() is HomeTossBody # 物理抓取的家具不能同时接待园丁。
	var choices: Array[StringName] = [] # HUD 只暴露实际模型支持的动作。
	if ready:
		choices = ResidentFurniture.actions(_view_focus)
	_resident_actions.visible = not choices.is_empty()
	for button: Button in _resident_actions.get_children(): # 动作名同时是按钮的稳定节点名。
		var kind := button.name # 同一台电视会有两个独立指令。
		button.visible = kind in choices
		if button.visible:
			var current := _resident.furniture_order_for(_view_focus) == kind # 正在走来的园丁可取消，已入坐可起身。
			button.text = HomeDisplayText.caption("action.%s.stop" % kind, ACTION_LABELS[kind][1]) if current and _resident.using_furniture(_view_focus) else (
					Global.localization.revision_text("ui.home.home_root._refresh_resident_actions", "取消前往") if current else HomeDisplayText.caption("action.%s.start" % kind, ACTION_LABELS[kind][0]))

## 将当前实物的 [param kind] 交给园丁。种植界面、普通点按和设备自身的开关继续各自可用。
func _ask_resident(kind: StringName) -> void:
	if _editor.active or _transition.busy or _world.travelling or _resident.is_model_hidden() or not is_instance_valid(_view_focus):
		return
	_input_router.cancel()
	if _resident.furniture_order_for(_view_focus) == kind:
		_resident.finish_furniture_action()
	elif not _resident.request_furniture_action(_view_focus, kind):
		var message := Global.localization.revision_text("ui.home.home_root._ask_resident", "园丁暂时到不了这里") # 抓取、门口或接近面被其他物件封住时保留现有观察。
		if kind == &"water" and _view_focus.definition.asset_id == HomePlantingRules.POT_ASSET and not _planting.resident_can_water(_view_focus):
			message = Global.localization.revision_text("ui.home.home_root._ask_resident", "这盆现在不用浇水")
		elif kind == &"watch" and not ResidentFurniture.available(_view_focus, kind, _media, _planting):
			message = Global.localization.revision_text("ui.home.home_root._ask_resident", "屏幕正忙")
		(_resident_actions.get_node(NodePath(String(kind))) as Button).text = message
		return
	_refresh_resident_actions()

## 家具进入游玩物理时收起选中的家具操作，不中断当前抓取。
func _on_play_changed() -> void:
	if is_instance_valid(_planting) and _playing.needs_reset():
		_dismiss_furniture()
	_refresh_resident_actions()

## [param id] 是图标身份。锁定区域的点击先定位实际扩建用地。
func _on_room_requested(id: StringName) -> void:
	if _transition.busy:
		return
	if id in HomeExpansion.AREAS and _world.room(id) == null:
		if _editor.active:
			_close_editor()
		if _expansion.inspect_locked(id):
			_request_room(&"")
			_selector.select_room(id)
			return
	_expansion.dismiss()
	_request_room(id)

## 读取结束后在房间过渡中装配。当前已在换房时继续完成已有运镜。
func _on_modules_prepared() -> void:
	_expansion.refresh_modules()
	if _transition.busy or _switch != null or not _world.has_prepared_rooms():
		return
	var target := _view_room # 总览可邀玩家参观刚完工的新房。
	if not _editor.active:
		var preferred := _expansion.preferred_room(_view_room.is_empty())
		if not preferred.is_empty():
			target = preferred
			_expansion.dismiss()
	_request_room(target, _view_focus if target == _view_room else null, true)

## [param id] 是新房间，[param detail] 是可选近景物件。[param install] 要求在交接时装配新房。
func _request_room(id: StringName, detail: HomeInteractable = null, install := false) -> void:
	if _transition.busy or (not id.is_empty() and _world.room(id) == null and not (install and _world.is_prepared(id))):
		return
	if _switch != null and id == _pending_room and detail == _pending_focus and not install:
		return
	if _pending_motion != detail:
		_pending_motion = null
	var followed := _camera.mode == HomeCamera.Mode.FOLLOW # 玩家主动选房、编辑或选择家具时交还镜头。
	if followed:
		set_process(false)
	_input_router.cancel()
	if detail != _view_focus or id != _view_room or install:
		_dismiss_furniture()
	_selector.select_room(id)
	_install_at_handoff = _install_at_handoff or install
	if _switch == null and id == _view_room and not install:
		if not is_instance_valid(detail):
			_aim(id, null)
		elif _camera.mode != HomeCamera.Mode.FOCUS:
			_camera.focus(_planting.focus_position(detail))
		elif detail != _view_focus:
			_camera.recenter_focus(_planting.focus_position(detail))
		_show_room(id, detail)
		return
	var origin := _camera.capture_pose() # 中途换目标时从实机当前画面继续运镜。
	_pending_room = id
	_pending_focus = detail
	if _switch != null:
		_switch.kill()
	else:
		_world.begin_travel()
		_resident.set_suspended(true)
		_resident_actions.hide()
		_planting.hide_water_cues()
		_workshop.suspend(true)
		_room_blend = HomeSurfaceFade.new(_world, true, _editor.carried_source())
	_handed_off = false
	_start_room_alpha = _room_alpha
	_start_guide_alpha = _guide_alpha
	var route_areas: Array[StringName] = [] # 只有真实存在或本次将装配的区域显示参照。
	for area: StringName in HomeStarterLayout.ROOM_NAMES:
		if _world.room(area) != null or (_install_at_handoff and _world.is_prepared(area)):
			route_areas.append(area)
	_guides.route(_view_room, id, route_areas)
	_input_router.room_switching = true
	_range_gate.entry.disabled = true
	_lamp_switch.hide()
	_refresh_reset_button()
	_editor.set_room_switching(true)
	if followed or not install or id != _view_room or id.is_empty():
		_aim(id, detail)
	_camera.set_process(false)
	_switch = create_tween()
	_switch.tween_method(_travel.bind(origin), 0.0, 1.0, TRAVEL_TIME)
	_switch.tween_callback(_finish_room_switch)

## [param progress] 的中段露出真实户型参照。[param origin] 为相机的出发姿态。
func _travel(progress: float, origin: Dictionary) -> void:
	_camera.travel_pose(origin, progress)
	_guide_alpha = maxf(smoothstep(.0,.24,progress) * (1.0 - smoothstep(.70,1.0,progress)),
			_start_guide_alpha * (1.0 - smoothstep(.0,.28,progress)))
	_guides.set_strength(_guide_alpha)
	if progress < HANDOFF - .035:
		_room_alpha = _start_room_alpha * (1.0 - smoothstep(.06,HANDOFF-.035,progress))
	else:
		if not _handed_off:
			_room_blend.set_stage_alpha(1.0)
			_world.set_wall_stage_alpha(1.0)
			var added: Array[StringName] = [] # 在两间房交接期间一次装配整批完成的区域。
			if _install_at_handoff:
				added = _world.mount_prepared()
				_install_at_handoff = false
				_editor.sync_mounted_rooms(added)
			_playing.rooms_mounted(added)
			if not _pending_room.is_empty() and _world.room(_pending_room) == null:
				_pending_room = _view_room
				_pending_focus = _view_focus
				_selector.select_room(_view_room)
			_show_room(_pending_room, _pending_focus)
			if not added.is_empty():
				_expansion.after_mount(added)
			_world.update_cutaway(_camera.destination_eye(), true)
			_room_blend = HomeSurfaceFade.new(_world, true, _editor.carried_source())
			_handed_off = true
		_room_alpha = smoothstep(HANDOFF,.94,progress)
	_room_blend.set_stage_alpha(_room_alpha)
	_world.set_wall_stage_alpha(_room_alpha)

## 回收过渡材质与参照，恢复正常的室内观察和编辑。
func _finish_room_switch() -> void:
	_switch = null
	if _room_blend != null:
		_room_blend.set_stage_alpha(1.0)
		_room_blend = null
	_world.set_wall_stage_alpha(1.0)
	_room_alpha = 1.0
	_guide_alpha = 0.0
	_pending_room = _view_room
	_pending_focus = null
	_guides.set_strength(0.0)
	_world.travelling = false
	_resident.set_suspended(_editor.active)
	_install_at_handoff = false
	_camera.finish_travel()
	_world.update_cutaway(_camera.camera.get_camera_transform().origin)
	_input_router.room_switching = false
	_range_gate.entry.disabled = _repository == null
	_editor.set_room_switching(false)
	_workshop.suspend(_editor.active)
	_inspect_furniture(null if _editor.active else _view_focus)
	var requested := _pending_motion # 连续选房时只执行真实落定的最后一件。
	_pending_motion = null
	if is_instance_valid(_view_focus) and not _editor.active:
		_view_focus.set_motion_focus(true)
		if requested == _view_focus:
			_present_motion(_view_focus)
	_show_help()
	_refresh_reset_button()
	if _world.has_prepared_rooms():
		_on_modules_prepared.call_deferred()

## [param id] 是正式显示的房间，[param detail] 可在房间到位后进一步观察。
func _show_room(id: StringName, detail: HomeInteractable) -> void:
	_view_room = id
	if is_instance_valid(_view_focus) and _view_focus != detail:
		_view_focus.set_motion_focus(false)
	_view_focus = detail
	_media.keep_room(id)
	_world.select_view(id)
	if _world.travelling or _editor.active:
		_planting.refresh_clock(true)
	_refresh_reset_button()
	_expansion.set_view(id)
	_title.text = Global.localization.revision_text("ui.home.home_root._show_room", "海滨家园") if id.is_empty() else HomeDisplayText.room_name(id)
	var editable := HomeStarterLayout.LIVING_ID if id.is_empty() else id # 总览默认编辑客厅饰面。
	_editor.set_room(editable)
	if is_instance_valid(detail):
		_detail_cutaway(detail)
		detail.set_motion_focus(not _editor.active and not _world.travelling)
	else:
		_view_focus = null
	if not _world.travelling and not _editor.active:
		_inspect_furniture(_view_focus)
	_show_help()

## [param detail] 的实际高度和底部也纳入特写遮挡，保障近景里的机械结构可见。
func _detail_cutaway(detail: HomeInteractable) -> void:
	var bounds := _planting.inspection_bounds(detail) # 作物可超出花盆的实体高度。
	if not bounds.has_volume() and HomeDecorLayout.Mount.kind(detail.definition.asset_id).is_empty() \
			and (detail.has_motion_parts() or not FurnitureMedia.hint(detail).is_empty()):
		var size := detail.definition.hit_size # 使用与真实选取包络一致的形状。
		bounds = detail.global_transform * AABB(detail.definition.hit_center - size * .5, size)
	_world.inspect_object(_planting.focus_position(detail), bounds)

## 为 [param id] 准备目标机位，[param detail] 存在时改为物件特写。
func _aim(id: StringName, detail: HomeInteractable) -> void:
	if id.is_empty():
		var bounds := _world.ground_bounds() # 总览框住已装配室内和当前工地。
		if _install_at_handoff:
			for area: StringName in HomeExpansion.AREAS: # 本次即将装配的一楼房间也参与机位。
				if area != &"attic" and _world.is_prepared(area):
					bounds = bounds.merge(HomeStarterLayout.footprint(area))
		var site := _expansion.context_site() # 只加入选中的扩建地点或正在施工的区域。
		var top := 4.07 if _world.room(&"attic") != null or _world.is_prepared(&"attic") else 3.2
		if not site.is_empty():
			bounds = bounds.merge(HomeStarterLayout.footprint(site))
			if site == &"attic":
				top = HomeStarterLayout.ATTIC_LANDING.y + 1.72
		var center := bounds.get_center() # 以可见几何和地坪中心为共同锚点。
		_camera.overview(_world.to_global(Vector3(center.x, (top - .17) * .5, center.y)), bounds.size, top + .17)
	else:
		_frame_room(id)
	if is_instance_valid(detail):
		_camera.focus(_planting.focus_position(detail))

## [param id] 的地面和后墙共同保持在室内画幅。
func _frame_room(id: StringName) -> void:
	var yaw: float = ROOM_YAWS.get(id, HomeCamera.DEFAULT_YAW) # 选择此室内的正面机位。
	var upper := id == &"attic" # 二层地坪采用阁楼锚。
	var has_stairs := _world.room(&"attic") != null or _world.is_prepared(&"attic") # 楼梯随阁楼进入房间。
	var top := 4.07 if id == HomeStarterLayout.LIVING_ID and has_stairs else (2.83 if upper else 3.20)
	var bottom := -.46 if upper else -.17 # 阁楼地面把收好的梯口包含在取景内。
	var dimensions := HomeStarterLayout.footprint(id).size
	var offset := Vector3.UP * (top + bottom) * .5 # 包围盒在建筑完成面以上的中心。
	if id == &"bathroom":
		dimensions.x += .32
		offset.x -= .16
	var center := HomeStarterLayout.footprint(id).get_center() # 使用实际锚点，机位可先到达尚未装配的房间。
	var origin := _world.to_global(Vector3(center.x, HomeStarterLayout.ATTIC_LANDING.y if upper else 0.0, center.y))
	_camera.frame_room(origin + offset, dimensions, top - bottom, yaw, upper)

## 概览中的工地变化时轻推镜头。
func _reframe_overview() -> void:
	if _view_room.is_empty() and _switch == null and not _transition.busy and _camera.mode != HomeCamera.Mode.FOLLOW:
		_aim(&"", null)

## 切入编辑时，抽屉为正在显示的房间留出操作区。
func _toggle_editor() -> void:
	if _transition.busy or _switch != null:
		return
	if _editor.active:
		_close_editor()
		return
	if not _editor.available():
		return
	_expansion.dismiss()
	_dismiss_furniture()
	_input_router.cancel()
	_playing.reset(false)
	_media.stop()
	var room_id := HomeStarterLayout.LIVING_ID if _view_room.is_empty() else _view_room # 总览进入默认房间。
	if _editor.begin(room_id):
		_range_gate.entry.hide()
		_resident.set_suspended(true, true)
		_planting.set_editing(true)
		_workshop.suspend(true)
		_coastal_backdrop.set_editing(true)
		_request_room(room_id)
		_edit_button.text = Global.localization.revision_text("ui.home.home_root._toggle_editor", "完成编辑")
		$UI/Root/Footer.hide()
		_refresh_reset_button()

## 收起装修目录与临时手势。
func _close_editor() -> void:
	_range_gate.entry.show()
	_input_router.cancel()
	_editor.end()
	_resident.set_suspended(_world.travelling)
	_planting.set_editing(false)
	_workshop.suspend(_world.travelling)
	_coastal_backdrop.set_editing(false)
	_edit_button.text = Global.localization.revision_text("ui.home.home_root._close_editor", "家具编辑")
	$UI/Root/Footer.show()
	_show_help()
	_refresh_reset_button()

## 显示输入方式或档案状态。
func _show_help() -> void:
	_lamp_switch.visible = _can_toggle_lamp()
	_refresh_resident_actions()
	if _camera.mode == HomeCamera.Mode.FOLLOW:
		_status.text = Global.localization.revision_text("ui.home.home_root._show_help", "跟随中 · 点园丁退出")
		return
	if not _profile_message.is_empty():
		_status.text = _profile_message
		return
	if _lamp_switch.visible:
		var on := _view_focus.lamp_is_on() # 文字显示已提交状态，三维灯光完成短暂过渡。
		_lamp_switch.text = Global.localization.revision_text("ui.home.home_root._show_help", "关灯") if on else Global.localization.revision_text("ui.home.home_root._show_help", "开灯")
		_status.text = HomeDisplayText.asset_name(_view_focus.definition.asset_id, _view_focus.display_name) + (Global.localization.revision_text("ui.home.home_root._show_help", " · 已开灯") if on else Global.localization.revision_text("ui.home.home_root._show_help", " · 已关灯"))
		return
	_status.text = HomeDisplayText.asset_name(_view_focus.definition.asset_id, _view_focus.display_name) if is_instance_valid(_view_focus) else Global.localization.revision_text("ui.home.home_root._show_help", "拖动环绕 · 双指缩放" if Global.mobile.touch else "拖动环绕 · 滚轮缩放")
	if is_instance_valid(_view_focus):
		var action := FurnitureMedia.hint(_view_focus) # 只在可以实际播放的家具上提示点击操作。
		if action.is_empty() and _view_focus.has_motion_parts():
			action = Global.localization.revision_text("ui.home.home_root._show_help", "点按互动")
		if not action.is_empty():
			_status.text = HomeDisplayText.asset_name(_view_focus.definition.asset_id, _view_focus.display_name) + " · " + action
	elif _resident != null and _resident.is_model_visible():
		_status.text = Global.localization.revision_text("ui.home.home_root._show_help", "点园丁跟随 · 长按搬动")

## 只操作当前正常观察模式选中的已摆灯具。
func _can_toggle_lamp() -> bool:
	return _profile_message.is_empty() and _repository != null and _repository.is_current() \
		and not _editor.active and not _transition.busy and _switch == null \
		and is_instance_valid(_view_focus) and _view_focus.is_lamp() \
		and _world.furnishings.contains(_view_focus)

## 独立按钮与镜头、游玩拖动共用已有界面命中仲裁。
func _toggle_lamp() -> void:
	if not _can_toggle_lamp():
		return
	_input_router.cancel()
	var on := not _view_focus.lamp_is_on() # 同一架灯的一次明确开关指令。
	if _repository.set_lamp_on(String(_view_focus.object_id), on):
		_view_focus.set_lamp_on(on)
		_show_help()
		SoundManager.play_other_SFX(&"tap")
	else:
		_status.text = Global.localization.revision_text("ui.home.home_root._toggle_lamp", "未保存灯光状态 · 请重试")

## 只有当前取景确实有临时挪动过的家具时才允许整理。
func _refresh_reset_button() -> void:
	_reset_button.set_available(not _editor.active and not _input_router.room_switching and not _transition.busy
			and _playing.needs_reset(), _view_room.is_empty())

## 以真实布置归还当前所见家具，避免当前手势继续给刚体施力。
func _reset_visible_furniture() -> void:
	if _editor.active or _input_router.room_switching or _transition.busy:
		return
	_input_router.cancel()
	var seen := _planting.focus_position(_view_focus) if is_instance_valid(_view_focus) else Vector3.INF # 当前特写的位置也可能被整理。
	var restored := _playing.reset() # 总览整理所有可见的一楼房间，阁楼独立。
	if not restored.is_empty() and seen.is_finite() and _camera.mode == HomeCamera.Mode.FOCUS:
		var anchor := _planting.focus_position(_view_focus) # 特写平滑跟随家具回到原处。
		if not anchor.is_equal_approx(seen):
			_camera.recenter_focus(anchor)
			_detail_cutaway(_view_focus)
	_play_cue.show_restore(restored, _camera.camera)
	if not restored.is_empty():
		SoundManager.play_other_SFX(&"tap")

## 靶场沿用家园切场器，只有场景被接纳才提交战斗参数。
func _enter_range() -> void:
	if _transition.busy or _switch != null or _editor.active:
		return
	_input_router.cancel()
	_expansion.dismiss()
	_dismiss_furniture()
	_media.stop()
	var route: Script = load("res://scripts/home/range/range_policy.gd") # 在真正入场时装配战场依赖。
	if route != null and route.enter(_transition, _repository):
		_resident.set_suspended(true, true)
	else:
		_status.text = "靶场暂时无法进入"

## 返回主城仍由共享加载器接管。
func _return_to_town() -> void:
	_pending_motion = null
	_media.stop()
	_expansion.dismiss()
	_input_router.cancel()
	if _switch != null:
		_switch.kill()
		_selector.select_room(_view_room)
		_finish_room_switch()
		_aim(_view_room, null)
	_dismiss_furniture()
	if _editor.active:
		_close_editor()
	if HomeEntry.return_to_town(_transition):
		_resident.set_suspended(true, true)
	elif not _transition.busy:
		_status.text = Global.localization.revision_text("ui.home.home_root._return_to_town", "暂时无法返回，请重试")

## 主城或靶场加载失败后保留家园可用。
func _on_return_failed() -> void:
	_resident.set_suspended(_editor.active or _world.travelling)
	_status.text = Global.localization.revision_text("ui.home.home_root._on_return_failed", "加载失败，请重试")

## [param event] 优先处理放置确认键，避免焦点所在的目录按钮重复取件。
func _input(event: InputEvent) -> void:
	if PVZCheat.is_open() or not is_instance_valid(_editor) or not _editor.carrying() or _transition.busy or _switch != null:
		return
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_input_router.cancel()
		_editor.activate(&"place")
		get_viewport().set_input_as_handled()

## [param event] 支持原来的编辑快捷键，返回键沿物件、房间、总览逐层退出。
func _unhandled_key_input(event: InputEvent) -> void:
	if PVZCheat.is_open() or _transition.busy or not event is InputEventKey or not event.pressed or event.is_echo():
		return
	if _range_gate.visible:
		if event.is_action_pressed("ui_cancel"):
			_range_gate.hide()
		get_viewport().set_input_as_handled()
		return
	if _editor.active:
		if event.is_action_pressed("ui_cancel"):
			_input_router.cancel()
			_editor.escape()
		elif _switch != null:
			return
		elif event.keycode == KEY_R:
			_editor.activate(&"rotate")
		elif event.keycode == KEY_Z and event.ctrl_pressed:
			_input_router.cancel()
			_editor.activate(&"undo")
		else:
			return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if _expansion.is_open():
			_expansion.dismiss()
			_selector.select_room(_view_room)
		elif _planting.is_open() or _workshop.is_open():
			_dismiss_furniture()
		elif _switch != null:
			_request_room(&"")
		elif _camera.mode in [HomeCamera.Mode.FOCUS, HomeCamera.Mode.FOLLOW]:
			_request_room(_view_room)
		elif not _view_room.is_empty():
			_request_room(&"")
		else:
			_return_to_town()
		get_viewport().set_input_as_handled()

## [param what] 应用事件中断输入所有权。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_expansion):
		_expansion.refresh_clock()
	if what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN] and is_instance_valid(_planting):
		_planting.refresh_clock()
		if is_instance_valid(_workshop):
			_workshop.refresh_clock()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_instance_valid(_input_router):
		_input_router.cancel()
		if what == NOTIFICATION_APPLICATION_PAUSED and is_instance_valid(_media):
			_media.stop()
		if is_instance_valid(_editor) and _editor.active:
			_editor.interrupt()

## 首屏和空间交接不参与持续帧耗判定，防止资源加载尖峰降低稳态画质。
func _can_sample_render_budget() -> bool:
	return _visual_ready and not _transition.busy and _switch == null and not _world.travelling

## 仅把可交互面板放进系统安全区。家具投影、交互光圈、抓取与相机均继续使用完整视口。
func _fit_phone() -> void:
	if not is_inside_tree():
		return
	var area: Rect2 = Global.mobile.safe_rect() # 屏幕方向切换时，挖孔与系统导航的避让方向可能改变。
	var hud: Control = $UI/Root # 原生锚点继续管理两侧抽屉及底栏。
	var edges := area.end - get_viewport().get_visible_rect().size # 安全区的右、下边距是相对全屏锚点的负偏移。
	hud.offset_left = area.position.x
	hud.offset_top = area.position.y
	hud.offset_right = edges.x
	hud.offset_bottom = edges.y
	_play_cue.offset_left = -area.position.x
	_play_cue.offset_top = -area.position.y
	_play_cue.offset_right = -edges.x
	_play_cue.offset_bottom = -edges.y
	var span := minf(area.size.x / 1008.0, clampf(Global.mobile.ui_scale, 0.98, 1.12)) # 房间选择与编辑按钮共用一排。
	var back: Button = $UI/Root/Back # 出口保持最靠左。
	var x := 14.0 # 各触点之间留独立间隙，避免重叠后遮住右邻按钮。
	for entry: Button in [back, _edit_button, _range_gate.entry, _reset_button]: # 编辑时保留靶场的位置，避免误触。
		var width := 126.0 if entry == back or entry == _edit_button else (116.0 if entry == _range_gate.entry else 54.0) # 文字与纯图标各自的最小触宽。
		entry.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 22))
		entry.position = Vector2(x, 11)
		entry.size = Vector2(width * span, 54)
		x += entry.size.x + 9
	_resident_visibility.size = Vector2(54, 54)
	_resident_visibility.position = Vector2(area.size.x - 68, 11)
	_selector.size = Vector2(420 * span, 62)
	_selector.position = Vector2(area.size.x - 78 - _selector.size.x, 7)
	_resident_actions.position = Vector2(14, 76)
	for action: Button in _resident_actions.get_children(): # 园丁交互只在聚焦家具后出现。
		action.custom_minimum_size.y = 52
		action.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 19, 22))
	_lamp_switch.custom_minimum_size.y = 52
	_status.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 20, 23))
	_title.add_theme_font_size_override("font_size", Global.mobile.font_size(25, 26, 29))
