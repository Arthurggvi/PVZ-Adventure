## 米露的随身画材。水粉由群青、石绿、朱红和藤黄构成，动作取样只依赖技能本身的时间。
extends RefCounted

## 透明画材与渲染工具。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 画盘、画笔、信、翅膀、绣球和厚涂笔触。
const SHEET: Texture2D = preload("res://assets/adventure/environment_fx/city_life/gouache.webp")
## 水粉笔尖的纸面坐标。
const TIP := Vector2(60, 484)
## 羽翼与卡片的连接处。
const ROOT := Vector2(66, 448)
## 笔头的厚涂和拖尾的薄色。
const TONES := [Color("74e4e3"), Color("ffa978"), Color("ff777a"), Color("bdadff")]
## 金粉透亮处。
const PEARL := Color("fff3c7")
## 轮廓的冷色阴影。
const INDIGO := Color("433877")

## 在 [param c] 中让两翼绕 [param at] 两侧相距 [param gap] 的肩部扇动。
## [param size] 为翅膀边长，[param phase] 为振翅相位，[param a] 控制折翼收拢，[param bank] 与卡倾角一致。
static func wings(c: CanvasItem, at: Vector2, gap: float, size: float, phase: float, a: float, bank: float) -> void:
	for side: int in [-1, 1]: # 一侧略先上抬。
		var beat := sin(phase + side * 0.18) # 升降与翅根开合相差四分之一拍。
		var hinge := at + Vector2(side * gap, 0).rotated(bank) # 围绕真实卡面旋转。
		var stretch := Vector2(side * (0.88 + beat * 0.1), 0.87 + cos(phase) * 0.13) # 镜像的翅根不动。
		Fx.stamp(c, SHEET, 3, hinge, size * (0.68 + a * 0.32), bank + side * (0.66 + beat * 0.45), Color(Color.WHITE, a), stretch, ROOT)

## 在 [param c] 上沿实际抛物线 [param path] 分三次拖出厚涂及细笔。总宽 [param width]、色号 [param index]、透明度 [param a]。
static func stroke(c: CanvasItem, path: PackedVector2Array, width: float, index: int, a: float) -> void:
	if path.size() < 2 or a < 0.005:
		return
	var primary: Color = TONES[index % 4] # 每条飞行轨迹保留一支主色。
	var shade: Color = TONES[(index + 3) % 4] # 遥远处向邻色过渡。
	Fx.ribbon(c, path, width, Color(INDIGO, 0.0), Color(primary, 0.97 * a))
	Fx.ribbon(c, path, 0.28 * width, Color(shade, 0.0), Color(PEARL, 0.83 * a), -1.2)
	Fx.ribbon(c, path, 0.15 * width, Color(primary, 0.0), Color(shade, 0.83 * a), 3.25)
	Fx.ribbon(c, path, 0.041 * width, Color(shade, 0.04 * a), Color(Color.WHITE, 0.94 * a), 6.32)

## 在 [param c] 的 [param point] 笔尖上挂住画柄。[param span] 为笔的图格边长，[param angle] 为整笔转角，[param a] 控制入纸。
static func brush(c: CanvasItem, point: Vector2, span: float, angle: float, a: float) -> void:
	if a < 0.005:
		return
	Fx.glow(c, point, Vector2(0.85, 0.64) * span, Color(TONES[2], 0.78 * a))
	Fx.stamp(c, SHEET, 1, point, span, angle, Color(Color.WHITE, a), Vector2.ONE, TIP)
	Fx.glint(c, point, 0.095 * span, Color(PEARL, a), angle * 0.6)

## 在 [param c] 的 [param at] 以 [param size] 范围散布有方向性的水粉滴。[param t] 从零到一，[param a] 随技能退场。
static func flecks(c: CanvasItem, at: Vector2, size: float, t: float, a: float) -> void:
	for i: int in 11: # 细笔末端挑出长短不同的颜料滴。
		var ray := Vector2.from_angle(2.40 * i + 0.31) # 错开方向。
		var u := minf(1.0, t * (0.98 + 0.11 * (i % 4))) # 近景的小点先消失。
		var pos := at + (ray * (0.38 + 0.56 * sin(u * PI * 0.5)) + Vector2(0, 0.52 * u * u - 0.29 * u)) * size # 轻微坠落。
		var alpha := a * (1.0 - smoothstep(0.47, 1.0, u)) # 纸面吸水收束。
		var width := size * (0.04 + (i % 3) * 0.019) * (1.0 - u) # 飞开时液滴变小。
		if width < 0.5 or alpha < 0.01:
			continue
		c.draw_line(pos, pos + ray * 1.43 * width, Color(TONES[i % 4], alpha), width, true)
		c.draw_circle(pos, 0.58 * width, Color(PEARL, alpha), true, -1, true)
