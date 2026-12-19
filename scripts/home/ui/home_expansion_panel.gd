## 家园扩建面板，显示房间预览、余额及在建进度，只向场景提交玩家意图。
extends Control
class_name HomeExpansionPanel

## 玩家确认支付后，请求开始扩建 [param room]。
signal build_requested(room: StringName)
## 玩家主动收起面板。场景收起时不会再发出请求。
signal dismissed
## 玩家点击常驻施工进度条，请求查看 [param room]。
signal active_requested(room: StringName)
## 相机应在画面右边预留 [param width] 个逻辑像素。
signal inset_changed(width: float)

## 悬浮面板与房间导航的右边距，单位为逻辑像素。
const RIGHT := 22.0
## 进度条与展开面板都紧接在导航下方。
const TOP := 78.0
## 文字主色为暖白，辅助色与家园海绿色按钮一致。
const INK := Color("#fff1d6")
## 次级文案保持与深色底面的对比度。
const MUTED := Color("#aec7b9")
## 暖金色用于施工与购买。
const AMBER := Color("#efc78b")
## 海盐绿用于面板状态和开放提示。
const MINT := Color("#a8e3c4")
## 无法购买及事务反馈的强调色。
const ALERT := Color("#ffc0a2")

## 扩建面板外壳及点击区域。
var _card: PanelContainer
## 面板关闭按钮，可由键盘发现。
var _close: Button
## 详情可在低视口滚动，确认按钮保留在面板底部。
var _scroll: ScrollContainer
## 正在查看的房间名。
var _title: Label
## 区分待扩建、施工中和正在开放的视觉状态。
var _status: Label
## 房间在户型内的简图。
var _plan: RoomPlan
## 扩建价格及标准工期；在建时换成进度。
var _terms: PanelContainer
## 正在施工时显示的进度栏。
var _progress_fields: PanelContainer
## 剩余逻辑时间、时钟异常或待保存提示。
var _clock: Label
## 以 0 至 1 表示的扩建进度。
var _progress: ProgressBar
## 当前玩家可用金币余额。
var _wallet: Label
## 面板内一句关键条件说明。
var _note: Label
## 当前操作的保存或购买反馈，换房时清除。
var _feedback: Label
## 唯一的支付确认入口。
var _buy: Button
## 面板收起时仍可点击的施工摘要。
var _strip: Button
## 摘要中同时标识施工状态和房间身份的文字。
var _strip_title: Label
## 摘要中的剩余时间或异常状态。
var _strip_clock: Label
## 摘要中的施工进度，比例与详情相同。
var _strip_progress: ProgressBar
## 短暂出现的完工通知，只用于显示。
var _toast: PanelContainer
## 完工通知中已开放的房间或数量。
var _toast_text: Label
## 完工通知连续滑入、停留和淡出的动画。
var _toast_motion: Tween
## 完工通知当前可见度，0 为完全退出。
var _toast_reveal := 0.0
## 面板上次打开时持有焦点的入口。
var _return_focus: Control

## 当前正在查看的房间身份。
var _room: StringName
## 已提交到主存档的在建房间，空身份表示没有工程。
var _active_room: StringName
## 已完工的扩建身份，用于阻止房间等待装配时重复购买。
var _unlocked_rooms: Array = []
## 当前余额，负数表示档案不可用。
var _balance := -1
## 剩余逻辑秒数，负数表示时钟不可用，0 表示等候开放。
var _remaining := -1
## 面板目标状态，可与正在播放的动画位置不同。
var _open := false
## 面板连续的位置和可见度，0 收起，1 完全展开。
var _reveal := 0.0
## 面板位移动画，可从任意进度反向。
var _motion: Tween
## 上一次发给相机的右侧预留宽度，单位为逻辑像素。
var _last_inset := 0.0

## 在导航下方组装可点控件，住房画面其余区域保留原手势。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_strip()
	_build_card()
	_build_toast()
	resized.connect(_layout)
	_layout()
	_render()

## 展开 [param room] 的扩建情况。已打开时切换内容，并保留当前位置。
func show_room(room: StringName) -> void:
	if not HomeExpansion.AREAS.has(room):
		return
	if room != _room or not _open:
		_room = room
		_plan.set_room(room)
		show_feedback("")
		_scroll.scroll_vertical = 0
		_render_card()
	if _open:
		return
	_open = true
	_return_focus = get_viewport().gui_get_focus_owner()
	_card.show()
	_close.grab_focus()
	_slide_to(1.0, false)

## 更新 [param balance]（金币），以及 [param active_room] 的 [param remaining]（逻辑秒）。
## 空房间表示没有工程，负余额表示档案不可用；负秒是未知时间，0 等待完工写盘。
## [param unlocked_rooms] 为已保存的开放房间，可能仍在等待场景装配。
func update_state(balance: int, active_room: StringName, remaining: int, unlocked_rooms: Array = []) -> void:
	if _balance == balance and _active_room == active_room and _remaining == remaining and _unlocked_rooms == unlocked_rooms:
		return
	if active_room != _active_room and active_room == _room and is_instance_valid(_feedback):
		show_feedback("")
		_scroll.scroll_vertical = 0
	_balance = balance
	_active_room = active_room
	_remaining = remaining
	if _unlocked_rooms != unlocked_rooms:
		_unlocked_rooms = unlocked_rooms.duplicate()
	if is_node_ready():
		_render()

## 在当前卡片中显示 [param message]。传空字符串时隐藏反馈。
func show_feedback(message: String) -> void:
	_feedback.text = message
	_feedback.visible = not message.is_empty()
	if _feedback.visible and _open:
		_scroll.call_deferred("ensure_control_visible", _feedback)

## 收起详情。[param immediate] 用于场景切换前立即复原保留空间。
func dismiss(immediate := false) -> void:
	if not _open and not immediate:
		return
	_open = false
	_slide_to(0.0, immediate)

## 返回详情的目标显示状态。退出动画继续拦住其所覆盖的手势。
func is_open() -> bool:
	return _open

## 判断视口中的 [param point] 是否被卡片或进度条占用。
func covers(point: Vector2) -> bool:
	return (_card.is_visible_in_tree() and _card.get_global_rect().has_point(point)) or (
		_strip.is_visible_in_tree() and _strip.get_global_rect().has_point(point))

## 显示 [param room] 的完工通知；[param count] 大于 1 时合并为一条提示。
func show_notice(room: StringName, count := 1) -> void:
	if is_instance_valid(_toast_motion):
		_toast_motion.kill()
	_toast_text.text = Global.localization.revision_text("ui.home.home_expansion_panel.show_notice", "%d 个房间现已开放") % count if count > 1 else Global.localization.revision_text("ui.home.home_expansion_panel.show_notice", "%s现已开放") % _room_name(room)
	_toast.show()
	_toast_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_motion.tween_method(_set_toast_reveal, _toast_reveal, 1.0, .28)
	_toast_motion.tween_interval(3.6)
	_toast_motion.tween_method(_set_toast_reveal, 1.0, 0.0, .30).set_ease(Tween.EASE_IN)
	_toast_motion.tween_callback(_toast.hide)

## 本地点击关闭键，通知场景复原选中房间。
func _request_dismiss() -> void:
	if _open:
		dismiss()
		dismissed.emit()

## 支付只有一个确认入口，由事务层核对真实余额和在建状态。
func _request_build() -> void:
	if _open and not _buy.disabled:
		build_requested.emit(_room)

## 向场景发出从施工摘要展开详情的请求。
func _request_active() -> void:
	if not _open and not _active_room.is_empty():
		active_requested.emit(_active_room)

## 动画可从途中继续到 [param endpoint]，[param immediate] 直接落位。
func _slide_to(endpoint: float, immediate: bool) -> void:
	if is_instance_valid(_motion):
		_motion.kill()
	if immediate:
		_set_reveal(endpoint)
		_finish_slide()
		return
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_reveal, _reveal, endpoint, .26 * maxf(.45, absf(endpoint - _reveal)))
	_motion.tween_callback(_finish_slide)

## 收起后释放控件，并将键盘焦点归还可见的原入口。
func _finish_slide() -> void:
	if _open:
		return
	var current_focus := get_viewport().gui_get_focus_owner() # 若已点其他控件则保留新焦点。
	var return_focus := current_focus != null and _card.is_ancestor_of(current_focus) # 判断要不要归还键盘焦点。
	_card.hide()
	if return_focus and is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null

## [param reveal] 为面板滑入比例。尺寸变化时沿用当前比例。
func _set_reveal(reveal: float) -> void:
	_reveal = reveal
	_layout()

## [param reveal] 为完工通知滑入进度。
func _set_toast_reveal(reveal: float) -> void:
	_toast_reveal = reveal
	_layout_toast()

## 按窗口宽度调整表面，并与相机共享正在露出的空间。
func _layout() -> void:
	var width := minf(maxf(1.0, size.x - RIGHT * 2.0), clampf(size.x * .32, 244.0, 340.0)) # 导航和详情同靠右。
	var height := clampf(size.y - TOP - 14.0, 1.0, 410.0) # 低窗口下允许详情滚动。
	if Global.mobile.enabled:
		width = clampf(size.x * 0.34 * Global.mobile.ui_scale, 356.0, 430.0)
		height = minf(510.0, size.y - TOP - 12.0)
	var inset := (width + RIGHT) * _reveal # 与可见边缘同步，不让相机先跳到端点。
	_card.position = Vector2(size.x - inset, TOP)
	_card.size = Vector2(width, height)
	_card.modulate.a = smoothstep(0.0, .82, _reveal)
	_strip.position = Vector2(size.x - width - RIGHT, TOP)
	_strip.size = Vector2(width, 51.0)
	_sync_strip()
	_layout_toast()
	if not is_equal_approx(inset, _last_inset):
		_last_inset = inset
		inset_changed.emit(inset)

## 完工通知在底部独立运动，不影响镜头或世界点击。
func _layout_toast() -> void:
	var width := minf(250.0, maxf(1.0, size.x - RIGHT * 2.0)) # 保持窄窗口内可读。
	_toast.size = Vector2(width, 64.0)
	_toast.position = Vector2(size.x - width - RIGHT, size.y - 83.0 + (1.0 - _toast_reveal) * 13.0)
	_toast.modulate.a = _toast_reveal

## 常驻摘要在面板离开时渐入，重开面板时让出交互区。
func _sync_strip() -> void:
	_strip.visible = not _active_room.is_empty() and _reveal < .25
	_strip.modulate.a = 1.0 - smoothstep(0.0, .25, _reveal)

## 将当前档案投影到详情与施工摘要。
func _render() -> void:
	if not _room.is_empty():
		_render_card()
	if not _active_room.is_empty():
		_strip_title.text = "%s · %s" % [Global.localization.revision_text("ui.home.home_expansion_panel._render", "正在开放") if _remaining == 0 else Global.localization.revision_text("ui.home.home_expansion_panel._render", "施工中"), _room_name(_active_room)]
		_strip_clock.text = _time_text(_remaining)
		_strip_progress.value = _construction_progress()
		_strip.tooltip_text = Global.localization.revision_text("ui.home.home_expansion_panel._render", "%s · %s\n查看扩建进度") % [_room_name(_active_room), _strip_clock.text]
		_strip.accessibility_name = _strip_title.text + Global.localization.revision_text("ui.home.home_expansion_panel._render", "，查看扩建进度")
		_strip.accessibility_description = _strip_clock.text
	_sync_strip()

## 刷新当前房间的条款、状态、钱袋与可点条件。
func _render_card() -> void:
	var building := _room == _active_room # 就算时钟故障也继续保留在建身份。
	var mounting := String(_room) in _unlocked_rooms # 已保存完工，但对应场景可能尚在后台装配。
	var opening := mounting or (building and _remaining == 0) # 房间真正可进入后再退出进度界面。
	var showing_progress := building or mounting # 从施工一直显示进度到正式交接。
	var purchase_focused := showing_progress and _buy.has_focus() # 确认后把焦点移到仍可见的操作。
	_title.text = _room_name(_room)
	_status.text = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "正在开放") if opening else (Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "施工中") if building else Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "待扩建"))
	_status.add_theme_color_override("font_color", MINT if opening else AMBER)
	_terms.visible = not showing_progress
	_progress_fields.visible = showing_progress
	_clock.text = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "正在装配") if mounting else _time_text(_remaining)
	_progress.value = 1.0 if mounting else _construction_progress()
	_wallet.text = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "余额暂不可用") if _balance < 0 else Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "%s 金币") % _money(_balance)
	_wallet.tooltip_text = _wallet.text
	_buy.text = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "确认开工")
	_buy.accessibility_name = _buy.text
	_buy.visible = not showing_progress
	_buy.disabled = showing_progress or _balance < HomeExpansion.COST or _remaining < 0 or not _active_room.is_empty()
	var reason := "" # 无法开工时也给出下一步可理解的原因。
	if not showing_progress and not _active_room.is_empty():
		reason = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "请等%s完工") % _room_name(_active_room)
	elif not showing_progress and _balance < 0:
		reason = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "存档不可用")
	elif _remaining < 0:
		reason = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "等待时钟同步")
	elif not showing_progress and _balance < HomeExpansion.COST:
		reason = Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "还差 %s 金币") % _money(HomeExpansion.COST - _balance)
	_note.visible = not reason.is_empty()
	_note.text = reason
	_note.add_theme_color_override("font_color", ALERT if _buy.disabled and not showing_progress else MUTED)
	_buy.tooltip_text = reason if _buy.disabled else Global.localization.revision_text("ui.home.home_expansion_panel._render_card", "一次扩建一间，离线计时")
	_buy.accessibility_description = _buy.tooltip_text
	if purchase_focused:
		_close.grab_focus()

## 施工进度仅为展示；时钟不可用时不填充进度条。
func _construction_progress() -> float:
	return clampf(1.0 - float(_remaining) / float(HomeExpansion.DURATION), 0.0, 1.0) if _remaining >= 0 else 0.0

## 设置扩建卡片的标题、滚动详情及独立购买按钮。
func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = &"ExpansionCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var surface := _surface(Color("#152e2ef7"), Color("#6b9482"), 15, 14.0) # 沿用导航底色，增加可读的描边。
	surface.shadow_color = Color("#07151480")
	surface.shadow_size = 10
	surface.shadow_offset = Vector2(0, 4)
	_card.add_theme_stylebox_override("panel", surface)
	add_child(_card)
	var column := VBoxContainer.new() # 确认键保持可见，详情单独滚动。
	column.add_theme_constant_override("separation", 10)
	_card.add_child(column)
	var header := HBoxContainer.new() # 主题名称和键盘可访问的关闭按钮。
	column.add_child(header)
	var section := _label(Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "家园扩建"), 18, MINT) # 此标题与具体房间名称各自承担导航语义。
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(section)
	_close = _button("", false, true)
	_close.tooltip_text = Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "收起扩建详情")
	_close.accessibility_name = _close.tooltip_text
	_close.pressed.connect(_request_dismiss)
	header.add_child(_close)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	column.add_child(_scroll)
	var details := VBoxContainer.new() # 从房间身份、图示到价格和当前余额依次展示。
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 9)
	_scroll.add_child(details)
	var room_heading := HBoxContainer.new() # 状态和房间放在一行，便于对照上方图标。
	_title = _label("", 28, INK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_heading.add_child(_title)
	_status = _label("", 17, AMBER)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	room_heading.add_child(_status)
	details.add_child(room_heading)
	var drawing := _well(details, 4.0) # 简图有自己的边界，滚动时与条款组保持分隔。
	_plan = RoomPlan.new()
	_plan.custom_minimum_size.y = 92.0
	_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawing.add_child(_plan)
	_terms = _well(details)
	var terms_row := HBoxContainer.new() # 用一行明确区分金额和工期。
	terms_row.add_theme_constant_override("separation", 13)
	_terms.add_child(terms_row)
	_add_term(terms_row, Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "费用"), Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "%s 金币") % _money(HomeExpansion.COST))
	_add_term(terms_row, Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "工期"), Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "%d 小时") % floori(float(HomeExpansion.DURATION) / 3600.0))
	_progress_fields = _well(details)
	var progress_column := VBoxContainer.new() # 剩余时间和进度条共用一块表面。
	progress_column.add_theme_constant_override("separation", 5)
	_progress_fields.add_child(progress_column)
	_clock = _label("", 22, AMBER)
	progress_column.add_child(_clock)
	_progress = _bar(6.0)
	progress_column.add_child(_progress)
	var wallet_row := HBoxContainer.new() # 钱包余额在展开详情中始终可见。
	wallet_row.add_theme_constant_override("separation", 9)
	wallet_row.add_child(_label(Global.localization.revision_text("ui.home.home_expansion_panel._build_card", "余额"), 17, MUTED))
	_wallet = _label("", 18, INK)
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wallet.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_wallet.mouse_filter = Control.MOUSE_FILTER_PASS
	wallet_row.add_child(_wallet)
	details.add_child(wallet_row)
	_note = _label("", 17, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_note)
	_feedback = _label("", 17, ALERT)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_feedback)
	_feedback.hide()
	_buy = _button("", true)
	_buy.custom_minimum_size.y = 54.0 if Global.mobile.enabled else 44.0
	_buy.pressed.connect(_request_build)
	column.add_child(_buy)
	_card.hide()

## 构建与扩建详情共用状态的轻量施工入口。
func _build_strip() -> void:
	_strip = _button("", false)
	_strip.name = &"ConstructionStatus"
	_strip.pressed.connect(_request_active)
	add_child(_strip)
	var content := VBoxContainer.new() # 整块摘要都可以点击，内部文字不夺取焦点。
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 12.0
	content.offset_right = -12.0
	content.offset_top = 6.0
	content.offset_bottom = -7.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 5)
	var row := HBoxContainer.new() # 将会变化的倒计时贴着右边缘。
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_strip_title = _label("", 15, INK)
	_strip_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_strip_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip_clock = _label("", 15, AMBER)
	row.add_child(_strip_title)
	row.add_child(_strip_clock)
	content.add_child(row)
	_strip_progress = _bar(4.0)
	content.add_child(_strip_progress)
	_strip.hide()

## 完工提示保持简短，不中断原有操作。
func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.name = &"ExpansionFinished"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_stylebox_override("panel", _surface(Color("#173831f5"), Color("#83bca2"), 12, 10.0))
	add_child(_toast)
	var content := VBoxContainer.new() # 结束提示和新开放房间分别排在两行。
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 2)
	content.add_child(_label(Global.localization.revision_text("ui.home.home_expansion_panel._build_toast", "扩建完成"), 15, MINT))
	_toast_text = _label("", 18, INK)
	content.add_child(_toast_text)
	_toast.add_child(content)
	_toast.hide()

## 为 [param parent] 添加一组条款标签及 [param caption]、[param value]。
func _add_term(parent: HBoxContainer, caption: String, value: String) -> void:
	var column := VBoxContainer.new() # 两项条款各自对齐，金额保留完整。
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	parent.add_child(column)
	column.add_child(_label(caption, 17, MUTED))
	column.add_child(_label(value, 19, AMBER))

## 在 [param parent] 中添加有 [param padding] 像素内边距的数据底板。
func _well(parent: VBoxContainer, padding := 8.0) -> PanelContainer:
	var panel := PanelContainer.new() # 较暗的数据组衬出暖白标题和琥珀数字。
	panel.add_theme_stylebox_override("panel", _surface(Color("#102625"), Color("#355a51"), 9, padding))
	parent.add_child(panel)
	return panel

## 返回字号为 [param font_size]、颜色为 [param ink] 的非交互文字。
func _label(text: String, font_size: int, ink: Color) -> Label:
	var label := Label.new() # 保留宿主家园主题字体。
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", Global.mobile.font_size(font_size, maxi(17, font_size), maxi(21, font_size)))
	label.add_theme_color_override("font_color", ink)
	return label

## 原生按钮有清楚的悬停和键盘反馈，[param primary] 为一次支付的主操作。
func _button(caption: String, primary: bool, close_icon := false) -> Button:
	var button: Button = HomeCloseButton.new() if close_icon else Button.new() # 使用标准触摸和键盘行为。
	var normal := AMBER if primary else Color("#203d38") # 支付动作使用唯一实心琥珀主色。
	var hover := Color("#ffdfab") if primary else Color("#2b4e45") # 光标经过时加亮表面。
	var pressed := Color("#d7ac73") if primary else Color("#365e51") # 按下时有独立视觉反馈。
	var caption_ink := Color("#233b34") if primary else INK # 保持暖亮背景上的文字对比。
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(18, 19, 22))
	button.add_theme_color_override("font_color", caption_ink)
	button.add_theme_color_override("font_hover_color", caption_ink)
	button.add_theme_color_override("font_focus_color", caption_ink)
	button.add_theme_color_override("font_pressed_color", caption_ink)
	button.add_theme_color_override("font_disabled_color", Color("#abc0b5"))
	button.add_theme_stylebox_override("normal", _surface(normal, normal.lightened(.14), 8, 2.0))
	button.add_theme_stylebox_override("hover", _surface(hover, hover.lightened(.25), 8, 2.0))
	button.add_theme_stylebox_override("pressed", _surface(pressed, pressed.lightened(.18), 8, 2.0))
	button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("disabled", _surface(Color("#263d38"), Color("#506c60"), 8, 2.0))
	return button

## 以 [param height] 个逻辑像素显示 0 至 1 的施工进度。
func _bar(height: float) -> ProgressBar:
	var bar := ProgressBar.new() # 进度旁另有清楚的文字时间，不用默认百分比。
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size.y = height
	bar.add_theme_stylebox_override("background", _surface(Color("#39524a"), Color("#39524a"), 5))
	bar.add_theme_stylebox_override("fill", _surface(AMBER, AMBER, 5))
	return bar

## 创建具有 [param fill]、[param edge]、[param radius] 和 [param padding] 的圆角表面。
func _surface(fill: Color, edge: Color, radius: int, padding := 0.0) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new() # 各状态保留自己的可修改样式。
	surface.bg_color = fill
	surface.border_color = edge
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(radius)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: # 数据组四边采用相同内边距。
		surface.set_content_margin(side, padding)
	return surface

## 返回 [param id] 的菜单显示名称。
func _room_name(id: StringName) -> String:
	return HomeDisplayText.room_name(id)

## 将非负金币 [param amount] 按千位分组，避免金额缩写。
func _money(amount: int) -> String:
	var digits := str(amount) # 以原始整数格式显示，避免浮点精度损失。
	var text := "" # 从左向右保留所有数字。
	for index: int in digits.length(): # 每个三位组与前一组用逗号分隔。
		if index > 0 and (digits.length() - index) % 3 == 0:
			text += ","
		text += digits[index]
	return text

## 按 [param seconds] 显示精确倒计时。零秒及负数用可读状态解释。
func _time_text(seconds: int) -> String:
	if seconds <= 0:
		return Global.localization.revision_text("ui.home.home_expansion_panel._time_text", "正在保存") if seconds == 0 else Global.localization.revision_text("ui.home.home_expansion_panel._time_text", "时钟待恢复")
	return "%02d:%02d:%02d" % [floori(float(seconds) / 3600.0), floori(float(seconds) / 60.0) % 60, seconds % 60]


## 用实际房间边界绘制小比例户型，不预先加载尚未开放的 3D 模型。
class RoomPlan extends Control:
	## 当前高亮房间身份；阁楼拥有独立楼层。
	var _room: StringName

	## 只在查看 [param room] 时刷新对应房间的轮廓。
	func set_room(room: StringName) -> void:
		_room = room
		queue_redraw()

	## 绘制基于实际占地的网格与各房间边界。
	func _draw() -> void:
		if _room.is_empty():
			return
		var rooms: Array[StringName] = [HomeStarterLayout.LIVING_ID,
			&"living_wing", &"kitchen_dining", &"bedroom", &"bathroom"] # 阁楼与楼下分开绘制。
		if _room == &"attic":
			rooms.assign([&"attic"])
		var bounds := HomeStarterLayout.footprint(rooms[0]) # 所有房间共用同一个米制缩放比例。
		for id: StringName in rooms: # 包含完整户型的边界。
			bounds = bounds.merge(HomeStarterLayout.footprint(id))
		var scale_px := maxf(1.0, minf((size.x - 34.0) / bounds.size.x, (size.y - 14.0) / bounds.size.y)) # 预留草图边距。
		var origin := (size - bounds.size * scale_px) * .5 - bounds.position * scale_px # 居中对齐所有房间。
		var grid := Color("#3968604d") # 浅格线为图示提供尺寸参照。
		for x: int in range(10, int(size.x) - 9, 12): # 横纵采用相同的像素网格。
			draw_line(Vector2(x, 6), Vector2(x, size.y - 6), grid, 1.0)
		for y: int in range(10, int(size.y) - 5, 12): # 两端留出边缘空隙。
			draw_line(Vector2(9, y), Vector2(size.x - 9, y), grid, 1.0)
		for id: StringName in rooms: # 先绘制其余房间，保证高亮边缘不被盖住。
			if id != _room:
				_draw_room(HomeStarterLayout.footprint(id), origin, scale_px, false)
		_draw_room(HomeStarterLayout.footprint(_room), origin, scale_px, true)

	## 把 [param footprint] 以 [param scale_px] 转为像素并绘于 [param origin]，仅 [param featured] 用暖金高亮。
	func _draw_room(footprint: Rect2, origin: Vector2, scale_px: float, featured: bool) -> void:
		var rect := Rect2(origin + footprint.position * scale_px, footprint.size * scale_px).grow(-1.3) # 留出结构接缝。
		draw_rect(rect, Color("#81633b") if featured else Color("#214742"))
		draw_rect(rect, Color("#f1d098") if featured else Color("#548173"), false, 1.2)
		if featured and rect.size.x > 9.0 and rect.size.y > 9.0:
			draw_rect(rect.grow(-3.5), Color("#f1d09862"), false, 1.0)
			draw_circle(rect.get_center(), 2.2, Color("#ffe4ad"), true, -1.0, true)
