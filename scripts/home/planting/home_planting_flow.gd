## 家园花盆的场景投影和交互。只有已显示的作物会装配美术。
extends Node
class_name HomePlantingFlow

## 玩家在房间里直接点击气泡失败时，由现有底栏提示原因。
signal watering_failed(message: String)

## 把仓库拒绝原因直接反馈给发起操作的面板。
const ERRORS := {
	&"unavailable": "家园存档暂不可用",
	&"busy": "操作处理中，请稍候",
	&"clock": "时间暂不可确认，请稍后重试",
	&"occupied": "这只花盆已经种有作物",
	&"no_seed": "这份种子已用完",
	&"space": "这里的空间不足以让植物长大",
	&"not_ready": "作物还在生长",
	&"not_dry": "这盆植物暂时不缺水",
	&"already_mature": "作物已经成熟",
	&"already_harvested": "今天的金币已领取",
	&"wrong_crop": "只有金盏花可回收为种子",
	&"save_failed": "种植操作未保存，请重试",
}

## 与装修共同操作同一个玩家档案。
var _repository: HomeRepository
## 当前已装配的房间和家具有唯一场景所有者。
var _world: HomeStarterWorld
## 气泡与正式选取共用同一透视相机。
var _camera: Camera3D
## 选中的单盆面板，房间切换时关闭。
var _panel: HomePlantingPanel
## 最近一次成功读取的家园快照。计时显示和场景取景共用。
var _snapshot: Dictionary = {}
## 真实摆件身份始终指向一只盆，空串表示面板收起。
var _selected := ""
## 已实例化的作物按摆件身份登记，沿用摆件的房间、选取和物理。
var _visuals: Dictionary[String, HomeCropVisual] = {}
## 只为当前房间里已经缺水的实物花盆装配标记。
var _water_cues: Dictionary[String, HomeWaterCue] = {}
## 装修期间保留作物美术，暂时收起可点击的浇水提示。
var _editing := false
## 场景内至多保留一次边界唤醒，关闭家园后随连接失效。
var _boundary: SceneTreeTimer

## [param repository] 管理当前主档，[param world] 提供家具，[param panel] 负责种植操作，[param camera] 用于气泡投影。
func configure(repository: HomeRepository, world: HomeStarterWorld, panel: HomePlantingPanel, camera: Camera3D) -> void:
	_repository = repository
	_world = world
	_panel = panel
	_camera = camera
	_panel.closed.connect(dismiss)
	_panel.sow_requested.connect(_sow)
	_panel.harvest_requested.connect(_harvest)
	_panel.recycle_requested.connect(_recycle)
	_panel.water_requested.connect(_water_selected)
	if _repository != null:
		_repository.watch(_read_checkpoint)
		_read_checkpoint()

## 点击实际摆放的 [param object] 后呈现它的播种或采收面板。
func inspect(object: HomeInteractable) -> void:
	if not _is_pot(object) or _repository == null or not _repository.is_current() or _snapshot.is_empty():
		dismiss()
	else:
		_selected = String(object.object_id)
	refresh_clock()

## 收起面板并解除选择，房间里的作物继续按时间推导。
func dismiss() -> void:
	if _selected.is_empty():
		return
	_selected = ""
	_panel.dismiss()

## 当前是否选择了一只真实花盆。
func is_open() -> bool:
	return not _selected.is_empty()

## [param screen] 落在面板的可操作区域时，不向下传递环绕或抓取手势。
func covers(screen: Vector2) -> bool:
	return _panel.covers(screen)

## [param editing] 为当前装修状态。结束编辑时重新核对时钟和可见花盆。
func set_editing(editing: bool) -> void:
	_editing = editing
	if _editing:
		hide_water_cues()
	else:
		refresh_clock()

## 切场与装修交接前关闭气泡，防止画面淡出期间浮在旧位置。
func hide_water_cues() -> void:
	for cue: HomeWaterCue in _water_cues.values(): # 安全交接不保留上一画面的提示。
		if is_instance_valid(cue):
			cue.hide()
			cue.queue_free()
	_water_cues.clear()

## 返回 [param screen] 下最前方的缺水标记身份，松手后仍需检查真实遮挡。
func water_target_at(screen: Vector2) -> String:
	if _editing or _world.travelling or PVZCheat.is_open():
		return ""
	var target := "" # 没有可命中的可见气泡。
	var nearest := INF # 透明气泡叠合时优先选前面的盆。
	var eye := _camera.get_camera_transform() # 用与渲染一致的相机深度比较重叠提示。
	for id: String in _water_cues: # 只查询已经缺水且已装配的气泡。
		var cue := _water_cues[id] # 跟随真实花盆变换，与家具拖动共用空间。
		if not is_instance_valid(cue) or not cue.contains(screen):
			continue
		var depth := (eye.origin - cue.global_position).dot(eye.basis.z) # 与着色器平面使用同一深度。
		if depth < nearest:
			target = id
			nearest = depth
	return target

## 核对 [param pot_id] 的老气泡是否仍覆盖本次松手点 [param screen]。
## 由家园输入在物理帧调用。只有被气泡消费时返回 true。
func try_water_tap(pot_id: String, screen: Vector2) -> bool:
	if pot_id != water_target_at(screen):
		return false
	var pot := _world.furnishings.placed_piece(pot_id) # 始终校验同一个已摆实物。
	if not _is_pot(pot):
		return false
	var cue := _water_cues[pot_id] # 水滴使用与相机平行的平面。
	var eye := _camera.project_ray_origin(screen) # 使用含面板偏移的真实射线。
	var ray := _camera.project_ray_normal(screen) # 与实际手指位置对应的透视方向。
	var forward := -_camera.get_camera_transform().basis.z # 气泡平面的法线方向。
	var depth := (cue.global_position - eye).dot(forward) # 从相机到气泡的正向距离。
	var limit := depth / maxf(ray.dot(forward), .001) # 将鼠标射线截到气泡绘制的深度。
	var marker := eye + ray * limit # 无碰撞体的作物仍能在这个范围内遮挡水滴。
	var layer := HomeInteractable.ATTIC_LAYER if pot.room_id == &"attic" else HomeInteractable.GROUND_LAYER # 与花盆选取层一致。
	var query := PhysicsRayQueryParameters3D.create(eye, marker, layer) # 只允许触达当前楼层的可见水滴。
	var hit := _camera.get_world_3d().direct_space_state.intersect_ray(query) # 与既有墙体切换共用实际碰撞层。
	var blocker: Object = hit.get("collider") # 气泡本身不建新的射线代理。
	if is_instance_valid(blocker) and (not blocker.has_meta(&"home_object") or blocker.get_meta(&"home_object") != pot):
		return false
	for id: String in _visuals: # 真实植株可越过花盆本身的选取碰撞体。
		var visual := _visuals[id] # 每盆只检查当前可见的植株网格。
		if id != pot_id and is_instance_valid(visual) and visual.obscures_water_cue(eye, marker):
			return false
	_water(pot_id)
	return true

## [param object] 带作物时把近景稍微抬高，留出花头和托盘的空间。
func focus_position(object: HomeInteractable) -> Vector3:
	var plots: Dictionary = _snapshot.get("plots", {}) # 保留空盆原来的近景尺度。
	if _is_pot(object) and plots.has(String(object.object_id)):
		return object.to_global(Vector3(0.0, .45, 0.0))
	return object.focus_position()

## 返回 [param object] 的盆身和冠幅世界包围盒；普通家具继续使用原有观察锚点。
func inspection_bounds(object: HomeInteractable) -> AABB:
	if not _is_pot(object):
		return AABB()
	var plots: Dictionary = _snapshot.get("plots", {}) # 同一盆的土与花冠共用一组遮挡采样位。
	var height := .98 if plots.has(String(object.object_id)) else .40 # 米制范围覆盖托盘至成熟花头。
	return object.global_transform * AABB(Vector3(-.31, 0.0, -.31), Vector3(.62, height, .62))

## 从统一时钟读取一次生长进度。[param at_handoff] 允许在过渡材质刚释放时更新目标房间。
func refresh_clock(at_handoff := false) -> void:
	if _world.travelling and not at_handoff:
		return
	var plots: Dictionary = _snapshot.get("plots", {}) # 非家园存档不产生种植条目。
	var needs_clock := not plots.is_empty() or not _selected.is_empty() # 空盆播种也需要一个有效的时间读数。
	var now := GameTimeService.now_unix_seconds() if needs_clock else -1
	var next := _sync_visuals(plots, now) # 已显示盆的最早可见阶段。
	if not _selected.is_empty():
		var pot := _world.furnishings.placed_piece(_selected) # 快照只读，继续用真实摆件决定可操作性。
		if _snapshot.is_empty() or not _is_pot(pot) or not _world.room_in_view(pot.room_id):
			dismiss()
		else:
			var plot: Dictionary = plots.get(_selected, {}) # 空盆可浏览全部持有种子。
			_panel.present(_selected, plot, HomePlantingRules.seed_rows(_snapshot.get("seeds", {})), now,
				_is_watering(_selected), _repository.can_water(plot, now))
			if now > 0 and plot.get("plant") == HomePlantingRules.MARIGOLD \
					and HomePlantingRules.stage(plot, now) == HomePlantingRules.Stage.MATURE \
					and not HomePlantingRules.can_harvest(plot, now):
				var midnight := HomePlantingRules.next_daily_harvest_at(plot) # 恢复旧档时也尊重已领取日期。
				next = midnight if next < 0 else mini(next, midnight)
	_arm_boundary(next, now)

## 把已提交的种子余额和花盆记录投影回接收事件的场景。
func _read_checkpoint() -> void:
	_snapshot = _repository.view()
	refresh_clock()

## [param plots] 为当前种植记录，[param now] 是共享读数。返回显示范围内最早的阶段边界。
func _sync_visuals(plots: Dictionary, now: int) -> int:
	for id: String in _visuals.keys(): # 收获、回收或换档可能移除原来的作物。
		var old := _visuals[id] # 被删除花盆的子节点也会自动释放。
		if not is_instance_valid(old) or not plots.has(id):
			if is_instance_valid(old):
				old.hide()
				old.queue_free()
			_visuals.erase(id)
	var next := -1 # 隐藏的房间在再次显示时才刷新。
	var thirsty: Array[String] = [] # 本轮可显示的气泡，按实际花盆身份同步。
	for id: String in plots:
		var piece := _world.furnishings.placed_piece(id) # 实例化始终依附正式花盆位置。
		if not _is_pot(piece) or not _world.room_in_view(piece.room_id):
			continue
		var visual := _visuals.get(id) as HomeCropVisual # 稳定的根节点随花盆搬动。
		var plot: Dictionary = plots[id] # 这里只读业务记录，不写存档。
		if visual == null:
			visual = HomeCropVisual.attach_to(piece)
			if visual == null:
				continue
			visual.watering_finished.connect(_on_watering_finished.bind(id), CONNECT_DEFERRED)
			_visuals[id] = visual
		elif now <= 0:
			continue
		var stage := HomePlantingRules.stage(plot, now) # 同时用于叶冠上方的气泡位置。
		visual.present(plot.plant, plot.quality, stage)
		if now > 0:
			var boundary := HomePlantingRules.next_stage_at(plot, now) # 休眠期间跳过的阶段由当前时间直接计算。
			if boundary > now:
				next = boundary if next < 0 else mini(next, boundary)
			var drought := HomePlantingRules.drought_at(plot) # 缺水也是统一时钟的一次性唤醒边界。
			if drought > now:
				next = drought if next < 0 else mini(next, drought)
			if not _editing and not _world.travelling and _repository.can_water(plot, now):
				thirsty.append(id)
				_show_water_cue(id, visual.get_parent() as Node3D, stage)
	for id: String in _water_cues.keys(): # 浇水、采收、恢复时钟和离开视野时撤掉不再适用的气泡。
		if id in thirsty:
			continue
		var cue := _water_cues[id] # 保存已经开始的短退场，不再接收点击。
		_water_cues.erase(id)
		if is_instance_valid(cue):
			cue.retire()
	return next

## 将 [param id] 的提示挂在真实 [param anchor] 上，气泡高度随 [param stage] 让出作物轮廓。
func _show_water_cue(id: String, anchor: Node3D, stage: int) -> void:
	var cue := _water_cues.get(id) as HomeWaterCue # 稳定水滴在同一状态下可重用。
	if not is_instance_valid(cue):
		cue = HomeWaterCue.new()
		cue.name = &"WaterCue"
		anchor.add_child(cue)
		cue.configure(_camera)
		_water_cues[id] = cue
	var height := .52 + .083 * stage # 盆内锚点到提示的距离保留水壶和叶冠的空间。
	cue.position = Vector3(0.0, height, 0.0)

## 为 [param next] 的最近状态变化登记一次场景唤醒。[param now] 是同一轮读取的逻辑秒。
func _arm_boundary(next: int, now: int) -> void:
	if next <= now or now <= 0:
		if is_instance_valid(_boundary):
			_boundary.timeout.disconnect(_on_boundary)
			_boundary.time_left = 0.0
			_boundary = null
		return
	var seconds := float(next - now) # 时间源按秒截断，边界重新确认实际读数。
	if is_instance_valid(_boundary):
		_boundary.time_left = seconds
	else:
		_boundary = get_tree().create_timer(seconds, true, false, true)
		_boundary.timeout.connect(_on_boundary, CONNECT_ONE_SHOT)

## 阶段或日界到了，只更新当前可见盆。过渡结束后房间会主动补读。
func _on_boundary() -> void:
	_boundary = null
	refresh_clock()

## [param object] 必须是场景所有者登记的实际可移动花盆。
func _is_pot(object: HomeInteractable) -> bool:
	return _world.furnishings.contains(object) and object.definition.asset_id == HomePlantingRules.POT_ASSET

## 以 [param plant]、[param quality] 的已选种子提交一次播种。
func _sow(plant: int, quality: int) -> void:
	if _selected.is_empty():
		return
	var error := _repository.plant_seed(_selected, plant, quality) # 种子扣减与新作物只提交一次。
	_read_checkpoint()
	if error.is_empty():
		SoundManager.play_other_SFX(&"home_seed_sow")
	_feedback(error, "已播种")

## 只有成功保存后，才播放金币或植物卡的回执。
func _harvest() -> void:
	if _selected.is_empty() or _is_watering(_selected):
		return
	var id := _selected # 先保存身份，面板刷新时仍可取得原来植株。
	var result := _repository.harvest_crop(id) # 成卡独立 UID 或今日金币与作物事务同步。
	if result.get("ok", false):
		var visual := _visuals.get(id) as HomeCropVisual # 当前实际种在盆里的种苗。
		if is_instance_valid(visual):
			var perennial := int(result.plant) == HomePlantingRules.MARIGOLD # 金盏花采后留盆。
			if not perennial:
				_visuals.erase(id)
				visual.name = &"HarvestedCrop"
			visual.play_harvest(perennial)
	_read_checkpoint()
	if result.get("ok", false):
		_panel.play_harvest(result)
	else:
		_feedback(StringName(result.get("error", &"save_failed")), "")

## 种植面板通过与气泡相同的事务给当前花盆浇水。
func _water_selected() -> void:
	if not _selected.is_empty():
		_water(_selected)

## [param pot] 须为实际陶盆。玩家指派沿用面板资格；[param autonomous] 为真时只主动照料自然缺水的作物。
func resident_can_water(pot: HomeInteractable, autonomous := false) -> bool:
	if _editing or _world == null or _world.travelling or not _is_pot(pot) or PVZCheat.is_open():
		return false
	var id := String(pot.object_id) # 读该摆件自己的作物，其他花盆和选中面板均无关。
	var plot: Dictionary = _snapshot.get("plots", {}).get(id, {}) # 未种作物的陶盆只产生物理落水表现。
	if plot.is_empty():
		return true
	var now := GameTimeService.now_unix_seconds() # 新手首次浇水留给玩家，可亲手浇或明确指派园丁。
	return _repository != null and not _is_watering(id) and _repository.can_water(plot, now) \
			and (not autonomous or HomePlantingRules.can_water(plot, now))

## [param pot] 已经有种植记录时返回真，尚未装配作物网格的远端房间也能在接近前定位土面。
func resident_has_crop(pot: HomeInteractable) -> bool:
	return _world != null and _is_pot(pot) and _snapshot.get("plots", {}).has(String(pot.object_id))

## 把园丁实际到达 [param landing] 的水提交到 [param pot]。仅有缺水作物才调用仓库，空盆直接显示涟漪。
func resident_water(pot: HomeInteractable, landing: Vector3) -> void:
	if not resident_can_water(pot):
		return
	var id := String(pot.object_id) # 同一帧中重新确认盆与作物的关系。
	if _snapshot.get("plots", {}).has(id):
		_water(id, landing)
	else:
		var ripple := HomeCropVisual.CropAction.new() # 空陶盆内的落水属于这个摆件，没有奖励或冷却。
		pot.add_child(ripple)
		ripple.receive_water(ripple.to_local(landing))

## 实际提交 [param pot_id] 的浇水。有限的 [param resident_landing] 由园丁手中的水壶供应，只反馈真实入水点。
func _water(pot_id: String, resident_landing := Vector3.INF) -> void:
	if _editing or _world.travelling or _repository == null or PVZCheat.is_open():
		return
	var result := _repository.water_crop(pot_id) # 冷却、成熟时间和确认时钟在仓库内共同提交。
	if result.get("ok", false):
		var visual := _visuals.get(pot_id) as HomeCropVisual # 保持原位播放水壶、水流及植株反馈。
		if is_instance_valid(visual):
			visual.play_watering(resident_landing)
	_read_checkpoint()
	if result.get("ok", false):
		if _selected == pot_id:
			_panel.feedback("已浇水 · 作物成熟" if result.matured else "已浇水 · 提前 1 小时")
	elif not resident_landing.is_finite():
		var error := StringName(result.get("error", &"save_failed")) # 时间或保存故障不播放已完成反馈。
		if is_open():
			_feedback(error, "")
		else:
			watering_failed.emit(ERRORS.get(error, "浇水暂不可用"))

## [param pot_id] 的有限动作释放后再解开当前面板的按键。
func _on_watering_finished(pot_id: String) -> void:
	if _selected == pot_id and is_instance_valid(_panel) and _panel.is_inside_tree():
		refresh_clock()

## 交互锁只覆盖刚浇水的这一盆。
func _is_watering(pot_id: String) -> bool:
	var visual := _visuals.get(pot_id) as HomeCropVisual # 直接读取有限动作，避免另开一只时钟。
	return is_instance_valid(visual) and visual.is_watering()

## 回收当前金盏花，仓库返还原品质种子并清空花盆。
func _recycle() -> void:
	if _selected.is_empty():
		return
	var error := _repository.recover_marigold(_selected) # 未提交时这株植物仍在原盆。
	_read_checkpoint()
	if error.is_empty():
		SoundManager.play_other_SFX(&"home_seed_recover")
	_feedback(error, "已回收原品质种子")

## 将 [param error] 转成玩家能处理的提示，空错误时显示 [param success]。
func _feedback(error: StringName, success: String) -> void:
	_panel.feedback(success if error.is_empty() else ERRORS.get(error, "该操作暂不可用"), not error.is_empty())

## 离开家园时释放尚未触发的边界唤醒。
func _exit_tree() -> void:
	_arm_boundary(-1, -1)
	HomeCropVisual.release_shared_art()
