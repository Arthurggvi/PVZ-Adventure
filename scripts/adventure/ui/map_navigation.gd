## 地图导航的唯一拥有者；临时选择器与加载反馈均随持久工具栏管理。
extends Node

## 打开、取消和关闭时同步工具栏输入锁。
signal navigation_state_changed

## 正式选择器由共享批次后台准备，工具栏不预载其表现依赖。
const PICKER_PATH := "res://scenes/adventure/AdventureDestinationPicker.tscn"
## 只解析权威布局和纹理路径，不创建窗口或加载纹理。
const Catalog = preload("res://scripts/adventure/destination_catalog.gd")
const Permit = preload("res://scripts/adventure/tutorial/journey_route_permit.gd")
## 场景、模态与地图选择器共用的临时资源请求实现。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 地图弹层与正式切场共用冷解析分段清单。
const EntryPlan = preload("res://scripts/ui/transitions/scene_entry_resource_plan.gd")
## 地区布局解析与窗口实例化使用同一故障断点协议。
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
## 不依赖地图素材的可取消反馈。
const LoadingView = preload("res://scripts/adventure/ui/modal_loading_view.gd")
## 僵尸岛卡片的稳定地区 ID。
const ZOMBIE_ISLAND := "zombie_island"
## 奇境大陆地区 ID 与配置卡、资源路径一致。
const WONDERLAND := "wonderland"
## 不日城是独立单关目的地，直接进入统一冒险战斗，不占用旧大陆地图。
const MIDNIGHT_CITY := "midnight_city"
## 今夜嘉年华的航海图标识，与关卡注册表里的数字编号分开。
const CARNIVAL := "carnival"
## 钟楼在海图上使用独立落点。
const CLOCK_TOWER := "clock_tower"
## 浮光只传递返回宿主，战场编队和音乐仍随实际进入的场景准备。
const StreamRoute = preload("res://scripts/adventure/sunlit_stream/route.gd")
## 单关目的地共享选档、权限复验、加载失败及冒险会话交接。
const SINGLE_STAGES := {
	MIDNIGHT_CITY: AdventureStageRegistry.MIDNIGHT_CITY,
	CARNIVAL: AdventureStageRegistry.CARNIVAL,
	CLOCK_TOWER: AdventureStageRegistry.CLOCK_TOWER,
	Catalog.STREAM: AdventureStageRegistry.SUNLIT_STREAM,
	Catalog.HAZE: AdventureStageRegistry.HAZE,
}
## 城镇卡片的稳定地区 ID，目标场景由主场景注册表提供。
const TOWN := "town"
## 正式乱流地区身份，复用原地图加载和输入锁。
const RIFT := "rift"

## 已完成准备并入树的真实选择器。
var _picker: Control
## 加载及失败期间保持相同输入所有权的轻量反馈。
var _feedback: Control
## 打开请求所属的真实场景。
var _source_scene: Node
## 本次许可覆盖选择器、后台加载和场景最终提交。
var _permit: Permit
## 当前请求身份，关闭后旧结果不能再发布。
var _request_id := 0
## 接受请求的帧编号，至少让轻量反馈先获得一次绘制机会。
var _request_frame := 0
## 当前请求是否已经开始解析和准备，失败后保留可关闭反馈。
var _preparation_started := false
## 仅当前请求持有的后台资源批次。
var _batch: ResourceBatch
## 已验证的布局直接交给真实窗口，避免再次读取 JSON。
var _layout: Dictionary = {}
## 从独立页返回时恢复的海图选择；普通打开为空。
var _preferred_destination := ""

## 没有地图导航请求时无需轮询。
func _ready() -> void:
	set_process(false)

## 加载期间也持有导航互斥锁，不允许其他窗口穿透打开。
func is_open() -> bool:
	return is_instance_valid(_picker) or is_instance_valid(_feedback)

## 为 [param scene] 打开航海图；[param preferred_destination] 可指定初始选中项。
func open_from(scene: Node, preferred_destination: String = "") -> bool:
	if not is_instance_valid(scene) or not scene.is_in_group(&"adventure_toolbar_surface"):
		return false
	if is_open():
		return _context_matches()
	var permit := Permit.new(scene)
	if not permit.allows():
		return false
	_permit = permit
	_request_id += 1
	_request_frame = Engine.get_process_frames()
	_preparation_started = false
	_source_scene = scene
	_preferred_destination = preferred_destination
	_feedback = LoadingView.new()
	_feedback.name = "MapDestinationLoading"
	_feedback.z_index = 100
	if scene.has_method(&"set_navigation_camera"):
		_feedback.shade_strength = 0.0
	_feedback.closed.connect(close)
	add_child(_feedback)
	set_process(true)
	navigation_state_changed.emit()
	return true

## 每帧只轮询共享批次；离场或换档立即撤销结果，后台句柄由加载后端回收。
func _process(_delta: float) -> void:
	if not is_open():
		return
	if not _context_matches():
		close()
		return
	if not is_instance_valid(_feedback):
		return
	if not _preparation_started:
		if Engine.get_process_frames() <= _request_frame:
			return
		_start_preparation()
		return
	if _batch == null:
		return
	var status: int = _batch.poll() # 只有完成状态才允许在主线程读取和实例化。
	_feedback.set_resource_activity(_batch.activity())
	_feedback.set_progress(_batch.progress())
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		_feedback.show_error("地图资源暂时无法加载，请关闭后重试。")
		_retire_batch()
		return
	_publish_picker(_request_id)

## 解析一次布局，并用同一份通过校验的路径清单后台准备完整首屏。
func _start_preparation() -> void:
	_preparation_started = true
	var catalog := Catalog.new() # 当前请求独享配置读取器，不保留全局缓存。
	var token: int = Checkpoint.begin(Catalog.ROOT + "layout.json", "地图布局解析")
	_layout = catalog.load_layout()
	Checkpoint.finish(token, "ok" if not _layout.is_empty() else "failed")
	if _layout.is_empty():
		_feedback.show_error(catalog.error_message)
		return
	var paths: PackedStringArray = EntryPlan.prepare_first(PICKER_PATH) # 先分帧解析界面组件，再准备根场景。
	paths.append(PICKER_PATH) # 场景静态依赖与 JSON 动态贴图同属本次请求。
	paths.append_array(catalog.resource_paths)
	_batch = ResourceBatch.new()
	if _batch.start(paths, 12_000) != OK: # 首次地图选择是轻量模态，失败应及时恢复入口。
		_feedback.show_error("地图资源暂时无法加载，请关闭后重试。")
		_retire_batch()

## [param request_id] 仍有效时才创建窗口；批次持有至同步构造结束。
func _publish_picker(request_id: int) -> void:
	if request_id != _request_id or not _context_matches():
		close()
		return
	var packed: PackedScene = _batch.get_resource(PICKER_PATH) as PackedScene # 只读取已完成资源。
	if packed == null:
		_feedback.show_error("地图窗口暂时无法打开，请关闭后重试。")
		_retire_batch()
		return
	var token: int = Checkpoint.begin(PICKER_PATH, "地图窗口实例化")
	var instance: Node = packed.instantiate() # 失败实例必须释放，不能遗留未入树节点。
	Checkpoint.finish(token, "ok" if instance is Control else "failed")
	if not instance is Control:
		if is_instance_valid(instance):
			instance.free()
		_feedback.show_error("地图窗口暂时无法打开，请关闭后重试。")
		_retire_batch()
		return
	_picker = instance as Control
	_picker.set("layout", _layout)
	_picker.set("current_destination_id", _destination_for_scene(_source_scene.scene_file_path))
	_picker.set("preferred_destination_id", _preferred_destination)
	if _source_scene.has_method(&"set_navigation_camera"):
		_picker.set("harbor_source", _source_scene)
	_preferred_destination = ""
	_picker.set_meta("prepared_resources", _batch.resources.duplicate())
	_picker.name = "MapDestinationPicker"
	_picker.close_requested.connect(close)
	_picker.destination_selected.connect(_navigate)
	_picker.background_coverage_changed.connect(_set_source_coverage.bind(request_id))
	add_child(_picker)
	_batch = null
	_layout = {}
	_feedback.dismiss() # 新选择器已可交互，旧卡片不再接收输入。
	_feedback = null

## 同时验证场景、档案对象与玩家名；任何身份变化都取消当前请求。
func _context_matches() -> bool:
	return _permit != null and _permit.allows()

## [param covered] 只影响仍由 [param request_id] 持有的来源场景。由宿主自行管理背景绘制。
func _set_source_coverage(covered: bool, request_id: int) -> void:
	if request_id == _request_id and is_instance_valid(_source_scene) and _source_scene.is_inside_tree() \
			and _source_scene.has_method(&"set_navigation_background_covered"):
		_source_scene.call(&"set_navigation_background_covered", covered)

## 关闭真实窗口或准备反馈，立即恢复导航输入，线程回收不阻塞当前帧。
func close() -> void:
	var was_open := is_open() # 即便重复关闭，也只向工具栏发布一次状态变化。
	_set_source_coverage(false, _request_id)
	set_process(false)
	_request_id += 1
	_retire_batch()
	if is_instance_valid(_picker):
		_picker.reset_harbor_view()
		_picker.hide()
		_picker.queue_free()
	if is_instance_valid(_feedback):
		_feedback.dismiss()
	_picker = null
	_feedback = null
	_source_scene = null
	if _permit != null:
		_permit.revoke()
	_permit = null
	_layout = {}
	_preferred_destination = ""
	if was_open:
		navigation_state_changed.emit()

## 取消立即撤销本次业务交付，线程句柄按加载后端协议有限回收。
func _retire_batch() -> void:
	if _batch != null:
		AdventureToolbar.retire_resource_batch(_batch)
		_batch = null

## 宿主退出时释放请求资格；常规切场使用同一个关闭路径。
func _exit_tree() -> void:
	close()

## 跳转至 [param destination_id] 对应的场景，当前位置走原界面的退场动效。
func _navigate(destination_id: String) -> void:
	if not is_instance_valid(_picker) or not _picker.is_presented():
		return
	if not _context_matches():
		close()
		return
	var target_scene: String = _destination_scene(destination_id) # 同一场景映射也用于展示当前位置。
	if target_scene.is_empty() or not _picker.can_select(destination_id) or not _permit.allows(target_scene):
		_picker.show_entry_error("当前剧情或目的地权限已变化，请重新选择。")
		return
	if _source_scene.scene_file_path == target_scene:
		_picker.close_current_destination()
		return
	# 档案和冒险进度由 AdventureSession 校验/保存，导航本身不接管用户状态。
	if (destination_id in [ZOMBIE_ISLAND, WONDERLAND] or SINGLE_STAGES.has(destination_id)) and not AdventureSession.prepare_adventure():
		_picker.show_entry_error(AdventureSession.entry_error)
		return
	var transition: Node = _source_scene.get_node_or_null("SceneTransition")
	if transition == null:
		_picker.show_entry_error("当前场景缺少统一场景切换组件。")
		return
	var on_failed := _transition_failed.bind(_request_id) # 失败只能恢复发起切换的同一次选择器。
	transition.transition_failed.connect(on_failed, CONNECT_ONE_SHOT)
	var paths: PackedStringArray = RiftModeAccess.dependencies() if destination_id == RIFT else PackedStringArray() # 只在进入乱流时准备内容。
	var lead: float = _picker.departure_lead_seconds(destination_id) # 资源立即开始读取，仅遮幕稍后接入。
	var guard: Callable = _permit.guard_for(target_scene) # 同一许可贯穿加载和提交。
	var accepted: bool = false # 单关目的地也由会话在切场被接纳后提交战斗态。
	if SINGLE_STAGES.has(destination_id):
		accepted = AdventureSession.enter_stage(SINGLE_STAGES[destination_id],
			StagePhaseDefinition.Kind.NORMAL, transition)
		if accepted and destination_id in [Catalog.STREAM, Catalog.HAZE]:
			StreamRoute.follow(get_tree(), _source_scene.scene_file_path, transition, destination_id)
	elif destination_id == Catalog.LADDER:
		accepted = LadderEntry.open_page(transition, lead, guard)
	else:
		accepted = transition.change_scene(target_scene, Callable(), paths, lead, true, {}, guard)
	if not accepted:
		transition.transition_failed.disconnect(on_failed)
		_picker.show_entry_error(AdventureSession.error_message if SINGLE_STAGES.has(destination_id) \
			and not AdventureSession.error_message.is_empty() else "场景加载请求未被接受，请稍后重试。")
		return
	_picker.play_departure(destination_id)

## 返回 [param destination_id] 的既有正式场景路径，不触发加载或档案操作。
func _destination_scene(destination_id: String) -> String:
	match destination_id:
		ZOMBIE_ISLAND: return AdventureSession.MAP_SCENE
		WONDERLAND: return "res://scenes/adventure/wonderland_map.tscn"
		MIDNIGHT_CITY: return "res://scenes/adventure/midnight_city_battle.tscn"
		CARNIVAL: return "res://scenes/adventure/carnival_battle.tscn"
		CLOCK_TOWER: return "res://scenes/adventure/clock_tower_battle.tscn"
		Catalog.STREAM: return StreamRoute.SCENE
		Catalog.HAZE: return StreamRoute.FRONT
		TOWN: return Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu]
		RIFT: return RiftModeAccess.SCENE
		Catalog.LADDER: return LadderEntry.PAGE_SCENE
		_: return ""

## 用 [param scene_path] 识别当前海图位置；未知宿主不显示虚构港口。
func _destination_for_scene(scene_path: String) -> String:
	for id: String in [TOWN, ZOMBIE_ISLAND, WONDERLAND, MIDNIGHT_CITY, CARNIVAL, CLOCK_TOWER, Catalog.STREAM, Catalog.HAZE, RIFT]: # 只读同一份实际导航映射。
		if _destination_scene(id) == scene_path:
			return id
	return ""

## [param request_id] 已被关闭或后续打开替代时忽略旧切场失败，不影响新反馈或新窗口。
func _transition_failed(request_id: int) -> void:
	if request_id != _request_id or not is_instance_valid(_picker):
		return
	if not _context_matches():
		close() # 新剧情接管时不留下导航错误窗口。
	else:
		_picker.show_entry_error("场景加载或通行条件已变化，可以重试。")
