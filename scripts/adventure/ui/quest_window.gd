## 任务簿绑定当前档案，奖励、选择、追踪均通过服务提交。
extends Control

## 普通模态与原生领奖表现信号。
signal closed
signal reward_presented(id: String)
## 首屏素材按原动态资源入口准备。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
const Frame = preload("res://scripts/adventure/ui/quest_window_frame.gd")
const Detail = preload("res://scripts/adventure/ui/quest_detail_view.gd")
const Choice = preload("res://scripts/adventure/ui/quest_choice_dialog.gd")
const Receipt = preload("res://scripts/adventure/ui/quest_reward_receipt.gd")
const Journey = preload("res://scripts/adventure/quests/quest_journey.gd")
const RewardBurst = preload("res://scripts/adventure/ui/reward_burst.gd")
## 任务簿沿用原先的中文字库。
const FONT = preload("res://assets/fonts/方正少儿_GBK.ttf")
## 档案身份、当前行、周期与可见分类。
var _opened_state: AdventureState
var _tasks: Array[Dictionary] = []
var _selected := "first_expedition"
var _period := ""
var _expanded := {"主线任务": true, "支线任务": true, "日常任务": true, "活动任务": true, "已完成": false}
## 按任务保留本次窗口中确认的书目，切换目录项时可恢复预览。
var _selected_books: Dictionary[String, String] = {}
## 当前独占书架；快速重复点击不会堆叠弹窗。
var _choice_dialog: Choice
## 任务簿真实控件及领取过程中的表现锁。
var _canvas: Control
var _directory: VBoxContainer
var _details: Control
var _detail: Detail
var _claim_button: Button
var _reward_burst: GPUParticles2D
var reward_playing := false
var _closing := false

## 准备首屏任务详情，不创建其他任务的奖励卡面。
static func get_initial_resource_paths() -> PackedStringArray:
	var paths: PackedStringArray = ResourcePaths.frame() # 列表按钮与当前详情公共素材。
	paths.append_array(ResourcePaths.skin(PackedStringArray(["controls/filter_field.png", "slots/item_slot_normal.png",
		"res://assets/adventure/ui/bottom_bar/icons/icon_quests.png"]), PackedStringArray(["buttons/action_neutral", "buttons/action_confirm"])))
	if Global.global_game_state != null:
		for task: Dictionary in AdventureQuestService.rows(Global.global_game_state.adventure_state):
			if str(task.id) != "first_expedition":
				continue
			var rows: Array[Dictionary] = [] # 只取当前选中任务的奖励。
			for reward: Dictionary in task.get("items", []):
				rows.append(ResourcePaths.ItemArt.entry(str(reward.id)).merged({"id": str(reward.id),
					"plant_type": int(Recipes.definition(str(reward.id)).get("plant_type", 0))}))
			ResourcePaths.inventory_rows(paths, rows)
	return paths

## 从正式资源与服务行建立窗口，绑定到打开时的特定档案。
func _ready() -> void:
	_opened_state = Global.global_game_state.adventure_state
	Global.refresh_quests()
	Global.quests_changed.connect(_refresh_tasks)
	Global.user_manager.signal_users_update.connect(_profile_changed)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not Global.mobile.enabled:
		theme = Theme.new()
		theme.default_font = FONT
	var frame := Frame.build(self)
	_canvas = frame.canvas
	_directory = frame.directory
	_details = frame.details
	_detail = Detail.new()
	_details.add_child(_detail)
	_detail.action_requested.connect(_action)
	_claim_button = _detail.claim_button
	_reward_burst = RewardBurst.create(_canvas, _details.position + Vector2(825, 586))
	_refresh_tasks()
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	modulate.a = 0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)

## 手机在安全区内居中，桌面保留工具栏。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_canvas, Frame.DESIGN, 10)
		return
	var factor := maxf(0.1, minf((size.x - 36) / Frame.DESIGN.x, (size.y - 94) / Frame.DESIGN.y))
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = (size - Vector2(0, 70) - Frame.DESIGN * factor) * 0.5

## 切档或同名档案重载后销毁旧窗口。
func _profile_changed() -> void:
	if Global.global_game_state == null or Global.global_game_state.adventure_state != _opened_state:
		request_close()

## 模式日常仍可在目录主动翻看，尚未体验的行默认折叠。
func _refresh_tasks() -> void:
	_profile_changed()
	if _closing:
		return
	var first := _tasks.is_empty()
	_tasks = AdventureQuestService.rows(_opened_state)
	var groups := AdventureQuestCatalog.GROUPS.duplicate()
	for row: Dictionary in _tasks:
		if row.daily and not row.get("mode_seen", true) and row.status == "active":
			if not groups.has("尚未体验的模式日常"):
				groups.insert(groups.find("日常任务") + 1, "尚未体验的模式日常")
			row.group = "尚未体验的模式日常"
	if first or not _tasks.any(func(r: Dictionary): return r.id == _selected):
		for row: Dictionary in _tasks:
			if row.status != "claimed" or row.get("choice_pending", false):
				_selected = str(row.id)
				break
	_directory.rebuild(_tasks, groups, _expanded, _selected, _select_task)
	_select_task(_selected)

## 选择 [param id] 不改变手动追踪或奖励。
func _select_task(id: String) -> void:
	_selected = id
	_directory.select(id)
	for row: Dictionary in _tasks:
		if row.id == id:
			_period = str(row.period)
			var book_id: String = _valid_book_draft(id) if row.choice_pending else "" # 仅显示仍符合当前持有物种的草稿。
			if not row.choice_pending:
				_selected_books.erase(id)
			_detail.show_row(row, _opened_state, reward_playing, book_id)
			return
	_detail.show_row({}, _opened_state, false)

## 教学和导航使用 [param data] 的任务身份；只展开、滚动与选择。
func focus_target(data: Dictionary) -> bool:
	for row: Dictionary in _tasks:
		if row.id == data.get("task_id", ""):
			_expanded[row.group] = true
			_selected = str(row.id)
			_refresh_tasks()
			_directory.reveal(_selected)
			return true
	return false

## 既有教学需要 [param id] 的实际按钮，而非执行领取操作。
func guide_reward(id: String) -> Control:
	return _claim_button if focus_target({"task_id": id}) else null

## [param id] 区分主动领奖、打开选书预览、追踪和定位。
func _action(id: String) -> void:
	_profile_changed()
	if _closing or _detail.row.is_empty():
		return
	match id:
		"claim", "claim_only": _claim_reward(id == "claim" and _selected == "first_expedition")
		"choice": _choose_book()
		"track", "auto":
			if not Journey.track(_opened_state, _selected if id == "track" else "", id == "track", false):
				Detail.Rewards.notice(self, "追踪目标", "保存失败，请重试。")
		"go":
			if not AdventureToolbar.navigate_quest(Journey.Destination.for_row(_opened_state, _detail.row)):
				Detail.Rewards.notice(self, "任务目标", "当前无法前往，请稍后重试。")

## 查询 [param task_id] 的待领取书目草稿；失效时清除，绝不替玩家改选。
func _valid_book_draft(task_id: String) -> String:
	var book_id: String = _selected_books.get(task_id, "") # 窗口临时选择，不是领取凭证。
	if not book_id.is_empty() and not AdventureQuestService.choice_options(_opened_state, task_id).any(
			func(option: Dictionary) -> bool: return option.id == book_id):
		_selected_books.erase(task_id)
		return ""
	return book_id

## 打开当前任务的单选书目，确认结果回写到当前窗口；资格仍由服务计算。
func _choose_book() -> void:
	if _closing or reward_playing or not _detail.row.get("choice_pending", false):
		return
	if is_instance_valid(_choice_dialog) and not _choice_dialog.is_queued_for_deletion():
		return
	var task_id: String = _selected # 弹窗打开时的任务身份，避免目录刷新后串选。
	var books: Array[Dictionary] = AdventureQuestService.choice_options(_opened_state, task_id) # 与提交校验共用权威候选。
	_choice_dialog = Choice.new()
	_choice_dialog.book_selected.connect(_preview_book.bind(task_id))
	_choice_dialog.present(self, books, _selected_books.get(task_id, ""))

## 保存 [param task_id] 预览的 [param book_id]；档案变化后丢弃弹窗确认。
func _preview_book(book_id: String, task_id: String) -> void:
	_profile_changed()
	if _closing:
		return
	_selected_books[task_id] = book_id
	_valid_book_draft(task_id)
	if task_id == _selected:
		_select_task(task_id)
		if not _claim_button.disabled:
			_claim_button.grab_focus.call_deferred()

## [param craft] 表示玩家明确选择领奖后去合成。只有本档成功提交才播放反馈并交接。
func _claim_reward(craft: bool = false) -> void:
	_profile_changed()
	if reward_playing or _closing or not Global.save_service.is_current_profile_loaded():
		return
	var id := _selected # 用当前任务身份查询预览书目并派发回执。
	var book_id: String = _valid_book_draft(id) if _detail.row.get("choice_pending", false) else "" # 校验当前书目。
	if _detail.row.get("choice_pending", false) and book_id.is_empty():
		_select_task(id)
		_choose_book()
		return
	var before := _opened_state.equipment.owned.keys() # 领奖前的装备实例，用于计算回执差集。
	var issue := AdventureQuestService.claim(_opened_state, Global.adventure_inventory, Global.global_game_state,
		Global.save_service.save_now, id, _period, AdventureQuestService.checkpoint_today(), false, book_id) # 同一次提交发放书和其余奖励。
	if not issue.is_empty():
		Global.quests_changed.emit()
		Detail.Rewards.notice(self, "任务奖励", issue)
		return
	Global.mobile.confirm()
	_selected_books.erase(id)
	var gained := Receipt.added(_opened_state, before) # 在广播资产变化前冻结本次新增装备。
	reward_playing = true
	_expanded["已完成"] = true
	Global.player_changed.emit()
	Global.quests_changed.emit()
	RewardBurst.play(_reward_burst)
	var feedback := create_tween()
	feedback.tween_interval(1.0)
	feedback.tween_callback(func():
		reward_playing = false
		_profile_changed()
		if _closing:
			return
		_select_task(_selected)
		reward_presented.emit(id)
		if _closing or id != _selected:
			return
		if craft:
			if not AdventureToolbar.navigate_quest({"feature": "research", "mode": "craft", "recipe_id": "recipe_wall_nut"}):
				Detail.Rewards.notice(self, "研究室", "奖励已领取，可从工具栏进入研究室。")
		else:
			Receipt.show_equipment(self, _opened_state, gained))

## 帮助入口优先打开当前任务对应说明，不改变任务或资产记录。
func open_help() -> void:
	AdventureToolbar.open_guide(Journey.Destination.lesson(_detail.row))

## Escape 与触屏关闭按钮走同一生命周期。
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		request_close()
		get_viewport().set_input_as_handled()

## 销毁当前簿及其所有临时子弹窗。
func request_close() -> void:
	if not _closing:
		_closing = true
		closed.emit()
		queue_free()
