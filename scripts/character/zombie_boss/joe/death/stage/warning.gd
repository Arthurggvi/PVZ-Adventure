## 终场炉膛状态字幕。在人物左侧的负空间显示告警，留出胸腔与栈桥的运动区域。
extends CanvasLayer

## 绘制底衬、状态线和文字的局部画布。
var display: Node2D
## 标题与英文副行共用的系统字族，优先采用可显示中文的字体。
var font: Font
## 当前帧的演出时序与全场权限。
var q: Dictionary = {}
## 随实际游戏窗口调整的逻辑画面尺寸。
var size: Vector2

## 接管终场告警的显示层，绘制节点随导演一起释放。
func bind() -> void:
	layer = 55
	display = Node2D.new()
	add_child(display)
	display.draw.connect(_draw_warning)
	var typeface := SystemFont.new() # 使用本机可用的第一套中西文字形。
	typeface.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	typeface.font_weight = 650
	font = typeface

## [param state] 来自死亡总谱，同一时钟控制文字进退和镜头静默。
func sample(state: Dictionary) -> void:
	q = state
	size = get_viewport().get_visible_rect().size
	display.queue_redraw()

## 四段状态分别随解锁、失控、蓄满与停电出现，最后一段将字色降至冷灰。
func _draw_warning() -> void:
	if q.is_empty() or not q.final:
		return
	var t: float = q.t # 从接手死亡身体起算的秒数。
	var age: float = q.age # 相对主爆发生点的秒数。
	var alpha := 0. # 单个状态段的可见包络。
	var title: String # 状态主行。
	var caption: String # 现有终端的英文副行。
	if t >= q.command and t < q.compress_at - .4:
		alpha = smoothstep(q.command, q.command + .55, t) * (1. - smoothstep(q.compress_at - 1.1, q.compress_at - .4, t))
		title = "能源限制已解除"
		caption = "TERMINAL OVERRIDE  /  POWER LIMIT REMOVED"
	elif t >= q.compress_at and t < q.launch - .72:
		alpha = smoothstep(q.compress_at, q.compress_at + .55, t) * (1. - smoothstep(q.launch - 1.45, q.launch - .72, t))
		title = "约束系统失效"
		caption = "CONTAINMENT LOST"
	elif t >= q.launch + 1.8 and age < -.90:
		alpha = smoothstep(q.launch + 1.8, q.launch + 2.25, t) * (1. - smoothstep(q.main - 1.55, q.main - .90, t))
		title = "自毁能量已锁定"
		caption = "TERMINAL DISCHARGE  /  NO RETURN"
	elif age > 4.:
		alpha = smoothstep(4., 4.6, age) * (1. - smoothstep(6.1, 7.05, age)) * .82
		title = "信号中断"
		caption = "CONNECTION LOST"
	if alpha < .003:
		return

	var scale_factor := minf(size.x / 1066., size.y / 600.) # 保持字幕相对安全画幅的字号。
	var origin := Vector2(size.x * .060, size.y * .845) # 固定左下基线，宽屏也给爆心留足空间。
	display.draw_set_transform(origin, 0., Vector2.ONE * scale_factor)
	var accent := Color(.99, .45, .26, alpha) if age < 0. else Color(.53, .72, .83, alpha) # 随停电切换为冷灰。
	var width := maxf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x,
		font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x) # 支撑两行文字的实际宽度。
	var underlay := Color(.022, .024, .040, .79 * alpha) # 在亮炉壁上保持文字对比度。
	var edge := Color(underlay, 0.) # 衬底在最后几个字之后柔和退入现场。
	display.draw_polygon(PackedVector2Array([Vector2(-12., -28.), Vector2(width + 24., -28.),
		Vector2(width + 24., 23.), Vector2(-12., 23.)]), PackedColorArray([underlay, underlay, underlay, underlay]))
	display.draw_polygon(PackedVector2Array([Vector2(width + 24., -28.), Vector2(width + 70., -28.),
		Vector2(width + 70., 23.), Vector2(width + 24., 23.)]), PackedColorArray([underlay, edge, edge, underlay]))
	display.draw_rect(Rect2(-12., -28., 3., 51.), accent)
	var text_x := lerpf(12., 5., alpha) # 铭牌入场时只有文字作短距离横移。
	display.draw_string(font, Vector2(text_x, -2.), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(.98, .96, .94, alpha))
	display.draw_string(font, Vector2(text_x, 15.), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(.81, .86, .91, alpha))
	display.draw_set_transform(Vector2.ZERO)
