## 艺术系大学生米露。笔尖先描出弧线，带着封蜡的信从最后一笔起飞。
extends "res://scripts/adventure/skills/city_life/stage.gd"

## 持笔前臂的枢轴与笔毫尖端都来自同一张手部原画。
const ELBOW := Vector2(1409, 552)
## 相对肘部的笔端，用于反推任意时刻的落笔位置。
const NIB := Vector2(931, 133) - ELBOW
## 画家和调色盘共用重心。
var _artist: Sprite2D
## 遮住肘弯截面，前臂在短袖中转动时保持圆润连接。
var _joint := Node2D.new()
## 笔与手腕一起绕袖口移动。
var _brush: Polygon2D
## 以红蜡为中心起飞的画中信。
var _letter: Sprite2D

## 画痕在手后面，信件浮在手前面。
func build() -> void:
	_artist = piece(Rect2(73, 0, 970, 1024), Vector2(151, 730), 4)
	add_child(_joint)
	_joint.draw.connect(func() -> void:
		_joint.draw_circle(Vector2(-3, -7), 62.0, Color("935e52"), true, -1.0, true)
		_joint.draw_circle(Vector2(-3, -8), 59.6, Color("e3a58f"), true, -1.0, true))
	_brush = cutout(PackedVector2Array([Vector2(912, 74), Vector2(1487, 74), Vector2(1487, 465),
		Vector2(1459, 492), Vector2(1356, 589), Vector2(1280, 622), Vector2(1096, 622),
		Vector2(1050, 263), Vector2(912, 241)]), ELBOW)
	_letter = piece(Rect2(1064, 629, 382, 370), Vector2(1322, 868))
	back.draw.connect(_stroke)
	front.draw.connect(_seal)

## [param t] 秒时的运笔姿态。肘部先向前画弧，收笔时再把笔尖带回。
static func _paint(t: float) -> Transform2D:
	var move := smoothstep(0.13, 0.61, t) # 由下向上挑起。
	var finish := smoothstep(0.55, 0.88, t) # 落下半笔，再停住。
	var shoulder := Vector2(154.0 - sin(move * PI) * 29.0, 342.0 - move * 46.0 + 24.0 * finish) # 袖口在前伸中略微下沉。
	return joint(shoulder, -0.365 + 0.76 * move - 0.43 * finish, 0.339)

## 用 [param t] 秒定位手部。飞信从收笔点的前方飞过，不静止悬在手上。
func pose(t: float) -> void:
	_brush.transform = _paint(t)
	_joint.transform = _brush.transform
	_artist.transform = joint(_brush.position, 0.048 * sin(7.0 * t + 0.4), 0.378)
	var fly := clampf((t - 0.54) / 0.50, 0.0, 1.0) # 信件从笔下飞出。
	var start := _paint(0.54) * NIB # 离开笔尖时的真实位置。
	var place := start.bezier_interpolate(Vector2(-75, 302), Vector2(76, 516), Vector2(380, 400), fly) # 沿人物左侧绕向调色盘。
	var appear := smoothstep(0.0, 0.37, fly) # 展开纸翼。
	_letter.transform = joint(place, -0.36 + 0.58 * sin(4.2 * fly), 0.115 + 0.242 * appear)
	_letter.modulate.a = appear

## 用笔尖的历史坐标逐段绘制，三色线条从调色盘上的朱红过渡到原技能的冷色。
func _stroke() -> void:
	var last := minf(0.54, age) # 收笔后画布只消隐。
	var first := maxf(0.14, age - 0.41) # 旧笔触逐渐退到画外。
	if last <= first:
		return
	var fan := PackedVector2Array() # 两侧边界取同一法向，避免不同线宽产生锯齿。
	var shine := PackedVector2Array() # 沿笔痕内沿延伸的白色湿光。
	var pigment := PackedColorArray() # 末端保留朱红。
	var sheen := PackedColorArray() # 中间一丝亮光，两端轻收。
	var width := smoothstep(0.0, 0.24, last - first) # 最初和末尾随笔触长度缩短。
	for i: int in 31: # 平滑弧线在低帧率下也不会穿过手掌。
		var u := i / 30.0 # 当前段的归一化比例。
		var t := lerpf(first, last, u) # 反求下笔的时刻。
		var at := _paint(t) * NIB # 与当前手部使用同一运动轨迹。
		var normal := ((_paint(t + 0.002) * NIB) - (_paint(t - 0.002) * NIB)).normalized().orthogonal() # 弧线法向。
		var weight := sin(PI * u) * width # 笔锋两端逐渐变细。
		var ink := Color(accent.lerp(Color("f37150"), u * u), 0.85 * weight) # 收笔靠近红色印泥。
		fan.append(at + normal * weight * 15.0)
		pigment.append(ink)
		shine.append(at + normal * weight * 4.0)
		sheen.append(Color("fff5cc", weight))
	if width > 0.09:
		for i: int in range(1, fan.size()): # 相邻两笔共用边界，不让弯曲处反复叠色。
			var a := pigment[i - 1] # 上一截起点。
			var b := pigment[i] # 这一截终点。
			back.draw_primitive(PackedVector2Array([fan[i - 1], fan[i], shine[i] * 2.0 - fan[i],
				shine[i - 1] * 2.0 - fan[i - 1]]), PackedColorArray([a, b, Color(b, b.a * 0.55), Color(a, a.a * 0.55)]), PackedVector2Array())
		back.draw_polyline_colors(shine, sheen, 3.5 * width, true)

## 只在收笔与纸翼打开时给笔毫和火漆一点亮光。
func _seal() -> void:
	spark(_brush.transform * NIB, 19.0, Color("ff9162"), 1.0 - smoothstep(0.0, 0.15, absf(age - 0.53)))
	spark(_letter.position, 14.0, Color("ffc285"), 1.0 - smoothstep(0.0, 0.10, absf(age - 0.785)))
