## 伊芙星光的透明渐变几何；每个绘制节点只提交一个批次。
extends RefCounted

## 浓靛色的空气层，让日间亮天与白雪上的星芒仍有清楚的轮廓。
const ABYSS := Color("202953")
## 冷白星芒的冰蓝外缘。
const FROST := Color("83e1ff")
## 青色子星和南十字星尾迹的极光色。
const MINT := Color("6affdf")
## 蓝紫尾丝与近地弧光的过渡色。
const IRIS := Color("a79eff")
## 冷星内芯使用微蓝的月白。
const MOON := Color("f7fdff")
## 暖星与碎光的浅金。
const AMBER := Color("ffd18a")

## 四个精准的芒尖和四个内凹肩部，坐标乘半径后仍保留尖锐的剪影。
const STAR_RIM := [Vector2(1.0, 0.0), Vector2(0.18, 0.18), Vector2(0.0, 1.0),
	Vector2(-0.18, 0.18), Vector2(-1.0, 0.0), Vector2(-0.18, -0.18),
	Vector2(0.0, -1.0), Vector2(0.18, -0.18)]

## 本节点当前一帧的顺序顶点。
var _vertices := PackedVector2Array()
## 与顶点一一对应的光色和透明度。
var _colors := PackedColorArray()

## 将 [param a]、[param b]、[param c] 与三顶点的 [param ca]、[param cb]、[param cc] 加入透明网格。
func triangle(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_colors.append(ca)
	_colors.append(cb)
	_colors.append(cc)

## 用 [param a] 至 [param d] 接续两个截面；[param near]、[param far] 是沿轨迹的梯度。
func strip(a: Vector2, b: Vector2, c: Vector2, d: Vector2, near: Color, far: Color) -> void:
	triangle(a, b, c, near, near, far)
	triangle(a, c, d, near, far, far)

## 在 [param a] 至 [param b] 之间绘制羽化光丝。[param width_a]、[param width_b] 为全宽像素，
## [param near]、[param far] 是中线色；羽化透明边避免亮线在平移时跳动。
func stroke(a: Vector2, b: Vector2, width_a: float, width_b: float, near: Color, far: Color) -> void:
	if a.distance_squared_to(b) < 0.04 or maxf(near.a, far.a) < 0.012:
		return
	var normal: Vector2 = (b - a).normalized().orthogonal() * 0.5 # 由中线向两侧铺开。
	var edge_a: Vector2 = normal * width_a # 光丝起点的半宽。
	var edge_b: Vector2 = normal * width_b # 光丝末端的半宽。
	var empty_a := Color(near, 0.0) # 羽化边保留起点色相。
	var empty_b := Color(far, 0.0) # 尾端可独立染色。
	triangle(a, a + edge_a, b + edge_b, near, empty_a, empty_b)
	triangle(a, b + edge_b, b, near, empty_b, far)
	triangle(a, b, b - edge_b, near, far, empty_b)
	triangle(a, b - edge_b, a - edge_a, near, empty_b, empty_a)

## [param center] 周围的软空气光，[param radius] 为两个半径，[param tone] 为峰值光色，
## [param rotation] 使扁形辉光贴合彗尾或地表的实际方向。
func light(center: Vector2, radius: Vector2, tone: Color, rotation: float = 0.0) -> void:
	if tone.a < 0.012:
		return
	var haze := Color(tone, tone.a * 0.21) # 外圈亮度小于中心，过渡不留色带。
	var edge := Color(tone, 0.0) # 外缘完全透明。
	var previous: Vector2 = Vector2(radius.x, 0.0).rotated(rotation) # 闭环首截面。
	for index: int in range(1, 15): # 每团软光使用十四个固定截面。
		var current: Vector2 = (Vector2.from_angle(float(index) * TAU / 14.0) * radius).rotated(rotation) # 本截面方位。
		triangle(center, center + previous * 0.41, center + current * 0.41, tone, haze, haze)
		strip(center + previous * 0.41, center + current * 0.41, center + current, center + previous, haze, edge)
		previous = current

## 在 [param pose] 下添加一组四芒；[param tone] 染色尖端和羽化边，[param hot] 定义高亮内芯，
## [param opacity] 为当前画面的强度。各芒沿同一渐变发光，剪影在亮、暗底色上均保持连贯。
func _rays(pose: Transform2D, tone: Color, hot: Color, opacity: float) -> void:
	var center: Vector2 = pose.origin # 四芒共用同一个发光点。
	var white := Color(hot, opacity) # 星芯保留暖白或月白。
	var inner := Color(hot.lerp(tone, 0.26), opacity) # 过渡到纤细芒尖之前仍可读。
	var edge := Color(tone.lerp(hot, 0.25), opacity * 0.88) # 色相集中在边缘和尖端。
	var empty := Color(tone, 0.0) # 极短的透明余量给锐尖做抗锯齿。
	for index: int in STAR_RIM.size(): # 依次连接锐尖与凹肩。
		var next: int = (index + 1) % STAR_RIM.size() # 闭合整组四芒。
		var a: Vector2 = pose * STAR_RIM[index] - center # 第一条由星芯指向轮廓的射线。
		var b: Vector2 = pose * STAR_RIM[next] - center # 下一条射线。
		triangle(center, center + a * 0.48, center + b * 0.48, white, inner, inner)
		strip(center + a * 0.48, center + b * 0.48, center + b, center + a, inner, edge)
		strip(center + a, center + b, center + b * 1.13, center + a * 1.13, edge, empty)

## 在 [param center] 画出尖芒星体；[param radius] 为沿 [param direction] 及其垂线的半径，
## [param tone] 为芒色，[param opacity] 为亮度。[param secondary] 按比例加入较短斜芒，[param hot] 为芯色。
func star(center: Vector2, radius: Vector2, direction: Vector2, tone: Color, opacity: float,
		secondary: float = 0.0, hot: Color = MOON) -> void:
	if opacity < 0.012:
		return
	var angle: float = direction.angle() # 第一组只随真正的飞行方向或天轴变化。
	if secondary > 0.0:
		_rays(Transform2D(angle + PI * 0.25, radius * secondary, 0.0, center), tone, hot, opacity * 0.67)
	_rays(Transform2D(angle, radius, 0.0, center), tone, hot, opacity)

## [param index] 和 [param seed_value] 的确定性噪声只为装饰采样，返回 [0,1) 且不消费战斗随机流。
static func sample(index: int, seed_value: int) -> float:
	return fposmod(sin(float(index) * 12.9898 + float(seed_value % 2531) * 0.349) * 43758.5453, 1.0)

## 将累积的面片提交到 [param host] 当前的绘制回调；每个实例每帧只提交一次。
func submit(host: CanvasItem) -> void:
	if _vertices.is_empty():
		return
	var indices := PackedInt32Array() # 面片独立插值，三角形按堆叠顺序提交。
	indices.resize(_vertices.size())
	for index: int in indices.size(): # 固定顺序对应顶点的进栈顺序。
		indices[index] = index
	RenderingServer.canvas_item_add_triangle_array(host.get_canvas_item(), indices, _vertices, _colors)
