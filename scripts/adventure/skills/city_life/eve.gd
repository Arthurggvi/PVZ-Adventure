## 交警伊芙。前臂从袖口旋起，红光扫过后，过街的小鸭在另一端回礼。
extends "res://scripts/adventure/skills/city_life/stage.gd"

## 衣袖中的肘关节，指挥棒和握柄保持为同一刚体。
const ELBOW := Vector2(1365, 563)
## 红灯管的上端和护手一端，均为分件图像素。
const TIP := Vector2(963, 53) - ELBOW
## 警示灯由握把上方开始发光。
const BASE := Vector2(1124, 289) - ELBOW
## 以袖口为原点的执勤姿态。
var _officer: Sprite2D
## 护手、指挥棒和白手套。
var _wand: Polygon2D
## 过街的第一只小鸭。
var _duck: Polygon2D

## 灯管、人物与回礼的小鸭分别持有自己的枢轴。
func build() -> void:
	_officer = piece(Rect2(85, 9, 813, 1005), Vector2(185, 806), 3)
	_wand = cutout(PackedVector2Array([Vector2(904, 2), Vector2(1509, 2), Vector2(1509, 675),
		Vector2(1303, 675), Vector2(1260, 630), Vector2(904, 630)]), ELBOW)
	_duck = cutout(PackedVector2Array([Vector2(1090, 645), Vector2(1274, 645), Vector2(1326, 689),
		Vector2(1420, 689), Vector2(1420, 1009), Vector2(1090, 1009)]), Vector2(1252, 980))
	back.draw.connect(_crossing)
	front.draw.connect(_light_wand)

## [param t] 为公共切入的秒数。指挥棒先抬起，到最高点时轻轻回弹。
static func _signal(t: float) -> Transform2D:
	var stop := smoothstep(0.11, 0.51, t) # 自斜下方向上挥动。
	var settle := smoothstep(0.485, 0.65, t) # 腕部惯性。
	var lower := smoothstep(0.78, 1.08, t) # 收回指令。
	var elbow := Vector2(142, 386) + Vector2(-16, -33) * (stop - lower) # 抬臂时送肩。
	return joint(elbow, -0.18 + 0.684 * stop - 0.104 * settle - 0.42 * lower, 0.467)

## 按 [param t] 还原人物的倾角和幼鸭两步短跳，重心始终跟着袖口。
func pose(t: float) -> void:
	_wand.transform = _signal(t)
	var beat := clampf((t - 0.20) / 0.58, 0.0, 1.0) # 向画面中间迈两步。
	var lift := absf(sin(TAU * beat)) # 两次腾空。
	_officer.transform = joint(_wand.position, 0.048 * cos(t * 6.5), 0.42)
	_duck.transform = joint(Vector2(451.0 - 102.0 * beat, 446.0 - 31.0 * lift), 0.19 * sin(beat * TAU), 0.35)
	_duck.modulate.a = smoothstep(0.21, 0.38, t)

## 灯光照出一小段斑马线。鸭脚落地时下方的受光面变窄，起跳时只留一层柔影。
func _crossing() -> void:
	var reveal := smoothstep(0.18, 0.57, age) # 从进场方向逐格照亮。
	if reveal == 0.0:
		return
	var floor_point := Vector2(_duck.position.x, 452.0) # 蹬起与落脚都以同一高度为基准。
	var light := accent.lerp(Color("d6fcff"), 0.56) # 地面映出所选技能的极光色。
	MingLanternArt.glow(back, floor_point, Vector2(264, 65), Color(light, reveal * 0.75))
	for i: int in 6: # 斜向路标和公共幕布平行。
		var fade := smoothstep(i * 0.12, i * 0.12 + 0.38, reveal) * (1.0 - i * 0.112) # 由近至远渐淡。
		var start := Vector2(462 - i * 39, 437 + i * 3) # 斑马线前缘。
		var across := Vector2(24, -1.85) # 透视后的近端宽度。
		var step := Vector2(-29, 25) # 同一组斜边。
		back.draw_colored_polygon(PackedVector2Array([start, start + across, start + across + step,
			start + step]), Color(light, fade * 0.68))
	back.draw_set_transform(floor_point, -0.08, Vector2(1.0, 0.15))
	back.draw_circle(Vector2.ZERO, 36.0 + (floor_point.y - _duck.position.y) * 0.33, Color("102644", reveal * 0.49), true, -1.0, true)
	back.draw_set_transform(Vector2.ZERO)

## 尾迹只记灯管两次经过的位置，白手套和角色脸部不被红光覆盖。
func _light_wand() -> void:
	var light := _wand.transform * TIP # 灯管的当前尖端位置。
	var grip := _wand.transform * BASE # 光晕在握把前止住。
	var tint := Color("ff4333") # 手势灯的红光和原技能的雪色辉光并存。
	var power := 0.32 + 0.36 * sin(PI * clampf((age - 0.20) / 0.58, 0.0, 1.0)) # 只强调一次停顿。
	for i: int in 6: # 沿真实灯管匀距取点。
		MingLanternArt.glow(front, light.lerp(grip, i / 5.0), Vector2(91, 91), Color(tint, power * 0.54))
	var prev := light # 加速时的弧长由历史姿态决定。
	for i: int in range(1, 11): # 尾迹持续约十分之一秒。
		var point := _signal(maxf(0.0, age - i * 0.012)) * TIP # 回溯灯管一端。
		var weight := 1.0 - i / 11.0 # 较早的痕迹更淡更细。
		if point.distance_squared_to(prev) > 0.36:
			front.draw_line(prev, point, Color(tint, weight * 0.41), 19.0 * weight, true)
			front.draw_line(prev, point, Color("ffbaa5", weight * 0.92), 4.0 * weight, true)
		prev = point
	spark(light, 20.0, Color("fff1d9"), 1.0 - smoothstep(0.0, 0.112, absf(age - 0.50)))
	spark(_duck.transform * Vector2(-116, -278), 11.0, accent, 1.0 - smoothstep(0.0, 0.13, absf(age - 0.78)))
