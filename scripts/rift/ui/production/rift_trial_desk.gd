## 保留当前温室台面和原路线牌，只在桌上打开一册只读试炼记录。
extends Control

## [signal closed] 实物收回后释放这次阅读。
signal closed

## 书页和数据均为当前已提交快照的只读投影。
const Pages := preload("res://scripts/rift/ui/production/rift_trial_desk_pages.gd")
const Readout := preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")
## 纸张与封皮沿用现有实体声部。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 牌在桌侧停下的三个中心与微倾角，沿用原顺序和原件。
const PARK := [Vector3(216.0, 367.0, -0.077), Vector3(453.0, 398.0, 0.072), Vector3(326.0, 727.0, -0.045)]
## 选关桌上的摆放位置，左侧为真实路线牌。
const ON_ROUTE := Vector2(663, 200)
## 其他房间在前景中央翻开同一册。
const ELSEWHERE := Vector2(420, 180)

## 前景等比的设计坐标，不缩放实际房间节点。
var _stage: Control
## 读纸时稍微压暗桌面，保持温室仍然可见。
var _shade: ColorRect
## 外层原有的键盘焦点，收册后还给原控件。
var _focus: Control
## 路线由父视图继续拥有；这页只暂借运动权限。
var _route: RiftRouteCanvas
## 每张原件回到的完整标准姿态。
var _rest: Array[Dictionary] = []
## 阅读时的停牌姿态，与桌侧的命中区共用。
var _parked: Array[Dictionary] = []
## 当前阅读条目与实际战斗去向相连的印记。
var _marks: Array[Panel] = []
## 只读墨迹和实体纸张。
var _book: Pages
## 当前书封开度，收中途时不突然跳到已展开。
var _fold := 0.0
## 共享牌和书的位置过渡。
var _motion: Tween
## 保证收回信号只发一次。
var _closing := false
## 合上书后交给原页面的第一项操作。
var _after_close: Callable
## 书页和牌都落稳后才显示印记。
var _ready_for_reading := false
## 当前是否影响下一张普通或精英牌。
var _related := false
## 印章细部借用同一份机制线稿。
var _mark_glyph := "defense"

## [param state] 已提交账本，[param source] 同桌保留的路线或房间。
func setup(state: RiftRunState, source: Control) -> void:
	_route = source as RiftRouteCanvas
	_focus = get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_shade = ColorRect.new()
	_shade.color = Color(0.025, 0.031, 0.021, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.size = RiftRouteConfig.DESIGN
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	if is_instance_valid(_route):
		_route._overlay_changed(true)
		_park_markers()
	_book = Pages.new()
	_stage.add_child(_book)
	_book.closed.connect(dismiss)
	_book.reading.connect(_record_changed)
	_book.setup(Readout.sections(state))
	_book.mouse_filter = Control.MOUSE_FILTER_STOP
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()
	_open()

## 展开沿用进行中的牌面位移；物件先落桌，读数再出现。
func _open() -> void:
	var landing: Vector2 = ON_ROUTE if is_instance_valid(_route) else ELSEWHERE # 同一温室构图里的实物落点。
	if Global.mobile.enabled:
		# 路线左边的三张牌仍需对准压印。只放大书，给页签和正文增加空间。
		_book.scale = Vector2.ONE * (1.14 if is_instance_valid(_route) else 1.32)
		landing = Vector2(611, 203) if is_instance_valid(_route) else (RiftRouteConfig.DESIGN - Pages.EXTENT * _book.scale) * .5
	_book.position = landing + Vector2(1090, 38)
	_book.rotation = 0.024
	_book.ink.modulate.a = 0.0
	_lock_ink(true)
	_motion = _timeline(Tween.EASE_OUT)
	_motion.tween_property(_book, "position", landing, 0.49).set_trans(Tween.TRANS_QUART)
	_motion.tween_property(_book, "rotation", 0.0, 0.40)
	_motion.tween_method(_turn, 0.0, 1.0, 0.29).set_delay(0.19).set_trans(Tween.TRANS_SINE)
	_motion.tween_property(_book.ink, "modulate:a", 1.0, 0.20).set_delay(0.35)
	_motion.tween_property(_shade, "color:a", 0.20, 0.35)
	_slide_cards(true)
	_motion.tween_callback(Foley.contact.bind(self, "transfer_rub", 0.25)).set_delay(0.11)
	_motion.tween_callback(Foley.contact.bind(self, "page_settle", 0.29)).set_delay(0.39)
	_motion.chain().tween_callback(_finish_open)

## 真正落定后允许滚动与点选。
func _finish_open() -> void:
	_ready_for_reading = true
	_lock_ink(false)
	if is_instance_valid(_route):
		_route.set_trial_layout(_parked)
	_update_marks()

## [param after] 收册并还原桌面后执行的可选操作。牌始终以当前真实姿态为起点。
func dismiss(after: Callable = Callable()) -> void:
	if after.is_valid() and not _after_close.is_valid():
		_after_close = after
	if _closing:
		return
	_closing = true
	if is_instance_valid(_route):
		_route._overlay_changed(true)
	_ready_for_reading = false
	_update_marks()
	_lock_ink(true)
	if _motion != null and _motion.is_valid():
		_motion.kill()
	_motion = _timeline(Tween.EASE_IN)
	_motion.tween_property(_book.ink, "modulate:a", 0.0, 0.12)
	_motion.tween_method(_turn, _fold, 0.0, 0.23).set_trans(Tween.TRANS_SINE)
	_motion.tween_property(_book, "position", _book.position + Vector2(1100, 32), 0.40).set_delay(0.035)
	_motion.tween_property(_book, "rotation", 0.032, 0.38)
	_motion.tween_property(_shade, "color:a", 0.0, 0.35).set_delay(0.05)
	_slide_cards(false)
	_motion.tween_callback(Foley.contact.bind(self, "clasp_close", 0.23)).set_delay(0.15)
	_motion.chain().tween_callback(_finish_close)

## 原页面先收回实体和命中区，再执行这次外侧点击。
func _finish_close() -> void:
	var after: Callable = _after_close # 发出关闭信号时宿主会清理本册。
	closed.emit()
	if after.is_valid():
		after.call()

## 复位借用的牌姿和命中区，强制离页时也释放尚未执行的操作。
func release_source() -> void:
	_after_close = Callable()
	if is_instance_valid(_route):
		for index: int in mini(_rest.size(), _route._cards.size()): # 还给原舞台自己的稳定牌位。
			_route._cards[index].set_pose(_rest[index])
		_route.set_trial_layout([])
	var active: Control = get_viewport().gui_get_focus_owner() # 保留退出、背包等工具刚收到的焦点。
	if (active == null or is_ancestor_of(active)) and is_instance_valid(_focus) and _focus.is_visible_in_tree() \
			and _focus.get_focus_mode_with_override() != Control.FOCUS_NONE:
		_focus.grab_focus()

## [param entering] 进入时收拢到桌侧，返回时沿原路径回位。
func _slide_cards(entering: bool) -> void:
	if not is_instance_valid(_route):
		return
	for index: int in _rest.size(): # 仅调整三张原件的视觉姿态。
		var card: RiftRouteCard = _route._cards[index] # 保留原图、种类和实体阴影。
		_route._motion.cancel(card)
		var origin: Dictionary = card.get_pose() # 从当下实际位置和缩放接住。
		origin["hover"] = card.hover_alpha
		var target: Dictionary = (_parked[index] if entering else _rest[index]).duplicate() # 过渡与落定后的命中区一致。
		target["hover"] = 0.0
		_motion.tween_method(_route._motion._blend.bind(card, origin, target), 0.0, 1.0, 0.40) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT).set_delay(index * 0.026)

## 只替普通战和精英战预留印章，未知概率和非战斗选择保持原样。
func _park_markers() -> void:
	for index: int in mini(PARK.size(), _route._cards.size()): # 实际冻结路线提供卡数与类型。
		var rest: Dictionary = RiftRouteProjection.normalized(RiftRouteConfig.POSES[index]) # 收册回到同一张牌、同一落点。
		var at: Vector3 = PARK[index] # 依原顺序为书册留出位置。
		var parked: Dictionary = rest.duplicate() # 缩小时纸厚和软影仍由原投影处理。
		parked.merge({"x": at.x, "y": at.y, "rz": at.z, "w": 201.0, "h": 301.5, "z": 0.0}, true)
		_rest.append(rest)
		_parked.append(parked)
		if not RiftRunRules.is_combat(str(_route._choices[index].kind)):
			continue
		var mark := Panel.new() # 小尺寸压印，环边沿用旧铜。
		mark.position = Vector2(at.x - 23.0, at.y + 132.0)
		mark.size = Vector2(46, 46)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.modulate.a = 0.0
		var plate := RiftAssemblyTheme.flat(Color("2b372a"), Color("bc9a66"), 23) # 暖铜和暗绿取自桌面与册皮。
		plate.shadow_size = 5
		plate.shadow_offset = Vector2(0, 3)
		plate.shadow_color = Color(0.04, 0.04, 0.02, 0.64)
		mark.add_theme_stylebox_override("panel", plate)
		_stage.add_child(mark)
		var glyph := RiftAssemblyGlyph.icon(mark, "defense", 25) # 与右页条目的图形使用同一来源。
		glyph.position = Vector2(10.5, 10.5)
		glyph.size = Vector2(25, 25)
		glyph.tint = Color("ddbf8a")
		_marks.append(mark)

## [param related] 条目确实与战斗相关，[param glyph] 实际读取的图形语义。
func _record_changed(related: bool, glyph: String) -> void:
	_related = related
	_mark_glyph = glyph
	_update_marks()

## 印章只在已展开且当前条目影响真实战斗时出现。
func _update_marks() -> void:
	for mark: Panel in _marks: # 一次短补间，不常驻闪烁。
		var glyph := mark.get_child(0) as RiftAssemblyGlyph # 同一实物的印面随条目换内容。
		glyph.kind = _mark_glyph
		glyph.queue_redraw()
		var pulse := RiftUiFeedback._tween(mark, "rift_trial_mark") # 快切时接续当前透明度。
		pulse.tween_property(mark, "modulate:a", 1.0 if _related and _ready_for_reading else 0.0, 0.16)

## [param fraction] 一次开合经过的书脊相位。
func _turn(fraction: float) -> void:
	_fold = fraction
	_book.turn(fraction)

## [param locked] 运动中的阅读热区同步禁用；取消键仍能收册。
func _lock_ink(locked: bool) -> void:
	_book.ink.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if locked else Control.MOUSE_BEHAVIOR_INHERITED
	_book.ink.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if locked else Control.FOCUS_BEHAVIOR_INHERITED

## [param ease] 书册滑入或出桌的缓动，补间与本场节点同寿命。
func _timeline(ease: Tween.EaseType) -> Tween:
	return create_tween().set_parallel(true).set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(ease)

## 书册与原路线使用同一分辨率，宽窗和窄窗仍对上桌面的木纹。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_stage, RiftRouteConfig.DESIGN, 0)
		return
	var factor := minf(size.x / RiftRouteConfig.DESIGN.x, size.y / RiftRouteConfig.DESIGN.y) # 同时缩放字和点击区。
	_stage.scale = Vector2.ONE * factor
	_stage.position = (size - RiftRouteConfig.DESIGN * factor) * 0.5

## [param event] 当前覆盖层优先处理取消键，避免打开背后的暂停栏。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
