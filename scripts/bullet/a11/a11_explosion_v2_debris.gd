## A11 爆炸的装甲裁区与速度拖影。每个爆点最多提交两个三角形批次。
extends RefCounted

## 使用飞行中的原弹体纹理，碎块仅改变采样区域和刚体姿态。
const BODY: Texture2D = preload("res://assets/adventure/projectiles/a11/missile_body.png")
## 运行时纹理的素材像素尺寸。
const ART_SIZE := Vector2(600.0, 169.0)
## 飞行姿态原点在弹体纹理中的像素坐标。
const ART_PIVOT := Vector2(300.0, 84.0)
## 爆射视觉中心比飞行姿态原点略偏向弹头。
const BURST_CENTER := Vector2(20.0, 0.0)
## 优先保留喷口、尾翼、徽章、斜纹外壳、红色弹尖和前箍。
const CUTS = [
	[Vector2(0, 46), Vector2(53, 46), Vector2(64, 86), Vector2(50, 121), Vector2(0, 133)],
	[Vector2(20, 0), Vector2(85, 1), Vector2(137, 52), Vector2(94, 63), Vector2(45, 53)],
	[Vector2(171, 50), Vector2(309, 50), Vector2(293, 118), Vector2(227, 128), Vector2(164, 117)],
	[Vector2(309, 48), Vector2(327, 21), Vector2(378, 23), Vector2(403, 54), Vector2(418, 101),
		Vector2(386, 121), Vector2(292, 123)],
	[Vector2(522, 58), Vector2(599, 84), Vector2(529, 113), Vector2(511, 94)],
	[Vector2(414, 48), Vector2(481, 45), Vector2(524, 59), Vector2(510, 111), Vector2(431, 129), Vector2(398, 107)],
	[Vector2(20, 168), Vector2(44, 119), Vector2(115, 117), Vector2(137, 124), Vector2(78, 168)],
	[Vector2(59, 55), Vector2(157, 48), Vector2(174, 63), Vector2(156, 122), Vector2(64, 125), Vector2(52, 97)],
	[Vector2(327, 150), Vector2(358, 113), Vector2(419, 105), Vector2(416, 126), Vector2(378, 152)],
]
## 最晚一片的最大可见时长，火星也在此之前结束。
const LIFETIME := 0.88

## 单个碎片或火星的解析轨迹和衰减参数。
class Particle:
	## 初始锚点和冲量，均以弹体素材像素为单位。
	var origin: Vector2
	## 初始速度，单位为素材像素每战斗秒。
	var velocity: Vector2
	## 出生延迟与可见总时长，单位为秒。
	var timing: Vector2
	## 分别为刚体角速度和拖影的最大像素半宽。
	var spin_width: Vector2
	## 碎片使用的共享纹理裁区。火星没有纹理顶点。
	var cut := PackedVector2Array()

## 爆点处的气流和重力已变换到同一个素材轴系。
var _wind: Vector2
## 世界向下的加速度在素材轴系中的分量，单位为像素每秒平方。
var _gravity: Vector2
## 装甲固定槽，按裁区顺序提交。
var _fragments: Array[Particle] = []
## 火星固定槽，种子仅在起爆时消费。
var _sparks: Array[Particle] = []
## 所有金属碎片共享一组 UV、顶点色和三角形。
var _metal_points := PackedVector2Array()
## 每片不同的反光与淡出乘色。
var _metal_colors := PackedColorArray()
## 固定指向原弹体纹理对应顶点的 UV。
var _metal_uvs := PackedVector2Array()
## 一次构造的各裁区三角索引。
var _metal_indices := PackedInt32Array()
## 火星和碎片拖影共用的顶点缓存。
var _trail_points := PackedVector2Array()
## 尾端为透明，头部为暖色反光。
var _trail_colors := PackedColorArray()
## 每道拖影的两个固定三角形。
var _trail_indices := PackedInt32Array()
## 当前帧使用的拖影槽数量。
var _trails_used := 0


## 按 [param fragments]、[param sparks] 分配固定槽，随机序列来自 [param random]。
## [param wind]、[param gravity] 已换成爆点素材轴系的速度和加速度。
func configure(fragments: int, sparks: int, random: RandomNumberGenerator, wind: Vector2, gravity: Vector2) -> void:
	_wind = wind
	_gravity = gravity
	for index: int in fragments: # 每片的物体轮廓沿弹壳真实 UV 切分。
		var corners := PackedVector2Array(CUTS[index]) # 本片在原纹理中的多边形。
		var piece := Particle.new() # 刚性顶点共用同一次抛射。
		var center := Vector2.ZERO # 裁区顶点质心作为片体旋转中心。
		for corner: Vector2 in corners: # 与图集几何同坐标的素材像素。
			center += corner
			_metal_uvs.append(corner / ART_SIZE)
		center /= float(corners.size())
		var offset: int = _metal_uvs.size() - corners.size() # 本片在公共批次中的首顶点。
		for triangle: int in Geometry2D.triangulate_polygon(corners): # 本片裁区的局部顶点索引。
			_metal_indices.append(offset + triangle)
		piece.cut = corners
		piece.origin = center - ART_PIVOT
		piece.velocity = Vector2(signf(piece.origin.x) * random.randf_range(1080.0, 2280.0),
			piece.origin.y * 6.4 + random.randf_range(-345.0, 318.0))
		piece.timing = Vector2(0.0, random.randf_range(0.47, LIFETIME))
		piece.spin_width = Vector2(random.randf_range(9.0, 27.0) * (-1.0 if index % 2 == 0 else 1.0),
			random.randf_range(3.2, 5.4))
		_fragments.append(piece)
	_metal_points.resize(_metal_uvs.size())
	_metal_colors.resize(_metal_uvs.size())
	for index: int in sparks: # 等量向正反两端射出，口径内保留少量纵向离散。
		var spark := Particle.new() # 火星共用无纹理渐变拖尾。
		var direction: float = 1.0 if index % 2 == 0 else -1.0 # 按素材的局部 X 轴交替。
		spark.origin = BURST_CENTER + Vector2(random.randf_range(-100.0, 100.0), random.randf_range(-20.0, 20.0))
		spark.velocity = Vector2(direction * random.randf_range(1750.0, 4370.0), random.randf_range(-730.0, 670.0))
		spark.timing = Vector2(random.randf_range(0.0, 0.044), random.randf_range(0.19, 0.71))
		spark.spin_width.y = random.randf_range(1.8, 4.9)
		_sparks.append(spark)
	var slots: int = fragments + sparks # 每个活跃物至多带一条拖影。
	_trail_points.resize(slots * 4)
	_trail_colors.resize(slots * 4)
	for slot: int in slots: # 四个顶点为尾、侧、头、侧，两个三角形组成尖薄火线。
		var start: int = slot * 4 # 拖影顶点起点。
		_trail_indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))


## 向 [param canvas] 提交战斗秒 [param age] 的两组几何，各批次只共享坐标和颜色。
func draw(canvas: CanvasItem, age: float) -> void:
	_trails_used = 0
	var offset := 0 # 当前碎片在合批缓存中的起点。
	var hot: float = 1.0 - smoothstep(0.046, 0.41, age) # 初始白闪过后，卷起的火流继续点亮金属断面。
	for piece: Particle in _fragments: # 所有顶点随同一片体旋转。
		var point: Vector2 = _position_at(piece, age, 4.7) # 先受初始冲量，后随风和重力漂离。
		var angle: float = piece.spin_width.x * _travel(age, 1.75) # 离开核心后旋转逐渐放缓。
		var fade: float = 1.0 - smoothstep(piece.timing.y * 0.57, piece.timing.y, age) # 透明碎片仍占固定顶点槽。
		var gleam: float = pow(0.5 + 0.5 * cos(angle * 2.4 + piece.origin.x * 0.023), 1.35) # 装甲翻转时短暂露出亮断面。
		var heat: float = hot * (0.24 + 0.76 * gleam) # 只给受光面升温，保留原装甲色。
		var tint := Color(0.86 + 0.14 * gleam, 0.83 + 0.15 * gleam - 0.11 * heat, 0.90 + 0.09 * gleam - 0.31 * heat, fade) # 原纹理直接画在火线前方。
		for corner: Vector2 in piece.cut: # 所有 UV 恒定，仅变换同一源片体的几何。
			_metal_points[offset] = point + (corner - ART_PIVOT - piece.origin).rotated(angle)
			_metal_colors[offset] = tint
			offset += 1
		if hot > 0.02 and fade > 0.01:
			_write_trail(point, _velocity_at(piece, age, 4.7), (0.86 + 0.21 * gleam) * piece.spin_width.y,
				Color(1.0, lerpf(0.57, 0.94, gleam), lerpf(0.19, 0.63, gleam), (0.48 + 0.27 * gleam) * hot * fade))
	for spark: Particle in _sparks: # 迟生火星进入自身短轨，晚帧跳过已经消失的光点。
		var elapsed: float = age - spark.timing.x # 从实际出生开始的秒数。
		if elapsed < 0.0 or elapsed >= spark.timing.y:
			continue
		var life: float = elapsed / spark.timing.y # 用于尺寸、色温与亮度渐变。
		var strength: float = (1.0 - life) * (1.0 - 0.53 * life) # 快速退为暗橙尾星。
		var tint := Color(1.0, lerpf(0.92, 0.43, life), lerpf(0.60, 0.10, life), 0.98 * strength) # 暖白火星在晴空和明亮甲板上仍可辨。
		_write_trail(_position_at(spark, elapsed, 7.4), _velocity_at(spark, elapsed, 7.4),
			spark.spin_width.y * lerpf(1.0, 0.47, life), tint)
	if _trails_used > 0:
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _trail_indices.slice(0, _trails_used * 6),
			_trail_points.slice(0, _trails_used * 4), _trail_colors.slice(0, _trails_used * 4))
	if not _metal_indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _metal_indices,
			_metal_points, _metal_colors, _metal_uvs, PackedInt32Array(), PackedFloat32Array(), BODY.get_rid())


## 将 [param point] 的 [param speed] 换成锐利的拖尾形状。[param width] 为半宽， [param tint] 含亮度。
func _write_trail(point: Vector2, speed: Vector2, width: float, tint: Color) -> void:
	if speed.length_squared() < 4.0:
		return
	var axis: Vector2 = speed.normalized() # 火星头部朝当前位移的切线。
	var side: Vector2 = axis.orthogonal() * width # 窄侧控制亮线像素覆盖。
	var length: float = clampf(speed.length() * 0.023, 5.0, 82.0) # 最长拖影初期约 13 个世界像素。
	var offset: int = _trails_used * 4 # 这个槽最多绘制一次。
	_trail_points[offset] = point - axis * length
	_trail_points[offset + 1] = point - side
	_trail_points[offset + 2] = point + axis * width * 1.6
	_trail_points[offset + 3] = point + side
	_trail_colors[offset] = Color(tint, 0.0)
	_trail_colors[offset + 1] = Color(tint, tint.a * 0.57)
	_trail_colors[offset + 2] = tint
	_trail_colors[offset + 3] = Color(tint, tint.a * 0.57)
	_trails_used += 1


## 返回 [param particle] 在 [param age] 的位置。[param drag] 为初始冲量的衰减率。
func _position_at(particle: Particle, age: float, drag: float) -> Vector2:
	return particle.origin + particle.velocity * _travel(age, drag) \
		+ _wind * (0.51 * (age - _travel(age, 5.0))) + _gravity * (0.5 * age * age)


## 返回 [param particle] 在 [param age] 的切向速度，使用同一个 [param drag]。
func _velocity_at(particle: Particle, age: float, drag: float) -> Vector2:
	return particle.velocity * exp(-drag * age) + _wind * (0.51 * (1.0 - exp(-5.0 * age))) + _gravity * age


## 返回指数速度衰减从起点到 [param age] 的时间积分，[param drag] 为正衰减率。
static func _travel(age: float, drag: float) -> float:
	return (1.0 - exp(-drag * age)) / drag
