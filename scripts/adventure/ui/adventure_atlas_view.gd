## 航海图的屏幕框架和固定目的地情报。
extends Control

## 原画、航路与目的地图钉。
const Chart = preload("res://scripts/adventure/ui/adventure_atlas_chart.gd")
## 海图配色与原生 Godot 控件样式。
const Style = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 航海图设计尺寸，用于同时缩放原画和点击矩形。
const DESIGN := Vector2(1600, 900)
## 海图和情报栏共用的上沿，单位为设计像素。
const CONTENT_TOP := 110.0
## 右侧固定情报宽度，单位为设计像素。
const DETAIL_WIDTH := 366.0
## 固定情报栏在海图设计坐标中的高度。
const DETAIL_HEIGHT := 730.0
## 重选时航线完整描出的时间，单位秒。
const SELECTION_SECONDS := 0.46
## 情报完全淡出后交换内容的归一化时点。
const COPY_SWAP := 0.17
## 船标起航到抵达的时间，单位秒。
const DEPARTURE_SECONDS := 0.40
## 海图单独展示启程的时间，单位秒。后半段与统一遮幕重叠。
const DEPARTURE_LEAD_SECONDS := 0.24

## 选择动效的起点快照。下一次选择继续使用画面上已经画到的位置。
class Selection extends RefCounted:
	## 本次选中的路线和情报 ID。
	var target: String
	## 在情报淡出时一起替换的标题、说明和航程。
	var detail: Dictionary
	## 每张展示图和相应图钉在这次重选前的亮度权重。
	var weights: Dictionary[String, float]
	## 目标航线已经画出的归一化弧长。
	var extent: float
	## 情报当前的纵向偏移与透明度，分别存于 x 和 y。
	var copy_pose: Vector2
	## 当前可见的情报是否需要换成新目的地。
	var swap_copy: bool

## 可点击的海图和航路。
var chart: Chart
## 顶部关闭按钮。
var back: TextureButton
## 情报栏唯一的导航确认按钮。
var action: Button
## 固定尺寸的情报栏，整块就位后承接图片和文字。
var _detail: Panel
## 已提交的港口就位进度，取景移动时避免反复写入同一面板姿态。
var _harbor_arrival := -1.0
## 指北针和方向文字共用的表现层。
var _compass: Control
## 固定裁切区域内的缩略图图层。
var _poster_stack: Control
## 本次出现过的目的地缩略图，按 ID 复用。
var _poster_layers: Dictionary[String, TextureRect] = {}
## 同步换页的情报文字。缩略图与确认按钮独立定位。
var _copy_group: Control
## 标题、说明和航程的独立就位层，仍随选中目标共同换页。
var _detail_body: Control
## 航程分隔线在情报文字就位时显露。
var _detail_rule: ColorRect
## 情报当前展示的目录 ID，可能暂时是淡出的旧目的地。
var _copy_id := ""
## 当前目的地类型，显示在展示图角落。
var _badge: Label
## 目的地名称。
var _name_label: Label
## 来自正式航海图目录的目的地简介。
var _description: Label
## 手机在正文区使用原生滚动，目的地名称和出发操作始终固定。
var _reading: ScrollContainer
## 画幅留给海图标题的空间。手机标题与已选航线同一时刻显现。
var _heading: Label
## 窄画幅地图与右栏在内容区内居中，动画仍从这个基准落位。
var _top := CONTENT_TOP
## 复用原按钮的方向图记，操作加宽时跟随末端。
var _arrow: Label
## 航路的实际起点。
var _origin_label: Label
## 航路的已选目的地。
var _destination_label: Label
## 全部目的地当前实际混合权重，连点时作为下一次起点。
var _weights: Dictionary[String, float] = {}
## 图钉、航路、缩略图与情报共用唯一一条选择补间。
var _selection_motion: Tween
## 只在路由接受后播放的启程取景补间。
var _departure_motion: Tween
## 启程演出的目的地 ID。
var _departure_id := ""
## 启程取景和船标共用的归一化进度。
var _departure := 0.0

## 用 [param art] 装配海图。[param staggered] 允许分帧准备仍未露出的原生界面。
func setup(art: Texture2D, staggered: bool = false) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = DESIGN
	theme = Style.make_theme()
	if staggered:
		await get_tree().process_frame
	back = TextureButton.new()
	back.name = "Close"
	back.ignore_texture_size = true
	back.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back.texture_normal = preload("res://assets/adventure/destination_picker/v1_2/art/close/close_normal.png")
	back.texture_hover = preload("res://assets/adventure/destination_picker/v1_2/art/close/close_hover.png")
	back.texture_pressed = preload("res://assets/adventure/destination_picker/v1_2/art/close/close_pressed.png")
	back.texture_focused = back.texture_hover
	back.focus_mode = FOCUS_ALL
	back.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	back.accessibility_name = Global.localization.revision_text("ui.adventure.ui.adventure_atlas_view.setup", "关闭航海图")
	Style.place(back, Rect2(1500, CONTENT_TOP - 68.0, 56, 56))
	add_child(back)
	chart = Chart.new()
	chart.name = "Chart"
	Style.place(chart, Rect2(44, CONTENT_TOP, 1120, 700))
	add_child(chart)
	chart.setup(art)
	if staggered:
		await get_tree().process_frame
	await _create_detail(staggered)
	_add_chart_compass()
	if Global.mobile.enabled:
		_build_mobile()

## 右栏和航海图分别排版。路线锚点仍由原画投影，正文使用游戏已有的滚动容器。
func _build_mobile() -> void:
	_heading = Style.text(self, Rect2(), Global.localization.text("mobile.chart", "航海图"), 30, Style.BRASS)
	_heading.add_theme_font_override("font", Style.title_font(theme.default_font))
	_reading = preload("res://scripts/ui/content_scroll.gd").new()
	_reading.style_vertical_bar(Style.LINE, Style.BRASS, Style.PAPER, 7)
	_detail_body.add_child(_reading)
	_description.reparent(_reading)
	_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_description.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_description.add_theme_constant_override("line_spacing", 5)
	_compass.scale = Vector2.ONE * 1.22
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

## [param area] 在主视口内，左右分栏共用真实可用宽度，旧的动画与路线继续指向同一海图。
func _fit_mobile(area: Rect2) -> void:
	var width := clampf(0.34 * area.size.x * Global.mobile.ui_scale, 322.0, minf(506.0, area.size.x * 0.42)) # 右侧目的地栏占用的逻辑宽度。
	var page := Vector2(width, area.size.y - 62.0) # 标题留在上方，正文、航线和按钮共享下方空间。
	var map_area := Vector2(area.size.x - width - 18, page.y) # 与情报栏之间保留一条明确的装订缝。
	var fit := minf(map_area.x / chart.size.x, map_area.y / chart.size.y) # 保持航标和航路与原始地图对齐。
	_top = area.position.y + 62
	chart.scale = Vector2.ONE * fit
	chart.position = (Vector2(area.position.x, _top) + (map_area - chart.size * fit) * 0.5).round()
	Style.place(_heading, Rect2(chart.position.x, area.position.y, map_area.x, 50))
	Style.place(back, Rect2(area.end.x - 75, area.position.y - 9, 75, 68))
	Style.place(_detail, Rect2(Vector2(area.end.x - width, _top), page))
	var poster := minf(page.y * 0.32, width * 0.47) # 预览固定占一段，留出更多可读正文。
	_poster_stack.size = Vector2(width - 2, poster)
	for image: TextureRect in _poster_layers.values(): # 换目的地时两张海报按同一裁切交叉淡化。
		image.size = _poster_stack.size
	_badge.add_theme_font_size_override("font_size", 18)
	_badge.size = Vector2(maxf(86.0, _badge.get_minimum_size().x), 34)
	_name_label.add_theme_font_size_override("font_size", mini(38, roundi(27 * Global.mobile.text_scale)))
	Style.place(_name_label, Rect2(18, poster + 5, width - 36, 54))
	_description.add_theme_font_size_override("font_size", roundi(18 * Global.mobile.text_scale))
	var route := page.y - 135.0 # 不随正文滚走的起点、终点与唯一出发入口。
	Style.place(_reading, Rect2(18, poster + 64, width - 30, maxf(48, route - poster - 75)))
	Style.place(_detail_rule, Rect2(18, route, width - 36, 1))
	for stop: Label in [_origin_label, _destination_label]: # 起终点同排，过长时保留前缀与省略号。
		stop.add_theme_font_size_override("font_size", mini(22, roundi(16 * Global.mobile.text_scale)))
		stop.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		stop.size = Vector2(width * 0.5 - 22, 47)
		stop.position = Vector2(18 if stop == _origin_label else width * 0.5, route + 1)
	_destination_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Style.place(action, Rect2(16, page.y - 82, width - 32, 65))
	action.add_theme_font_size_override("font_size", mini(28, roundi(20 * Global.mobile.text_scale)))
	Style.place(_arrow, Rect2(action.size.x - 56, 0, 39, action.size.y))

## 在 [param host_size] 内保持原画和命中坐标等比，手机版的背景覆盖整个窗口。
func fit_in(host_size: Vector2) -> void:
	if Global.mobile.enabled:
		size = host_size
		position = Vector2.ZERO
		scale = Vector2.ONE
		if is_instance_valid(_heading) and host_size.x > 1 and host_size.y > 1:
			_fit_mobile(Global.mobile.safe_rect(17.0))
		return
	var factor: float = minf(host_size.x / DESIGN.x, host_size.y / DESIGN.y) # 取两轴允许的共同倍率。
	scale = Vector2.ONE * maxf(factor, 0.001)
	position = (host_size - DESIGN * factor) * 0.5

## [param at_rest] 表示投影已接到原生海图。[param amount] 只推进落位后的线条、面板和文字。
func set_harbor_arrival(at_rest: bool, amount: float) -> void:
	chart.visible = at_rest
	var arrival := amount if at_rest else 0.0 # 投影期间右栏始终让出画幅。
	if is_equal_approx(_harbor_arrival, arrival):
		return
	_harbor_arrival = arrival
	chart.set_harbor_ink(smoothstep(0.0, 0.82, arrival))
	_compass.modulate.a = smoothstep(0.10, 0.48, arrival)
	var plate := smoothstep(0.04, 0.46, arrival) # 情报栏以完整形状在右侧轻轻落位。
	var print_view := smoothstep(0.35, 0.75, arrival) # 预览和它的角标作为一组出现。
	var reading := smoothstep(0.44, 0.89, arrival) # 一次露出完整字形，留足标题和正文的空间。
	var confirm := smoothstep(0.62, 1.0, arrival) # 航程读得清楚后才显露操作。
	var clasp := smoothstep(0.37, 0.85, arrival) # 关闭图记随面板就位。
	_detail.visible = plate > 0.0
	if is_instance_valid(_heading):
		_heading.visible = at_rest
		_heading.modulate.a = reading
	_detail.position.y = _top + 12.0 * (1.0 - plate)
	_detail.self_modulate.a = plate
	_poster_stack.modulate.a = print_view
	_badge.self_modulate.a = print_view
	_detail_body.modulate.a = reading
	_detail_body.position.y = 5.0 * (1.0 - reading)
	_detail_rule.self_modulate.a = reading
	action.modulate.a = confirm
	back.visible = clasp > 0.0
	back.modulate.a = clasp
	back.pivot_offset = back.size * 0.5
	back.scale = Vector2.ONE * lerpf(0.92, 1.0, clasp)

## 将 [param id] 对应的 [param detail] 和 [param course] 提交到海图。
## [param animate] 从当前画面接续航路与情报。确认按钮立即显示即将提交的目标。
func show_destination(id: String, detail: Dictionary, course: PackedVector2Array, animate: bool) -> void:
	action.text = detail.action
	_prepare_poster(id, detail.poster)
	chart.prepare_course(id, course)
	if _selection_motion != null and _selection_motion.is_valid():
		_selection_motion.kill()
	var selection := Selection.new() # 从真实帧取样，改选时透明度和描线都不跳变。
	selection.target = id
	selection.detail = detail
	selection.weights = _weights.duplicate()
	selection.extent = chart.course_extent(id)
	selection.copy_pose = Vector2(_copy_group.position.y, _copy_group.modulate.a)
	selection.swap_copy = _copy_id != id
	if not animate:
		_paint_selection(1.0, selection)
		return
	_selection_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_selection_motion.tween_method(_paint_selection.bind(selection), 0.0, 1.0, SELECTION_SECONDS)

## 返回 [param id] 的海图启程留白；没有航路时沿用默认遮幕节奏。
func departure_lead_seconds(id: String) -> float:
	return DEPARTURE_LEAD_SECONDS if chart.has_course(id) else 0.0

## 正式切场请求被接受后，为 [param id] 播放一次可与遮幕重叠的启程。
func play_departure(id: String) -> void:
	if not chart.has_course(id):
		return
	_departure_id = id
	_animate_departure(1.0, DEPARTURE_SECONDS)

## 路由失败时从当前取景平缓回到原位，保留已经选中的目的地。
func reset_departure() -> void:
	if _departure > 0.0:
		_animate_departure(0.0, 0.18)
	elif _departure_motion != null and _departure_motion.is_valid():
		_departure_motion.kill()

## 将当前启程进度在 [param seconds] 秒内推进到 [param target]。
func _animate_departure(target: float, seconds: float) -> void:
	if _departure_motion != null and _departure_motion.is_valid():
		_departure_motion.kill()
	_departure_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_departure_motion.tween_method(_set_departure, _departure, target, seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## 用 [param amount] 同步航标与取景，有效范围为 0 到 1。
func _set_departure(amount: float) -> void:
	_departure = amount
	chart.apply_departure(_departure_id, amount)

## 为 [param id] 按需建立 [param art] 的图层，本次打开内复用贴图和布局。
func _prepare_poster(id: String, art: Texture2D) -> void:
	if _poster_layers.has(id):
		return
	var picture := TextureRect.new() # 每个图层只借用一份已有缩略图纹理。
	picture.texture = art
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.hide()
	_poster_stack.add_child(picture)
	picture.size = _poster_stack.size
	_poster_layers[id] = picture

## 根据 [param selection] 的起点按 [param progress] 绘制一帧完整海图。
## 缩略图按权重合成，底图保持实色，反选时也不闪出底板。
func _paint_selection(progress: float, selection: Selection) -> void:
	var blend: float = smoothstep(0.0, 0.89, progress) # 先稳定缩略图，给航标留下短暂的收笔时间。
	var covered := 0.0 # 已提交的底部图层累计权重。
	for id: String in _poster_layers: # 登记顺序固定，连续重选不会改变叠放关系。
		var image: TextureRect = _poster_layers[id] # 未参与过渡的图层保持隐藏。
		var weight: float = lerpf(selection.weights.get(id, 0.0), 1.0 if id == selection.target else 0.0, blend) # 当前真实画面份额。
		_weights[id] = weight
		image.visible = weight > 0.0001
		if image.visible:
			covered += weight
			image.modulate.a = weight / covered
	var extent: float = lerpf(selection.extent, 1.0, smoothstep(0.02, 1.0, progress)) # 航迹的笔尖以真实弧长推进。
	chart.apply_selection(_weights, selection.target, extent)
	_paint_copy(progress, selection)

## 随 [param progress] 淡出 [param selection] 的旧文字后换页，再淡入新文字。
func _paint_copy(progress: float, selection: Selection) -> void:
	if not selection.swap_copy or progress < COPY_SWAP:
		var fraction: float = smoothstep(0.0, COPY_SWAP, progress) # 从被打断的透明度与位置继续。
		var target_pose := Vector2(-4.0, 0.0) if selection.swap_copy else Vector2(0.0, 1.0) # 反选回可见情报时直接回正。
		var pose: Vector2 = selection.copy_pose.lerp(target_pose, fraction) # x 是纵向位置，y 是透明度。
		_copy_group.position.y = pose.x
		_copy_group.modulate.a = pose.y
		return
	if _copy_id != selection.target:
		_copy_group.modulate.a = 0.0
		_apply_copy(selection.target, selection.detail)
	var appear: float = smoothstep(COPY_SWAP, 0.72, progress) # 新文字由下方轻移到原有阅读位置。
	_copy_group.position.y = lerpf(7.0, 0.0, appear)
	_copy_group.modulate.a = appear

## 将 [param id] 的整组 [param detail] 在不可见时一次性替换。
func _apply_copy(id: String, detail: Dictionary) -> void:
	_copy_id = id
	_name_label.text = detail.title
	_description.text = detail.description
	if is_instance_valid(_reading):
		_reading.scroll_vertical = 0
	_badge.text = detail.badge
	_badge.size.x = maxf(74.0, _badge.get_minimum_size().x)
	_origin_label.text = "○  " + str(detail.origin)
	_origin_label.visible = not str(detail.origin).is_empty()
	_destination_label.text = "◆  " + str(detail.arrival)
	_destination_label.visible = not str(detail.arrival).is_empty()

## 海图内部的指北针不拦截用户点击。
func _add_chart_compass() -> void:
	_compass = Control.new()
	_compass.mouse_filter = MOUSE_FILTER_IGNORE
	chart.add_child(_compass)
	var north := Style.text(_compass, Rect2(30, 22, 44, 24), "北", 18, Style.BRASS) # 位于海面的左上方。
	north.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	north.add_theme_color_override("font_outline_color", Style.SHELL)
	north.add_theme_constant_override("outline_size", 2)
	var needle := Control.new() # 与原画独立的方向提示。
	needle.mouse_filter = MOUSE_FILTER_IGNORE
	Style.place(needle, Rect2(43, 49, 18, 34))
	needle.draw.connect(_draw_needle.bind(needle))
	_compass.add_child(needle)

## 在 [param needle] 中绘制指向图板北方的长菱形。
func _draw_needle(needle: Control) -> void:
	var outline := PackedVector2Array([Vector2(9, 0), Vector2(18, 17), Vector2(9, 34), Vector2(0, 17), Vector2(9, 0)]) # 闭合指针轮廓。
	needle.draw_polyline(outline, Style.BRASS, 1.7, true)
	needle.draw_colored_polygon(PackedVector2Array([Vector2(9, 2), Vector2(9, 32), Vector2(0, 17)]), Color("ddbd7fc8"))

## [param staggered] 在结构和字体之间分摊第一次装配。框体、文字和按钮保持同一布局。
func _create_detail(staggered: bool) -> void:
	var detail := Panel.new() # 同样的固定区域服务所有目的地。
	_detail = detail
	detail.name = "Detail"
	detail.mouse_filter = MOUSE_FILTER_STOP
	detail.add_theme_stylebox_override("panel", Style.frame(Style.PANEL, Style.LINE, 8))
	detail.clip_contents = true
	Style.place(detail, Rect2(1190, CONTENT_TOP, DETAIL_WIDTH, DETAIL_HEIGHT))
	add_child(detail)
	_poster_stack = Control.new()
	_poster_stack.name = "Posters"
	_poster_stack.mouse_filter = MOUSE_FILTER_IGNORE
	_poster_stack.clip_contents = true
	Style.place(_poster_stack, Rect2(1, 1, DETAIL_WIDTH - 2, 211))
	detail.add_child(_poster_stack)
	_copy_group = Control.new()
	_copy_group.name = "Copy"
	_copy_group.mouse_filter = MOUSE_FILTER_IGNORE
	detail.add_child(_copy_group)
	_badge = Style.text(_copy_group, Rect2(13, 13, 74, 27), "", 16, Color("ffebc5"))
	_badge.add_theme_stylebox_override("normal", Style.frame(Color("13282de8"), Color("b5a37b8a"), 4))
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_body = Control.new()
	_detail_body.mouse_filter = MOUSE_FILTER_IGNORE
	_copy_group.add_child(_detail_body)
	_name_label = Style.text(_detail_body, Rect2(28, 235, 310, 50), "", 40)
	_name_label.add_theme_font_override("font", Style.title_font(theme.default_font))
	if staggered:
		await get_tree().process_frame
	_description = Style.text(_detail_body, Rect2(28, 292, 310, 116), "", 18, Style.MUTED) # 给较长的介绍预留四行。
	_description.add_theme_constant_override("line_spacing", 2)
	_description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var route_top: float = _description.position.y + _description.size.y + 13.0 # 段落与航程分隔线留 13 个设计像素。
	_origin_label = Style.text(_detail_body, Rect2(29, route_top + 6, 310, 28), "", 18, Style.MINT)
	_destination_label = Style.text(_detail_body, Rect2(29, route_top + 43, 310, 28), "", 18, Style.BRASS)
	_detail_rule = ColorRect.new()
	_detail_rule.color = Style.LINE
	_detail_rule.mouse_filter = MOUSE_FILTER_IGNORE
	Style.place(_detail_rule, Rect2(28, route_top, 310, 1))
	detail.add_child(_detail_rule)
	action = Style.button(detail, Rect2(28, 656, 310, 48), "", true)
	action.name = "Action"
	_arrow = Style.text(action, Rect2(270, 0, 29, 48), "→", 23, Color("211b11")) # 方向标志不拦截按钮。
	_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
