## 手动打开的轻量帮助页；关闭恢复宿主，不更改任务、奖励或材料。
extends Control

## 原始界面材质与中文字体由任务皮肤复用。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 短提示和帮助正文共享目录。
const Catalog = preload("res://scripts/adventure/tutorial/journey_guide_catalog.gd")
## 关闭自动引导使用现有档案事务。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 输入借用与书页内容分开，关闭时归还原窗口。
const InputGuard = preload("res://scripts/adventure/tutorial/journey_book_input.gd")
## 打开者提供实际被覆盖的业务窗口，不按节点名字猜测。
var covered_window: Control
## 工具栏自身的快捷输入也在阅读期间暂缓。
var input_host: Node
## 每本手册持有一次独立输入快照。
var _input_guard: InputGuard
## 关闭时交还输入所有权。
signal closed
## 调用者指定的初始页，仅用于定位。
var lesson_id: String = ""
## 本窗口绑定的档案。
var _state: AdventureState
## 全部内容的固定设计画布。
var _canvas: Control
## 当前页的标题与正文。
var _heading: Label
## 当前帮助正文，内容过长时使用书页内滚动。
var _body: RichTextLabel
## 开关文案随真实保存结果刷新。
var _toggle: Button
## 仅释放自己实际取得的菜单暂停权。
var _owns_pause: bool = false
## 防止重复关闭信号。
var _closing: bool = false

## 创建可点击目录；没有自动翻页，也不会清除任何教学或业务记录。
func _ready() -> void:
	_state = Global.global_game_state.adventure_state
	process_mode = Node.PROCESS_MODE_ALWAYS
	if is_instance_valid(input_host):
		_input_guard = InputGuard.new()
		_input_guard.acquire(input_host, covered_window, _state)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font = preload("res://assets/fonts/方正少儿_GBK.ttf")
	if AdventureCombatAccess.owns_combat(Global.game_para) and not get_tree().paused:
		TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.Menu)
		_owns_pause = TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.Menu)
	var shade := ColorRect.new() # 手动阅读时拦住背景点击，保留现有暂停规则。
	shade.color = Color(0.03, 0.04, 0.02, 0.68)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.size = Vector2(1040, 610)
	add_child(_canvas)
	Art.panel(_canvas, "panels/wood_ninepatch.png", Vector2.ZERO, _canvas.size, 30)
	Art.panel(_canvas, "panels/parchment_ninepatch.png", Vector2(252, 28), Vector2(760, 554), 24)
	Art.label(_canvas, Global.localization.revision_text("ui.guide.journey_guide_book._ready", "冒险手册"), Vector2(28, 26), Vector2(200, 48), 30, Color("ffe8b0"))
	var close: TextureButton = Art.button(_canvas, "controls/close", Vector2(944, 34), Vector2(48, 48), request_close) # 焦点移到手册自己的关闭键。
	close.focus_mode = Control.FOCUS_ALL
	close.grab_focus.call_deferred()
	var scroll := ScrollContainer.new() # 目录可直接点选，手机无需悬停。
	scroll.position = Vector2(28, 91)
	scroll.size = Vector2(198, 427)
	_canvas.add_child(scroll)
	var list := VBoxContainer.new() # 每页是一条短标题，不显示任务红点。
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for id: String in Catalog.available_pages(): # 按已登记的手册顺序构建。
		var entry := Button.new() # 当前页在正文标题中明确显示。
		entry.text = Catalog.title(id)
		entry.custom_minimum_size.y = 42
		entry.add_theme_font_size_override("font_size", 22)
		entry.pressed.connect(_select.bind(id))
		list.add_child(entry)
	_heading = Art.label(_canvas, "", Vector2(290, 78), Vector2(630, 62), 38)
	_body = RichTextLabel.new()
	_body.position = Vector2(292, 160)
	_body.size = Vector2(662, 350)
	_body.add_theme_font_size_override("normal_font_size", 26)
	_body.add_theme_color_override("default_color", Color("493820"))
	_canvas.add_child(_body)
	_toggle = Art.action_button(_canvas, "", "buttons/action_neutral", Vector2(28, 535), Vector2(198, 43), _toggle_guides)
	_sync_toggle()
	_select(Catalog.page_for(lesson_id))
	resized.connect(_fit)
	_fit()
	Global.user_manager.signal_users_update.connect(_check_profile)

## [param id] 只定位展示内容；不重置首引导，也不模拟消费。
func _select(id: String) -> void:
	if id not in Catalog.available_pages():
		id = "start"
	_heading.text = Catalog.title(id)
	_body.text = Catalog.text(id)

## 开关只控制本档冒险自动说明；裂隙手册保留自己的开关。
func _toggle_guides() -> void:
	if Global.global_game_state.adventure_state != _state:
		request_close()
		return
	var disabled: bool = not _state.tutorial_steps.get("adventure_guides_disabled", false) # 按当前真实状态取反。
	if Progress.update_steps(_state, Global.global_game_state, Global.save_service.save_now, {"adventure_guides_disabled": disabled}):
		_sync_toggle()
		Global.quests_changed.emit()
	else:
		_toggle.text = Global.localization.revision_text("ui.guide.journey_guide_book._toggle_guides", "保存失败，重试")

## 文案明确开关对象，避免与裂隙已有独立教学开关混淆。
func _sync_toggle() -> void:
	_toggle.text = Global.localization.revision_text("ui.guide.journey_guide_book._sync_toggle", "冒险引导：关") if _state.tutorial_steps.get("adventure_guides_disabled", false) else Global.localization.revision_text("ui.guide.journey_guide_book._sync_toggle", "冒险引导：开")

## 手册尺寸跟随逻辑视口，保持现有字体和纸面比例。
func _fit() -> void:
	var factor: float = maxf(0.1, minf((size.x - 24) / 1040.0, (size.y - 30) / 610.0)) # 两侧各留至少12像素。
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = (size - _canvas.size * factor) * 0.5

## 切档后关闭旧页，不让旧开关写入新档。
func _check_profile() -> void:
	if Global.global_game_state.adventure_state != _state:
		request_close()

## 按返回只收起本手册；下层窗口不会同时被关闭。
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		request_close()

## 手柄等非键盘 [param event] 沿用相同返回动作，不把下层窗口一并关闭。
func _unhandled_input(event: InputEvent) -> void:
	_unhandled_key_input(event)

## 所有关闭路径共用一次信号和暂停释放。
func request_close() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	queue_free()

## 仅归还本页取得的菜单暂停，不清除结算、演出或其他窗口的暂停。
func _exit_tree() -> void:
	if _input_guard != null:
		_input_guard.release()
	if _owns_pause:
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.Menu)
