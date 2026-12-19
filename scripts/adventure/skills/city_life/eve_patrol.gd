## 伊芙的冰雪交通队。以冷蓝冰晶和暖色反光漆区别命中与路权提示。
extends RefCounted

## 交通道具、警帽雏鸭与接触冰花。
const SHEET: Texture2D = preload("res://assets/adventure/environment_fx/city_life/patrol.webp")
## 透明图集和柔光。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 夜蓝色反光条底漆。
const COAT := Color("162655")
## 冰雪蓝。
const BLUE := Color("4eacff")
## 反光白。
const SNOW := Color("eaffff")
## 亮起的黄色反光条。
const AMBER := Color("ffca49")
## 指挥棒的灯芯。
const RED := Color("ff3849")
## 指挥棒的发光端点，相对原格左上角。
const END := Vector2(421, 56)

## 在 [param c] 上将 [param point] 标为当前目标。路面半径 [param radius]，收束角 [param spin]，着色 [param shade]，透明度 [param alpha]。
static func aim(c: CanvasItem, point: Vector2, radius: float, spin: float, shade: Color, alpha: float) -> void:
	if alpha < 0.01:
		return
	Fx.glow(c, point, Vector2(3.5, 1.35) * radius, Color(shade, 0.61 * alpha))
	c.draw_set_transform(point, 0, Vector2(1, 0.49))
	for i: int in 4: # 留四个口，朝命中点收拢。
		var start := spin + i * PI * 0.5 # 四重对称的短弧。
		c.draw_arc(Vector2.ZERO, radius, start, start + 1.15, 14, Color(COAT, 0.73 * alpha), 5.0, true)
		c.draw_arc(Vector2.ZERO, radius, start, start + 1.15, 14, Color(SNOW if i % 2 else shade, alpha), 2.8, true)
		var axis := Vector2.from_angle(start + 1.36) # 对准光口的反光钉。
		c.draw_line(axis * radius * 0.73, axis * radius * 1.12, Color(shade, alpha), 3.0, true)
	c.draw_set_transform(Vector2.ZERO)

## [param at] 是交通灯中心。[param aspect] 为自上而下的红、黄、绿三种灯相，[param span] 是整灯高，[param alpha] 控制出入场。
## [param c] 局部画布内压暗未点亮的红灯，确保同一时间只亮一色。
static func signal_lamp(c: CanvasItem, at: Vector2, span: float, aspect: int, alpha: float) -> void:
	if alpha < 0.01:
		return
	var scale := span / 512.0 # 灯镜中心在图格中略偏右。
	Fx.stamp(c, SHEET, 2, at, span, 0.0, Color(Color.WHITE, alpha), Vector2.ONE, Vector2(261, 256))
	if aspect != 0:
		c.draw_circle(at + Vector2(2, -124) * scale, 60.0 * scale, Color(Color("491e3b"), alpha * 0.98), true, -1, true)
	var center := at + Vector2(2, -124 + aspect * 134) * scale # 当前镜片中心。
	var tone: Color = [RED, AMBER, Color("38ffce")][aspect] # 颜色随窗口时长改变。
	Fx.glow(c, center, Vector2.ONE * span * 0.70, Color(tone, alpha))
	c.draw_circle(center, 51.0 * scale, Color(tone, alpha * 0.8), true, -1, true)
	c.draw_circle(center + Vector2(-14, -21) * scale, 13 * scale, Color(SNOW, alpha * 0.84), true, -1, true)

## 在 [param c] 上令警棒亮端追随 [param tip]，整棒长度由 [param span] 和抬腕角 [param turn] 控制，[param a] 随轨迹消失。
static func baton(c: CanvasItem, tip: Vector2, span: float, turn: float, a: float) -> void:
	if a < 0.006:
		return
	var hot := tip + Vector2(-0.17, 0.23).rotated(turn) * span # 发光筒中部。
	Fx.glow(c, hot, Vector2.ONE * span, Color(RED, 0.72 * a))
	Fx.stamp(c, SHEET, 1, tip, span, turn, Color(Color.WHITE, a), Vector2.ONE, END)
	Fx.glint(c, tip, 0.19 * span, Color(AMBER, a), turn - 0.19)
