## 纯绘图辅助层：持续输运、舱缝透光与向外压力片；不拥有身体、时钟或屏幕纹理。
extends Node2D
## 宽压力体拥有三维截面，细丝只作尾声补充。
const PRESSURE = preload("pressure_volume.gd")
var _pressure: PRESSURE = PRESSURE.new() # 每个深度层独立持有无时钟绘图器。
## 冷白细芯、青色中层、紫色外晕分别绘制，兼容 LDR/GL Compatibility。
const CORE: Color = Color(0.84, 0.98, 1.0)
## 中层电离能量色。
const CYAN: Color = Color(0.12, 0.70, 1.0)
## 外缘场色；不作为环境光场的另一份灯光租约。
const VIOLET: Color = Color(0.48, 0.20, 0.92)
var _frame: Dictionary = {} # 来自主入口的只读姿态与事件数据。
var _front: bool = true # 是否绘制身体前方的层。

## 本辅助节点只给自身应用加法混合，灰烟留在主入口的普通透明层。
func _ready() -> void:
	var additive: CanvasItemMaterial = CanvasItemMaterial.new() # 显式局部发光材质。
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive

## data 为统一时钟帧，front 指定几何位于身体前面或后面。
func present(data: Dictionary, front: bool) -> void:
	_frame = data
	_front = front
	queue_redraw()

## path 为局部折线；width 是青色中层宽度，gain 控制三层独立透明度。
func _stroke(path: PackedVector2Array, width: float, gain: float) -> void:
	if path.size() < 2 or gain < 0.001:
		return
	draw_polyline(path, Color(VIOLET, gain * 0.11), maxf(0.7, width * 3.6), true)
	draw_polyline(path, Color(CYAN, gain * 0.52), maxf(0.7, width), true)
	draw_polyline(path, Color(CORE, gain * 0.84), maxf(0.55, width * 0.26), true)

## a/b 为锁定端点，seed 为固定扰动相位，gain 为发光强度，width 为青色中层宽度。
## 主干只连续弯曲，不会逐帧重抽随机折线。
func _arc(a: Vector2, b: Vector2, seed: float, gain: float, width: float) -> void:
	var path: PackedVector2Array = PackedVector2Array([a]) # 两端固定的传导路径。
	var normal: Vector2 = (b - a).orthogonal().normalized() # 电弧细扰动的横向方向。
	var span: float = minf(13.0 * float(_frame["scale"]), a.distance_to(b) * 0.18) # 扰动限制在真实接头附近。
	var clock: float = float(_frame["t"]) # 主导演时间，保持连续相位。
	for segment: int in range(1, 10): # 电弧的内部细分，不包含两个固定端点。
		var u: float = float(segment) / 10.0 # 沿传输方向的归一化位置。
		var bend: float = sin(u * 17.0 + seed + clock * 8.0) * 0.57 + sin(u * 43.0 - clock * 15.0 + seed * 0.7) * 0.25 # 两种连续扰动频率。
		path.append(a.lerp(b, u) + normal * bend * span * sin(u * PI))
	path.append(b)
	_stroke(path, width, gain)
	var fork: Vector2 = path[6] + normal * span * 0.47 + (b - a) * 0.06 # 一条局部分叉，仅横跨近邻场区。
	_stroke(PackedVector2Array([path[5], path[6], fork]), width * 0.42, gain * 0.40)

## center 为本地内芯，axis/normal 为胸舱方向，size 为两轴半径，tint 为中心颜色与透明度。
## 透明三角扇构成局部柔光椭圆，不盖全身。
func _glow(center: Vector2, axis: Vector2, normal: Vector2, size: Vector2, tint: Color) -> void:
	for segment: int in range(20): # 柔光椭圆的扇面细分。
		var a: float = TAU * float(segment) / 20.0 # 当前边缘角度。
		var b: float = TAU * float(segment + 1) / 20.0 # 后一边缘角度。
		var first: Vector2 = center + axis * cos(a) * size.x + normal * sin(a) * size.y # 第一透明边缘点。
		var second: Vector2 = center + axis * cos(b) * size.x + normal * sin(b) * size.y # 第二透明边缘点。
		draw_polygon(PackedVector2Array([center, first, second]), PackedColorArray([tint, Color(tint, 0.0), Color(tint, 0.0)]))

## 只沿身体当前胸舱与可选 seams 透光；damage 不改变任何身体几何或遮罩。
func _conduction() -> void:
	var points: Dictionary = _frame["points"] # 当前身体驱动的本地锚点。
	var chest: Vector2 = points["chest"] # 胸舱亮芯位置。
	var down: Vector2 = (Vector2(points["pelvis"]) - chest).normalized() # 当前躯干纵向。
	var across: Vector2 = down.orthogonal() # 胸舱短裂口的横向。
	var age: float = float(_frame["age"]) # 主爆相对时间。
	var size: float = float(_frame["scale"]) # 当前身体的本地尺寸。
	var charge: float = float(_frame["charge"]) # 升压阶段能量。
	var power: float = charge if age < 0.0 else (exp(-age * 4.8) + 0.55 * exp(-pow((age - 0.10) / 0.10, 2.0))) * (1.0 - smoothstep(0.55, 1.55, age)) # 短时舱内亮芯，与外部压力体分离。
	power *= float(_frame["amount"]) * (0.91 + 0.09 * sin(float(_frame["t"]) * 19.0))
	var flare: float = 1.0 if age < 0.0 else 1.0 + 0.50 * exp(-pow((age - 0.10) / 0.11, 2.0)) # 只放大舱内窄芯，不用白团覆盖身体。
	_glow(chest, across, down, Vector2(19.0, 27.0) * size * flare, Color(VIOLET, power * 0.16))
	_glow(chest, across, down, Vector2(10.0, 18.0) * size * flare, Color(CYAN, power * 0.29))
	_glow(chest, across, down, Vector2(3.5, 9.0) * size * flare, Color(CORE, power * 0.70))
	var seams: Array = _frame["seams"] # 作者结构线优先；缺省只画胸舱内的一道窄裂隙。
	if seams.is_empty():
		_stroke(PackedVector2Array([chest - across * 7.0 * size, chest + down * 2.0 * size, chest + across * 9.0 * size - down * 3.0 * size]), 1.5 * size, power * 0.72)
	else:
		for seam: PackedVector2Array in seams: # 与主体破损一致的一条结构路径。
			_stroke(seam, size * (0.65 + float(_frame["damage"]) * 1.1), power * 0.78)
	var failure: float = smoothstep(0.34, 0.48, float(_frame["phase"])) * power * (1.0 - smoothstep(0.0, 0.38, age)) # 断路失败后保留连续输运。
	_arc(points["left_hand"], chest + down * 10.0 * size, 3.1, failure, 1.7 * size)
	_arc(points["right_shoulder"], chest - down * 5.0 * size, 11.7, failure * 0.53, size)

## 绘制顺序遵守后景压力片→身体→前景窄芯；本层完全不读取屏幕。
func _draw() -> void:
	if _frame.is_empty() or float(_frame["amount"]) <= 0.0 or float(_frame["age"]) >= 1.85:
		return
	_pressure.draw_layer(self, _frame, _front)
	if _front:
		_conduction()
