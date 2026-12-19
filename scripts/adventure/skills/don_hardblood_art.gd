## 堂吉诃德硬血与血潮共享的二维面片，颜色由黑曜红漆过渡到暖金锐面。
extends RefCounted

## 最暗裂面与血潮投影，遮住高亮草坪的底色。
const INK := Color("2d071a")
## 主要硬化血晶颜色。
const CRIMSON := Color("dc174b")
## 半透明新鲜血层及带抛光的棱缘。
const VERMILION := Color("ff4c68")
## 接触和裂缝根部的高温反光。
const GOLD := Color("ffc275")
## 借一点暖白突出真正的切面。
const IVORY := Color("fff0cc")

## 固定预算的硬血顶点批；不为碎屑、裂片或命中标记创建节点。
class Batch:
	## 面片的同画布二维坐标。
	var vertices := PackedVector2Array()
	## 供三角形插值的逐点颜色。
	var colors := PackedColorArray()
	## 单次绘制中三角形的索引。
	var indices := PackedInt32Array()

	## [param a]、[param b]、[param c] 构成有明确朝向的玻璃面，[param ca]、[param cb]、[param cc] 为三角高光。
	func face(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
		var slot: int = vertices.size() # 每个三角按发出顺序覆盖前层。
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)
		indices.append(slot)
		indices.append(slot + 1)
		indices.append(slot + 2)

	## 从 [param base] 画宽度为 [param width] 的硬化切面到 [param tip]，根色 [param shade] 与刃色 [param shine] 分两面。
	func thorn(base: Vector2, tip: Vector2, width: float, shade: Color, shine: Color) -> void:
		if base.distance_squared_to(tip) < 0.001 or maxf(shade.a, shine.a) < 0.012:
			return
		var axis: Vector2 = (tip - base).normalized().orthogonal() # 切面的宽度沿刀脊法线展开。
		var saddle: Vector2 = base.lerp(tip, 0.28) # 一面稍宽形成不对称血晶。
		var dark: Vector2 = saddle + axis * width * 0.53 # 较宽的红黑背脊。
		var edge: Vector2 = saddle - axis * width * 0.38 # 窄侧通常接住金色高光。
		face(base, dark, tip, shade, shade, shine)
		face(base, tip, edge, shade, shine, Color(shine, shine.a * 0.59))

	## [param center]、[param radius] 锚定溅射的椭圆。[param start]、[param sweep] 定方向，[param tone] 到薄外缘羽化。
	## [param width] 是波峰全宽，[param steps] 固定成本，[param tooth] 为稳定波齿的振幅。
	func ring(center: Vector2, radius: Vector2, start: float, sweep: float, width: float, tone: Color, steps: int, tooth: float = 0.0) -> void:
		if tone.a < 0.012:
			return
		var rim := Color(tone, tone.a * 0.045) # 边沿淡出以保持透明地表。
		for segment: int in steps: # 两层羽化与同形曲线共用固定采样数。
			var a: float = start + sweep * float(segment) / float(steps) # 当前弧段开始角。
			var b: float = start + sweep * float(segment + 1) / float(steps) # 当前弧段结束角。
			var da: Vector2 = Vector2.from_angle(a) # 前一径向方向。
			var db: Vector2 = Vector2.from_angle(b) # 后一径向方向。
			var aa: Vector2 = center + da * (radius + Vector2.ONE * sin(a * 8.0) * tooth) # 每段宽度有硬血齿缺。
			var bb: Vector2 = center + db * (radius + Vector2.ONE * sin(b * 8.0) * tooth) # 相邻弧仍连在同一主峰。
			var wa: Vector2 = da * width * 0.5 # 前一横截面的透明边缘。
			var wb: Vector2 = db * width * 0.5 # 后一横截面的透明边缘。
			face(aa, bb, aa - wa, tone, tone, rim)
			face(bb, bb - wb, aa - wa, tone, rim, rim)
			face(aa, aa + wa, bb, tone, rim, tone)
			face(bb, aa + wa, bb + wb, tone, rim, rim)

	## 从 [param begin] 到 [param end] 画收尖裂光，[param w] 为首段全宽，[param tone] 为高温中脊。
	func fissure(begin: Vector2, end: Vector2, w: float, tone: Color) -> void:
		if begin.distance_squared_to(end) < 0.001 or tone.a < 0.012:
			return
		var mid: Vector2 = begin.lerp(end, 0.47) # 越远端越狭窄。
		var side: Vector2 = (end - begin).normalized().orthogonal() * w * 0.5 # 尾部切面张角来自真实裂线。
		var edge := Color(tone, 0.0) # 透明边将金线并入暗色底沟。
		face(begin, begin + side, mid, tone, edge, tone)
		face(begin, begin - side, mid, tone, edge, tone)
		face(mid, begin + side, end, tone, edge, edge)
		face(mid, begin - side, end, tone, edge, edge)

	## 向 [param host] 当前 CanvasItem 一次提交所有硬血面片。
	func submit(host: CanvasItem) -> void:
		if not indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(host.get_canvas_item(), indices, vertices, colors)

## 仅在真实扣损者 [param point] 处绘制注血刻痕。[param age] 为回执后秒数，[param size] 缩放尖刃和环。
## [param seed_value] 分散同批承伤者的切面角度。
static func receipt(art: Batch, point: Vector2, age: float, size: float, seed_value: int) -> void:
	if age < 0.0 or age >= 0.5:
		return
	var fade: float = 1.0 - smoothstep(0.07, 0.50, age) # 红影尾态比亮白长。
	var flash: float = 1.0 - smoothstep(0.03, 0.23, age) # 暖白只用在真正接触的短帧段。
	var pulse: float = smoothstep(0.0, 0.39, age) # 波纹从实际受击坐标向外扩张。
	var axis := Vector2(1.0, -0.58).normalized() * (14.0 + pulse * 20.0) * size # 主刻痕默认由左下斜穿右上。
	var scale: Vector2 = Vector2(15.0, 7.6) * size * (1.0 + pulse * 1.66) # 窄椭圆沉到承伤者脚旁。
	var foot: Vector2 = point + Vector2(0.0, 26.0) # 天地分层：亮切面在受击框，余波贴近脚边。
	art.ring(foot, scale, 0.18, 5.68, 9.0 * size, Color(CRIMSON, fade * 0.88), 17, 1.9)
	art.ring(foot, scale * 0.95, 0.42, 4.91, 4.2 * size, Color(GOLD, flash * 0.89), 13, 1.15)
	art.thorn(point - axis, point + axis, 14.0 * size, Color(INK, fade * 0.81), Color(VERMILION, fade))
	art.thorn(point - axis * 0.7, point + axis * 0.65, 8.0 * size, Color(CRIMSON, flash), Color(IVORY, flash))
	for chip: int in 5: # 几颗切面掠过原受击点，数量与 FPS 无关。
		var angle: float = float(chip) * 2.39996 + float(seed_value % 19) * 0.67 # 黄金角分开碎片亮边。
		var travel: Vector2 = Vector2.from_angle(angle) * Vector2(1.0, 0.68) # 初速椭圆扩散。
		var shard: Vector2 = point + travel * (8.0 + 32.0 * pulse) * size + Vector2(0.0, 53.0 * age * age) # 抛弧受重力向下弯曲。
		art.thorn(shard, shard + travel * (9.0 - 5.0 * pulse) * size, 4.9 * size, Color(CRIMSON, fade), Color(GOLD, fade * 0.87))
