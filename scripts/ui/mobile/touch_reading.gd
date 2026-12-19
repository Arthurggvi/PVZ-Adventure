## 手持端的说明阅读入口。只挂在显式声明的只读内容或选择项，不抢接购买、种植和删除。
extends Node

## 同一手势只安排一次长按，使用真实时间避免战斗倍速影响。
var _delay := Timer.new()
## 按下的原控件，离树或不可见时不得打开旧说明。
var _source: Control
## 只在长按成立时从原界面读取最新内容。
var _request: Callable
## 起点使用折射和控件缩放之前的主视口坐标，取消按压时只会经过一次原有映射。
var _origin := Vector2.ZERO
## 折射后的鼠标事件保留原点的元数据键。普通窗口无需了解战场脚本。
var _physical_key: StringName
## 触点索引，-1 代表鼠标或尚未收到真实触点的模拟鼠标。
var _finger := -1
## 取消长按前的按压时使用原设备编号，以便引擎匹配触点。
var _device := 0
## 多点手势取消时，第二指随后到达的 GUI 按下事件也不能重新计时。
var _blocked_frame := -1
## 同一时刻只保留一个可关闭的说明窗口。
var _popup: PopupPanel

## 启动后保持空闲，直到收到主动登记控件的按下事件。
func _ready() -> void:
	_delay.one_shot = true
	_delay.wait_time = 0.48
	_delay.ignore_time_scale = true
	add_child(_delay)
	_delay.timeout.connect(_open)
	set_process_input(false)

## [param target] 的 GUI 归属由引擎判断；[param request] 不带参数，只负责显示相关说明。
## [param physical_key] 标记只转发模拟鼠标的画面变换层提供的原始视口位置。
func watch(target: Control, request: Callable, physical_key: StringName = &"") -> void:
	target.gui_input.connect(_pressed.bind(target, request, physical_key))

## [param event] 交给 [param target] 原本的点选路径，单独记录 [param request]，不吞掉鼠标模拟事件。
## [param physical_key] 非空且存在于事件上时，使用画面变换前的位置判断移动。
func _pressed(event: InputEvent, target: Control, request: Callable, physical_key: StringName) -> void:
	if _blocked_frame == Engine.get_process_frames() or is_instance_valid(_popup) or get_viewport().gui_is_dragging():
		return
	var mapped := not physical_key.is_empty() and event.has_meta(physical_key) # 普通触摸只从真实手指开始一次计时。
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_finger = event.index
	elif event is InputEventMouseButton and (mapped or event.device != InputEvent.DEVICE_ID_EMULATION) \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_finger = -1
	else:
		return
	_device = event.device
	_physical_key = physical_key if mapped else &""
	_origin = event.get_meta(physical_key) if mapped else target.get_global_transform_with_canvas() * event.position
	_source = target
	_request = request
	_delay.start()
	set_process_input(true)

## 画面转换层仅向 GUI 转发鼠标时，观察其截留的原触摸 [param event]，不重投到其他控件。
## 第一指沿用已命中按钮的倒计时。拖动、第二指和释放仍交给同一取消规则。
func observe_touch(event: InputEvent) -> void:
	if _delay.is_stopped() or _physical_key.is_empty():
		return
	if _finger == -1 and _device == InputEvent.DEVICE_ID_EMULATION and event is InputEventScreenTouch and event.pressed:
		_finger = event.index
		_device = event.device
	_input(event)

## [param event] 中的拖动、第二指、取消或提前松手均取消长按。保留引擎的滚动、拖放与按钮抬起行为。
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and event.index != _finger:
			_blocked_frame = Engine.get_process_frames()
			if is_instance_valid(_source) and _source is BaseButton and _source.is_pressed():
				# 第二指收回按钮按压。保留两根真实手指，让双指技能仍可判断张开距离。
				_delay.stop()
				set_process_input(false)
				_cancel_button_press(_source, false)
		if not event.pressed or event.index != _finger or event.canceled:
			cancel()
	elif event is InputEventScreenDrag and event.index == _finger:
		if event.position.distance_to(_origin) > 12.0:
			cancel()
	elif _finger == -1 and event is InputEventMouseButton and not event.pressed:
		cancel()
	elif _finger == -1 and event is InputEventMouseMotion:
		var point: Vector2 = event.position if _physical_key.is_empty() else event.get_meta(_physical_key, event.position) # 静止手指下的水波不算拖动。
		if point.distance_to(_origin) > 12.0:
			cancel()

## 系统收回触点、改变档案或当前窗口离场时取消等待。
func cancel() -> void:
	_delay.stop()
	set_process_input(false)
	_source = null
	_physical_key = &""
	_request = Callable()

## 再次检查控件可见性与原生拖放，离场后不执行捕获旧数据的回调。
func _open() -> void:
	# 如果手指已经开始拖动物品，延时回调不得打断这次拖放。
	var allowed := is_instance_valid(_source) and _source.is_visible_in_tree() and not get_viewport().gui_is_dragging()
	set_process_input(false)
	if allowed and _request.is_valid():
		_request.call()
	cancel()

## 长按成立后在 [param button] 的视口内取消原触点和模拟按压。使用取消标志，不能激活一次短按。
## 只有弹窗会接走后续触摸。双指手势传入 [param end_touch] 为假，保留原始触点序列。
func _cancel_button_press(button: BaseButton, end_touch: bool = true) -> void:
	var view := button.get_viewport() # 使用接收原始输入的视口，浮窗开启后原控件收不到释放。
	if end_touch and _finger >= 0:
		var touch := InputEventScreenTouch.new() # 真机保留真实的手指序号。
		touch.device = _device
		touch.index = _finger
		touch.position = _origin
		touch.canceled = true
		view.push_input(touch, true)
	var release := InputEventMouseButton.new() # 鼠标预览与触屏生成的鼠标按压都需要收尾。
	release.button_index = MOUSE_BUTTON_LEFT
	release.device = InputEvent.DEVICE_ID_EMULATION if _finger >= 0 else _device
	release.position = _origin
	release.global_position = _origin
	release.canceled = true
	view.push_input(release, true)

## 在 [param source] 所属窗口下显示 [param caption] 和 [param content]。原窗口退出时自动释放。
func show_text(source: Control, caption: String, content: String) -> void:
	if not is_instance_valid(source) or not source.is_visible_in_tree() or content.strip_edges().is_empty() or is_instance_valid(_popup):
		return
	# 只有实际打开阅读窗的长按才取消旧按压。卡片转入战场后仍可正常长按种植。
	if _delay.is_stopped() and is_instance_valid(_source) and _source is BaseButton:
		_cancel_button_press(_source)
	var sheet := preload("res://scripts/ui/mobile/reading_popup.gd").new() # 没有独立业务数据或额外资源目录。
	_popup = sheet
	source.add_child(sheet)
	source.visibility_changed.connect(sheet.hide, CONNECT_ONE_SHOT)
	sheet.present(caption, content)

## 返回键首先关闭说明窗口，原有选择状态保持不变。
func dismiss() -> bool:
	if not is_instance_valid(_popup) or not _popup.visible:
		return false
	_popup.hide()
	return true
