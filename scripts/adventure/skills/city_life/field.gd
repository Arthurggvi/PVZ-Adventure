## 都市人生战场公共画笔。所有坐标均由真实施法节点传入，不读取档案、不创建战斗时钟。
extends RefCounted

## 各岗位共用的径向柔光，只涉及一张小纹理。
const Light := preload("res://scripts/adventure/skills/clockmaker_art_ornaments.gd")
## 每张画材图集为三列两行。取样边界落在相邻分件间的透明处，保住小鸭伸出的喙。
const FRAMES := [
	Rect2(0, 0, 527, 516), Rect2(527, 0, 497, 516), Rect2(1024, 0, 512, 516),
	Rect2(0, 516, 527, 508), Rect2(527, 516, 497, 508), Rect2(1024, 516, 512, 508),
]
## 按动作加载短音，底层仍走游戏的效果音总线。
const Cue := preload("res://scripts/adventure/skills/character_skill_world_cue.gd")

## 在 [param host] 叠加短音 [param clip]，音量为 [param gain] 分贝、音高为 [param pitch] 倍。
static func sound(host: Node, clip: String, gain: float = -6.5, pitch: float = 1.0) -> void:
	Cue.play(host, "city_life/" + clip, gain, pitch)

## 返回当前 [param t] 在起始 [param start]、显现 [param up]、收束 [param down] 和结束 [param end] 之间的可见度。
static func gate(t: float, start: float, up: float, down: float, end: float) -> float:
	return smoothstep(start, up, t) * (1.0 - smoothstep(down, end, t))

## 在 [param c] 上绘制 [param atlas] 的分件 [param cell]，以 [param pivot] 为原图格内像素锚点。
## [param at] 是锚点的目标坐标，[param span] 是方格边长，[param turn] 是弧度，[param ink] 控制着色。
## [param stretch] 为局部缩放，横向取负可镜像。结束时恢复恒等变换。
static func stamp(c: CanvasItem, atlas: Texture2D, cell: int, at: Vector2, span: float, turn: float = 0.0,
		ink: Color = Color.WHITE, stretch: Vector2 = Vector2.ONE, pivot: Vector2 = Vector2(256, 256)) -> void:
	if ink.a < 0.004 or span < 0.2:
		return
	var frame: Rect2 = FRAMES[cell] # 透明分隔缝只影响取样，不改变分件坐标。
	var origin := Vector2(cell % 3, floori(cell / 3.0)) * 512.0 # 设计方格的左上角。
	c.draw_set_transform(at, turn, stretch * (span / 512.0))
	c.draw_texture_rect_region(atlas, Rect2(frame.position - origin - pivot, frame.size), frame, ink)
	c.draw_set_transform(Vector2.ZERO)

## 以 [param p] 为中心，在 [param c] 上投下 [param size] 大的 [param color] 色光。
static func glow(c: CanvasItem, p: Vector2, size: Vector2, color: Color) -> void:
	Light.glow(c, p, size, color)

## [param c] 的触点 [param p] 以 [param r] 为长轴，短亮芯与 [param color] 柔光一起绕 [param angle] 展开。
static func glint(c: CanvasItem, p: Vector2, r: float, color: Color, angle: float = 0.0) -> void:
	if r < 0.3 or color.a < 0.01:
		return
	glow(c, p, Vector2.ONE * r * 3.7, Color(color, color.a * 0.72))
	var ray := Vector2.from_angle(angle) * r # 主芒延续移动方向。
	var side := ray.orthogonal() # 交叉短芒。
	var core := Color(color.lerp(Color.WHITE, 0.85), color.a) # 中心偏白，周边保留岗位颜色。
	c.draw_primitive(PackedVector2Array([p - ray, p + side * 0.13, p + ray, p - side * 0.13]), PackedColorArray([core]), PackedVector2Array())
	c.draw_primitive(PackedVector2Array([p - side * 0.72, p + ray * 0.13, p + side * 0.72, p - ray * 0.13]), PackedColorArray([core]), PackedVector2Array())

## 在 [param c] 的实际路径 [param points] 上铺开一条由 [param tail] 过渡至 [param head] 的色带。
## [param width] 为最宽处总宽，[param offset] 为横向偏移所占的宽度比例。急转弯也只连接相邻截面。
static func ribbon(c: CanvasItem, points: PackedVector2Array, width: float, tail: Color, head: Color, offset: float = 0.0) -> void:
	var last := points.size() - 1 # 最后一点通常是当前施法触点。
	if last < 1 or width <= 0.1 or maxf(tail.a, head.a) < 0.01:
		return
	var previous := points[0] # 起点收拢为笔尖。
	var side := Vector2.ZERO # 上一个截面的半宽。
	var color := tail # 只做沿弧线的色彩插值。
	for i: int in range(1, last + 1): # 相邻两段共享法向，避免弯折处留下裂口。
		var u := float(i) / last # 这点处于整条带子的位置。
		var normal := (points[mini(i + 1, last)] - points[i - 1]).normalized().orthogonal() # 以相邻轨迹求切线。
		var edge := normal * (0.5 * width * sqrt(u) * (1.0 - 0.34 * pow(u, 9.0))) # 靠近折返点向里收锋。
		var center := points[i] + normal * offset * width # 亮边与主笔触并行。
		var ink := tail.lerp(head, u) # 笔头迎光。
		c.draw_primitive(PackedVector2Array([previous + side, center + edge, center - edge, previous - side]),
			PackedColorArray([color, ink, ink, color]), PackedVector2Array())
		previous = center
		side = edge
		color = ink
