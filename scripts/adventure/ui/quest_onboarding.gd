## 冒险短提示与戴夫演出编排。游戏开放条件仍由真实任务和阶段结算决定。
extends CanvasLayer

## 业务里程碑、短提示、手册与原生剧情各有独立边界。
const Progress = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
const Tip = preload("res://scripts/adventure/tutorial/journey_tip.gd")
const Book = preload("res://scripts/adventure/tutorial/journey_guide_book.gd")
const Dave = preload("res://scripts/adventure/tutorial/journey_dave_dialogue.gd")
## 复用当前档案已有的节点存储。
const Steps = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 支线在任务目录中的唯一身份。
const SEARCH_QUEST := AdventureQuestCatalog.Extra.GHOSTLY_LEAD_ID
## 工具栏提供已验证的窗口与真实入口。
var toolbar: Node
## 跨档或切场时释放表现，不持有旧玩家窗口。
var _state: AdventureState
## 当前非模态短提示。
var _tip: Control
## 玩家主动打开的帮助窗口。
var _book: Control
## 原商店解锁演出占用的独立遮幕。
var _dialogue: Control
## 同一提示只创建一次；关闭状态由提示自己事务保存。
var _shown: String = ""
## 建筑边缘高亮与提示卡同时撤下。
var _board_guide: Control
var _refresh_queued := false
## 仅在当前宿主内抑制玩家明确延后的可选对白；切场或换档重新计算资格。
var _postponed: Array[String] = []

## 低频观察入口，提示自身只跟随控件几何，不逐帧扫描任务清单。
func _ready() -> void:
	layer = 60
	var timer := Timer.new() # 解锁、关闭窗口和切场都能在短时间内自然接续。
	timer.wait_time = 0.25
	timer.timeout.connect(_refresh)
	add_child(timer)
	timer.start()
	Global.quests_changed.connect(notify_context)
	notify_context()

## 业务提交和切场主动唤醒；低频计时仅用于窗口/过渡恢复。
func notify_context() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_deferred.call_deferred()

func _refresh_deferred() -> void:
	_refresh_queued = false
	if is_inside_tree():
		_refresh()

## 换档或切场时清除现有提示；[param next] 是已经被统一切场接纳的宿主。
func reset(next: Node = null) -> void:
	_postponed.clear()
	if is_instance_valid(next) and _state != null and _state == Global.global_game_state.adventure_state \
			and Global.save_service.is_current_profile_loaded():
		var step := "" # 实际到达玩法后完成对应提示，加载失败仍留在来源地图。
		if next.scene_file_path == RiftModeAccess.SCENE and _state.tutorial_steps.get(Steps.TELEPORTER_ACCIDENT, false):
			step = Steps.SAIL_TO_RIFT
		elif next.scene_file_path == LadderEntry.PAGE_SCENE and _state.tutorial_steps.get(Steps.LADDER_INVITATION, false):
			step = Steps.SAIL_TO_LADDER
		elif next.scene_file_path == AdventureToolbarFeatures.DAILY_TRIAL_LOBBY and AdventureToolbarFeatures.can_open_daily_trial():
			step = Steps.DAILY_TRIAL
		elif next.scene_file_path == HomeEntry.HOME and AdventureToolbarFeatures.can_open_home() and Tip.pending(_state, Steps.HOME_VISIT_GUIDE):
			step = Steps.HOME_VISIT_GUIDE
		if not step.is_empty():
			Steps.mark_step(_state, Global.global_game_state, Global.save_service.save_now, step)
	_clear_tip()
	for node: Control in [_dialogue, _book]: # 演出节点销毁会释放其音频或暂停所有权。
		if is_instance_valid(node):
			node.free()
	_dialogue = null
	_book = null
	notify_context()

## 手动重看可在自动引导关闭时使用，不重置已经完成的阅读或任务记录。
func open_guide(lesson_id: String = "") -> void:
	if is_instance_valid(_book) or is_instance_valid(_dialogue) or not Global.save_service.is_current_profile_loaded():
		return
	_clear_tip()
	_state = Global.global_game_state.adventure_state
	_book = Book.new()
	_book.lesson_id = lesson_id
	_book.input_host = toolbar
	for feature: String in ["quests", "research", "library", "player", "inventory", "almanac", "shop", "settings"]: # 只借出当前真实窗口的输入。
		var covered: Control = toolbar.modal_for(feature) # 未发布或已关闭的窗口不应被接管。
		if is_instance_valid(covered):
			_book.covered_window = covered
			break
	add_child(_book)
	_book.closed.connect(func() -> void: _book = null)

## 先核对当前档案，再按实际窗口决定提示是否适合出现。
func _refresh() -> void:
	if not is_instance_valid(toolbar):
		return
	var current: AdventureState = Global.global_game_state.adventure_state # 不因自己打开手册而误判档案失效。
	if current != _state:
		reset()
		_state = current
	if is_instance_valid(_book) or is_instance_valid(_dialogue):
		return
	var context: Dictionary = toolbar.guide_context() # 工具栏负责入口、过渡和模态资格。
	if _state == null or not context.get("ready", false):
		_clear_tip()
		return
	var scene: Node = get_tree().current_scene # 切场遮幕消失后再出场，不能将对白挂到已卸载的战场。
	if not is_instance_valid(scene):
		_clear_tip()
		return
	var transition: Node = scene.get_node_or_null("SceneTransition") # 统一切场器持有独占输入权。
	if transition != null and transition.busy:
		_clear_tip()
		return
	var quests: Control = context.get("quests") # 领奖动画完整播完后才处理开店剧情。
	if is_instance_valid(quests) and quests.reward_playing:
		_clear_tip()
		return
	var story: String = Progress.story_step(_state, scene.scene_file_path, _postponed) # 结算剧情独立于可关闭的操作提示。
	var step: String = Progress.next_step(_state) if not _state.facilities_unlocked_by_cheat else "" # 商店与既有提示仍由原来的规则选择。
	if not story.is_empty():
		_clear_tip()
		if _has_operation_window(context):
			return
		if is_instance_valid(quests):
			toolbar.close_quests_for_guide()
			return
		_dialogue = Dave.new()
		_dialogue.state = _state
		_dialogue.step = story
		_dialogue.postponed.connect(_postpone_story)
		_dialogue.tree_exited.connect(_on_dialogue_exited.bind(_dialogue), CONNECT_ONE_SHOT)
		add_child(_dialogue)
		return
	if _state.facilities_unlocked_by_cheat:
		_clear_tip()
		return
	if is_instance_valid(quests) or _has_operation_window(context):
		_clear_tip()
		return
	if _show_route_tip(scene):
		return
	if step.is_empty():
		_clear_tip()
	elif step == "first_reward":
		_show("guide_first_reward", "首胜奖励到了，去任务页领取。", "quests", "去领奖")
	elif step == "library_intro":
		_show("guide_library_intro", "四星开馆，五星一转。", "library", "去看看")

## 航海图仍由原门面打开。真实鼠标、键盘和提示按钮使用同一个推荐目的地。
func preferred_destination() -> String:
	if _state == null or _state != Global.global_game_state.adventure_state:
		return ""
	if _state.tutorial_steps.get(Steps.LADDER_INVITATION, false) and LadderEntry.is_available() \
			and Tip.pending(_state, Steps.SAIL_TO_LADDER):
		return "ladder"
	if _state.tutorial_steps.get(Steps.EDGAR_ESCAPE, false) and not Steps.story_resolved(_state, Steps.WONDERLAND_ARRIVAL) \
			and Tip.pending(_state, Steps.SAIL_TO_WONDERLAND):
		return "wonderland"
	if _state.tutorial_steps.get(Steps.TELEPORTER_ACCIDENT, false) and RiftModeAccess.available() \
			and Tip.pending(_state, Steps.SAIL_TO_RIFT):
		return "rift"
	return ""

## 逐个核对 [param scene] 上的真实目标。每处最多显示一条可收起的提示。
func _show_route_tip(scene: Node) -> bool:
	var path: String = scene.scene_file_path # 同一教学层也挂在战场；这些提示只连接地图入口。
	if path not in [AdventureSession.MAP_SCENE, Progress.WONDERLAND_SCENE, RiftModeAccess.TOWN]:
		return false
	if _show_home_route(scene):
		return true
	var destination: String = preferred_destination() # 领取邀请函后先引导本次新解锁的航线。
	if destination == "ladder":
		_show(Steps.SAIL_TO_LADDER, "打开世界地图，前往海上的天梯。", "map", "打开世界地图", "天梯已解锁")
		return true
	if path == RiftModeAccess.TOWN and AdventureToolbarFeatures.can_open_daily_trial() \
			and AdventureStageCatalog.is_cleared(_state, AdventureStageRegistry.EDGAR_TEMPLE_ID, StagePhaseDefinition.Kind.NORMAL) \
			and Tip.pending(_state, Steps.DAILY_TRIAL):
		_show_building_tip(scene, Steps.DAILY_TRIAL, "noticeboard", "点击告示板，查看今日悬赏。", "每日试炼已解锁")
		return true
	if destination == "wonderland" and path != Progress.WONDERLAND_SCENE:
		_show(Steps.SAIL_TO_WONDERLAND, "戴夫在奇境大陆见过埃德加。", "map", "打开航海图", "前往奇境大陆")
		return true
	if destination == "rift":
		_show(Steps.SAIL_TO_RIFT, "从航海图追踪传送机留下的航迹。", "map", "打开航海图", RiftModeAccess.DISPLAY_NAME + "已解锁")
		return true
	if path == Progress.WONDERLAND_SCENE and _state.quests.records.has(SEARCH_QUEST) \
			and not AdventureQuestService.claimed(_state, SEARCH_QUEST) and Tip.pending(_state, Steps.WONDERLAND_QUEST):
		if _shown != Steps.WONDERLAND_QUEST or not is_instance_valid(_tip):
			_clear_tip()
			_shown = Steps.WONDERLAND_QUEST
			var complete: bool = AdventureQuestService.completed(_state, SEARCH_QUEST) # 提前通关时提示领奖，无需重打。
			var message: String = "已通关致幻洋流普通阶段。前往任务簿领取奖励。" if complete else "沿致幻洋流寻找埃德加，通关普通阶段。"
			_tip = Tip.show_once(self, _state, _shown, message, null, _open_search_quest, "查看任务", "鬼使神差")
		return true
	return false

## [param scene] 是冒险地图或滨海城镇。完成浇水后，将目的地从家园换为百货。
func _show_home_route(scene: Node) -> bool:
	if not Steps.story_resolved(_state, Steps.HOME_OPENING):
		return false
	var watered: bool = _state.tutorial_steps.get(Steps.HOME_FIRST_WATER, false) # 只在家园事务成功后切换目的地。
	var step := Steps.HOME_MARKET_GUIDE if watered else Steps.HOME_VISIT_GUIDE # 到达家园后由屋内说明接手。
	if not Tip.pending(_state, step):
		return false
	var heading := "家居百货" if watered else "家园正式开放" # 标题与实际下一站一致。
	if scene.scene_file_path == RiftModeAccess.TOWN:
		var entry := "furniture_market" if watered else "home" # 真实建筑轮廓提供定位与高亮。
		var message := "点击家居百货的皮卡，看看今天上架的家具。" if watered else "点击自己的家园，去看看戴夫的礼包。" # 待交付状态也能准确指路。
		_show_building_tip(scene, step, entry, message, heading)
	elif _shown != step or not is_instance_valid(_tip):
		_clear_tip()
		_shown = step
		var destination := "逛家居百货" if watered else "看看你的家园" # 地图说明只给出下一站。
		_tip = Tip.show_once(self, _state, step, "回滨海城镇%s。" % destination, null,
			_return_home_to_town.bind(scene), "返回滨海城镇", heading)
	return true

## 在 [param scene] 中定位 [param entry] 的真实命中轮廓。文案由 [param step]、[param message] 和 [param heading] 指定。
func _show_building_tip(scene: Node, step: String, entry: String, message: String, heading: String) -> void:
	if _shown == step and is_instance_valid(_tip):
		return
	_clear_tip()
	_shown = step
	_board_guide = scene.entry_layer
	var target: Control = _board_guide.guide_entry(entry) if is_instance_valid(_board_guide) else null # 箭头沿用建筑热区。
	_show(step, message, "", "", heading, target)

## 通过 [param source] 已有切场器回滨海城镇，加载失败保留原地图和提示。
func _return_home_to_town(source: Node) -> void:
	if source == get_tree().current_scene and not blocks_scene_entries():
		HomeEntry.return_to_town(source.get_node_or_null("SceneTransition"))

## 打开任务簿并定位搜索支线；照常检查当前档案、窗口与输入资格。
func _open_search_quest() -> void:
	if toolbar.navigate_quest({"feature": "quests", "task_id": SEARCH_QUEST}):
		_clear_tip()

## [param context] 中的操作窗口各自给一句当前说明，编排层不叠加第二张提示。
func _has_operation_window(context: Dictionary) -> bool:
	for key: String in ["research", "library", "player"]: # 当前实际业务窗口。
		if is_instance_valid(context.get(key)):
			return true
	return false

## [param step] 标识阅读进度，[param message] 为短句；[param feature] 和 [param caption] 只提供可选去处。
## [param heading] 和 [param target] 可为解锁提示添加标题与建筑定位。
func _show(step: String, message: String, feature: String, caption: String, heading: String = "", target: Control = null) -> void:
	if _shown != step:
		_clear_tip()
		_shown = step
	if not is_instance_valid(_tip):
		var action: Callable = _open_feature.bind(feature) if not feature.is_empty() else Callable() # 告示板引导保留真实建筑点击。
		_tip = Tip.show_once(self, _state, step, message, target, action, caption, heading)

## 点击 [param feature] 后由真实窗口接手；失败保留当前提示，不伪造到达。
func _open_feature(feature: String) -> void:
	if toolbar.request_feature(feature):
		_clear_tip()

## 短提示消失并不意味着阅读已保存或任务已完成。
func _clear_tip() -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
	_shown = ""
	if is_instance_valid(_board_guide):
		_board_guide.guide_entry("")
	_board_guide = null

## 非模态短提示不会挡住地图、拖卡或工具栏操作。
func _postpone_story(step: String) -> void:
	if step in Progress.OPTIONAL and step not in _postponed:
		_postponed.append(step)

func _on_dialogue_exited(dialogue: Control) -> void:
	if _dialogue == dialogue:
		_dialogue = null
		notify_context()

## 在新剧情创建前的同一帧也不能开下一关；不等待 250ms 调度周期。
func blocks_scene_entries() -> bool:
	if owns_input():
		return true
	var scene := get_tree().current_scene
	return is_instance_valid(scene) and Global.save_service.is_current_profile_loaded() \
		and not Progress.blocking_story_step(Global.global_game_state.adventure_state, scene.scene_file_path).is_empty()

func owns_input() -> bool:
	return is_instance_valid(_book) or is_instance_valid(_dialogue)
