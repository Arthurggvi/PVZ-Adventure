## 每日试炼大厅。读取已冻结的今日悬赏，界面只负责显示、打法和操作入口。
extends Control

## 海报按短边覆盖全屏，操作栏在海报之上独立适配安全区。
func _enter_tree() -> void:
	Global.mobile.use_wide(self)

## 今日海报与奖励侧栏共用同一场景。
const Board = preload("res://scripts/daily_trial/ui/daily_trial_board.gd")
## 本页与主城共用纸角压点，并在出战时交出取景速度。
const Travel = preload("res://scripts/daily_trial/ui/daily_trial_travel.gd")

## 当前档案仓库，仅大厅存活期间持有。
var _repo: DailyTrialRepository
## 已保存的当日快照。
var _data: Dictionary = {}
## 与快照版本一致的今日 Boss。
var _spec: DailyTrialBossDefinition
## 展示及输入层。
var _board: Control
## 统一切场器是否已接纳一次请求。
var _routing := false
## 当日书目和出战角色均允许挑战，切场失败后据此恢复按钮。
var _can_start := false

## 交给切场器预热固定图标，海报在快照确定后按需载入。
static func get_initial_resource_paths() -> PackedStringArray:
	return Board.initial_resource_paths()

## 揭幕只等待已选首领与可见奖单，隐藏的打法不阻塞入场。
func is_visual_ready() -> bool:
	return is_instance_valid(_board) and _board.is_content_ready()

## 读取真实档案、恢复已中断凭证并呈现当日快照。
func _ready() -> void:
	_board = Board.new()
	add_child(_board)
	await _board.build($SceneTransition.has_route_visual())
	_board.challenge_requested.connect(_begin)
	_board.return_requested.connect(_return_town)
	$SceneTransition.transition_failed.connect(_route_failed)

	_repo = DailyTrialEntry.repository()
	if _repo == null:
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "请先选择存档。"))
		return
	if not _repo.recover_interrupted():
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "无法恢复上次挑战，请检查存档后重试。"))
		return
	var entries: Dictionary = DailyTrialCatalog.entries() # 今日抽取只使用正式登记的独立 Boss。
	if entries.is_empty():
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "暂无首领开放。"))
		return
	_data = _repo.ensure_offer(entries)
	if _data.is_empty() or _data.offer.is_empty():
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "今日悬赏暂不可用。请检查存档和转职书目。"))
		return
	var candidate: DailyTrialBossDefinition = entries.get(str(_data.offer.boss)) as DailyTrialBossDefinition # 只能呈现与已冻结版本一致的打法。
	if candidate == null or candidate.revision != str(_data.offer.revision):
		_board.present(null, _data.offer, _data.claimed, false)
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "首领资料已更新，下个经济日重新开放。"))
		return
	_spec = candidate
	var books_valid := DailyTrialRewards.valid_books(int(_data.offer.plant), _data.offer.books) # 书目失效时优先提示开放时间。
	_can_start = books_valid and DailyTrialEntry.can_challenge_with_character(Global.global_game_state.adventure_state)
	_board.present(_spec, _data.offer, _data.claimed, _can_start)
	if not books_valid:
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "今日书目已更新，下个经济日重新开放。"))
	elif not _can_start:
		_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._ready", "狸狸子不能参加每日试炼，请回主城更换角色。"))

## [param pressure] 与主城纸角共享同一几何状态。
func set_daily_trial_pressure(pressure: float) -> void:
	_board.set_notice_pressure(pressure)

## [param distance] 为沿选卡镜头方向横移的视口宽比例。题签和按钮保持在原位。
func set_daily_trial_preview(distance: float) -> void:
	_board.set_poster_preview(distance)

## 曝光区域只复用当前就绪的主视觉。
func notice_picture() -> Dictionary:
	return _board.notice_picture()

## [param presence] 控制告示栏交接时独立于原画的大厅排版。
func set_daily_trial_foreground(presence: float) -> void:
	_board.set_notice_foreground(presence)

## 确认进入选卡，开战前仍由原有档案事务检查日期。
func _begin() -> void:
	if _routing or not _can_start:
		return
	_routing = DailyTrialEntry.open_trial($SceneTransition, _repo, _data, _spec)
	_board.set_routing(_routing)
	_board.show_status("" if _routing else Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._begin", "暂时无法挑战，请重新打开大厅。"))

## 返回告示栏所在的正式主城，经同一个切场器准备首屏。
func _return_town() -> void:
	if _routing:
		return
	var town: String = Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu] # 正式主城的注册路径。
	_routing = $SceneTransition.change_scene(town, Callable(), Travel.notice_resources(), 0.0, true,
		Travel.between(Travel.HALL, Travel.TOWN))
	_board.set_routing(_routing)
	if _routing:
		_board.show_status("")

## 统一加载失败后恢复原入口与焦点。
func _route_failed() -> void:
	_routing = false
	_board.set_routing(false)
	_board.show_status(Global.localization.revision_text("ui.daily_trial.daily_trial_lobby._route_failed", "场景加载失败，请重试。"))
