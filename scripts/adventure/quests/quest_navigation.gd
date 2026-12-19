## 工具栏持有的一次定位请求。先等功能窗口发布或目标场景揭幕，再定位真实控件。
extends Node

## 奇境地图与首次进入地图的正常场景资源一致。
const WONDERLAND := "res://scenes/adventure/wonderland_map.tscn"
const Permit = preload("res://scripts/adventure/tutorial/journey_route_permit.gd")
## 资源与界面分阶段加载；到期后撤销定位资格。
const TIMEOUT := 45_000
## 当前请求来源、档案身份、目的地和截止时刻。
var _request: Dictionary = {}
var _permit: Permit
## 仅用于屏蔽已撤销请求的失败通知。
var _serial := 0

## 没有异步交接时不轮询。
func _ready() -> void:
	set_process(false)

## 只接受 [param path] 对应的城镇和两张冒险地图。
static func is_map_host(path: String) -> bool:
	return path in [AdventureSession.MAP_SCENE, WONDERLAND, RiftModeAccess.TOWN]

## 只登记 [param destination]。原战场负责退出、结算和 [param return_path] 的加载。
func after_battle(destination: Dictionary, return_path: String) -> bool:
	if not is_map_host(return_path) or destination.is_empty() or not _capture(destination):
		return false
	_request["path"] = return_path
	_request["kind"] = "resume"
	return true

## [param destination] 只定位，不提交交易、选卡、扣次或开战。
func navigate(destination: Dictionary) -> bool:
	var scene: Node = get_tree().current_scene # 当前宿主和切场器受入场身份约束。
	if not is_instance_valid(scene) or not is_map_host(scene.scene_file_path) or not _capture(destination):
		return false
	var feature: String = destination.get("feature", "")
	if feature in ["quests", "player", "research", "library", "inventory"]:
		if not AdventureToolbar.feature_status(feature).allowed:
			cancel()
			return false
		var ticket: int = AdventureToolbar.modal_ticket(feature) # 同功能已发布或仍加载均不得再次 toggle。
		if ticket < 0 and not AdventureToolbar.request_feature(feature):
			cancel()
			return false
		_request["kind"] = "modal"
		_request["ticket"] = AdventureToolbar.modal_ticket(feature)
		return true
	var path := "" # 只允许有限登记目的地，不能由任务打开任意资源路径。
	match feature:
		"stage":
			for number: int in AdventureStageRegistry.STAGES:
				var id := AdventureStageRegistry.stage_id(number)
				if id != &"" and str(id) == destination.get("stage_id", "") and AdventureStageCatalog.is_unlocked(number, _request.state):
					path = WONDERLAND if AdventureStageRegistry.region_for(id) == "wonderland" else AdventureSession.MAP_SCENE
					break
		"ladder":
			if LadderEntry.is_available():
				path = LadderEntry.PAGE_SCENE
		"rift":
			if RiftModeAccess.available():
				path = RiftModeAccess.SCENE
	if path.is_empty() or not _permit.allows(path) or not AdventureToolbar.feature_status("map").allowed:
		cancel()
		return false
	_request["path"] = path
	_request["kind"] = "scene"
	var quests: Control = AdventureToolbar.modal_for("quests") # 接纳后再关原窗口，失败保留反馈。
	if scene.scene_file_path != path:
		var transition := scene.get_node_or_null("SceneTransition") # 使用来源场景自己的既有切场器。
		if transition == null or transition.busy or (feature == "stage" and not AdventureSession.prepare_adventure()):
			cancel()
			return false
		var guard: Callable = _permit.guard_for(path)
		var accepted: bool = LadderEntry.open_page(transition, 0.0, guard) if feature == "ladder" \
			else transition.change_scene(path, Callable(), RiftModeAccess.dependencies() if feature == "rift" else PackedStringArray(), 0.0, true, {}, guard)
		if not accepted:
			cancel()
			return false
		transition.transition_failed.connect(_failed.bind(_serial), CONNECT_ONE_SHOT)
	if is_instance_valid(quests):
		quests.request_close()
	return true

## 冻结 [param destination] 与档案身份；同名档案重载也使旧请求失效。
func _capture(destination: Dictionary) -> bool:
	cancel()
	if destination.is_empty() or not Global.save_service.is_current_profile_loaded() or Global.global_game_state == null:
		return false
	var scene := get_tree().current_scene # 场景中间的空帧不建立意图。
	if not is_instance_valid(scene):
		return false
	var permit := Permit.new(scene)
	if not permit.allows():
		return false
	_permit = permit
	_request = {"destination": destination.duplicate(true), "source": scene.get_instance_id(),
		"state": permit.state, "deadline": Time.get_ticks_msec() + TIMEOUT}
	set_process(true)
	return true

## 只在等待加载的短时间内核对身份和就绪，不遍历任务。
func _process(_delta: float) -> void:
	if _request.is_empty():
		return
	if _permit == null or not _permit.profile_matches():
		cancel()
		return
	var scene := get_tree().current_scene # 切换过程中 current_scene 有一帧允许为空。
	if is_instance_valid(scene) and Permit.story_blocks(scene):
		if _request.kind == "modal":
			cancel()
		else:
			_request.deadline = Time.get_ticks_msec() + TIMEOUT # 目标剧情完成后才恢复定位。
		return
	if Time.get_ticks_msec() > int(_request.deadline):
		_failed(_serial)
		return
	if not is_instance_valid(scene):
		return
	var dest: Dictionary = _request.destination
	if _request.kind == "modal":
		if scene.get_instance_id() != _request.source or AdventureToolbar.modal_ticket(dest.feature) != _request.ticket:
			cancel()
			return
		var modal := AdventureToolbar.modal_for(dest.feature) # 只在真实窗口发布后定位一次。
		if modal == null:
			return
		var ok: bool = dest.feature == "inventory" or (modal.has_method("focus_target") and modal.call("focus_target", dest) == true)
		cancel()
		if not ok:
			_notice(Global.localization.revision_text("ui.adventure.quests.quest_navigation._process", "目标已变化，可在当前窗口重新选择。"))
		return
	if scene.scene_file_path != _request.path:
		if scene.get_instance_id() != _request.source:
			cancel()
		return
	var transition := scene.get_node_or_null("SceneTransition") # 地图自身异步准备期间不抢焦点。
	if (transition != null and transition.busy) or get_tree().paused:
		return
	if _request.kind == "resume":
		if not AdventureToolbar.feature_status("map").allowed:
			return
		if not navigate(dest):
			_notice(Global.localization.revision_text("ui.adventure.quests.quest_navigation._process", "当前无法前往，请在任务簿重新选择。"))
		return
	if dest.feature == "stage":
		if not AdventureToolbar.feature_status("map").allowed:
			return
		if not scene.has_method("focus_stage") or not scene.call("focus_stage", str(dest.stage_id)):
			_failed(_serial)
			return
	elif dest.feature == "ladder":
		if not scene.is_navigation_ready():
			return
		if dest.has("floor") and not scene.focus_floor(int(dest.floor)):
			_failed(_serial)
			return
	cancel()

## 玩家取消、更换请求或切档时立即失效旧身份。
func cancel() -> void:
	_serial += 1
	if _permit != null:
		_permit.revoke()
	_permit = null
	_request = {}
	set_process(false)

## [param serial] 对应当前请求才显示错误并恢复普通交互。
func _failed(serial: int) -> void:
	if serial == _serial:
		var silent := _permit == null or not _permit.profile_matches() or Permit.story_blocks(get_tree().current_scene)
		cancel()
		if not silent:
			_notice(Global.localization.revision_text("ui.adventure.quests.quest_navigation._failed", "暂时无法定位目标，请稍后重试。"))

## 在当前宿主保留可关闭的简短 [param message]。
func _notice(message: String) -> void:
	var host := get_tree().current_scene # 场景正在交接时不向已离树的节点投递弹窗。
	if not is_instance_valid(host):
		return
	var notice := AcceptDialog.new()
	notice.dialog_text = message
	notice.confirmed.connect(notice.queue_free)
	notice.canceled.connect(notice.queue_free)
	host.add_child(notice)
	Global.mobile.style_dialog(notice)
	notice.popup_centered()
