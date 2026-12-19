## 路线上的试提与装配包共用同一袋体，画布由进入和离开时的动作驱动。
extends Control

## [signal closed] 发出时袋体已离开桌面，可以释放覆盖层。
signal closed

## 固定横向构图，视口变化只缩放共同的袋体与热区。
const DESIGN := Vector2(1440, 810)
## 摊开时袋体与桌面的关系，单位为设计像素。
const BAG_RECT := Rect2(52, 26, 1336, 752)
## 收在屏幕下方时袋体的位置。
const STOWED := Vector2(-278, 796)
## 试提时露出左肩，提手与包内物件仍在画外。
const PEEK := Vector2(-220, 678)
## 半提时的透视压缩与斜度，和摊开共用枢轴。
const PEEK_SCALE := Vector2(0.72, 0.67)
## 半提时袋体顺时针倾角，单位为弧度。
const PEEK_ANGLE := 0.365
## 只在悬停或开包时加载，试看与正页共享此图。
const BODY_ART := "res://assets/rift/ui/assembly_satchel.webp"
## 原商店皮革、纸和扣件拟音。
const Foley := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 复用库存事务的背包内胆。
const Interior := preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")

## 只在真正打开背包后装入原生物件。
var inventory: Interior
## 同步压低原房间曝光的屏幕遮罩。
var _shade: ColorRect
## 保持统一比例的设计坐标宿主。
var _canvas: Control
## 试提与摊开期间连续运动的袋体和阴影。
var _bag: Control
## 展开期间仍在桌面绘制的真实房间。
var _source: Control
## 选关本身的文字和按钮单独退场，避免从把手空隙里露字。
var _table_tools: Control
## 遮住之前的界面透明度，强制离页时也能还原。
var _tools_alpha := 1.0
## 进入前的键盘或手柄焦点，收起后还给同一控件。
var _source_focus: Control
## 背后页面原有的鼠标递归模式，暂时锁住后原样还原。
var _source_mouse := Control.MOUSE_BEHAVIOR_INHERITED
## 背后页面原有的焦点递归模式。
var _source_keys := Control.FOCUS_BEHAVIOR_INHERITED
## 试提、展开和收合共用的唯一补间，中断时接住当前姿态。
var _motion: Tween
## 记录入口是否正被鼠标悬停，重复信号不重启动作。
var _peeking := false
## 防止重复关闭产生多个回调。
var _closing := false

## [param active] 指针是否在选关背包图标上。只动袋体，原选关输入保持可用。
func peek(active: bool) -> void:
	if is_instance_valid(inventory) or active == _peeking:
		return
	_peeking = active
	_prepare()
	_stop_motion()
	_bag.show()
	_motion = _new_motion()
	_motion.tween_property(_bag, "position", PEEK if active else STOWED, 0.28 if active else 0.23) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if active else Tween.EASE_IN_OUT)
	if not active:
		_motion.chain().tween_callback(_bag.hide)

## [param state] 冻结构筑快照，[param source] 原位保留的房间，[param equip] 原装配意图。
func setup(state: RiftRunState, source: Control, equip: Callable) -> void:
	_prepare()
	_stop_motion()
	var continue_peek := _bag.visible # 点击时直接使用试提的实时姿态，连收回帧也可接续。
	inventory = Interior.new()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_source = source
	if source is RiftRouteCanvas:
		_table_tools = source._chrome
		_tools_alpha = _table_tools.modulate.a
	_source_focus = get_viewport().gui_get_focus_owner()
	if is_instance_valid(_source):
		_source_mouse = _source.mouse_behavior_recursive
		_source_keys = _source.focus_behavior_recursive
		_source.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		_source.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED

	_bag.add_child(inventory)
	inventory.size = BAG_RECT.size
	inventory.setup_run(state, Global.mobile.touch)
	inventory.fit_satchel()
	inventory.equip_requested.connect(equip)
	inventory.close_requested.connect(dismiss)
	_open(continue_peek)

## 原位收拢；路线回到试提前的同一条桌边。
func dismiss() -> void:
	if _closing or not is_instance_valid(inventory):
		return
	_closing = true
	_lock_bag(true)
	inventory.close_readout()
	_stop_motion()
	_motion = _new_motion()
	var from_route := is_instance_valid(_table_tools) # 选关桌沿用左下方入口，其他房间沿用正向收包。
	_motion.tween_property(_bag, "position", STOWED if from_route else BAG_RECT.position + Vector2(40, 440), 0.38)
	_motion.tween_property(_bag, "scale", PEEK_SCALE if from_route else Vector2(0.92, 0.81), 0.38)
	_motion.tween_property(_bag, "rotation", PEEK_ANGLE if from_route else 0.038, 0.38)
	_motion.tween_property(inventory, "modulate:a", 0.0, 0.17).set_trans(Tween.TRANS_SINE)
	_motion.tween_property(_bag, "modulate:a", 0.0, 0.16).set_delay(0.22)
	_motion.tween_property(_shade, "color:a", 0.0, 0.30).set_delay(0.08).set_trans(Tween.TRANS_SINE)
	if from_route:
		_motion.tween_property(_table_tools, "modulate:a", _tools_alpha, 0.18).set_delay(0.18).set_trans(Tween.TRANS_SINE)
	_motion.tween_callback(Foley.contact.bind(self, "clasp_close", 0.27)).set_delay(0.075)
	_motion.chain().tween_callback(closed.emit)

## 把鼠标和焦点还给原房间，父视图随后释放覆盖层。
func release_source() -> void:
	if is_instance_valid(inventory): inventory.set_interaction_enabled(false)
	if is_instance_valid(_table_tools):
		_table_tools.modulate.a = _tools_alpha
	if is_instance_valid(_source):
		_source.mouse_behavior_recursive = _source_mouse
		_source.focus_behavior_recursive = _source_keys
	if is_instance_valid(_source_focus) and _source_focus.is_visible_in_tree():
		_source_focus.grab_focus()

## 只创建袋体和阴影，正式展开时才准备内容与输入。
func _prepare() -> void:
	if is_instance_valid(_bag):
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	_shade = ColorRect.new()
	_shade.color = Color(0.019, 0.024, 0.018, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.clip_contents = true
	_canvas.size = DESIGN
	add_child(_canvas)
	_bag = Control.new()
	_bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag.size = BAG_RECT.size
	_bag.pivot_offset = BAG_RECT.size * Vector2(0.50, 0.56)
	_bag.position = STOWED
	_bag.scale = PEEK_SCALE
	_bag.rotation = PEEK_ANGLE
	_bag.hide()
	_canvas.add_child(_bag)
	var cast := _picture(RiftRouteConfig.texture("shadow")) # 阴影以既有桌面纹理的同一光向落下。
	cast.self_modulate.a = 0.82
	cast.position = Vector2(-39, 67)
	cast.size = BAG_RECT.size + Vector2(78, -18)
	var cloth := _picture(load(BODY_ART) as Texture2D) # 袋体贴图保持与整包相同的取景。
	cloth.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cloth.size = BAG_RECT.size
	Global.mobile.bind_modal(self, _fit)
	resized.connect(_fit)
	_fit()

## [param texture] 不参与输入的袋体或阴影素材，返回普通贴图控件。
func _picture(texture: Texture2D) -> TextureRect:
	var layer := TextureRect.new() # 同随袋体变换的视觉层。
	layer.texture = texture
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_SCALE
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag.add_child(layer)
	return layer

## 窄视口等比缩放，同一热区始终附着在素材上。
func _fit() -> void:
	if Global.mobile.enabled:
		Global.mobile.fit(_canvas, DESIGN, 0)
		return
	var factor := minf(size.x / DESIGN.x, size.y / DESIGN.y) # 当前横向构图的统一倍率。
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = (size - DESIGN * factor) * 0.5

## [param continue_peek] 已提起时直接从原姿态接续；触屏或键盘从桌沿开始。
func _open(continue_peek: bool) -> void:
	_lock_bag(true)
	if not continue_peek and not is_instance_valid(_table_tools):
		_bag.position = BAG_RECT.position + Vector2(42, 510)
		_bag.scale = Vector2(0.955, 0.80)
		_bag.rotation = 0.044
		_bag.modulate.a = 0.67
	_bag.show()
	inventory.modulate.a = 0.0
	_motion = _new_motion().set_ease(Tween.EASE_OUT)
	_motion.tween_property(_bag, "position", BAG_RECT.position, 0.51)
	_motion.tween_property(_bag, "scale", Vector2.ONE, 0.47).set_trans(Tween.TRANS_BACK)
	_motion.tween_property(_bag, "rotation", 0.0, 0.43)
	_motion.tween_property(_bag, "modulate:a", 1.0, 0.14)
	_motion.tween_property(inventory, "modulate:a", 1.0, 0.22).set_delay(0.12)
	_motion.tween_property(_shade, "color:a", 0.59, 0.42).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(_table_tools):
		_motion.tween_property(_table_tools, "modulate:a", 0.0, 0.19).set_trans(Tween.TRANS_SINE)
	_motion.tween_callback(Foley.contact.bind(self, "transfer_rub", 0.29)).set_delay(0.093)
	_motion.tween_callback(Foley.contact.bind(self, "page_settle", 0.28)).set_delay(0.285)
	inventory.settle_pockets(_motion)
	_motion.chain().tween_callback(_lock_bag.bind(false))

## [param locked] 袋体仍在运动时防止移动的装配目标被误触。
func _lock_bag(locked: bool) -> void:
	inventory.set_interaction_enabled(not locked and not _closing)

## 续接时停止旧补间，不重设袋体位置。
func _stop_motion() -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()

## 所有补间以真实时间运行，切场由节点生命周期撤销。
func _new_motion() -> Tween:
	return create_tween().set_ignore_time_scale(true).set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

## [param event] 正式打开后才消费取消键，试提不盖住选关操作。
func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(inventory) and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()
