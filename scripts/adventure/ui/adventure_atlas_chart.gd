## 世界航海图的地标、航迹和启程演出。导航与加载仍由窗口宿主负责。
extends Control

## 目的地图钉。
const Pin = preload("res://scripts/adventure/ui/adventure_atlas_pin.gd")
## 海图轮廓及高光色板。
const Style = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 航路虚线的节距和实线长度，单位为图框设计像素。
const DASH_STEP := 12
## 一条虚线段实际占用的设计像素。
const DASH_LENGTH := 4.8

## 本窗口内的一条航路。路径支持沿弧长行进，虚线可合批绘制。
class Course extends RefCounted:
	## 经航点拟合的真实航向。
	var curve := Curve2D.new()
	## 烘焙后的总弧长，单位为海图设计像素。
	var length := 0.0
	## 出航取景和抵达涟漪共用的目的地坐标。
	var arrival := Vector2.ZERO
	## 预采样虚线，每两个点构成一段。
	var dashes := PackedVector2Array()
	## 选线路径已画到的弧长比例，退场时保留。
	var extent := 0.0
	## 保留分段虚线绘制指令，渐变只调整自身透明度。
	var stroke: Node2D
	## 当前提交到虚线层的比例，包含出航船标补亮的部分。
	var painted_extent := 0.0

## 原画、航路和图钉共用的取景层。外部线框和指北针固定不动。
var _map_layer: Control
## 各条虚线独立保留画指令，改变一条不会重新画其他航线。
var _strokes: Node2D
## 移动航标、光尾与抵达涟漪共用的绘制层。
var _beacons: Node2D
## 每个开放目的地只缓存一条已计算的航路。
var _courses: Dictionary[String, Course] = {}
## 当前实际的航路与图钉亮度，快速改选时保留。
var _weights: Dictionary[String, float] = {}
## 启程演出的路由 ID，空值表示未起航。
var _departure_id := ""
## 启程时沿航路推进的 0 到 1 进度。
var _departure := 0.0
## 港口取景完成后从实际码头补上图钉和航线。其他来源原样显示全幅。
var _harbor_ink := 1.0
## 当前图面中已装配的目的地图钉，以稳定 ID 索引。
var pins: Dictionary[String, Pin] = {}

## 用 [param texture] 建立固定边框中的原画和坐标一致的取景层。
func setup(texture: Texture2D) -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_map_layer = Control.new()
	_map_layer.name = "MapLayer"
	_map_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_map_layer)
	_map_layer.size = size
	var art := TextureRect.new() # 原画只算一次布局。
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = MOUSE_FILTER_IGNORE
	_map_layer.add_child(art)
	art.size = size
	_strokes = Node2D.new()
	_strokes.name = "Strokes"
	_map_layer.add_child(_strokes)
	_beacons = Node2D.new()
	_beacons.name = "Beacons"
	_beacons.draw.connect(_draw_beacons)
	_map_layer.add_child(_beacons)
	var outline := Panel.new() # 线框位于取景层之外，画面推近时仍压在边缘。
	outline.mouse_filter = MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override("panel", Style.frame(Color.TRANSPARENT, Color("ddbd7f78"), 5))
	add_child(outline)
	outline.size = size

## 添加由 [param id] 和 [param caption] 辨识的图钉，[param position_ratio] 对应原画。
## [param kind] 为绘制角色，[param callback] 负责选中，[param allowed] 来自正式目录许可。
func add_pin(id: String, caption: String, position_ratio: Vector2, kind: String,
		callback: Callable, allowed: bool) -> Pin:
	var pin := Pin.new() # 图钉只发出选择意图。
	pin.name = id
	_map_layer.add_child(pin)
	pin.setup(caption, kind)
	pin.project_to(position_ratio * size, size.x)
	pin.disabled = not allowed
	if not allowed:
		pin.focus_mode = FOCUS_NONE
	pin.pressed.connect(callback)
	pins[id] = pin
	return pin

## 使用 [param points] 为 [param id] 预计算虚线及可连续取样的曲线。
func prepare_course(id: String, points: PackedVector2Array) -> void:
	if points.size() < 2 or _courses.has(id):
		return
	var course := Course.new() # 不在输入过程中重复读取或生成贴图。
	course.curve.bake_interval = 3.0
	for index: int in points.size(): # Catmull-Rom 切向让转向连续。
		var center: Vector2 = points[index] * size # 当前航点的设计坐标。
		var previous: Vector2 = points[maxi(0, index - 1)] * size # 首端使用单侧切向。
		var following: Vector2 = points[mini(points.size() - 1, index + 1)] * size # 尾端使用单侧切向。
		var tangent: Vector2 = (following - previous) / 6.0 # 贝塞尔柄按相邻航点距离计算。
		course.curve.add_point(center, -tangent, tangent)
	course.length = course.curve.get_baked_length()
	if course.length <= 0.001:
		return
	course.arrival = course.curve.sample_baked(course.length)
	for offset: int in range(0, ceili(course.length), DASH_STEP): # 折点处也维持连续节距。
		course.dashes.append(course.curve.sample_baked(float(offset), true))
		course.dashes.append(course.curve.sample_baked(minf(course.length, float(offset) + DASH_LENGTH), true))
	course.stroke = Node2D.new()
	course.stroke.name = id
	course.stroke.hide()
	course.stroke.draw.connect(_draw_course.bind(course))
	_strokes.add_child(course.stroke)
	_courses[id] = course

## 查询 [param id] 是否存在出发点和目的地之间的有效航路。
func has_course(id: String) -> bool:
	return _courses.has(id)

## 返回 [param id] 当前实际绘制到的比例，用于从打断位置接续。
func course_extent(id: String) -> float:
	var course: Course = _courses.get(id) # 无航路的场景没有方向标。
	return course.extent if course != null else 0.0

## 用 [param weights] 更新亮度，同时把 [param target] 的航路绘制到 [param extent]。
func apply_selection(weights: Dictionary[String, float], target: String, extent: float) -> void:
	_weights = weights
	if _courses.has(target):
		_courses[target].extent = extent
	for id: String in pins: # 交互矩形不随显示变化。
		var amount: float = _weights.get(id, 0.0) # 中断过渡时是实际的旧亮度。
		pins[id].set_selection_amount(amount)
		var course: Course = _courses.get(id) # 已完全淡出的旧线路下次从头描线。
		if course != null and id != target and amount <= 0.001:
			course.extent = 0.0
	_beacons.queue_redraw()
	_refresh_strokes()

## [param id] 和 [param amount] 共同驱动向目的地取景与出港航标。
func apply_departure(id: String, amount: float) -> void:
	if amount > 0.0 and id != _departure_id and _courses.has(id):
		_map_layer.pivot_offset = _courses[id].arrival
	_departure = amount
	_departure_id = id if amount > 0.0 else ""
	var approach: float = smoothstep(0.08, 1.0, amount) # 船先离岸，海图随后跟进。
	_map_layer.scale = Vector2.ONE * (1.0 + 0.068 * approach)
	_refresh_strokes()
	_beacons.queue_redraw()

## [param amount] 从港口起点补出原生航线，只作用于图钉和线段。
func set_harbor_ink(amount: float) -> void:
	if is_equal_approx(_harbor_ink, amount):
		return
	_harbor_ink = amount
	for id: String in pins: # 港湾圆点先交接，名称与其他地标再接入。
		if id == "town":
			pins[id].set_caption_presence(smoothstep(0.08, 0.59, amount))
		else:
			pins[id].modulate.a = smoothstep(0.18, 1.0, amount)
	_refresh_strokes()
	_beacons.queue_redraw()

## 同步各条虚线的实际亮度。只有描到的长度改变才提交新画指令。
func _refresh_strokes() -> void:
	for id: String in _courses: # 每条虚线独立保留绘制指令。
		var course: Course = _courses[id] # 本次打开缓存的路线与绘制层。
		var weight: float = _weights.get(id, 0.0) # 渐变交给 CanvasItem 的透明度。
		var extent: float = maxf(course.extent, _departure) if id == _departure_id else course.extent # 出航可继续点亮尚未描到的部分。
		extent *= _harbor_ink
		course.stroke.visible = weight > 0.001 and extent > 0.001
		if not course.stroke.visible:
			continue
		var opacity := Color(1.0, 1.0, 1.0, weight) # 保留虚线原来的色值和描边比例。
		if course.stroke.self_modulate != opacity:
			course.stroke.self_modulate = opacity
		if not is_equal_approx(course.painted_extent, extent):
			course.painted_extent = extent
			course.stroke.queue_redraw()

## 仅更新正在移动的航标及涟漪，完整航线不随船重绘。
func _draw_beacons() -> void:
	for id: String in _courses: # 退场时仍按旧笔尖位置淡出。
		var course: Course = _courses[id] # 地理位置与虚线一致。
		var weight: float = _weights.get(id, 0.0) # 退场时使用实际画面亮度。
		var traced: float = course.extent * _harbor_ink # 描线笔尖的实际位置。
		var underway: bool = id == _departure_id # 正式出航的路线另有起航船标。
		if weight > 0.001 and traced > 0.003 and traced < 0.997:
			var stroke_light: float = minf(1.0, sqrt(weight) * sin(traced * PI) * 1.55) # 选线笔尖在完成时收光。
			if underway:
				stroke_light *= 1.0 - smoothstep(0.0, 0.24, _departure) # 船标起步时让仍在半途的笔尖淡出。
			_draw_beacon(course, traced, stroke_light, false)
		if underway:
			_draw_beacon(course, _departure, smoothstep(0.0, 0.23, _departure), true)
			_draw_arrival(course, smoothstep(0.77, 1.0, _departure))

## 提交 [param course] 当前长度下的虚线及正在描绘的末段，亮度由对应绘制层统一处理。
func _draw_course(course: Course) -> void:
	var stroke: Node2D = course.stroke # 本路线独立的画指令拥有者。
	var extent: float = course.painted_extent # 提交到绘制层的归一化长度。
	var dashes: PackedVector2Array = course.dashes # 绘制时复用已烘好的虚线坐标。
	var shade := Color(0.043, 0.14, 0.17, 0.82) # 海岸边的细描边。
	var gold := Color(0.96, 0.84, 0.56) # 航迹和主操作共用暖金。
	var segment_count: int = dashes.size() >> 1 # 一条线段有两个端点。
	var head: float = course.length * extent / float(DASH_STEP) # 与航标使用同一弧长。
	var offset_in_dash: float = fposmod(head, 1.0) * float(DASH_STEP) # 当前节距内的实线或留白。
	var complete: int = segment_count if extent >= 1.0 else mini(segment_count, floori(head)) # 已经过的完整节距。
	if complete > 0:
		var painted: PackedVector2Array = dashes if complete == segment_count else dashes.slice(0, complete * 2) # 完整段只提交两条画指令。
		stroke.draw_multiline(painted, shade, 5.0, true)
		stroke.draw_multiline(painted, gold, 2.0, true)
	if complete < segment_count and offset_in_dash > 0.0:
		var start: Vector2 = dashes[complete * 2] # 最后一段的原始起点。
		var tip: Vector2 = start.lerp(dashes[complete * 2 + 1], minf(1.0, offset_in_dash / DASH_LENGTH)) # 留白阶段停在实线末端。
		stroke.draw_line(start, tip, shade, 5.0, true)
		stroke.draw_line(start, tip, gold, 2.0, true)

## 在 [param course] 的弧长比例 [param progress] 绘制方向航标。
## [param intensity] 决定高光强度，[param sailing] 使启程船标比普通描线笔尖更清楚。
func _draw_beacon(course: Course, progress: float, intensity: float, sailing: bool) -> void:
	if intensity <= 0.002:
		return
	var offset: float = course.length * progress # 船标行进与描线路径共用弧长。
	var point: Vector2 = course.curve.sample_baked(offset, true) # 船标位置。
	var forward: Vector2 = (course.curve.sample_baked(minf(course.length, offset + 5.0), true) \
		- course.curve.sample_baked(maxf(0.0, offset - 5.0), true)).normalized() # 两侧取样避免首尾转向突跳。
	var side: Vector2 = forward.orthogonal() # 尾迹的法向。
	var path_glow := PackedVector2Array() # 只沿船后少量真实航线取样。
	var wake_length := 95.0 if sailing else 52.0 # 设计像素下的尾迹长度。
	for step: int in 7: # 数量有限的折点足够描绘这一小段弧线。
		path_glow.append(course.curve.sample_baked(maxf(0.0, offset - wake_length * (1.0 - float(step) / 6.0)), true))
	_beacons.draw_polyline(path_glow, Color(0.98, 0.78, 0.36, 0.11 * intensity), 10.0 if sailing else 7.5, true)
	_beacons.draw_polyline(path_glow, Color(1.0, 0.92, 0.67, 0.55 * intensity), 2.1, true)
	var radius := 12.0 if sailing else 7.0 # 启程船标在短时遮幕前仍容易辨认。
	_beacons.draw_arc(point, radius, 0.0, TAU, 26, Color(0.98, 0.84, 0.53, 0.48 * intensity), 1.25, true)
	var keel: PackedVector2Array = PackedVector2Array([
		point + forward * radius, point - forward * radius * 0.52 + side * radius * 0.44,
		point - forward * radius * 0.17, point - forward * radius * 0.52 - side * radius * 0.44,
	]) # 指南针式船标，尖端沿真正的航向。
	_beacons.draw_colored_polygon(keel, Color(1.0, 0.94, 0.72, intensity))

## 在 [param course] 的目的地画出扩散的抵达涟漪。[param progress] 为涟漪自身进度。
func _draw_arrival(course: Course, progress: float) -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	var radius: float = lerpf(13.0, 38.0, progress) # 设计像素下从图钉向海面扩散。
	var fade: float = sin(PI * progress) # 轮廓从柔和亮起到被遮幕接走。
	_beacons.draw_arc(course.arrival, radius, 0.0, TAU, 32, Color(0.98, 0.84, 0.53, 0.66 * fade), 1.6, true)
