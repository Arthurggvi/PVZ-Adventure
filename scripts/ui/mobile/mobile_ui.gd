## 只管理窗口布局、阅读和手持设备交互偏好。桌面保留原视口与输入，所有业务仍通过原有门面提交。
extends Node

## 在界面比例、文字、安全区或活动窗口变化后通知仍在树内的宿主。
signal layout_changed
## 系统打断输入时供长按、阅读浮层和拖动释放指针。
signal input_interrupted

## 安卓为正式入口。桌面编辑器的隔离预览可以选择同一套排版，发行桌面包忽略环境变量。
var enabled: bool = OS.has_feature("android") or (OS.has_feature("editor") and OS.get_environment("PVZ_PREVIEW_ANDROID_UI") == "1")
## 保留其他触屏平台既有行为，让隔离预览与手机共用战斗输入分支。
var touch: bool = enabled or OS.has_feature("mobile")
## 正文相对手机设计字号的倍率选项，配置保存百分数，不依赖菜单顺序。
const TEXT_STEPS := [100, 115, 130, 150]
## 控件密度与文字大小分开，较大的界面通过重排或滚动适配。
const UI_STEPS := [90, 100, 110, 120]
## 默认给说明文字额外的阅读空间。
const DEFAULT_TEXT := 115
## 由现有配置服务按活动档案读写。
var text_percent := DEFAULT_TEXT
## 常规界面保持推荐的触控布局。
var ui_percent := 100
## 仅用户主动开启后，确认操作才提供短震动。
var haptics := false
## 技能按钮优先靠左，默认仍在右边。实际布置还要避让棋盘和系统遮挡。
var skills_left := false
## 未启用手机排版的宿主仍可使用同一几何公式。
var ui_scale: float:
	get: return ui_percent * 0.01 if enabled else 1.0
## 同一段说明在列表和完整阅读页共用用户选择。
var text_scale: float:
	get: return text_percent * 0.01 if enabled else 1.0
## 统一的显示面，归还给固定战场时不改投影或战斗坐标。
var _surface: CanvasLayer
## 按场景树中仍在场的宿主共享扩展画幅。结算覆盖大厅时，两者都可能还在树内。
const WIDE_GROUP := &"mobile_wide_hosts"
## 延迟到引擎完成窗口和旋转处理之后刷新一遍。
var _refresh_queued := false
## 本次布局使用同一份原生安全区，单位为窗口像素；空矩形表示系统尚未完成布局。
var _native_safe := Rect2i()
## 统一管理说明长按与阅读窗，只有移动端在树内持有。
const TouchReading = preload("res://scripts/ui/mobile/touch_reading.gd")
## 全设备共用一个长按计时器，桌面无需构造。
var reading: TouchReading
## 上次触觉反馈时间，防止连续触摸叠加。
var _last_pulse_ms := -1000
## 仅追踪当前正在编辑的原生输入框，失焦或离场即停止读取系统键盘高度。
var _editing: LineEdit
## 输入面板保持自己的布局逻辑，服务只在高度变化时通知它。
var _keyboard_layout: Callable
## 上一帧系统键盘已占用的原生像素高度。
var _keyboard_height := 0

## 只为移动端安装展示层，不在启动时加载菜单、战斗和美术资产。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if not enabled:
		return
	_surface = preload("res://scripts/ui/mobile/mobile_frame.gd").new()
	add_child(_surface)
	reading = TouchReading.new()
	add_child(reading)
	input_interrupted.connect(reading.cancel)
	get_tree().scene_changed.connect(reading.cancel)
	get_window().size_changed.connect(refresh)
	get_window().dpi_changed.connect(refresh)
	if OS.has_feature("android"):
		_native_safe = DisplayServer.get_display_safe_area()
		# 系统栏动画和左右横屏互换时，Window 的宽高可能完全不变。
		var insets := Timer.new() # 只检查系统遮挡，不为整组窗口创建逐帧回调。
		insets.wait_time = 0.35
		insets.ignore_time_scale = true
		insets.timeout.connect(_check_insets)
		add_child(insets)
		insets.start()
	get_tree().scene_changed.connect(refresh)
	refresh_window_mode()

## 模板在全屏切换和活动恢复时会重设挖孔模式。只在这些时机请求一次，后续布局交给 refresh。
func refresh_window_mode() -> void:
	if enabled and OS.has_feature("android"):
		preload("res://scripts/ui/mobile/android_window.gd").allow_cutout()
	refresh()

## [param owner] 是已入树的扩景宿主。共用原生分组，避免为交叠的页面手工转交窗口。
func use_wide(owner: Node) -> void:
	if not enabled or not is_instance_valid(owner) or not owner.is_inside_tree():
		return
	if owner.tree_exited.is_connected(_release_wide):
		return
	owner.add_to_group(WIDE_GROUP)
	owner.tree_exited.connect(_release_wide, CONNECT_ONE_SHOT)
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	refresh()

## 宿主离树后，Godot 已从组中移除它。只有最后一个宿主退出，才归还固定棋盘画幅。
func _release_wide() -> void:
	if not is_inside_tree() or get_tree().has_group(WIDE_GROUP):
		return
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	refresh()

## 合并同一帧内系统栏、横屏和配置引起的多次刷新。
func refresh() -> void:
	if enabled and is_inside_tree() and not _refresh_queued:
		_refresh_queued = true
		_apply_window.call_deferred()

## 安卓系统栏可能晚于全屏请求完成排版。仅在系统实际改动边距后通知现有布局服务。
func _check_insets() -> void:
	var next := DisplayServer.get_display_safe_area() # 沿用模板提供的系统栏和屏幕挖孔合并结果。
	if next.has_area() and next != _native_safe:
		refresh()

## 窗口已确定实际尺寸后再通知弹窗与功能区，避免用旧变换计算安全区。
func _apply_window() -> void:
	_refresh_queued = false
	if not is_inside_tree() or not is_instance_valid(_surface):
		return
	if OS.has_feature("android"):
		_native_safe = DisplayServer.get_display_safe_area()
	_surface.present(get_tree().has_group(WIDE_GROUP))
	layout_changed.emit()

## 返回视口坐标下的安全布局区。[param inset] 是额外逻辑边距，异常系统值回退完整视口。
func safe_rect(inset: float = 0.0) -> Rect2:
	var view := get_viewport().get_visible_rect() # 此时视口可能是固定棋盘，也可能是可扩展地图。
	var safe := view # 桌面和没有遮挡信息的设备保留整个可见区域。
	if enabled and OS.has_feature("android"):
		var native := Rect2(_native_safe) # 系统返回原生屏幕像素。
		var projection := get_viewport().get_screen_transform() # 由引擎处理窗口位置、留边和 DPI。
		if native.has_area() and not is_zero_approx(projection.determinant()):
			var clipped := view.intersection(projection.affine_inverse() * native) # 不把保留区外的景物当作按钮位置。
			if clipped.has_area():
				safe = clipped
	return safe.grow(-minf(maxf(inset, 0.0), maxf(0.0, minf(safe.size.x, safe.size.y) * 0.5 - 1.0)))

## [param field] 按需使用系统输入法。[param layout] 是按当前窗口重新定位输入行的原有回调。
func watch_keyboard(field: LineEdit, layout: Callable) -> void:
	if enabled and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		field.focus_entered.connect(_start_keyboard.bind(field, layout))
		field.focus_exited.connect(layout)

## [param field] 获得焦点后，输入法可能延后数帧才出现。每次切换均重新通知 [param layout]。
func _start_keyboard(field: LineEdit, layout: Callable) -> void:
	_editing = field
	_keyboard_layout = layout
	_keyboard_height = -1
	set_process(true)

## [param _delta] 不参与计算。输入法动画沿用系统节奏，不推测设备的键盘高度。
func _process(_delta: float) -> void:
	if is_instance_valid(_editing) and _editing.is_visible_in_tree() and _editing.has_focus() and _keyboard_layout.is_valid():
		var height := DisplayServer.virtual_keyboard_get_height() # 系统像素高度仅作变化检测。
		if height != _keyboard_height:
			_keyboard_height = height
			_keyboard_layout.call()
		return
	_editing = null
	_keyboard_layout = Callable()
	set_process(false)

## 返回主视口内可供输入控件使用的底边。无软键盘时返回可见区域高度。
func keyboard_top() -> float:
	var bottom := get_viewport().get_visible_rect().end.y # 可见区不含固定场景的装饰边。
	if not enabled or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return bottom
	var height := DisplayServer.virtual_keyboard_get_height() # 原生像素高度只在输入期间读取。
	if height <= 0:
		return bottom
	# 复用原生窗口已经用于指针的偏移和倍率。
	var local_top := get_window().get_final_transform().affine_inverse() * Vector2(0, get_window().size.y - height)
	return clampf(local_top.y, 0.0, bottom)

## [param host] 取得整个手机界面时临时收回底栏。[param arrange] 仍由组件负责自身的控件排布。
func bind_modal(host: Control, arrange: Callable) -> void:
	if enabled:
		host.set_meta("covers_toolbar", true)
		layout_changed.connect(arrange)

## 为 [param window] 的整个显示周期衬底，滚动、缩放和焦点仍由原生窗口负责。
func shade_window(window: Window) -> void:
	var layer := CanvasLayer.new() # 在游戏与嵌入窗口之间，不截获返回键和外部点击。
	layer.layer = 126
	layer.visible = window.visible
	add_child(layer)
	var shade := ColorRect.new() # 只提升对话和正文的可读性。
	shade.color = Color("120e0a9e")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.visibility_changed.connect(func() -> void:
		if is_instance_valid(layer):
			layer.visible = window.visible)
	window.tree_exiting.connect(layer.queue_free, CONNECT_ONE_SHOT)

## [param dialog] 入树后调用一次。按 [param design] 排版，可指定 [param destructive] 和 [param editor]。
## 桌面保留原生窗口、按钮和调用方既有的居中方式。
func style_dialog(dialog: AcceptDialog, design := Vector2(650, 212), destructive := false, editor: LineEdit = null) -> void:
	if enabled:
		preload("res://scripts/ui/mobile/mobile_dialog.gd").new().attach(dialog, design, destructive, editor)

## 将 [param canvas] 的设计内容放进安全区，保留原动画枢轴。[param design] 不含外部阴影。
## [param margin] 为逻辑留白，[param maximum] 限制放大倍率，返回实际比例用于同步文字与滚动。
func fit(canvas: Control, design: Vector2, margin: float = 10.0, maximum: float = INF) -> float:
	var area := safe_rect(margin) # 顶层画布的父控件与视口对齐。
	var factor := minf(maximum, minf(area.size.x / design.x, area.size.y / design.y)) # 不裁掉整张面板。
	canvas.scale = Vector2.ONE * factor
	canvas.position = area.get_center() - design * (0.5 * factor) - canvas.pivot_offset * (1.0 - factor)
	return factor

## 返回排版字号。桌面沿用 [param desktop]，手机以 [param base] 为基准，叠加玩家的阅读偏好。
## 仅固定宽度按钮和单行读数使用 [param maximum] 封顶，默认 0 代表不限制。
func font_size(desktop: int, base: int, maximum: int = 0) -> int:
	if not enabled:
		return desktop
	var points := roundi(base * text_scale) # 沿用引擎的整数字号，避免同一行字因舍入不同而错位。
	return mini(points, maximum) if maximum > 0 else points

## 从 [param config] 恢复偏好。缺失和非法字段分别回退，桌面端也保留已有移动配置。
func restore(config: ConfigFile) -> void:
	if is_instance_valid(reading):
		reading.cancel()
		reading.dismiss()
	var letters: Variant = config.get_value("mobile", "text_percent", DEFAULT_TEXT) # 旧档没有此项。
	var controls: Variant = config.get_value("mobile", "ui_percent", 100) # 保留整数选项以便未来扩展。
	text_percent = letters if letters is int and letters in TEXT_STEPS else DEFAULT_TEXT
	ui_percent = controls if controls is int and controls in UI_STEPS else 100
	haptics = is_same(config.get_value("mobile", "haptics", false), true)
	skills_left = is_same(config.get_value("mobile", "skills_left", false), true)
	refresh()

## 写入原玩家的 [param config]，不另建存档或跨用户共享设置。
func store(config: ConfigFile) -> void:
	if enabled or text_percent != DEFAULT_TEXT or ui_percent != 100 or haptics or skills_left:
		config.set_value("mobile", "text_percent", text_percent)
		config.set_value("mobile", "ui_percent", ui_percent)
		config.set_value("mobile", "haptics", haptics)
		config.set_value("mobile", "skills_left", skills_left)

## [param letters] 和 [param controls] 为对应百分数，[param vibrate] 开关确认振动。[param left] 控制技能列偏好。
## 通过现有配置门面一次性写盘，失败回滚全部偏好并返回错误码。
func apply_options(letters: int, controls: int, vibrate: bool, left: bool = skills_left) -> Error:
	if not enabled or not letters in TEXT_STEPS or not controls in UI_STEPS:
		return ERR_INVALID_PARAMETER
	var old_letters := text_percent # 写入失败时保留本机上一组设置。
	var old_controls := ui_percent # 面板密度不能独自生效。
	var old_vibrate := haptics # 不在未保存的情况下开启触觉反馈。
	var old_side := skills_left # 技能位置与其他设置按档案整体写入。
	text_percent = letters
	ui_percent = controls
	haptics = vibrate
	skills_left = left
	var result: Error = Global.config_service.save_config() # 与音量、快捷键和研究室设置共用一次完整写入。
	if result != OK:
		text_percent = old_letters
		ui_percent = old_controls
		haptics = old_vibrate
		skills_left = old_side
	else:
		refresh()
		confirm()
	return result

## 系统打断当前操作，撤销根视口里正在移动的控件。由引擎派发拖放结束，不提交落点。
func _cancel_drag() -> bool:
	var view := get_viewport() # 原生背包、战前卡栏和乱流装配都在这个根视口内。
	if not view.gui_is_dragging():
		return false
	view.gui_cancel_drag()
	return true

## 返回键依次释放阅读窗口、拖动和文本编辑状态，没有可收起的输入层时交回原游戏。
func consume_back() -> bool:
	if not enabled or not is_inside_tree():
		return false
	reading.cancel()
	if reading.dismiss() or _cancel_drag():
		return true
	var focus := get_viewport().gui_get_focus_owner() # 按活动焦点处理，避免误关下面的窗口。
	if is_instance_valid(_editing) and _editing.is_visible_in_tree() and _editing.has_focus():
		focus = _editing # 嵌入式对话框有自己的焦点，不能只询问根视口。
	if focus is LineEdit and focus.is_editing():
		focus.unedit()
		focus.release_focus()
	elif focus is TextEdit and DisplayServer.virtual_keyboard_get_height() > 0:
		focus.release_focus()
	else:
		return false
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	return true

## 高频操作和纯浏览不震动，正式安卓端仅在关键确认时调用。
func confirm() -> void:
	if enabled and haptics and OS.has_feature("android"):
		var now := Time.get_ticks_msec() # 真实时间不受战斗倍速影响。
		if now - _last_pulse_ms >= 110:
			_last_pulse_ms = now
			Input.vibrate_handheld(24)

## [param what] 为系统生命周期消息。原档案、音频和战斗计时仍由各自的所有者恢复。
func _notification(what: int) -> void:
	if not enabled or not is_inside_tree():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel_drag()
		input_interrupted.emit()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		refresh_window_mode()
