## 从实际家园布置和种植记录选择下一句教程，交互仍由原编辑器和种植面板处理。
extends Node

## 家园和地图共用短提示的样式、指向和关闭记录。
const Tip := preload("res://scripts/adventure/tutorial/journey_tip.gd")
## 屋内操作和逛百货分别读取持久化的教程状态。
const Progress := preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## 当前家园的仓库，只接收本档案成功提交的改动。
var _repository: HomeRepository
## 进入家园时绑定的冒险档案，用于读取教程状态。
var _state: AdventureState
## 最近一次已提交的布置、种子和作物。
var _snapshot: Dictionary
## 根据真实编辑状态决定摆放后何时退出编辑。
var _editor: HomeDecorEditor
## 引导选取家具时用于定位抽屉里的花盆卡。
var _drawer: HomeEditorDrawer
## 引导播种和浇水时用于定位当前种植面板控件。
var _planting: HomePlantingPanel
## 原有家具编辑键，进入与退出装修均指向这个控件。
var _edit: Button
## 原有返回主城按钮，完成浇水后用于指路。
var _back: Button
## 一次仅显示一张提示，同一步的文案和箭头原位更新。
var _tip: AdventureJourneyTip
## 当前提示对应的关闭标记，转向百货时换成新的标记。
var _step := ""

## [param repository] 绑定已开放的主档。[param editor]、[param drawer] 和 [param planting] 是当前家园的操作界面。
## [param edit] 与 [param back] 提供真实的家具编辑和返回主城定位。
func configure(repository: HomeRepository, editor: HomeDecorEditor, drawer: HomeEditorDrawer,
		planting: HomePlantingPanel, edit: Button, back: Button) -> void:
	_repository = repository
	_state = Global.global_game_state.adventure_state
	_editor = editor
	_drawer = drawer
	_planting = planting
	_edit = edit
	_back = back
	_read_checkpoint()
	_refresh()
	if is_queued_for_deletion():
		return
	_repository.watch(_read_checkpoint)
	var timer := Timer.new() # 只在教程存活时读取编辑模式和面板焦点，布置快照仅在保存后重读。
	timer.wait_time = 0.25
	timer.timeout.connect(_refresh)
	add_child(timer)
	timer.start()

## 观察仓库提交；拖动预览和未确认的选种不会推进教程。
func _read_checkpoint() -> void:
	_snapshot = _repository.view()

## 找到当前可做的一步，并把提示的点击目标指向对应原生控件。
func _refresh() -> void:
	if not _repository.is_current() or _snapshot.is_empty():
		queue_free()
		return
	var watered: bool = _state.tutorial_steps.get(Progress.HOME_FIRST_WATER, false) # 已写盘的首次浇水也能跨进家延续百货说明。
	var step := Progress.HOME_MARKET_GUIDE if watered else Progress.HOME_SETUP_GUIDE # 可以分别收起两个场景的说明。
	if not Tip.pending(_state, step):
		queue_free()
		return
	if watered:
		_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "回主城买家具"), _back)
		return
	var plots: Dictionary = _snapshot.plots # 花盆稳定身份对应空盆或实际作物。
	var seed := HomePlantingRules.seed_key(HomePlantingRules.OPENING_PLANT, HomePlantingRules.OPENING_QUALITY) # 教程只指引普通豌豆射手。
	if _guide_watering(plots, step):
		return
	if not _snapshot.seeds.has(seed):
		_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "成熟后点花盆采收"))
	elif _has_empty_pot(plots):
		if _editor.active:
			_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "完成编辑后点花盆"), _edit)
		else:
			_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "在花盆里播种普通豌豆射手"), _planting.guide_opening_control())
	elif _editor.active:
		_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "选花盆，点空地摆放"), _drawer.guide_furniture_card(HomePlantingRules.POT_ASSET))
	else:
		_show(step, Global.localization.revision_text("ui.home.home_opening_guide._refresh", "点「家具编辑」摆花盆"), _edit)

## 引导尚未成熟的普通豌豆射手。[param plots] 是已提交的作物，[param step] 为当前教程的关闭记录。
func _guide_watering(plots: Dictionary, step: String) -> bool:
	for plot: Dictionary in plots.values(): # 允许玩家自行选择空盆，位置由真实作物决定。
		if not HomePlantingRules.is_opening_crop(plot):
			continue
		var now := GameTimeService.hot_unix_seconds() # 作物在离线期间也可能已经成熟。
		if HomePlantingRules.stage(plot, now) == HomePlantingRules.Stage.MATURE:
			continue
		if _editor.active:
			_show(step, Global.localization.revision_text("ui.home.home_opening_guide._guide_watering", "完成编辑后浇水"), _edit)
		elif _repository.can_water(plot, now):
			_show(step, Global.localization.revision_text("ui.home.home_opening_guide._guide_watering", "点水滴浇水"), _planting.guide_opening_control())
		else:
			_show(step, Global.localization.revision_text("ui.home.home_opening_guide._guide_watering", "出现水滴时浇水"))
		return true
	return false

## 查找布置中一只尚无 [param plots] 记录的花盆。库存中的花盆尚不能播种。
func _has_empty_pot(plots: Dictionary) -> bool:
	for record: Dictionary in _snapshot.furniture: # 使用已保存的实物身份检测空盆。
		if record.asset == String(HomePlantingRules.POT_ASSET) and not plots.has(record.id):
			return true
	return false

## 用 [param step] 持久化关闭状态，更新 [param message] 和可选 [param target] 的屏幕定位。
func _show(step: String, message: String, target: Control = null) -> void:
	if _step != step and is_instance_valid(_tip):
		_tip.queue_free()
		_tip = null
	_step = step
	if is_instance_valid(_tip):
		_tip.revise(message, target)
	else:
		_tip = Tip.show_once(self, _state, step, message, target, Callable(), "", Global.localization.revision_text("ui.home.home_opening_guide._show", "家居百货") if step == Progress.HOME_MARKET_GUIDE else Global.localization.revision_text("ui.home.home_opening_guide._show", "家园")) as AdventureJourneyTip
