## 把正式扩建状态投影到房间图标、施工卡和实际建筑坐标。
extends Node
class_name HomeExpansionFlow

## 工地的预览范围变化后，只有一楼总览需要重新取景。
signal site_changed

## 支付失败的界面反馈保持在当前扩建卡内。
const ISSUES := {
	&"coins": "金币不足，需要 200,000 金币。",
	&"busy": "已有区域正在施工。",
	&"placement": "请先移开扩建门口或阁楼楼梯位置的家具。",
	&"clock": "施工时钟暂不可用，请重试。",
	&"save": "开工记录未能保存，请重试。",
	&"unavailable": "请使用已载入的玩家存档。",
	&"open": "该区域已开放。",
}
## 场景及当前档案的扩建接口。
var _repository: HomeRepository
var _world: HomeStarterWorld
var _selector: HomeRoomSelector
var _panel: HomeExpansionPanel
var _site: HomeConstructionSite
## 仅在存在施工时每秒读取一次统一时钟。
var _clock_tick: Timer
var _snapshot: Dictionary = {}
var _job := &""
var _remaining := 0
## 最近一次到期的区域可在总览中接续自然运镜。
var _completed := &""
## 当前卡片及取景使用的稳定区域身份。
var _preview := &""
var _view := &""

## 连接 [param repository] 和正式 [param world]，由 [param selector]、[param panel] 和 [param site] 显示状态。
func configure(repository: HomeRepository, world: HomeStarterWorld, selector: HomeRoomSelector,
		panel: HomeExpansionPanel, site: HomeConstructionSite) -> void:
	_repository = repository
	_world = world
	_selector = selector
	_panel = panel
	_site = site
	_clock_tick = Timer.new()
	_clock_tick.wait_time = 1.0
	_clock_tick.timeout.connect(refresh_clock)
	add_child(_clock_tick)
	_panel.build_requested.connect(_start)
	_panel.dismissed.connect(_on_dismissed)
	if _repository != null:
		_repository.watch(_refresh)
		Global.global_game_state.coin_value_changed.connect(_coins_changed)
	_refresh()
	if not _job.is_empty():
		refresh_clock.call_deferred()

## [param id] 是房间图标。对于尚未安装的扩建区显示对应资料，返回是否拦截正常房间导航。
func inspect_locked(id: StringName) -> bool:
	if id not in HomeExpansion.AREAS or _world.room(id) != null:
		return false
	_preview = id
	_selector.select_room(id)
	_panel.show_room(id)
	_refresh_presentation()
	if HomeExpansion.is_open(_snapshot, id):
		_world.retry_room(id)
		_panel.show_feedback("正在开放区域…")
	_sync_site()
	return true

## 收起当前扩建卡。工地本身仍可从总览及施工入口查看。
func dismiss() -> void:
	if _preview.is_empty():
		return
	_preview = &""
	_panel.dismiss()
	_sync_site()
	site_changed.emit()

## 是否正在展示扩建资料。
func is_open() -> bool:
	return _panel.is_open()

## 返回当前总览需要容纳的预留占地，无施工或预览时为空身份。
func context_site() -> StringName:
	return _preview if not _preview.is_empty() else (_job if not _job.is_empty() else _completed)

## 呈现在 [param id] 房间取景中可见的工地。
func set_view(id: StringName) -> void:
	_view = id
	_sync_site()

## [param overview] 指明当前是否处于总览。只有当前预览或在总览到期的施工主动邀请进入。
func preferred_room(overview: bool) -> StringName:
	if _world.is_prepared(_preview):
		return _preview
	return _completed if overview and _world.is_prepared(_completed) else &""

## [param rooms] 是本批已装配区域。通知和工地收尾发生在同一次空间交接。
func after_mount(rooms: Array[StringName]) -> void:
	_refresh_presentation()
	if rooms.is_empty():
		return
	if _preview in rooms:
		dismiss()
	var highlight := _completed if _completed in rooms else rooms[0] # 单个工地从实际地点发出完工反馈。
	if highlight == _view or (_view.is_empty() and highlight != &"attic"):
		_site.celebrate(highlight)
	_panel.show_notice(highlight, rooms.size())
	if _completed in rooms:
		_completed = &""

## 同步图标的装配状态，加载失败也保留点击重试入口。
func refresh_modules() -> void:
	_refresh_presentation()
	if not _preview.is_empty() and _world.load_failed(_preview):
		_panel.show_feedback("区域读取失败，点击房间图标重试。")

## 重新读取倒计时。只有到期才尝试写入完工记录。
func refresh_clock() -> void:
	if _job.is_empty() or _repository == null or not _repository.is_current():
		return
	var now := GameTimeService.hot_unix_seconds() # 显示与完工判定共用统一逻辑时钟。
	_read_remaining(now)
	if _remaining == 0:
		var finished := _repository.finish_expansion(now) # 仓库再次确认已提交时钟，成功才开始装配。
		if not finished.is_empty():
			_completed = finished
			_refresh()
			return
	_refresh_presentation()

## [param area] 是确认扣款的扩建区。
func _start(area: StringName) -> void:
	var issue := _repository.begin_expansion(area) if _repository != null else &"unavailable" # 界面从不自行扣金币。
	if issue.is_empty():
		_refresh()
	else:
		_panel.show_feedback(Global.localization.revision_text("ui.home.expansion.placement", ISSUES[issue])
				if issue == &"placement" else ISSUES.get(issue, "当前无法开工。"))

## 收拢正式进度，资产解码在后台完成。
func _refresh() -> void:
	var before := context_site() # 只在构图改变时通知镜头。
	var past_job := _job # 完工后在装配交接前保留原工地。
	_snapshot = _repository.view() if _repository != null else {}
	_job = StringName(_snapshot.get("construction", {}).get("room", ""))
	if not past_job.is_empty() and past_job != _job and HomeExpansion.is_open(_snapshot, past_job) and _world.room(past_job) == null:
		_completed = past_job
	_world.sync_unlocked(_snapshot.get("unlocked", []))
	if _job.is_empty():
		_clock_tick.stop()
		_remaining = 0
	else:
		_read_remaining(GameTimeService.hot_unix_seconds())
		if _clock_tick.is_stopped():
			_clock_tick.start()
	_refresh_presentation()
	_sync_site()
	if before != context_site():
		site_changed.emit()

## 以逻辑秒 [param now] 更新尚需时间。-1 对应暂时读不到时钟。
func _read_remaining(now: int) -> void:
	_remaining = clampi(HomeExpansion.deadline(_snapshot.construction) - now, 0, HomeExpansion.DURATION) if now > 0 else -1

## 发布金币、工期和四种房间状态，时间步进不会重建界面。
func _refresh_presentation() -> void:
	var coins := _repository.coin_balance() if _repository != null else -1 # 无档案时不允许确认。
	_panel.update_state(coins, _job, _remaining, _snapshot.get("unlocked", []))
	for area: StringName in HomeExpansion.AREAS: # 所有图标始终保留用于查看扩建位置。
		var state := &"locked" # 锁定是可点击的预览状态。
		if _world.room(area) != null:
			state = &"ready"
		elif HomeExpansion.is_open(_snapshot, area):
			state = &"opening"
		elif area == _job:
			state = &"building"
		_selector.set_area_state(area, state, _progress() if area == _job else 0.0)
	if not _job.is_empty() and _view.is_empty() and context_site() == _job:
		_site.set_progress(_progress())

## UI 和工地使用同一 0–1 进度。
func _progress() -> float:
	return 1.0 - float(_remaining) / HomeExpansion.DURATION if _remaining >= 0 else 0.0

## 工地只在总览公开，绑定房屋的原始世界坐标。
func _sync_site() -> void:
	var id := context_site() # 卡片可临时切到另一处仍未完工的区域。
	if not _view.is_empty() or id.is_empty() or _world.room(id) != null:
		_site.hide_site()
	else:
		var finished := id == _completed # 100% 的工地维持到房间正式出现。
		_site.present(id, id == _job or finished, 1.0 if finished else (_progress() if id == _job else 0.0))

## [param _balance] 已提交的总金币变动，重新检查当前购买资格。
func _coins_changed(_balance: int) -> void:
	_refresh_presentation()

## 关闭卡片时恢复总览的实际工地和选中位置。
func _on_dismissed() -> void:
	if not _preview.is_empty():
		_preview = &""
		_selector.select_room(_view)
		_sync_site()
		site_changed.emit()
