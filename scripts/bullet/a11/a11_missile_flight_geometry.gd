## A11 飞行喷流和风切线的顶点色几何，同一发导弹只占一个特效批次。
extends RefCounted

## 母版喷口相对于飞行逻辑枢轴的位置。推力向局部负 X 排出。
const NOZZLE := Vector2(-291.0, 0.0)
## 原画红色锥尖在素材坐标中的实际位置，与碰撞共用。
const NOSE := Vector2(294.0, 0.0)
## 正常与兼容画质的尾焰分段数。
const FULL_SEGMENTS: int = 10
## 少量分段也能保留近喷口的蓝白芯和温暖外焰。
const LOW_SEGMENTS: int = 6
## 七列从一侧透明边缘穿过连续的橙、金、白芯到另一侧。
const CROSS_SECTION: Array[float] = [-1.56, -1.0, -0.59, 0.0, 0.59, 1.0, 1.56]
## 一次性压缩亮迹从发出到完全透明的战斗秒。
const PULSE_SECONDS: float = 0.25

## 正常档的固定连边拓扑，由所有导弹共同使用。
static var _full_links := PackedInt32Array()
## 兼容档的固定连边拓扑。
static var _low_links := PackedInt32Array()

## 本发用于喷流和短线的画布局部顶点。
var _vertices := PackedVector2Array()
## 中心不透明、外围连续衰减的逐点颜色。
var _colors := PackedColorArray()
## 以原色顺序绘制，进一步追加的尾迹可和初始喷流一起提交。
var _indices := PackedInt32Array()


## 首次创建时建立共享的固定喷流连接关系。
func _init() -> void:
	if _full_links.is_empty():
		_full_links = _build_links(FULL_SEGMENTS)
		_low_links = _build_links(LOW_SEGMENTS)


## 返回 [param seconds] 发射后时刻的美术微动。[param facing] 为世界横向朝向，反转时曲线仍抬头。
static func departure_pose(seconds: float, facing: float) -> Transform2D:
	var phase: float = fposmod(seconds, 1.0) * TAU # 入巡航后的细微推进振动保持连续。
	var dip: float = smoothstep(0.0, 0.045, seconds) * (1.0 - smoothstep(0.052, 0.115, seconds)) # 刚出膛时短暂下沉。
	var rise: float = smoothstep(0.039, 0.148, seconds) * (1.0 - smoothstep(0.173, 0.447, seconds)) # 抬头峰值对准进入加速段。
	var settle: float = smoothstep(0.25, 0.386, seconds) * (1.0 - smoothstep(0.394, 0.55, seconds)) # 回正时一次轻微弹性回落。
	var angle: float = facing * deg_to_rad(0.64 * dip - 3.17 * rise + 0.42 * settle + 0.27 * sin(3.0 * phase) + 0.11 * sin(7.0 * phase)) # 鼻尖相对真实位置始终在约四个世界像素内。
	return Transform2D(angle, NOSE - NOSE.rotated(angle)) # 绕真实鼻尖俯仰，观察到的尖端保持在水平弹道。


## 起爆后只清空跟随喷流，仍可用同一批次绘制已经在空气中的尾迹。
func clear() -> void:
	_vertices.clear()
	_colors.clear()
	_indices.clear()


## 开始一帧新批次。[param pose] 使喷口匹配当前视觉枢轴，[param seconds] 取战斗时钟。
## [param reduced] 减少分段，[param throttle] 控制拉长收窄的焰形及内部移动压缩波。
func plume(pose: Transform2D, seconds: float, reduced: bool, throttle: float) -> void:
	var phase: float = fposmod(seconds, 1.0) * TAU # 3、5、9 Hz 波形在一秒边界一致。
	var drive: float = lerpf(0.55, 0.34, throttle) * sin(phase * 5.0) + lerpf(0.25, 0.46, throttle) * sin(phase * 9.0 + 0.7) + 0.20 * cos(phase * 3.0) # 高速段的高频推力更强。
	var length: float = lerpf(352.0, 567.0, throttle) + lerpf(18.0, 31.0, throttle) * drive # 加速时把尾焰拉成长而窄的亮芯。
	var steps: int = LOW_SEGMENTS if reduced else FULL_SEGMENTS # 根据画质选择同样形状的采样密度。
	var columns: int = CROSS_SECTION.size() # 各行共用一套不对称锥形截面。
	_vertices.resize((steps + 1) * columns)
	_colors.resize(_vertices.size())
	_indices.clear()
	_indices.append_array(_low_links if reduced else _full_links)
	for row: int in range(steps + 1): # 从紧贴喷口的蓝白热芯采样到远端赤橙尾尖。
		var u: float = float(row) / float(steps) # 沿负 X 从口沿到尾尖。
		var line_y: float = (3.0 + 8.1 * u) * u * sin(phase * 5.0 - (9.7 + 6.8 * throttle) * u) # 波峰逐步向后传播。
		var wrinkle: float = sin(phase * 9.0 - 23.0 * u) * sin(PI * u) # 金焰上向后游走的收缩与明度节奏。
		var base: float = lerpf(42.0, 33.0, throttle) + 4.4 * drive # 从宽暖喷焰压成高速窄芯。
		var band: float = base * pow(maxf(0.001, 1.0 - u), 0.71) * (1.0 + 0.23 * wrinkle) # 收束轮廓残留少量湍流。
		var fade: float = 1.0 - smoothstep(lerpf(0.66, 0.77, throttle), 1.0, u) # 高速段保留更长的可读金橙末焰。
		var cold: float = 1.0 - smoothstep(0.03, lerpf(0.28, 0.40, throttle), u) # 蓝白的热芯向下游延伸。
		var corona: Color = Color(0.91, 0.23, 0.065, 0.78 * fade).lerp(Color(0.19, 0.53, 0.89, 0.79 * fade), cold) # 外层仍以蓝橙边缘衬托亮背景。
		var mantle: Color = Color(1.0, 0.75 + 0.13 * wrinkle, 0.30, fade).lerp(Color(1.0, 0.38, 0.06, 0.89 * fade), smoothstep(0.29, 0.96, u)).lerp(Color(0.55, 0.86, 1.0, fade), cold) # 金色过渡层。
		var core: Color = Color(1.0, 0.99, 0.90, fade).lerp(Color(1.0, 0.51, 0.12, fade), smoothstep(0.41, 0.91, u)).lerp(Color(0.93, 0.99, 1.0, fade), cold) # 连续白热轴。
		var edge := Color(corona, 0.0) # 外缘和附近色相一致，只衰减透明度。
		var colors := PackedColorArray([edge, corona, mantle, core, mantle, corona, edge]) # 两侧只保留一次柔和色带。
		var center: Vector2 = NOZZLE + Vector2(5.0 - u * length, line_y) # 口沿略压进深色喷口之后由机身盖住。
		var roll: float = 0.10 * sin(phase * 5.0 - 19.0 * u + 1.1) * u # 上下轮廓不做单纯镜像。
		for column: int in columns: # 相邻横截共享顶点，生成羽化带和实体芯。
			var radius: float = CROSS_SECTION[column] # 带正负号以选择上下边缘。
			var vertex: int = row * columns + column # 本截面的连续存储位置。
			_vertices[vertex] = pose * (center + Vector2(0.0, band * radius * (1.0 + signf(radius) * roll)))
			_colors[vertex] = colors[column]
	for index: int in (1 if reduced else 3): # 高压点沿蓝白芯依次浮动，小面积提亮。
		var at: float = 29.0 + lerpf(29.0, 43.0, throttle) * index + 4.4 * sin(phase * 5.0 + 0.82 * index) # 稳态高推力下沿轴拉开。
		var center: Vector2 = NOZZLE - Vector2(at, 1.2 * sin(phase * 3.0 - index)) # 局部喷流中线。
		var half: float = 12.0 + 4.0 * throttle - 2.4 * index # 越往远处亮点越小。
		streak(pose * (center + Vector2(half, 0.0)), pose * (center - Vector2(half, 0.0)),
			7.4 - 1.55 * index, Color(1.0, 0.99, 0.91, 0.80 - 0.14 * index), 0.52)


## 从已脱离的 [param pose] 和 [param drift] 采样亮压缩波。[param seconds] 为脉冲年龄，[param reduced] 减少旁边短火丝。
func separation(pose: Transform2D, drift: Vector2, seconds: float, reduced: bool) -> void:
	var u: float = clampf(seconds / PULSE_SECONDS, 0.0, 1.0) # 闪峰先长出来，离开火焰后再熄灭。
	var amount: float = smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.44, 1.0, u)) # 一次连续的强光，无持续闪烁。
	if amount <= 0.004:
		return
	var center: Vector2 = pose * (NOZZLE - Vector2(39.0 + 120.0 * u + 550.0 * u * u, 0.0)) + drift # 沿出生时的喷口轴向后加速。
	var axis: Vector2 = pose.x # 旧轴经过世界变换，起爆和后来转弯都不会拉回机尾。
	var head: Vector2 = center + axis * (20.0 + 13.0 * u) # 冷白亮芯靠近压缩团的前端。
	var tail: Vector2 = center - axis * (31.0 + 82.0 * u) # 越往后越细长。
	streak(head, tail, lerpf(19.0, 6.0, u), Color(1.0, 0.42, 0.12, amount * 0.82), 0.31)
	streak(head, tail.lerp(head, 0.31), lerpf(9.1, 3.6, u), Color(0.72, 0.94, 1.0, amount), 0.37)
	if not reduced:
		for sign_value: float in [-1.0, 1.0]: # 两道剪切细火丝沿着亮团外缘扩散。
			var edge: Vector2 = center + pose.y * sign_value * (11.0 + 28.0 * u) # 少量径向分离。
			streak(edge, edge + (tail - center) * 0.78, 3.4, Color(1.0, 0.67, 0.30, amount * 0.64))


## 将 [param start] 至 [param finish] 的世界风切线以暗边和细冷芯叠画。[param variation] 改变宽度，[param fade] 控制消散。
func contrail(start: Vector2, finish: Vector2, variation: float, fade: float) -> void:
	streak(start, finish, 6.2 + 3.4 * variation, Color(0.13, 0.21, 0.29, 0.62 * fade), 0.26)
	streak(start, finish, 2.9 + 1.7 * variation, Color(0.72, 0.89, 0.98, 0.90 * fade), 0.26)


## 将 [param start] 到 [param finish] 的短线加进批次。[param width] 为艺术像素半宽，
## [param tint] 含亮点透明度，[param apex] 定位高亮脊线在短线中的比例。
func streak(start: Vector2, finish: Vector2, width: float, tint: Color, apex: float = 0.23) -> void:
	var start_index: int = _vertices.size() # 每条短线只需要五个顶点。
	var spine: Vector2 = start.lerp(finish, apex) # 渐变最亮处靠近短线前缘。
	var side: Vector2 = (finish - start).orthogonal().normalized() * width # 飞弹转向后仍跟随这条旧线的方向。
	var clear := Color(tint, 0.0) # 尾尖和侧边都羽化。
	_vertices.append_array(PackedVector2Array([start, spine + side, finish, spine - side, spine]))
	_colors.append_array(PackedColorArray([Color(tint, 0.19 * tint.a), clear, clear, clear, tint]))
	_indices.append_array(PackedInt32Array([start_index, start_index + 1, start_index + 4,
		start_index + 1, start_index + 2, start_index + 4, start_index + 2, start_index + 3,
		start_index + 4, start_index + 3, start_index, start_index + 4]))


## 将本发全部局部顶点色送到已进入绘制流程的 [param canvas]，无需材质或软光纹理。
func submit(canvas: RID) -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas, _indices, _vertices, _colors)


## 返回 [param sections] 段锥形带的固定三角索引。
static func _build_links(sections: int) -> PackedInt32Array:
	var links := PackedInt32Array() # 各段用一行顶点连接前后截面。
	var columns: int = CROSS_SECTION.size() # 截面宽度恒定。
	for row: int in sections: # 每段连接两个相邻截面。
		for column: int in columns - 1: # 每对横向相邻顶点组成两个三角。
			var first: int = row * columns + column # 当前小矩形第一点。
			var next: int = first + columns # 下一截面的同列点。
			links.append_array(PackedInt32Array([first, next, first + 1, first + 1, next, next + 1]))
	return links
