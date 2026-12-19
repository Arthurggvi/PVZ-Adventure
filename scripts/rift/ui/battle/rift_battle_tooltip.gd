## 复用卡牌详情的战场浮签。短签穿透鼠标，长签接收滚轮；暂停时仍可阅读。
extends PanelContainer
class_name RiftBattleTooltip

## 牌桌复用相同的安全区、背景与说明字号规则。
const Phone := preload("res://scripts/rift/ui/production/rift_mobile_desk.gd")


## 固定题头、首行和滚动正文之间的间距，单位为界面像素。
const SECTION_GAP := 4

## 物件名称。
var _heading: Label = Label.new()
## 第一行短属性从长词条中分出。
var _lead: Label = Label.new()
## 仅较长说明接管滚轮与停留。
var _scroll: ScrollContainer = ScrollContainer.new()
## 原生纵列统一排列卡片和正文，并向滚动区提供换行后的完整高度。
var _page := VBoxContainer.new()
## 当前读者能否移入浮签。
var _long: bool = false
## 输入正文，用于相同目标的低频更新。
var _source_body: String = ""
## 权威词条与实际操作说明。
var _body: Label = Label.new()
## 卡牌属性挂载在实时状态与说明之间。
var _card: VBoxContainer = VBoxContainer.new()
## 内容不变时只刷新生命值及锚点，弹道不会被重复开始。
var _source_card: Dictionary = {}
## 当前淡入，仅在新说明首次出现时播放。
var _fade: Tween
## 最近的视口锚点，供窗口变化后重排。
var _anchor: Rect2 = Rect2()
## 浮签父坐标系中的可用范围，内容或视口变化时重新投影。
var _safe: Rect2
## 与可用范围同坐标系的目标，用于确定阅读高度和贴边方向。
var _target: Rect2
## 允许宿主先配置再进入显示树。
var _built: bool = false
## 普通离开的真实毫秒；-1表示读者仍在长浮签内。
var _leave_at: int = -1
## 本浮签独立的鼠标/触屏阅读手势，不共享战场输入状态。
var _reader: RiftBattleTooltipInput = RiftBattleTooltipInput.new()

## 无参数。浮签边缘、字体以及容器只构造一次。
func _ready() -> void:
	_build()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	minimum_size_changed.connect(reset_size)
	resized.connect(_place)
	set_process(false)
	hide()

## 无参数。题签与正文互不挤压，使用父主题的中文字体。
func _build() -> void:
	if _built: return
	_built = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 110
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",RiftBattleSkin.surface("tray",14))
	var column: VBoxContainer = VBoxContainer.new() # 名称和正文一列对齐。
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation",SECTION_GAP)
	add_child(column)
	for label: Label in [_heading,_lead]: # 固定题签与首行不随正文滚动。
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(label)
		label.minimum_size_changed.connect(_fit_height)
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	# 始终为竖向滚动条预留宽度，正文是否溢出不能反过来改变换行。
	_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.mouse_filter=Control.MOUSE_FILTER_IGNORE
	column.add_child(_scroll)
	_body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_page.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_page.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation",6)
	_page.minimum_size_changed.connect(_fit_height)
	_scroll.add_child(_page)
	_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_card.add_theme_constant_override("separation",6)
	_card.hide()
	_page.add_child(_card)
	_page.add_child(_body)
	_lead.hide()
	_heading.theme_type_variation = &"RiftHeading"
	_heading.add_theme_font_size_override("font_size",Global.mobile.font_size(21,23,29))
	_heading.add_theme_color_override("font_color",RiftBattleSkin.INK)
	_lead.add_theme_font_size_override("font_size",Global.mobile.font_size(15,18,24))
	_lead.add_theme_color_override("font_color",RiftBattleSkin.POSITIVE)
	_body.add_theme_font_size_override("font_size",Global.mobile.font_size(15,18,24))
	_body.add_theme_color_override("font_color",RiftBattleSkin.TEXT)

## [param title] 真实名称，[param body] 实时状态或说明，[param anchor] 视口范围，[param card] 可选的卡牌详情。
func show_content(title: String, body: String, anchor: Rect2, card: Dictionary = {}) -> void:
	_build()
	_leave_at=-1
	set_process(false)
	if title.is_empty() and body.is_empty():
		dismiss()
		return
	var entering: bool = not visible # 同一目标更新生命值时沿用当前透明度。
	if not entering and _heading.text==title and _source_body==body and _source_card==card and _anchor==anchor: return
	if entering or _heading.text!=title: _scroll.scroll_vertical=0
	if _heading.text!=title: _heading.text = title
	if _source_body!=body or _source_card.is_empty()!=card.is_empty():
		_source_body=body
		var cut: int = body.find("\n") # 首行短数值或状态单独着墨。
		var short: bool = cut<0 and body.length()<=46 and not card.is_empty() # 生命值及当前可用性优先于固定属性。
		_lead.text=body if short else (body.left(cut) if cut>0 and cut<=46 else "")
		_body.text="" if short else (body.substr(cut+1) if not _lead.text.is_empty() else body)
	_lead.visible=not _lead.text.is_empty()
	if entering or _source_card!=card:
		_source_card=card
		RiftUiStyle.clear(_card)
		_card.visible=not card.is_empty()
		if _card.visible:
			RiftAssemblyPopover.item_details(_card,card)
			Phone.readout(_card,18,23)
	_heading.visible = not title.is_empty()
	_body.visible = not _body.text.is_empty()
	_scroll.visible = _body.visible or _card.visible
	_anchor = anchor
	show()
	_layout()
	if entering:
		if _fade: _fade.kill()
		modulate.a = 0.0
		_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		_fade.tween_property(self,"modulate:a",1.0,.09)

## 只在内容、目标或视口改变时定宽。禁止用排版后的高度切换宽度，否则换行可在同一帧中反复触发重排。
func _layout() -> void:
	if not is_inside_tree() or not visible:
		return
	var safe := get_viewport_rect() # 桌面窗口本身就是可见范围。
	if Global.mobile.enabled:
		safe = Global.mobile.safe_rect()
	elif OS.has_feature("mobile"):
		var native_safe := Rect2(DisplayServer.get_display_safe_area()) # 手机刘海位于原生屏幕坐标。
		var logical := get_viewport().get_screen_transform().affine_inverse() * native_safe # 设备安全区换算成视口坐标。
		if safe.intersects(logical):
			safe = safe.intersection(logical)
	var inverse := (get_global_transform_with_canvas() * get_transform().affine_inverse()).affine_inverse() # 从视口转到浮签父坐标。
	_safe = inverse * safe.grow(-6)
	_target = inverse * _anchor
	var font := _body.get_theme_font("font") # 正文未换行时的自然字宽。
	var wanted := _heading.get_theme_font("font").get_string_size(_heading.text,HORIZONTAL_ALIGNMENT_LEFT,-1,_heading.get_theme_font_size("font_size")).x # 标题与各行共用的阅读宽度。
	for line: String in _source_body.split("\n"): # 显式分行的内容分别测量。
		wanted = maxf(wanted, font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,_body.get_theme_font_size("font_size")).x)
	if _card.visible:
		var compact := bool(_source_card.get("readout",{}).get("compact_capacity",false)) # 棋盘上的短签保留弹道图自然宽度。
		wanted = maxf(wanted, maxf((146.0 if compact else 306.0) * (1.36 if Global.mobile.enabled else 1.0), _card.get_combined_minimum_size().x))
	var inset := get_theme_stylebox("panel").get_minimum_size().x # 两侧留白及滚动条不占正文行宽。
	if _scroll.visible:
		inset += _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	custom_minimum_size.x = minf(_safe.size.x, clampf(ceilf(wanted + inset), 118.0, 555.0 if Global.mobile.enabled else 480.0))
	_fit_height()
	reset_size()
	_place()

## 题头和正文由容器按既定宽度换行。这里只更新可读高度和滚动输入，长文保留完整内容。
func _fit_height() -> void:
	if not visible or not _safe.has_area():
		return
	var fixed := get_theme_stylebox("panel").get_minimum_size().y # 固定题头、首行与上下内距。
	for label: Label in [_heading, _lead]: # 每行与下一个可见区块之间留出纵列间距。
		if label.visible:
			fixed += label.get_combined_minimum_size().y + SECTION_GAP
	var available := maxf(_target.position.y - _safe.position.y, _safe.end.y - _target.end.y) - 5.0 # 取目标上、下留白较多的一侧。
	var limit := maxf(22.0, floorf(minf(minf(available, _safe.size.y) - fixed, _safe.size.y * 0.52))) # 至少可读一行。
	var height := ceilf(_page.get_combined_minimum_size().y) if _scroll.visible else 0.0 # 原生内容高度，单位为界面像素。
	_scroll.custom_minimum_size.y = minf(height, limit)
	_long = height > limit
	mouse_filter = Control.MOUSE_FILTER_STOP if _long else Control.MOUSE_FILTER_IGNORE
	_scroll.mouse_filter = mouse_filter
	_scroll.get_v_scroll_bar().mouse_filter = mouse_filter

## 外框大小变化只重新贴边，不能回写子控件尺寸或再次请求排版。
func _place() -> void:
	if not visible or not _safe.has_area():
		return
	var top := _target.end.y + 4.0 # 优先下方，不足时翻至上方。
	if top + size.y > _safe.end.y:
		top = _target.position.y - size.y - 4.0
	position = Vector2(
		clampf(_target.get_center().x - size.x * 0.5, _safe.position.x, maxf(_safe.position.x, _safe.end.x - size.x)),
		clampf(top, _safe.position.y, maxf(_safe.position.y, _safe.end.y - size.y)))

## 无参数。长签鼠标移入或触屏阅读期间，宿主保留当前只读目标。
func owns_pointer() -> bool:
	return _long and is_visible_in_tree() and (_reader.touch_reading or Rect2(Vector2.ZERO,size).has_point(get_local_mouse_position()))

## 无参数。普通离开允许移入长签；短签仍立即隐藏。
func request_dismiss() -> void:
	if not is_visible_in_tree() or not _long: dismiss(); return
	if _reader.touch_reading: return # 触屏没有悬停，不要求抬手后160毫秒内重新触摸。
	_leave_at=Time.get_ticks_msec()
	set_process(true)
## [param _delta] 只计真实离开时间，不影响战斗；移入长签期间允许持续滚动。
func _process(_delta: float) -> void:
	if owns_pointer(): _leave_at=-1; return
	var now: int=Time.get_ticks_msec() # 与战斗倍速无关的跨缝宽限。
	if _leave_at<0: _leave_at=now
	elif now-_leave_at>=160: dismiss()
## [param event] 阅读控制器只接管签内滚动，签外新操作继续交给真实战场。
func _input(event: InputEvent) -> void:
	_reader.handle(self,event)
## 无参数。立刻让出视觉所有权，拖放途中不会留下旧说明。
func dismiss() -> void:
	_reader.cancel()
	if _fade: _fade.kill()
	set_process(false)
	_leave_at=-1
	hide()
