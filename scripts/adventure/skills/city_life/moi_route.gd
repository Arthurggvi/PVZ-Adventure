## 哔哔外卖的骑手、送达点和草莓奶油。均由落刀或环绕的原时钟驱动。
extends RefCounted

## 世界画布公用的渐变、轨迹和图集笔刷。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 头盔、定位点、甜品和跟车的小幽灵。
const SHEET: Texture2D = preload("res://assets/adventure/environment_fx/city_life/scooter.webp")
## 反光漆高光。
const HONEY := Color("ffcc34")
## 甜品投影和轮迹的暗色。
const GRAPE := Color("401c4e")
## 草莓酱高光。
const BERRY := Color("ff4769")
## 保温箱反出的冷光。
const LILAC := Color("dac1ff")
## 前灯内圈。
const CREAM := Color("fffbc3")

## 在 [param c] 的 [param foot] 处弹出导航标。以 [param span] 定标，随 [param t] 升降，[param a] 控制收束。
static func pin(c: CanvasItem, foot: Vector2, span: float, t: float, a: float) -> void:
	if a < 0.005:
		return
	var u := fposmod(t * 1.84, 1.0) # 水平波纹缓慢扩散。
	var at := foot - Vector2(0, span * (0.06 + 0.054 * sin(6.0 * t))) # 尖端贴近落点。
	Fx.glow(c, foot, Vector2(1.7, 0.56) * span, Color(HONEY, a * 0.98))
	c.draw_set_transform(foot, 0, Vector2(1.0, 0.32))
	c.draw_circle(Vector2.ZERO, span * (0.23 + 0.41 * u), Color(CREAM, (1.0 - u) * a), false, 3.0, true)
	c.draw_circle(Vector2.ZERO, span * 0.18, Color(GRAPE, a * 0.77), true, -1, true)
	c.draw_circle(Vector2.ZERO, span * 0.17, Color(CREAM, a), false, 2.4, true)
	c.draw_set_transform(Vector2.ZERO)
	Fx.stamp(c, SHEET, 1, at, span * (0.72 + 0.28 * a), 0.062 * sin(t * 7.0), Color(Color.WHITE, a), Vector2.ONE, Vector2(233, 481))

## 在 [param c] 上沿 [param path] 画车尾反光带。按 [param width] 和 [param a] 定标，[param lead] 区分前车和后车。
static func trail(c: CanvasItem, path: PackedVector2Array, width: float, a: float, lead: bool) -> void:
	var tint := HONEY if lead else LILAC # 车头为暖黄，队员为冷紫。
	Fx.ribbon(c, path, width, Color(BERRY if lead else GRAPE, 0.0), Color(tint, 0.74 * a))
	Fx.ribbon(c, path, width * 0.21, Color(tint, 0.0), Color(CREAM, a), 1.86)
	Fx.ribbon(c, path, width * 0.078, Color(tint, 0.04 * a), Color(Color.WHITE, a), -5.3)

## 在 [param c] 的 [param point] 绘制一名车手。朝向 [param right]、倾斜 [param tilt]、弹跳相位 [param phase]。
## [param lead] 决定是否带车，[param span] 为画面边长，[param opacity] 仅控制出入场。
static func rider(c: CanvasItem, point: Vector2, right: bool, tilt: float, phase: float, lead: bool, span: float, opacity: float) -> void:
	var face := 1.0 if right else -1.0 # 镜像时前灯也镜像。
	var bounce := 0.026 * sin(phase) # 车轮与头盔的微小颠簸。
	var stretch := Vector2(face * (1.0 - bounce), 1.0 + bounce) # 转向不做整图倒置。
	Fx.glow(c, point, Vector2(1.8, 1.45) * span, Color(HONEY if lead else LILAC, 0.65 * opacity))
	Fx.stamp(c, SHEET, 0 if lead else 5, point, span, tilt, Color(Color.WHITE, opacity), stretch)
	if lead:
		var lamp := point + (Vector2(0.38, 0.1) * stretch * span).rotated(tilt) # 根据图集前灯锚点投影。
		Fx.glint(c, lamp, span * (0.16 + 0.032 * sin(phase)), Color(CREAM, opacity), tilt)
		Fx.glow(c, lamp + Vector2(face * span * 0.12, 0), Vector2(0.9, 0.33) * span, Color(HONEY, opacity * 0.9))

## 以 [param at] 为接触点，在 [param c] 上用 [param span] 大小溅开奶油。[param seconds] 从撞地算起，[param face] 控制惯性方向。
static func splash(c: CanvasItem, at: Vector2, span: float, seconds: float, face: float) -> void:
	var a := Fx.gate(seconds, -0.01, 0.035, 0.44, 0.91) # 先压扁，再展开，最后散入地面。
	if a < 0.004:
		return
	var rise := 1.0 - pow(1.0 - smoothstep(0.0, 0.33, seconds), 2.0) # 奶油飞溅前半段快，后半段慢。
	var sink := smoothstep(0.20, 0.91, seconds) # 回落收尾。
	Fx.glow(c, at, Vector2(2.1, 0.45) * span, Color(BERRY, a * 0.83))
	for i: int in 2: # 两扇有前后层次的奶油，主扇朝向送达方向。
		var dir := face if i == 1 else -face # 左右不完全对称。
		var extent := Vector2(dir * (0.45 + rise * 0.5), (0.18 + rise * 0.63) * (1.0 - sink * 0.6)) # 保持根部在地面。
		var root := at + Vector2(dir * span * 0.20 * rise, 0) # 初始重叠防止穿底。
		Fx.stamp(c, SHEET, 3, root, span * (0.71 + i * 0.31), -dir * rise * 0.12, Color(Color.WHITE, a), extent, Vector2(177, 427))
	for i: int in 5: # 不同初速的草莓和糖粒受同方向重力。
		var u := clampf(seconds / (0.61 + (i % 3) * 0.13), 0.0, 1.0) # 各自的落地时点。
		var v := -0.74 + 0.4 * i # 分散方向。
		var pos := at + Vector2(v * face * u, -u * (1.0 - u) * (2.82 + 0.59 * (i % 3))) * span # 水平飞行叠加抛物线。
		var alpha := a * (1.0 - smoothstep(0.66, 1.0, u)) # 离开前熄灭。
		if i % 2 == 0:
			Fx.stamp(c, SHEET, 4, pos, span * (0.23 + 0.05 * (i % 3)), v * u * 8.0, Color(Color.WHITE, alpha))
		else:
			Fx.glint(c, pos, 0.12 * span, Color(CREAM, alpha), u * 3.0)

## [param c] 上的周期短斩。沿原三格 [param area] 落下细窄反光带，按 [param age] 秒退去。只有 [param landed] 时才弹出签收标。
static func cleave(c: CanvasItem, area: Rect2, age: float, landed: bool) -> void:
	var u := smoothstep(0.0, 0.24, age) # 从上往下扫过整段。
	var a := 1.0 - smoothstep(0.09, 0.55, age) # 即时判定，不延迟点亮。
	var center := area.get_center() # 保持三格的中轴线。
	var half := Vector2(0.12 * area.size.x, 0.48 * area.size.y) # 速度线轻微向右倾斜。
	var path := PackedVector2Array([center - half, center - half * 0.26, center + half * 0.58, center + half]) # 全长一次覆盖。
	Fx.ribbon(c, path, area.size.x * 0.62, Color(GRAPE, 0.14 * a), Color(GRAPE, 0.70 * a))
	trail(c, path, area.size.x * 0.52, a, true)
	var edge := center + half * (u * 2 - 1) # 反光带下冲的触点。
	c.draw_line(center - half * 0.86, center + half * 0.92, Color(CREAM, 0.87 * a), 3.4 * a, true)
	Fx.glint(c, edge, 31.0 * a, Color(CREAM, a), -0.18)
	Fx.glow(c, edge, Vector2(120, 71), Color(HONEY, a * 0.72))
	Fx.stamp(c, SHEET, 5, edge, 78.0, 0.64, Color(Color.WHITE, a * (1.0 - smoothstep(0.16, 0.39, age))))
	if landed:
		pin(c, center + Vector2(0, 17 - 12 * u), minf(71, area.size.x), age, Fx.gate(age, 0.01, 0.14, 0.41, 0.75))
