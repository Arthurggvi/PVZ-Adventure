## 连续宽压力体连接举手姿态和能量面；柔光层、弯折褶皱与回弹共用事件时钟。
extends RefCounted

## 读取正式屏障的统一受压包络。
const Surface := preload("res://scripts/character/zombie_boss/joe/boundary_surface.gd")
## 290像素身体对应的世界尺度。
var _unit: float = 1.0
## 固定17乘11的连续体积顶点，避免每帧重建小数组。
var _points := PackedVector2Array()
## 体积颜色与柔边透明度，和顶点同尺寸复用。
var _colors := PackedColorArray()
## 160个小格的固定连接表，仅创建一次。
var _indices := PackedInt32Array()
## 十一个不随时间变化的横向柔边系数，避免逐顶点逐帧重复幂运算。
var _feather := PackedFloat32Array()

## 缓存连续宽压力体拓扑，不创建纹理、视口或额外节点。
func _init() -> void:
	_points.resize(187)
	_colors.resize(187)
	for column: int in range(11): # 固定横截面边缘透明度，只在构造时计算。
		var side: float = (float(column) - 5.0) / 5.0 # 从负侧外缘到正侧外缘。
		_feather.append(pow(maxf(0.0, 1.0 - side * side), 2.2))
	for row: int in range(16): # 纵向相邻截面。
		for column: int in range(10): # 横向相邻截面。
			var first: int = row * 11 + column # 当前小格左上角。
			_indices.append_array(PackedInt32Array([first, first + 11, first + 1, first + 1, first + 11, first + 12]))

## [param unit] 为角色的统一世界比例。
func configure(unit: float) -> void:
	_unit = unit

## [param batch] 提交几何；[param t] 为动作秒数；[param ctx] 保留动态手部；[param surface] 提供真墙面。
func draw(batch: Object, t: float, ctx: Dictionary, surface: RefCounted) -> void:
	if t < 0.55 or t >= 17.46:
		return
	var feet: Vector2 = ctx.get("feet", Vector2.ZERO) # 真实本体脚点，所有周身气流围绕它形成。
	var chest: Vector2 = ctx.get("chest", feet - Vector2(0.0, 170.0) * _unit) # 真实胸部供能中心。
	var left: Vector2 = ctx.get("left_hand", chest) # 抬起手掌之一。
	var right: Vector2 = ctx.get("right_hand", chest) # 另一手掌的真实位置。
	var force: float = float(ctx.get("strain", Surface.pressure_at(t))) # 直接读取身体当帧受压，保持手臂与墙体同步。
	var gain: float = smoothstep(0.55, 1.55, t) * (0.76 + force * 0.36) # 宽场在亮熔炉上也可读，白热只落在内部移动压力包。
	for hit: Vector4 in ctx.get("boundary_hits", []): # 真实撞击沿同一宽压力体回传，不生成独立电缆。
		var age: float = t - hit.z # 与动作同一秒制时钟。
		if age >= 0.0 and age < 0.7:
			gain += hit.w * exp(-age * 9.0) * 0.22
	if t >= 16.5:
		gain *= 1.0 - smoothstep(16.5, 17.46, t)
	var source: Vector2 = left.lerp(right, 0.46).lerp(chest, 0.24) # 胸部与两掌共同支撑宽发射面，全部跟随同一真实姿态。
	var finish: Vector2 = surface.at_y(source.y + 18.0 * _unit) # 碰到实际墙体的同高度区域。
	_volume(batch, source, finish, t, gain, force)
	batch.glow(chest, Vector2(68.0, 76.0) * _unit, Color(0.15, 0.48, 1.0), gain * 0.22)
	for hand: Vector2 in [left, right]: # 手部光团贴紧实际动画，不是固定画布标记。
		batch.glow(hand, Vector2(43.0, 37.0) * _unit, Color(0.15, 0.53, 1.0), gain * 0.90)
		batch.glow(hand, Vector2(10.0, 8.0) * _unit, Color(0.77, 0.96, 1.0), gain * 0.52)
	for layer: int in range(5): # 由脚侧上升的五层宽气鞘，各自有连续生命相位。
		var phase: float = fposmod(t * 0.75 + float(layer) * 0.2, 1.0) # 上升循环相位。
		var y: float = lerpf(feet.y - 8.0 * _unit, chest.y - 46.0 * _unit, phase) # 不改变本体脚点。
		var width: float = (38.0 + 23.0 * sin(phase * PI)) * _unit # 衣袍两侧的体积弯折。
		var alpha: float = sin(phase * PI) * gain * 0.31 # 在出生和消失时完全透明。
		for side: float in [-1.0, 1.0]: # 仅在轮廓两侧形成气鞘，不用白色矩形覆盖胸部。
			var center: Vector2 = Vector2(chest.x + side * width, y) # 当前外气鞘位置。
			batch.glow(center, Vector2(24.0, 47.0) * _unit, Color(0.23, 0.63, 1.0), alpha)

## [param batch] 接收 [param source] 至 [param finish] 的完整多层压力体，横截面边缘透明。
## [param t] 驱动褶皱；[param gain] 和 [param force] 同时控制亮度和受压横截面。
func _volume(batch: Object, source: Vector2, finish: Vector2, t: float, gain: float, force: float) -> void:
	var direction: Vector2 = finish - source # 真实的手到墙方向。
	if direction.length_squared() < 4.0:
		return
	var normal: Vector2 = Vector2(-direction.y, direction.x).normalized() # 压力体的横向截面。
	var traveling: float = fposmod(t * 0.62, 1.0) # 宽体内部移动的压力包，不建立独立光缆。
	for along: int in range(17): # 压力体从掌心向屏障的有限采样。
		var u: float = float(along) / 16.0 # 归一传播位置。
		var center: Vector2 = source.lerp(finish, u) + normal * sin(u * PI) * (sin(t * 3.7 - u * 5.0) * 9.0 + sin(t * 6.1 + u * 11.0) * 3.0) * _unit # 多尺度翻卷的同一连续宽体。
		var span: float = lerpf(32.0, 103.0, u) * _unit * (1.18 - force * 0.20) # 压力向墙上大片区域扩散，保持完整体积。
		var longitudinal: float = 0.30 + 0.70 * sin(u * PI * 0.82 + 0.35) # 同一截面只计算一次连续纵向密度。
		var packet: float = exp(-pow((u - traveling) / 0.19, 2.0)) # 有宽度的移动热包，不能沿全程变成白色杆。
		for cross: int in range(11): # 十一个渐变横截面采样，中心体积完整。
			var v: float = (float(cross) - 5.0) / 5.0 # 横截面范围负一至一。
			var flow: float = 0.5 + 0.5 * sin(u * 17.0 + v * 5.0 - t * 6.2 + 0.8 * sin(u * 9.0 - v * 7.0 + t * 2.8)) # 多层密度直接写进连续体，取消硬边独立光褶。
			var fold: float = 0.91 + 0.19 * flow # 受压时截面翻卷。
			var density: float = _feather[cross] * longitudinal # 固定透明柔边与连续两端，避免横截面硬边。
			var heat: float = pow(flow, 4.0) * (0.10 + packet * 0.34) # 少量白热嵌入广域银蓝云层。
			var index: int = along * 11 + cross # 固定网格的复用位置。
			_points[index] = center + normal * v * span * fold
			_colors[index] = Color(0.07 + heat * 0.78, 0.48 + heat * 0.95, 1.0 + heat, gain * density * (0.48 + flow * 0.35))
	batch.triangles(_points, _indices, _colors)
