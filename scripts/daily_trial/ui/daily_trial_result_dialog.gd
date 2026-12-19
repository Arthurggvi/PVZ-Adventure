## 战后沿场边摆上的悬赏结报。真实战场保留在视野内，奖励与印章只读入账回执。
extends CanvasLayer
class_name DailyTrialResultDialog

## 与悬赏页共用的已有贴图、文字和原生木牌行动按钮。
const Art = preload("res://scripts/adventure/ui/inventory_skin.gd")
## 中文正文和海报手写题签。
const AtlasStyle = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 正式道具目录和书皮圆章构图。
const ItemArt = preload("res://scripts/adventure/ui/inventory_item_art.gd")
## 将本次真实书目装成完整书皮。
const PromotionVisual = preload("res://scripts/adventure/ui/promotion_book_visual.gd")
## 为本次四本转职书构造最小可见素材批次。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 复用共享装配队列，避免四本书同一帧实例化卡面。
const VisualQueue = preload("res://scripts/adventure/ui/prepared_visual_queue.gd")
## 转职书在鼠标、触摸和按键下共用说明。
const TipButton = preload("res://scripts/daily_trial/ui/daily_trial_tip_button.gd")
## 与场景预热同时完成木托合拢。
const Travel = preload("res://scripts/daily_trial/ui/daily_trial_travel.gd")

## 保持图文和按钮一起等比缩放的横屏逻辑尺寸。
const DESIGN := Vector2(1120, 630)
## 结报在棋盘右侧的停靠位置及纸面尺寸，单位为逻辑像素。
const REPORT := Rect2(574, 48, 500, 477)
## 木托正面和厚度都落在这块纸面外廓内。
const BOARD_FACE := Rect2(-8, -7, 516, 560)
## 案板的底沿是物理铰链，原点相对于结报纸面。
const BOARD_HINGE := Vector2(258, 551)
## 合起时纸面贴合底沿，只剩木边视角。
const FOLDED := 1.569
## 落印后留在纸上的统一角度。
const IMPRINT_ANGLE := -7.0
## 结报木托底部的操作行，相对纸面左上角。
const ACTIONS := Rect2(0, 493, 500, 52)
## 与主城一致的金币图标。
const COIN := "res://assets/adventure/ui/player/icons/coin_badge.png"
## 与大厅共用的手写活字。
const HANDWRITING := "res://assets/fonts/方正少儿_GBK.ttf"
## 纸面上的正文、次级说明和细墨线。
const INK := Color("3c281c")
## 纸面上的次级说明。
const FADED_INK := Color("65452d")
## 纸面的栏线，保留底纹。
const RULE := Color("7d533f66")

## 持久回执；空字典表示同一事务尚未保存。
var _receipt: Dictionary
## 入场时冻结的奖励清单，只在入账后使用。
var _offer: Dictionary
## 本场真实首领的名称及撤离标记。
var _brief: Dictionary
## 同一战果的保存重试。
var _retry: Callable
## 返回悬赏页的正式路由。
var _leave: Callable
## 败退后再次打开原试炼选卡的可选路由。
var _replay: Callable
## 回到主城公告栏的可选路由。
var _town: Callable
## 正在等待场景转换结果，或同步保存调用尚未返回。
var _busy := false
## 等纸页及印记停稳后才开放按钮。
var _introducing := false

## 拦截未落在操作区的鼠标事件，透明地保留当前战场。
var _cover: Control
## 前景逻辑画布。
var _page: Control
## 将整个实物木托围绕同一条底沿投影，落定后恢复原生控件的整数坐标。
var _ledger_hinge: Node2D
## 和木托分开绘制的棋盘接触影。
var _ledger_shadow: Control
## 木托相对棋盘的俯仰，零表示平放，单位为弧度。
var _board_pitch := 0.0
## 整个木托，包括纸张及所有操作，作为一件实物入场。
var _ledger: Control
## 羊皮纸上的活字与实际入账物品。
var _report: Control
## 和大厅题签一致的手写字体。
var _display: FontFile
## 数字采用独立的等权重西文字体。
var _numbers: SystemFont
## 随入账情况切换账目版与单印版的用时小标题。
var _time_title: Label
## 右侧图面上的战斗用时。
var _time: Label
## 区分当场的记录与奖励账目。
var _divider: ColorRect
## 接触后留在纸上的印文。
var _stamp: Control
## 印章的动态影子，单独投在纸面上。
var _stamp_shadow: Control
## 带木质手柄和橡胶底的实物印章。
var _stamp_tool: Control
## 印章内随回执变化的活字。
var _stamp_text: Label
## 当前回执对应的印泥颜色。
var _stamp_ink := Color("813f34")
## 奖励入账、已领取或保存异常时的短提示。
var _status: Label
## 只承载已入账实物，隐藏时不影响固定纸张布局。
var _rewards: Control
## 已入账技能书对应的提示按钮。
var _books: Array[Button] = []
## 保存或路由反馈，固定于按钮下方。
var _feedback: Label
## 同时占据主操作位的保存按钮。
var _save_action: Button
## 退回悬赏的按钮。
var _leave_action: Button
## 败退后再次选卡的按钮。
var _replay_action: Button
## 回主城公告栏的按钮。
var _town_action: Button
## 路由失败后优先恢复刚才的焦点。
var _route_action: Button
## 点击或按确认键展开的书目说明。
var _book_tip: PanelContainer
## 当前说明的触发按钮，移开焦点时收起。
var _tip_owner: Button
## 跟随结报生灭，兼容设置变化时自动落到最终姿态。
var _motion: Tween
## 分批完成已入账技能书封。
var _visual_queue: Node

## [param receipt] 为持久回执，[param offer] 为已冻结的当日奖励。
## [param retry] 返回同一战斗的保存回执。[param leave]、[param replay] 和 [param town] 应返回路由是否接纳。
## [param brief] 提供首领名和是否撤退。空回执期间只开放 [param retry]。
func present(receipt: Dictionary, offer: Dictionary, retry: Callable, leave: Callable,
		brief: Dictionary = {}, replay: Callable = Callable(), town: Callable = Callable()) -> void:
	_receipt = receipt
	_offer = offer
	_brief = brief
	_retry = retry
	_leave = leave
	_replay = replay
	_town = town
	layer = 94
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_refresh()
	Global.config_service.optional_rendering_changed.connect(_on_rendering_changed)
	_retire_battle_hud()
	_animate(true)

## 正式路由失败时留在已结算画面，并恢复本回执允许的操作。
func return_failed() -> void:
	_busy = false
	_feedback.text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog.return_failed", "暂时无法前往，请重试。")
	if _motion != null:
		_motion.kill()
	if not is_zero_approx(_board_pitch) and not Global.config_service.optional_rendering_disabled:
		_introducing = true
		_sync_actions()
		_ledger_hinge.show()
		_ledger_shadow.show()
		_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		_motion.tween_method(_set_ledger_pitch, _board_pitch, 0.0, Travel.REPORT_FOLD_SECONDS) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.finished.connect(_restore_actions)
		return
	_restore_actions()

## 路由失败后把操作还给原来的纸面和按钮。
func _restore_actions() -> void:
	_motion = null
	_introducing = false
	_set_ledger_pitch(0.0)
	_ledger_hinge.show()
	_ledger_shadow.show()
	_sync_actions()
	_focus_action(_route_action)

## 组装结报木托、纸面和操作行，建立一次视口适配。
func _build() -> void:
	_cover = Control.new()
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_cover.mouse_force_pass_scroll_events = false
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page = Control.new()
	_page.size = DESIGN
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.theme = Theme.new()
	_page.theme.default_font = AtlasStyle.body_font()
	_cover.add_child(_page)
	_display = (load(HANDWRITING) as FontFile).duplicate() as FontFile
	_display.msdf_pixel_range = 16
	_display.multichannel_signed_distance_field = true
	_numbers = SystemFont.new()
	_numbers.font_names = PackedStringArray(["Arial", "Roboto", "Noto Sans"])
	_numbers.font_weight = 700
	_numbers.fallbacks = [_page.theme.default_font]
	_visual_queue = VisualQueue.new()
	add_child(_visual_queue)
	_ledger_shadow = _surface(_page, Rect2(Vector2.ZERO, DESIGN))
	_ledger_shadow.draw.connect(_draw_ledger_shadow)
	_ledger_hinge = Node2D.new()
	_ledger_hinge.position = REPORT.position
	_page.add_child(_ledger_hinge)
	_ledger = _surface(_ledger_hinge, Rect2(Vector2.ZERO, Vector2(REPORT.size.x, ACTIONS.end.y + 8.0)))
	_panel(_ledger, Rect2(BOARD_FACE.position + Vector2(0, 8), BOARD_FACE.size), Color("221713"), Color("533925"), 9)
	_panel(_ledger, BOARD_FACE, Color("31221c"), Color("956c4b"), 9)
	_build_report()
	_build_actions()
	_cover.resized.connect(_fit)
	_fit()

## 右侧报告的固定版式。战报标签、印记、正文和实物使用同一张羊皮纸。
func _build_report() -> void:
	_report = _surface(_ledger, Rect2(Vector2.ZERO, REPORT.size))
	Art.panel(_report, "panels/parchment_ninepatch.png", Vector2.ZERO, REPORT.size, 31)
	var heading := _text(_report, Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_report", "悬赏结报"), Rect2(32, 26, 185, 44), 37, INK) # 状态由印章表达，标题保持稳定。
	heading.add_theme_font_override("font", _display)
	var target := _text(_report, str(_brief.get("title", "")), Rect2(231, 35, 235, 31), 24, FADED_INK) # 结报归属当前交战的首领。
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rule(_report, Rect2(32, 84, 436, 1), RULE)
	_time_title = _text(_report, Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_report", "战斗用时"), Rect2(33, 105, 208, 27), 21, FADED_INK)
	_time = _text(_report, "", Rect2(31, 136, 235, 55), 48, INK)
	_time.add_theme_font_override("font", _numbers)
	_stamp = _surface(_report, Rect2(311, 115, 147, 66))
	_stamp.pivot_offset = _stamp.size * 0.5
	_stamp.rotation_degrees = IMPRINT_ANGLE
	_stamp.draw.connect(_draw_stamp)
	_stamp_text = _text(_stamp, "", Rect2(4, 3, 139, 60), 43, _stamp_ink)
	_stamp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_text.add_theme_font_override("font", _display)
	_divider = _rule(_report, Rect2(32, 209, 436, 1), RULE)
	_status = _text(_report, "", Rect2(32, 222, 436, 38), 27, INK)
	_status.add_theme_font_override("font", _display)
	_rewards = _surface(_report, Rect2(32, 268, 436, 194))
	var paper_shadow := _surface(_report, Rect2(Vector2.ZERO, REPORT.size)) # 只有墨盒的投影落在纸面。
	paper_shadow.clip_contents = true
	_stamp_shadow = _surface(paper_shadow, Rect2())
	_stamp_shadow.draw.connect(_draw_stamp_shadow)
	_stamp_shadow.hide()
	_stamp_tool = _surface(_report, Rect2())
	_stamp_tool.draw.connect(_draw_stamp_tool)
	_stamp_tool.hide()

## 左右路由按钮与保存按钮占同一行，只有本回执对应的动作显示。
func _build_actions() -> void:
	_save_action = _button(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "重试保存"), "buttons/action_confirm", ACTIONS, _save)
	_replay_action = _button(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "再次挑战"), "buttons/action_danger", ACTIONS, _go_replay)
	_leave_action = _button(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "回到悬赏"), "buttons/action_confirm", ACTIONS, _go_lobby)
	_town_action = _button(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "回到主城"), "buttons/action_neutral", ACTIONS, _go_town)
	_replay_action.tooltip_text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "重新选择出战阵容")
	_leave_action.tooltip_text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_actions", "查看今日悬赏和首领打法")
	_feedback = _text(_ledger, "", Rect2(ACTIONS.position.x, 556, ACTIONS.size.x, 24), Global.mobile.font_size(17, 19, 20), Color("ffd3ab"))
	_feedback.add_theme_color_override("font_shadow_color", Color("211815"))
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## 按已持久状态更新标题、用时、落印和奖项。未保存状态绝不实例化奖励图标。
func _refresh() -> void:
	var pending := _receipt.is_empty() # 未持久化前无可显示的战果与耗时。
	var victory := bool(_receipt.get("victory", false)) # 只读取回执判定胜负。
	var awarded := bool(_receipt.get("awarded", false)) # 权威资产发放标记。
	var withdrawn := bool(_brief.get("withdrawn", false)) and not victory # 主动撤离与被击败用不同印章。
	_layout_receipt(awarded, pending)
	_time.text = _elapsed_text(int(_receipt.get("elapsed_ms", 0)))
	_status.text = ""
	_rewards.hide()
	if pending:
		_set_stamp(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "待存"), Color("774d2d"))
		_status.text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "保存战果后继续")
	elif awarded:
		_set_stamp(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "首胜"), Color("914039"))
		_status.text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "每日首胜奖励已入账")
		if _books.is_empty() and not _offer.is_empty():
			_build_rewards()
		_rewards.show()
	elif victory:
		_set_stamp(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "告捷"), Color("60502c"))
		_status.text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "今日首胜奖励已领取")
	elif withdrawn:
		_set_stamp(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "撤离"), Color("80512d"))
	else:
		_set_stamp(Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._refresh", "失利"), Color("853d37"))
	_sync_actions()

## [param awarded] 决定是否陈列奖单。[param pending] 隐藏尚无回执的用时。
func _layout_receipt(awarded: bool, pending: bool) -> void:
	var lower := 0.0 if awarded else 239.0 # 单印占据纸张中央，用时退到底部记录栏。
	_time_title.position = Vector2(33, 105 + lower)
	_time.position = Vector2(31, 136 + lower)
	_time_title.visible = not pending
	_time.visible = not pending
	_divider.position.y = 209.0 if awarded else 321.0
	_divider.visible = not pending
	_stamp.position = Vector2(311, 115) if awarded else Vector2(123, 135)
	_stamp.size = Vector2(147, 66) if awarded else Vector2(254, 112)
	_stamp.pivot_offset = _stamp.size * 0.5
	_stamp_tool.size = _stamp.size
	_stamp_tool.pivot_offset = _stamp.pivot_offset
	_stamp_shadow.size = _stamp.size
	_stamp_shadow.pivot_offset = _stamp.pivot_offset
	_stamp_text.position = Vector2(4, 3)
	_stamp_text.size = _stamp.size - Vector2(8, 6)
	_stamp_text.add_theme_font_size_override("font_size", 43 if awarded else 76)
	_status.position.y = 222.0 if awarded else 264.0
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if awarded else HORIZONTAL_ALIGNMENT_CENTER

## 只读取真正发放的数量和仍存在的实际道具 ID。
func _build_rewards() -> void:
	_reward_value(Rect2(0, 0, 207, 43), COIN, Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._build_rewards", "金币"), int(_offer.get("coins", 0)))
	var materials := DailyTrialRewards.material_rewards(_offer) # 与实际到账道具一致。
	for index: int in materials.size(): # 金币之后陈列三种强化材料。
		var row: Dictionary = materials[index] # 实际到账项目。
		var slot: int = index + 1 # 金币占第一格。
		var id: String = str(row.id) # 道具身份。
		var caption: String = DailyTrialDisplayText.item_name(id, str(ItemRegistry.get_item_definition(id).get("name", id))) # 正式品名。
		_reward_value(Rect2(227 * (slot % 2), 44 * floori(slot / 2.0), 209, 43), ItemArt.icon_uri(id), caption, int(row.count))
	_rule(_rewards, Rect2(216, 4, 1, 78), RULE)
	_rule(_rewards, Rect2(0, 89, 436, 1), RULE)
	var ids: Array = _offer.get("books", []) # 真实奖励的书目顺序即一至四阶。
	for index: int in mini(4, ids.size()): # 每阶显示自己的书面与真名。
		_build_book(str(ids[index]), index)

## 在 [param bounds] 放置 [param icon]、[param caption] 和账面数量 [param amount]。
func _reward_value(bounds: Rect2, icon: String, caption: String, amount: int) -> void:
	var tile := _surface(_rewards, bounds) # 图标旁的标签让截图与手柄界面同样可辨。
	Art.image(tile, icon, Vector2(0, 1), Vector2(42, 42))
	_text(tile, caption, Rect2(50, 0, 153, 19), 15, FADED_INK)
	var count := _text(tile, "×" + _group_count(amount), Rect2(50, 18, 153, 25), 24, INK) # 奖励数字不缩略。
	count.add_theme_font_override("font", _numbers)

## 显示第 [param index] 阶的真实书目 [param id]，也能以原生提示查看完整品名。
func _build_book(id: String, index: int) -> void:
	var item := ItemRegistry.get_item_definition(id) # 名称来自本场四个真实物品 ID。
	var button: Button = TipButton.new() # 无标签图标仍保留键盘和读屏语义。
	button.tooltip_text = "%s ×1" % DailyTrialDisplayText.item_name(id, str(item.get("name", id)))
	button.accessibility_name = button.tooltip_text
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", _plate_style(Color("82553c26"), Color("81543f70"), 5))
	button.add_theme_stylebox_override("pressed", _plate_style(Color("82553c3c"), Color("81543fac"), 5))
	button.add_theme_stylebox_override("focus", _plate_style(Color.TRANSPARENT, Color("7a4c35"), 5))
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	_rewards.add_child(button)
	button.position = Vector2(109 * index + 2, 100)
	button.size = Vector2(102, 77)
	button.pressed.connect(_toggle_book_tip.bind(button))
	button.focus_exited.connect(func():
		if _tip_owner == button:
			_dismiss_book_tip())
	_books.append(button)
	var art := _surface(button, Rect2(16, 1, 70, 70)) # 可见格内分帧准备原生合成书皮。
	var fallback := Art.image(art, ItemArt.icon_uri(id), Vector2.ZERO, art.size) # 加载期间显示原生阶位封面。
	var paths := PackedStringArray() # 只请求当前书皮与对应圆章。
	ResourcePaths.inventory_rows(paths, [{"id": id, "category": "promotion_book"}])
	_visual_queue.enqueue(art, paths, func():
		if PromotionVisual.draw(art, id, Rect2(Vector2.ZERO, art.size)):
			fallback.hide(), func(): pass)

## 给 [param caption] 和 [param base] 构造可聚焦木牌；位置由 [param bounds] 决定，[param callback] 为动作。
func _button(caption: String, base: String, bounds: Rect2, callback: Callable) -> Button:
	var button := Art.action_button(_ledger, caption, base, bounds.position, bounds.size, callback) # 焦点为独立描线。
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(24, 25, 28))
	button.add_theme_constant_override("outline_size", 0)
	button.add_theme_stylebox_override("focus", _plate_style(Color.TRANSPARENT, Color("ffe1a6"), 5))
	return button

## 根据回执及回调有效性布置动作并统一锁定。胜利和败退分别突出合理的下一步。
func _sync_actions() -> void:
	var pending := _receipt.is_empty() # 保存时不能离开战场。
	var victory := bool(_receipt.get("victory", false)) # 胜后主操作回悬赏，败后主操作重新选卡。
	var ready := not _busy and not _introducing # 只在纸张稳定且没有路由时响应输入。
	_save_action.visible = pending and _retry.is_valid()
	_replay_action.visible = not pending and not victory and _replay.is_valid()
	_leave_action.visible = not pending and _leave.is_valid()
	_town_action.visible = not pending and _town.is_valid()
	var visible_actions: Array[Button] = [] # 按惯常从左到右放置次要动作和主动作。
	if _town_action.visible:
		visible_actions.append(_town_action)
	if _leave_action.visible:
		visible_actions.append(_leave_action)
	if _replay_action.visible:
		visible_actions.append(_replay_action)
	if _save_action.visible:
		visible_actions.append(_save_action)
	if not visible_actions.is_empty():
		var spacing := 10.0 # 木牌之间保留板面缝隙。
		var width := (ACTIONS.size.x - spacing * (visible_actions.size() - 1)) / visible_actions.size() # 同一行完整覆盖。
		for index: int in visible_actions.size(): # 留给键盘的空间邻接与视觉顺序一致。
			var action := visible_actions[index] # 当前可见的真实操作。
			action.position = ACTIONS.position + Vector2(index * (width + spacing), 0)
			action.size = Vector2(width, ACTIONS.size.y)
	for action: Button in [_save_action, _leave_action, _replay_action, _town_action]: # 禁用包括键盘回车和手柄按钮。
		action.disabled = not ready or not action.visible
	for book: Button in _books: # 转场时也不打开奖励提示。
		book.disabled = not ready

## 优先尝试 [param preferred]，否则聚焦当前可用的主要操作。
func _focus_action(preferred: Button = null) -> void:
	for action: Button in [preferred, _save_action, _replay_action, _leave_action, _town_action]: # 首次出现、重试和失败恢复共用。
		if is_instance_valid(action) and action.visible and not action.disabled:
			action.grab_focus()
			return

## 保存仍失败时保留待存状态，成功时用真实回执替换一次并盖结果印。
func _save() -> void:
	if _busy or _introducing or not _receipt.is_empty() or not _retry.is_valid():
		return
	_busy = true
	_sync_actions()
	var result: Variant = _retry.call() # 原事务重试只允许返回真正的持久回执。
	_busy = false
	if not result is Dictionary or result.is_empty():
		_feedback.text = Global.localization.revision_text("ui.daily_trial.daily_trial_result_dialog._save", "保存仍未成功，请重试。")
		_sync_actions()
		_focus_action(_save_action)
		return
	_receipt = result
	_feedback.text = ""
	_refresh()
	_animate(false)

## 回到悬赏前交给正式切场器。
func _go_lobby() -> void:
	_route(_leave, _leave_action)

## 以本次已提交挑战重新进入选卡。
func _go_replay() -> void:
	_route(_replay, _replay_action)

## 回公告栏前交给正式切场器。
func _go_town() -> void:
	_route(_town, _town_action)

## 由 [param callback] 发起正式路由，[param action] 记录恢复焦点的位置。接受后锁定全部控制。
func _route(callback: Callable, action: Button) -> void:
	if _busy or _introducing or _receipt.is_empty() or not callback.is_valid() or not action.visible:
		return
	_dismiss_book_tip()
	_route_action = action
	_busy = true
	_feedback.text = ""
	_sync_actions()
	if callback.call() != true:
		return_failed()
		return
	if not Global.config_service.optional_rendering_disabled:
		_fold_for_departure()

## 已接纳的操作用同一铰链合上木托。目标未就绪时下方仍是当前棋盘。
func _fold_for_departure() -> void:
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_motion.tween_method(_set_ledger_pitch, _board_pitch, FOLDED, Travel.REPORT_FOLD_SECONDS) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.finished.connect(func():
		_ledger_hinge.hide()
		_ledger_shadow.hide()
		_motion = null)

## 交战已锁定时，沿原来所在的屏幕边缘收起操作和进度。棋盘及战斗实体保留原位。
func _retire_battle_hud() -> void:
	var field := get_parent() as MainGameManager # 只有结束交战的本局战场能提供这些原生控件。
	var hud: CanvasLayer = field.canvas_layer_ui # 结报拥有自己的层，遮罩不随战斗控件离场。
	var card_bar: CardSlotRoot = field.card_slot_root # 卡栏有自己的画布层，和其他战斗控件一起收尾。
	field.suns.hide()
	field.card_manager.card_slot_norm.card_slot_candidate.hide() # 选卡板已退到场外，随卡栏移动时也须保持在场外。
	if Global.config_service.optional_rendering_disabled:
		hud.hide()
		card_bar.hide()
		return
	var retreat := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) \
		.set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for top: Control in [card_bar, hud.get_node("All_UI")]: # 卡栏和菜单从顶部离开。
		retreat.tween_property(top, "position:y", top.position.y - 130.0, 0.21)
	for bottom: Control in [field.level_info, field.coin_bank_label]: # 血条和硬币提示从底部离开。
		retreat.tween_property(bottom, "position:y", bottom.position.y + 112.0, 0.21)
	retreat.chain().tween_callback(hud.hide)
	retreat.parallel().tween_callback(card_bar.hide)

## [param include_ledger] 为真时沿底沿放平木托；重试保存成功只在原托换盖实印。
func _animate(include_ledger: bool) -> void:
	if _motion != null:
		_motion.kill()
	if Global.config_service.optional_rendering_disabled:
		_play_imprint()
		_finish_motion()
		return
	_introducing = true
	_sync_actions()
	_stamp.hide()
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	if include_ledger:
		_set_ledger_pitch(1.26)
		_motion.tween_method(_set_ledger_pitch, 1.26, -0.046, 0.31).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_method(_set_ledger_pitch, -0.046, 0.0, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(_ready_stamp_tool)
	_motion.tween_method(_set_stamp_lift, 1.0, 0.0, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_callback(_land_imprint)
	_motion.tween_interval(0.06)
	_motion.tween_method(_set_stamp_lift, 0.0, 1.0, 0.23).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.finished.connect(_finish_motion)

## 用 [param pitch] 投影刚性板面，底沿固定，顶端在纵向缩短并随高度侧偏。
func _set_ledger_pitch(pitch: float) -> void:
	_board_pitch = pitch
	var plane := Transform2D(Vector2.RIGHT, Vector2(sin(pitch) * 0.19, cos(pitch)), Vector2.ZERO) # 同一幅纸和按钮共享刚体投影。
	plane.origin = REPORT.position + BOARD_HINGE - plane.basis_xform(BOARD_HINGE)
	_ledger_hinge.transform = plane
	_ledger_shadow.queue_redraw()

## 计算木托和棋盘分离时沿光线投出的影子。落定后阴影回到木托底沿。
func _draw_ledger_shadow() -> void:
	var silhouette := PackedVector2Array() # 以画布坐标记录影子的四角。
	for corner: Vector2 in [BOARD_FACE.position, Vector2(BOARD_FACE.end.x, BOARD_FACE.position.y),
			BOARD_FACE.end, Vector2(BOARD_FACE.position.x, BOARD_FACE.end.y)]: # 依照木托面的顺时针顺序构造凸四边形。
		var clearance := maxf(0.0, (BOARD_HINGE.y - corner.y) * sin(_board_pitch)) # 此角到最终纸面的垂直距离。
		silhouette.append(_ledger_hinge.transform * corner + Vector2(-0.15, 0.22) * clearance + Vector2(7, 9))
	var center := (silhouette[0] + silhouette[2]) * 0.5 # 软边由同中心的三层阴影组成。
	for ring: int in range(3, 0, -1): # 外层笔触最宽，同时有两层更靠近木托。
		var contour := PackedVector2Array() # 每一层独立沿对角线扩张，供画布一次绘制。
		for point: Vector2 in silhouette: # 四个顶点均沿从中心出发的方向略向外扩。
			contour.append(point + (point - center).normalized() * float(ring * 5))
		_ledger_shadow.draw_colored_polygon(contour, Color("17121236"))

## 在纸之外拿稳实体印章，然后沿真实接触点下压。
func _ready_stamp_tool() -> void:
	_set_stamp_lift(1.0)
	_stamp_shadow.show()
	_stamp_tool.show()

## [param lift] 从离开纸面的一移至接触的零。实物和影子各自投影，接触时边缘对齐。
func _set_stamp_lift(lift: float) -> void:
	var reach := REPORT.position.y + _stamp.position.y + _stamp.size.y + 52.0 # 抬到屏外再退出，实体始终完整。
	_stamp_tool.position = _stamp.position + Vector2(34.0 * lift, -reach * lift)
	_stamp_tool.scale = Vector2(1.0 + lift * 0.04, 1.0 - lift * 0.27)
	_stamp_tool.rotation_degrees = IMPRINT_ANGLE + lift * 16.0
	_stamp_shadow.position = _stamp.position + Vector2(3.0 + lift * 15.0, 4.0 - reach * lift * 1.06)
	_stamp_shadow.scale = Vector2(1.0 + lift * 0.06, 1.0 - lift * 0.21)
	_stamp_shadow.rotation_degrees = _stamp_tool.rotation_degrees
	_stamp_tool.queue_redraw()
	_stamp_shadow.queue_redraw()

## 印章底面触纸的同一帧落墨，印记留在纸上，继续抬起实物。
func _land_imprint() -> void:
	_stamp.show()
	_play_imprint()

## 完成回执播放结果短音；撤离和待保存只播放纸面反馈。
func _play_imprint() -> void:
	var cue := "page" # 尚无持久结果时不播放代表胜负的声音。
	if not _receipt.is_empty() and not bool(_brief.get("withdrawn", false)):
		cue = "victory" if bool(_receipt.victory) else "defeat"
	RiftUiFeedback.attach(self)
	RiftUiFeedback.cue(self, cue)

## 木托和印文保持在最终位置，并在实物印章退出后恢复本次回执对应的操作。
func _finish_motion() -> void:
	_motion = null
	_set_ledger_pitch(0.0)
	_stamp_tool.hide()
	_stamp_shadow.hide()
	_stamp.show()
	_introducing = false
	_sync_actions()
	_focus_action()

## [param disabled] 为真时立即跳到当前印章的静态状态。
func _on_rendering_changed(disabled: bool) -> void:
	if disabled and _motion != null:
		_motion.kill()
		_finish_motion()

## 在纸面上投下印章底面的三层接触影。
func _draw_stamp_shadow() -> void:
	var bounds := Rect2(Vector2(4, 4), _stamp_shadow.size - Vector2(8, 8)) # 接触时紧贴印文外框。
	_stamp_shadow.draw_rect(bounds.grow(7.0), Color("291b161f"))
	_stamp_shadow.draw_rect(bounds.grow(3.0), Color("291b1635"))
	_stamp_shadow.draw_rect(bounds, Color("291b163c"))

## 木质手柄、压板和浸墨的胶垫构成独立实物，顺序反映其遮挡关系。
func _draw_stamp_tool() -> void:
	var pad := Rect2(Vector2(3, 3), _stamp_tool.size - Vector2(6, 6)) # 与真正印下的外框等宽。
	var lid := Rect2(pad.position + Vector2(-4, -13), pad.size) # 顶板略向来光侧投影，露出胶垫厚度。
	_stamp_tool.draw_rect(pad, Color("492723"))
	_stamp_tool.draw_rect(Rect2(pad.position + Vector2(0, -5), pad.size), Color("5f3928"))
	_stamp_tool.draw_rect(lid, Color("b47e4d"))
	_stamp_tool.draw_rect(lid.grow(-4), Color("96704d"), false, 2.0)
	_stamp_tool.draw_rect(lid, Color("553727"), false, 3.0)
	for stripe: float in [0.23, 0.38, 0.63, 0.76]: # 暖色木板上的连续细纹与手柄分开绘制。
		var grain_y := lid.position.y + lid.size.y * stripe # 每条木纹固定在真实盖面上。
		_stamp_tool.draw_line(Vector2(lid.position.x + 8, grain_y),
			Vector2(lid.end.x - 8, grain_y + 1), Color("633d2759"), 1.1, true)
	var foot := lid.get_center() # 印章的握柄固定在压板的受力中心。
	var width := minf(29.0, lid.size.x * 0.17) # 较小的首胜实物同样保留手柄比例。
	_stamp_tool.draw_set_transform(foot, 0.0, Vector2(width, 1.0))
	_stamp_tool.draw_colored_polygon(PackedVector2Array([
		Vector2(-1.22, 2), Vector2(-1.1, -5), Vector2(-0.62, -17), Vector2(-0.74, -34),
		Vector2(-0.58, -41), Vector2(0.47, -44), Vector2(0.70, -39), Vector2(0.59, -21),
		Vector2(0.86, -11), Vector2(1.16, -2), Vector2(0.95, 6), Vector2(-0.78, 8),
	]), Color("573522"))
	_stamp_tool.draw_colored_polygon(PackedVector2Array([
		Vector2(-0.95, 2), Vector2(-0.68, -10), Vector2(-0.37, -22), Vector2(-0.55, -37),
		Vector2(0.05, -42), Vector2(0.42, -39), Vector2(0.29, -21), Vector2(0.61, -7), Vector2(0.70, 2),
	]), Color("a26a40"))
	_stamp_tool.draw_set_transform(Vector2.ZERO)
	_draw_stamp_cap(foot + Vector2(-width * 0.04, -39.0), Vector2(width * 0.67, 8))

## 用 [param center]、[param radii] 在握柄顶部绘制扁椭圆光面。
func _draw_stamp_cap(center: Vector2, radii: Vector2) -> void:
	var oval := PackedVector2Array() # 光面是随物体投影的闭合轮廓。
	for step: int in range(24): # 24 个顶点足以保持高速动画中的圆顺边缘。
		oval.append(center + Vector2.from_angle(TAU * float(step) / 24.0) * radii)
	_stamp_tool.draw_colored_polygon(oval, Color("d4a168"))
	oval.append(oval[0])
	_stamp_tool.draw_polyline(oval, Color("6d452d"), 1.8, true)

## [param caption] 与 [param color] 同时更换印章字样和印泥。
func _set_stamp(caption: String, color: Color) -> void:
	_stamp_ink = color
	_stamp_text.text = caption
	_stamp_text.add_theme_color_override("font_color", color)
	_stamp.queue_redraw()

## 手工墨线的方形印章。只在战果变化或变换时随纸面重绘。
func _draw_stamp() -> void:
	var outer := Rect2(Vector2(3, 3), _stamp.size - Vector2(6, 6)) # 墨线与旋转控件保留安全边。
	_stamp.draw_rect(outer, Color(_stamp_ink, 0.08))
	_stamp.draw_rect(outer, _stamp_ink, false, 3.0)
	_stamp.draw_rect(outer.grow(-6), Color(_stamp_ink, 0.46), false, 1.0)

## 展开 [param button] 对应的书名，悬停本身仍用原生提示。
func _toggle_book_tip(button: Button) -> void:
	var already_open := _tip_owner == button # 同一图标二次确认收起。
	_dismiss_book_tip()
	if already_open or _busy or _introducing:
		return
	_tip_owner = button
	_book_tip = TipButton.make_tip(button.tooltip_text, _page.theme.default_font)
	_book_tip.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_book_tip.z_index = 3
	_page.add_child(_book_tip)
	_book_tip.reset_size()
	var origin: Vector2 = _page.get_global_transform_with_canvas().affine_inverse() * button.get_global_transform_with_canvas().origin # 换算到逻辑画布坐标。
	_book_tip.position = Vector2(clampf(origin.x + (button.size.x - _book_tip.size.x) * 0.5, 22, DESIGN.x - _book_tip.size.x - 22),
		origin.y - _book_tip.size.y - 5)

## 清除触屏或键盘展开的说明，保留原生悬停。
func _dismiss_book_tip() -> void:
	if is_instance_valid(_book_tip):
		_book_tip.hide()
		_book_tip.queue_free()
	_book_tip = null
	_tip_owner = null

## [param event] 按到提示所属图标之外时先收起说明，随后仍交给目标按钮。
func _input(event: InputEvent) -> void:
	if not is_instance_valid(_tip_owner) or not event.is_pressed():
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var local: Vector2 = _tip_owner.get_global_transform_with_canvas().affine_inverse() * event.position # 判断是否仍按在同一本书。
		if not Rect2(Vector2.ZERO, _tip_owner.size).has_point(local):
			_dismiss_book_tip()

## [param event] 由暂停结报接管，避免取消键或未命中的操作继续送往战场。
func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_cover):
		return
	get_viewport().set_input_as_handled()
	if _busy or _introducing or not event.is_action_pressed(&"ui_cancel") or event.is_echo():
		return
	if is_instance_valid(_tip_owner):
		_dismiss_book_tip()
	elif _leave_action.visible:
		_go_lobby()

## 让实物、文字和输入命中共用同一等比变换，纵横比变化后居中。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_page, DESIGN, 6)
		return
	var ratio := minf(_cover.size.x / DESIGN.x, _cover.size.y / DESIGN.y) # 保持所有按钮在可见区内。
	_page.scale = Vector2.ONE * ratio
	_page.position = (_cover.size - DESIGN * ratio) * 0.5

## 在 [param parent] 的 [param bounds] 创建不抢输入的固定排版表面。
func _surface(parent: Node, bounds: Rect2) -> Control:
	var node := Control.new() # 位置以父画布的逻辑像素计。
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.position = bounds.position
	node.size = bounds.size
	return node

## 在 [param parent] 用 [param fill]、[param border] 和 [param radius] 绘制 [param bounds] 内的底板。
func _panel(parent: Control, bounds: Rect2, fill: Color, border: Color, radius: int) -> void:
	var panel := Panel.new() # 不改变正文、按钮和板面的命中顺序。
	panel.add_theme_stylebox_override("panel", _plate_style(fill, border, radius))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.position = bounds.position
	panel.size = bounds.size

## 用 [param fill]、[param border] 和 [param radius] 建立圆角纸板或焦点描线。
static func _plate_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 透明填色时只保留描边。
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style

## 在 [param parent] 的 [param bounds] 印出 [param color] 的细线。
func _rule(parent: Control, bounds: Rect2, color: Color) -> ColorRect:
	var rule := ColorRect.new() # 线条属于板面，不参与输入。
	rule.color = color
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)
	rule.position = bounds.position
	rule.size = bounds.size
	return rule

## 为 [param parent] 放置 [param bounds] 内的 [param value]，以 [param pixels] 和 [param color] 排印。
func _text(parent: Control, value: String, bounds: Rect2, pixels: int, color: Color) -> Label:
	var label := Art.label(parent, value, bounds.position, bounds.size, pixels, color) # 去掉背包小标签的亮色投影。
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

## 将 [param elapsed_ms] 的持久耗时写为分、秒和十分之一秒，不跨分四舍五入。
static func _elapsed_text(elapsed_ms: int) -> String:
	var tenths := floori(float(maxi(0, elapsed_ms)) / 100.0) # 截取已记录的十分位。
	return "%02d:%02d.%d" % [floori(float(tenths) / 600.0), floori(float(tenths % 600) / 10.0), tenths % 10]

## [param amount] 为真实的整数数量，分组只改变显示。
static func _group_count(amount: int) -> String:
	var digits := str(amount) # 日常经济奖励均为非负数。
	var first := digits.length() % 3 # 首段可能只有一位或两位。
	if first == 0:
		first = 3
	var groups := PackedStringArray([digits.left(first)]) # 金额组间保留可辨的千位分隔。
	for index: int in range(first, digits.length(), 3): # 剩余部分每组三位。
		groups.append(digits.substr(index, 3))
	return ",".join(groups)
