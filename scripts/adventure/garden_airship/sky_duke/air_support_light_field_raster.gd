## 猩红光场的栅格化缓冲。横纵可分的宽光只遍历低频覆盖区，直射在输出像素中保持独立。
extends RefCounted

## 宽光的低频采样尺寸。两档在相同位置取样，以保持相同的层次和能量。
const GRID := Vector2i(16, 9)
## 向下的影响半径较小，来自云海下方的光主要向上延展。
const LOWER_RATIO := 0.64

## 低频像素的散射与余辉总量，提交前由光场归一化。
var broad := PackedVector2Array()
## 输出尺寸的 RGBA8 缓冲。局部直射只修改 R 字节。
var pixels := PackedByteArray()
## 一发光源的两路横向权重，复用于该范围内所有行。
var _row := PackedVector2Array()


## 保留固定低频宽光和行缓存。
func _init() -> void:
	broad.resize(GRID.x * GRID.y)
	_row.resize(GRID.x)


## 给 [param source] 增加两路宽光。它的 XY 是视口起点，Z 是景深，W 是战斗秒龄。
## [param energy] 按直射、散射、余辉排序，[param drift] 为余辉的视口风偏。
## [param width_scale] 将核的参考宽度转为当前有效画幅比例。
func add_broad(source: Vector4, energy: Vector3, drift: Vector2, width_scale: float) -> void:
	if energy.y == 0.0 and energy.z == 0.0:
		return
	var center := Vector2(source.x, source.y) * Vector2(GRID) - Vector2(0.5, 0.5) # 像素中心对齐 SCREEN_UV。
	var spread: float = 0.82 + source.z * 0.28 + minf(source.w / 0.32, 1.0) * 0.30 # 散射外扩，远处更弥散。
	var linger: float = 0.94 + source.z * 0.20 + source.w * 0.28 # 余辉保持更软的纵深。
	var scatter := center - Vector2(0.0, (0.125 + source.z * 0.057 + source.w * 0.49) * GRID.y) # 向上扩散的云间散射叶。
	var glow := center + (drift - Vector2(0.0, 0.24 + source.z * 0.064 + source.w * 0.16)) * Vector2(GRID) # 余辉继续升散并随云风微移。
	var scatter_radius := Vector2(0.226 * GRID.x * width_scale, 0.34 * GRID.y) * spread # 左右与向上有效半径。
	var glow_radius := Vector2(0.37 * GRID.x * width_scale, 0.47 * GRID.y) * linger # 更宽的余辉半径。
	if energy.y == 0.0:
		scatter = glow # 晚期只访问余辉所占的范围。
		scatter_radius = glow_radius
	elif energy.z == 0.0:
		glow = scatter # 早期只访问散射所占的范围。
		glow_radius = scatter_radius
	var left: int = maxi(0, ceili(minf(scatter.x - scatter_radius.x, glow.x - glow_radius.x))) # 相交区域左列。
	var right: int = mini(GRID.x, floori(maxf(scatter.x + scatter_radius.x, glow.x + glow_radius.x)) + 1) # 相交区域右边界。
	var top: int = maxi(0, ceili(minf(scatter.y - scatter_radius.y, glow.y - glow_radius.y))) # 相交区域上行。
	var bottom: int = mini(GRID.y, floori(maxf(scatter.y + scatter_radius.y * LOWER_RATIO,
		glow.y + glow_radius.y * LOWER_RATIO)) + 1) # 相交区域下边界。
	if left >= right or top >= bottom:
		return
	var x_center := Vector2(scatter.x, glow.x) # 两路中心允许沿当前云风分离。
	var y_center := Vector2(scatter.y, glow.y) # 两路各自保留随景深变化的抬升。
	var x_inverse := Vector2(1.0 / scatter_radius.x, 1.0 / glow_radius.x) # 分离两轴，横向权重每列计算一次。
	var y_inverse := Vector2(1.0 / scatter_radius.y, 1.0 / glow_radius.y) # 上游的归一化距离比例。
	var radiance := Vector2(energy.y, energy.z) # 两路宽光在进入软肩之前按能量相加。
	for x: int in range(left, right): # 两个宽核的相交列并集。
		var distance: Vector2 = (Vector2(x, x) - x_center) * x_inverse # 横向按各自椭圆半径归一。
		var weight: Vector2 = (Vector2.ONE - distance * distance).max(Vector2.ZERO) # 平滑截断，不夹紧光源坐标。
		_row[x] = radiance * weight * weight
	for y: int in range(top, bottom): # 宽光向上比向下延伸更远。
		var distance: Vector2 = (Vector2(y, y) - y_center) * y_inverse # 正方向在光源下方。
		distance += distance.max(Vector2.ZERO) * (1.0 / LOWER_RATIO - 1.0)
		var weight: Vector2 = (Vector2.ONE - distance * distance).max(Vector2.ZERO) # 两路各自的纵向肩部。
		weight *= weight
		var offset: int = y * GRID.x # 当前低频行的起始索引。
		for x: int in range(left, right): # 复用横向权重，仅遍历屏内覆盖区域。
			broad[offset + x] += _row[x] * weight


## 向 [param size] 输出网格上的 [param origin] 加入 [param direct] 直射。
## [param depth] 控制核大小，[param width_scale] 修正画幅比例。返回是否有可见直射字节。
func add_direct(origin: Vector2, depth: float, direct: float, size: Vector2i, width_scale: float) -> bool:
	if direct <= 0.0:
		return false
	var center := origin * Vector2(size) - Vector2(0.5, 0.5) # 不夹紧画外锚点。
	var radius := (Vector2(lerpf(0.043, 0.023, depth) * width_scale,
		lerpf(0.038, 0.027, depth)) * Vector2(size)).max(Vector2(1.15, 1.10)) # 兼容档亚像素源仍能采到。
	var left: int = maxi(0, ceili(center.x - radius.x)) # 核覆盖的可见首列。
	var right: int = mini(size.x, floori(center.x + radius.x) + 1) # 核覆盖的右边界。
	var top: int = maxi(0, ceili(center.y - radius.y)) # 核覆盖的可见首行。
	var bottom: int = mini(size.y, floori(center.y + radius.y) + 1) # 核覆盖的下边界。
	var byte_peak: float = direct * 255.0 # 纹理字节中的中心能量。
	var lit: bool = false # 映射到可见像素时才要求上传。
	for y: int in range(top, bottom): # 只访问窄核和画幅的交集。
		var dy: float = (y - center.y) / radius.y # 归一化纵向距离，同行复用。
		for x: int in range(left, right): # 当前行的直射光字节。
			var dx: float = (x - center.x) / radius.x # 归一化横向距离。
			var weight: float = maxf(0.0, 1.0 - dx * dx - dy * dy) # 椭圆光核软截断。
			var light: int = roundi(byte_peak * weight * weight) # 能量量化为 0..255。
			if light == 0:
				continue
			var index: int = (y * size.x + x) * 4 # R 为直射，其余通道保持原值。
			var peak: int = maxi(pixels[index], light) # 保留局部最亮的发射源。
			var extra: int = mini(pixels[index], light) # 叠加部分只用少量高光余量。
			pixels[index] = peak + roundi(extra * (255 - peak) * (0.22 / 255.0))
			lit = true
	return lit
