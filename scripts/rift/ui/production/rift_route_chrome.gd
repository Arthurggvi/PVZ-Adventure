## 推进页的边角工具与常驻状态，暂停仍由同一临时层管理。
extends Control
class_name RiftRouteChrome

## 暂停层显隐同步约束底层牌的键盘和触摸输入。
signal overlay_changed(open: bool)
## [param active] 鼠标是否停在背包图标上；只改变袋体试提，不发送开包命令。
signal bag_hovered(active: bool)

## 与牌桌整层同进同出的一行进度和资源读数。
const RouteStatus := preload("res://scripts/rift/ui/production/rift_route_status.gd")

## 原控制器的意图入口，不拥有游戏业务。
var _requested: Callable
## 已保存快照，用于判断暂停中的结束资格。
var _state: RiftRunState
## 独立的路线刻度和资源读数。
var _status: RouteStatus
## 可同步禁用的边角按钮。
var _buttons: Array[Button] = []
## 仅工具悬停时出现的短名称。
var _tooltip: Label
## 主动展开的暂停菜单。
var _overlay: Control
## 保存与动画期间不接受工具操作。
var _locked: bool = false
## 需要先收起试炼册时接管暂停操作，返回是否已接管。
var before_pause: Callable

## [param state] 已保存快照，[param requested] 控制器意图，[param tools_only] 战斗准备页只显示桌角工具。
func setup(state: RiftRunState,requested: Callable,tools_only: bool=false) -> void:
	_state = state
	_requested = requested
	size = RiftRouteConfig.DESIGN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not tools_only:
		RiftRouteConfig.caption(self,"时空乱流",Vector2(166 if Global.mobile.enabled else 154,62),Vector2(300,60),Global.mobile.font_size(30,36,42))
		_status = RouteStatus.new()
		add_child(_status)
		_status.setup(state)
	_tool("back",Vector2(105,88),"返回城镇",_send.bind("exit"))
	_tool("pause",Vector2(1805,88),"暂停",toggle_pause)
	_tool("bag",Vector2(108,970),"背包",_send.bind("inventory"))
	_tool("trial",Vector2(183,970),"试炼",_send.bind("contracts"))
	_tooltip = RiftRouteConfig.caption(self,"",Vector2.ZERO,Vector2(240,48),24)
	_tooltip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tooltip.hide()

## [param state] 起手选择完成后，用真实路线更新常驻状态。
func update_state(state: RiftRunState) -> void:
	_state = state
	if _status!=null:
		_status.update_state(state)

## [param key] 图标，[param center] 中心，[param title] 悬停名称，[param action] 明确的原生操作。
func _tool(key: String,center: Vector2,title: String,action: Callable) -> void:
	var button := Button.new() # 大于图形的命中区，避免小图标难点中。
	button.position = center-Vector2(36,36)
	button.size = Vector2(72,72)
	button.icon = RiftRouteConfig.icon(key)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",42)
	if Global.mobile.enabled:
		var edge := clampf(108.0 * Global.mobile.ui_scale,104.0,120.0) # 顶端工具占约 60 逻辑像素。
		button.size = Vector2.ONE * edge
		button.position = center - button.size*.5
		button.add_theme_constant_override("icon_max_width",67)
		if key == "bag" or key == "trial":
			# 手机没有悬停提示，保留书桌线描图标并补齐可读名称。
			button.text = title
			button.add_theme_color_override("font_color",RiftRouteConfig.INK)
			button.add_theme_font_override("font",RiftRouteConfig.font())
			button.add_theme_font_size_override("font_size",Global.mobile.font_size(24,34,41))
			button.size = Vector2(202,edge)
			button.position = Vector2(62 if key == "bag" else 285,center.y-edge*.5)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style: String in ["normal","hover","pressed","disabled"]: # 静止时不生成背景容器。
		button.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new() # 只给键盘焦点一个低对比细轮廓。
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("8b899e")
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(4)
	button.add_theme_stylebox_override("focus",focus)
	add_child(button)
	_buttons.append(button)
	button.pressed.connect(action)
	button.accessibility_name = title
	if Global.mobile.enabled:
		return
	if key == "bag":
		button.mouse_entered.connect(_bag_hover.bind(true))
		button.mouse_exited.connect(_bag_hover.bind(false))
	else:
		button.mouse_entered.connect(_show_tip.bind(title,center))
		button.focus_entered.connect(_show_tip.bind(title,center))
		button.mouse_exited.connect(_hide_tip)
		button.focus_exited.connect(_hide_tip)

## [param active] 入口的真实悬停状态；暂停或提交期间阻止重新提包。
func _bag_hover(active: bool) -> void:
	bag_hovered.emit(active and not _locked and not is_instance_valid(_overlay))

## [param value] 短名称，[param center] 对应工具位置，提示不覆盖主牌面。
func _show_tip(value: String,center: Vector2) -> void:
	if _locked or not is_instance_valid(_tooltip): return
	_tooltip.text = value
	_tooltip.position = Vector2(clampf(center.x-120,28,1650),center.y-84 if center.y>900 else center.y+47)
	_tooltip.show()

## 离开工具后恢复静止页面。
func _hide_tip() -> void:
	if is_instance_valid(_tooltip): _tooltip.hide()

## [param command] 原有控制器命令，关闭工具提示后发出。
func _send(command: String) -> void:
	if _locked: return
	close_popover()
	_requested.call(command,"",{})

## [param locked] 同步锁定所有工具，避免翻牌中打开另一个页面。
func set_locked(locked: bool) -> void:
	_locked = locked
	for button: Button in _buttons: # 不留下可聚焦的禁用操作。
		button.disabled = locked
		button.focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	_hide_tip()
	if locked:
		bag_hovered.emit(false)
		close_popover()

## 关闭临时层；返回是否确实关闭了一层，供取消键处理。
func close_popover() -> bool:
	if not is_instance_valid(_overlay): return false
	remove_child(_overlay)
	_overlay.queue_free()
	_overlay = null
	for button: Button in _buttons: # 恢复工具，提交期间仍保持锁定。
		button.disabled = _locked; button.focus_mode = Control.FOCUS_NONE if _locked else Control.FOCUS_ALL
	overlay_changed.emit(false)
	return true

## 打开或关闭暂停菜单；仅提供已有保存返回与结束入口。
func toggle_pause() -> void:
	if _locked: return
	if before_pause.is_valid() and bool(before_pause.call(toggle_pause)): return
	if close_popover(): return
	var panel: Panel = _pause_panel() # 主动展开的轻量操作层。
	_menu_row(panel,"继续旅程",22,close_popover).grab_focus()
	_menu_row(panel,"保存并返回",82,_send.bind("exit"))
	_menu_row(panel,"指南",142,_send.bind("guide"))
	if RiftRunFlow.can_retire(_state):
		panel.size.y=290
		_menu_row(panel,"结束旅程",202,_confirm_retirement)

## 确认画面留在当前暂停层。取消会交还路线输入，确认才请求保存终局。
func _confirm_retirement() -> void:
	close_popover()
	var panel: Panel = _pause_panel() # 延续当前菜单的坐标和输入遮罩。
	RiftRouteConfig.caption(panel,"按目前成绩结算，\n本局将不可继续。",Vector2(26,19),Vector2(308,82),22)
	_menu_row(panel,"取消",103,close_popover).grab_focus()
	_menu_row(panel,"确认结算",158,_send.bind("retire_confirmed"))

## 暂停和确认共用同一屏幕位置。背景点击关闭当前面板。
func _pause_panel() -> Panel:
	_hide_tip()
	_overlay = Control.new()
	_overlay.size = RiftRouteConfig.DESIGN
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.z_index = 100
	_overlay.focus_mode = Control.FOCUS_ALL
	add_child(_overlay)
	for button: Button in _buttons: # 暂停层不能通过Tab穿回背景工具。
		button.disabled = true; button.focus_mode = Control.FOCUS_NONE
	_overlay.grab_focus()
	bag_hovered.emit(false)
	overlay_changed.emit(true)
	_overlay.gui_input.connect(_outside)
	var panel := Panel.new() # 暂停菜单落在右上角，轨迹仍居中可见。
	panel.position = Vector2(1465,150)
	if Global.mobile.enabled:
		panel.scale = Vector2.ONE * clampf(1.65*Global.mobile.ui_scale,1.58,1.78)
		panel.position = Vector2(1850.0-360.0*panel.scale.x,160.0)
	panel.size = Vector2(360,230)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var skin := StyleBoxFlat.new() # 无胶囊圆角，少量阴影建立归属。
	skin.bg_color = Color(0.09,0.13,0.11,0.96)
	skin.set_corner_radius_all(3)
	skin.shadow_color = Color(0,0,0,0.22)
	skin.shadow_size = 14
	panel.add_theme_stylebox_override("panel",skin)
	_overlay.add_child(panel)
	return panel

## [param event] 暂停菜单外的点击或触摸关闭该菜单。
func _outside(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed): close_popover()

## [param parent] 菜单宿主，[param title] 文案，[param y] 行位置，[param action] 操作。返回可设置焦点的按钮。
func _menu_row(parent: Node,title: String,y: float,action: Callable) -> Button:
	var button := Button.new() # 菜单行仅用文字响应，不另套胶囊。
	button.text = title
	button.position = Vector2(26,y)
	button.size = Vector2(308,54)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_override("font",RiftRouteConfig.font())
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(25,24,27))
	for style: String in ["normal","hover","pressed","focus"]: # 保留文字焦点而不叠装饰框。
		button.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	button.add_theme_color_override("font_color",RiftRouteConfig.INK)
	button.add_theme_color_override("font_hover_color",Color("f1f1de"))
	parent.add_child(button)
	button.pressed.connect(action)
	return button
