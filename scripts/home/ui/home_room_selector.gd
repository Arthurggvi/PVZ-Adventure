## 家园右上角图标导航。活动底板随当前房间平滑横移。
extends Control
class_name HomeRoomSelector

## 点击 [param room_id] 请求进入房间，空身份为总览。
signal room_requested(room_id: StringName)

## 与真实房间身份对应的导航顺序。
const ORDER: Array[StringName] = [
	&"", &"living_room", &"living_wing", &"kitchen_dining", &"bedroom", &"bathroom", &"attic",
]
## 图标条边距和相邻点击区的间距。
const INSET := 4.0
const GAP := 2.0

## 原生按钮负责可访问性、键盘焦点及触屏。
var _buttons: Dictionary[StringName, HomeRoomIcon] = {}
## 底板保留连续的索引坐标，窗口大小变化时无需重启动效。
var _index := 0.0
## 选中底板最终停靠的导航索引。
var _target := 0
## 上一次横移动画，用于从中途的位置继续。
var _slide: Tween
## 图标条共用的圆角背景。
var _shell: StyleBoxFlat
## 随选中房间移动的活动底板。
var _plate: StyleBoxFlat

## 创建图形及统一的底板。
func _ready() -> void:
	_shell = StyleBoxFlat.new()
	_shell.bg_color = Color("#142b2dee")
	_shell.border_color = Color("#7e9a8b55")
	_shell.set_border_width_all(1)
	_shell.set_corner_radius_all(11)
	_plate = StyleBoxFlat.new()
	_plate.bg_color = Color("#e9c999")
	_plate.border_color = Color("#ffe1ae")
	_plate.set_border_width_all(1)
	_plate.set_corner_radius_all(8)
	for id: StringName in ORDER: # 依照可见顺序创建控件以保留键盘导航。
		var icon := HomeRoomIcon.new() # 名称供键盘、读屏提示与实际位置验证。
		icon.name = id if not id.is_empty() else &"Overview"
		icon.room_id = id
		icon.pressed.connect(_request.bind(id))
		_buttons[id] = icon
		add_child(icon)
	resized.connect(_layout_icons)
	_layout_icons()
	select_room(&"", true)

## [param room_id] 为按钮身份。[param enabled] 由模块是否实际装配决定。
func set_available(room_id: StringName, enabled: bool) -> void:
	if _buttons.has(room_id):
		_buttons[room_id].disabled = not enabled

## [param room_id] 对应房间，[param state] 为 ready、locked、building 或 opening。
## [param progress] 为施工完成比例。已锁定的房间仍可点击，供玩家打开扩建界面。
func set_area_state(room_id: StringName, state: StringName, progress := 0.0) -> void:
	if not _buttons.has(room_id):
		return
	_buttons[room_id].disabled = false
	_buttons[room_id].set_area_state(state, progress)

## [param room_id] 是活动房间。[param immediate] 用于初始化或直接布置。
func select_room(room_id: StringName, immediate := false) -> void:
	var index := ORDER.find(room_id) # 所有状态共享同一房间索引。
	if index < 0 or (index == _target and not immediate):
		return
	_target = index
	for id: StringName in _buttons: # 图形的动效与底板采用同一目标。
		_buttons[id].set_selected(id == room_id, immediate)
	if _slide != null:
		_slide.kill()
	if immediate:
		_set_index(float(index))
	else:
		_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide.tween_method(_set_index, _index, float(index), .21)

## [param room_id] 是被点击的图标。
func _request(room_id: StringName) -> void:
	room_requested.emit(room_id)

## [param value] 为活动底板位于两个房间之间的位置。
func _set_index(value: float) -> void:
	_index = value
	queue_redraw()

## 算出含间距的单个图标步长。
func _step() -> float:
	return (size.x - INSET * 2.0 + GAP) / float(ORDER.size())

## 根据容器尺寸布置所有实际点击区。
func _layout_icons() -> void:
	var step := _step() # 圆角底板和按钮使用同一几何。
	for i: int in ORDER.size(): # 索引与活动底板的坐标系一致。
		var icon: HomeRoomIcon = _buttons[ORDER[i]] # 对应位置的实际点击区。
		icon.position = Vector2(INSET + float(i)*step, INSET)
		icon.size = Vector2(step - GAP, size.y - INSET * 2.0)
	queue_redraw()

## 绘制整条背景与选中指示。
func _draw() -> void:
	if _shell == null:
		return
	draw_style_box(_shell, Rect2(Vector2.ZERO, size))
	var step := _step() # 位置随当前窗口宽度推导。
	draw_style_box(_plate, Rect2(INSET + _index * step, INSET, step - GAP, size.y - INSET * 2.0))
