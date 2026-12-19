## 单场练习工具。计分板避开种植区，选卡和换靶共用原生重选暂停，退出后不保留任何练习状态。
extends Node

## 目标、计分与练习模式。
const Targets = preload("res://scripts/home/range/range_targets.gd")
## 场内临时卡组。
const Cards = preload("res://scripts/home/range/range_cards.gd")
## 练习面板和基础控件。
const UI = preload("res://scripts/home/range/range_ui.gd")
## 换卡面板按需创建。
const Picker = preload("res://scripts/home/range/range_picker.gd")
## 靶位参数按需创建。
const Settings = preload("res://scripts/home/range/range_settings.gd")
## 关卡参数和编辑器共用的卡栏容量。
const CAPACITY := Cards.CAPACITY
## 战斗资源计划只准备实际使用的敌方种类。
const SPECIES := Targets.SPECIES
## 本场无轮间重选，复用原生重选因素，绝不清除菜单等其他暂停。
const PAUSE := TreePauseManager.E_PauseFactor.ReChooseCard
## 暂停中接收键盘或移动端返回，关掉面板时吞掉本次取消操作。
class Overlay extends ColorRect:
	## 通知练习场释放独占的暂停。
	signal dismissed

	## [param event] 优先交给最上层练习面板，避免穿透到战斗菜单。
	func _input(event: InputEvent) -> void:
		if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			dismissed.emit()
## 宿主和独立冒险上下文用于核对档案有效性。
var _game: MainGameManager
## 正式装备快照，不发放任何奖励。
var _context: AdventureCombatContext
## 独立于真实背包的临时卡栏。
var _cards := Cards.new()
## 原生模拟中的靶子。
var _targets := Targets.new()
## 随战斗暂停的操作层。
var _toolbar: Panel
## 暂停时仍可操作的遮罩，打开时独占指针。
var _shade: Overlay
## 首次及后续编辑均使用同一页码和搜索条件。
var _picker: Picker
## 参数页保留节点，每次打开时读取最新卡栏。
var _settings: Settings
## 仅显示实战中最常用的三项数字。
var _metrics: Array[Label] = []
## 限制文本更新为每秒十次，实际伤害仍逐次入账。
var _ui_time := 0.0

## 进入 [param game] 后初始化 [param context] 的临时卡栏，默认不限阳光和冷却。
func start(game: MainGameManager, context: AdventureCombatContext) -> void:
	_game = game
	_context = context
	_cards.state = Global.global_game_state.adventure_state
	var battle := _game.card_manager.card_slot_battle # 只调整本局卡栏的开关。
	battle.set_selection_open(false)
	battle.set_cheat_infinite_sun(true)
	battle.set_cheat_no_cooldown(true)
	add_child(_targets)
	_targets.setup(game)
	_targets.arrange()
	_build_hud()
	var transition := game.get_node_or_null("SceneTransition") # 遮幕释放之后才暂停编辑，避免打断初次切场。
	if transition != null and transition.busy:
		transition.revealed.connect(_pick, CONNECT_ONE_SHOT)
	else:
		_pick.call_deferred()

## 侧栏位于原生菜单之下，模态层位于全部战场控件之上。
func _build_hud() -> void:
	var layer := CanvasLayer.new() # 只属于当前游戏实例。
	layer.layer = 45
	add_child(layer)
	_toolbar = Panel.new()
	layer.add_child(_toolbar)
	_toolbar.size = Vector2(115, 414)
	_toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	_toolbar.position += Vector2(-8, 29)
	_toolbar.add_theme_stylebox_override("panel", UI.PanelTheme.surface(Color("#102c27f5"), UI.LINE, 15))
	UI.button(_toolbar, Rect2(8, 9, 99, 46), "配卡", _pick, true, 19)
	UI.button(_toolbar, Rect2(8, 62, 99, 44), "换靶", _configure, false, 18)
	for index: int in range(3): # 标题和数值分行，避免缩小字体。
		var y := 118 + index * 64 # 相邻数据组间留出空白。
		UI.caption(_toolbar, Rect2(0, y, 115, 23), ["秒伤", "总伤害", "上一击"][index], 16, UI.PanelTheme.MUTED, true)
		_metrics.append(UI.caption(_toolbar, Rect2(0, y + 21, 115, 34), "0", 21, UI.PanelTheme.AMBER if index == 0 else UI.PanelTheme.INK, true))
	UI.button(_toolbar, Rect2(8, 311, 99, 43), "统计清零", _targets.reset, false, 17)
	UI.button(_toolbar, Rect2(8, 362, 99, 43), "清空植物", _clear_plants, false, 17)
	var top := CanvasLayer.new() # 面板的按键与搜索在暂停中照常工作。
	top.layer = 65
	top.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(top)
	_shade = Overlay.new()
	_shade.dismissed.connect(_close)
	_shade.color = Color(.02, .07, .055, .7)
	top.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.hide()
	_shade.gui_input.connect(_modal_input)
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_fit_tools)
		_game.mobile_skill_side_changed.connect(_fit_tools)
		_fit_tools()

## [param event] 落在面板外时收起，保留已应用的配置。
func _modal_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_shade.accept_event()
		_close()

## [param panel] 使用暂停中的指针操作，先收回任何旧卡或铲子。
func _open(panel: Control) -> void:
	_game.hand_manager.curr_hm_status = HandManager.E_HandManagerStatus.Null
	_toolbar.hide()
	_shade.show()
	panel.show()
	TreePauseManager.start_tree_pause(PAUSE)

## 第一次进入直接选植物，以后可随时重新打开。
func _pick() -> void:
	if _shade.visible or get_tree().paused or not _context.is_current():
		return
	_cards.edit(_game.card_manager.card_slot_battle)
	if _picker == null:
		_picker = Picker.new()
		_shade.add_child(_picker)
		_picker.setup(_cards)
		_picker.apply_requested.connect(_apply)
		_picker.canceled.connect(_close)
	else:
		_picker.refresh()
	_open(_picker)

## 确认前再次验证当前档案，换卡不会重新创建场上植物。
func _apply() -> void:
	if not _context.is_current() or not _cards.apply(_game.card_manager.card_slot_battle):
		_picker.unavailable()
		return
	_close()

## 将靶位和训练开关集中在一张面板，平时让出战场。
func _configure() -> void:
	if _shade.visible or get_tree().paused:
		return
	if _settings == null:
		_settings = Settings.new()
		_shade.add_child(_settings)
		_settings.setup(_game, _targets)
		if Global.mobile.enabled:
			Global.mobile.layout_changed.connect(_fit_settings)
			_fit_settings()
		_settings.closed.connect(_close)
	_settings.refresh()
	_open(_settings)

## 只解除由当前页面申请的暂停。
func _close() -> void:
	if not _shade.visible:
		return
	for panel: Control in _shade.get_children(): # 隐藏后移交输入，选卡草稿重新打开时重建。
		panel.hide()
	_shade.hide()
	_toolbar.show()
	TreePauseManager.end_tree_pause(PAUSE)

## 连同承托植物和不占位植株原生退场，保留卡组和靶位设置。
func _clear_plants() -> void:
	_game.hand_manager.curr_hm_status = HandManager.E_HandManagerStatus.Null
	_game.plant_cell_manager.clear_all_plant_cell_data()
	_targets.reset()

## 按战斗时间 [param delta] 限频显示数值，打开面板或暂停不会稀释秒伤。
func _process(delta: float) -> void:
	_ui_time += delta
	if _ui_time < .1 or _metrics.is_empty():
		return
	_ui_time = 0.0
	var values := [_targets.dps(), _targets.total, _targets.last] # 超出八位时才改用万为单位。
	for i: int in range(_metrics.size()): # 三项共用同一进位规则。
		_metrics[i].text = str(values[i]) if values[i] < 100000000 else "%.1f万" % (values[i] / 10000.0)
		_metrics[i].tooltip_text = str(values[i])

## 强制切场也要释放当前面板持有的暂停。
func _exit_tree() -> void:
	if is_instance_valid(_shade) and _shade.visible:
		TreePauseManager.end_tree_pause(PAUSE)

## 靶场计数和四个工具使用技能列对侧的屋前留白；上方避开玩家名牌、暂停和倍速。
func _fit_tools() -> void:
	if not is_inside_tree() or not is_instance_valid(_toolbar):
		return
	var safe: Rect2 = Global.mobile.safe_rect(10) # 以固定战场的逻辑坐标布局。
	var room := maxf(1.0, safe.size.y - 115.0) # 两侧顶部保留同样高度，换边时按钮不会上下跳动。
	var factor := minf(room / _toolbar.size.y, clampf(Global.mobile.ui_scale, 1.0, 1.10)) # 不遮挡最外一列。
	_toolbar.scale = Vector2.ONE * factor
	_toolbar.position = Vector2(safe.position.x if _game.mobile_skills_on_right else safe.end.x - _toolbar.size.x * factor,
			safe.position.y + 115 + (room - _toolbar.size.y * factor) * .5)

## 保证换靶框的确认行和上方墓碑按钮均在安全区。
func _fit_settings() -> void:
	if is_inside_tree() and is_instance_valid(_settings):
		Global.mobile.fit(_settings, _settings.size, 10, maxf(1.0, Global.mobile.ui_scale))
