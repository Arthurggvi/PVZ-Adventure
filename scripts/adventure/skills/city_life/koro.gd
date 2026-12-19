## 游戏程序员。猫爪抢先按下空格，屏幕上的像素猫从按键跳进斜幕。
extends "res://scripts/adventure/skills/city_life/stage.gd"

## 两端的指尖和猫爪都以同一个键帽为落点。
const KEY := Vector2(221, 441)
## 跳跃精灵沿用显示器上那只卷尾猫的轮廓，每一行是一排像素。
const PIXELS := ["          1  1 ", "1         1111 ", "1        111111", " 11     1111111", "  111111111111 ", "   111111111   ", "  11111111111  ", " 11    11   11 "]
## 键盘遮住腰间衣摆，前面的铜指独立叠在空格键上。
var _board: Polygon2D
## 人物以伸出的机械指尖为锚点俯身。
var _coder: Sprite2D
## 铜指的前景轮廓，与人物使用完全相同的变换。
var _finger: Polygon2D
## 与电脑里同一只黑猫，前爪随起跳向前伸。
var _cat: Sprite2D

## 自后向前搭好程序员、键盘、手和黑猫。
func build() -> void:
	_coder = piece(Rect2(5, 1, 892, 1019), Vector2(593, 1002), 1)
	_board = cutout(PackedVector2Array([Vector2(947, 737), Vector2(1536, 737), Vector2(1536, 960),
		Vector2(870, 960), Vector2(870, 859)]), Vector2(1201, 874))
	_finger = cutout(PackedVector2Array([Vector2(594, 739), Vector2(804, 738), Vector2(786, 848),
		Vector2(748, 914), Vector2(682, 939), Vector2(641, 918), Vector2(605, 1016),
		Vector2(577, 1016), Vector2(578, 957), Vector2(603, 886), Vector2(584, 862)]), Vector2(593, 1002))
	_cat = piece(Rect2(897, 129, 604, 431), Vector2(1423, 481))
	front.draw.connect(_jump)

## 将 [param t] 秒的跳跃分成猫爪抢按、指尖急停、抬腕三拍。
func pose(t: float) -> void:
	var drop := smoothstep(0.10, 0.40, t) # 猫先扑到空格上。
	var touch := smoothstep(0.13, 0.48, t) - smoothstep(0.50, 0.74, t) # 机械手指迟一步，随后让开。
	var bounce := smoothstep(0.36, 0.41, t) - smoothstep(0.41, 0.55, t) # 敲击的下沉回弹。
	var at := KEY + Vector2(0.0, bounce * 5.0) # 键盘落点按自身倾角计算。
	_board.transform = joint(at, -0.055, 0.595)
	_coder.transform = joint(at + Vector2(43.0 + 5.0 * touch, -25.0 + touch * 20.0),
		-0.036 + 0.071 * touch + 0.023 * sin(t * 7.0), 0.407)
	_finger.transform = _coder.transform
	_cat.transform = joint(at + Vector2(-26.0 - 52.0 * (1.0 - drop), -58.0 * (1.0 - drop) + 2.0),
		-0.25 * (1.0 - drop) + 0.042 * bounce, 0.373)

## [param u] 为起跳后归一化时间。第二次轻跳令像素猫向右上方离开键盘。
static func _point(u: float) -> Vector2:
	return KEY + Vector2(8.0 + u * 171.0, -19.0 - 137.0 * u - sin(u * PI) * 132.0 - 29.0 * smoothstep(0.44, 0.58, u))

## 在真实按键交汇后才弹出像素猫，短轨迹与月光取自本次技能的强调色。
func _jump() -> void:
	var u := clampf((age - 0.39) / 0.60, 0.0, 1.0) # 离键后时间。
	var strength := smoothstep(0.0, 0.095, u) * (1.0 - smoothstep(0.82, 1.0, u)) # 回到原幕前收走。
	var light := accent.lerp(Color("ffe7ac"), 0.62) # 空格键的响应色。
	spark(KEY, 25.0, light, 1.0 - smoothstep(0.0, 0.115, absf(age - 0.42)))
	if strength <= 0.0:
		return
	var center := _point(u) # 高处的半弧与手指错开。
	MingLanternArt.glow(front, center, Vector2(127, 114), Color(light, strength * 0.43))
	for i: int in range(1, 8): # 起跳的断线轨迹。
		var pos := _point(maxf(0.0, u - i * 0.037)) # 逐点回溯。
		var extent := Vector2.ONE * (6.6 - i * 0.64) # 远点更小。
		front.draw_rect(Rect2(pos, extent), Color(light, strength * (1.0 - i * 0.103)))
	var px := 4.2 * strength # 以整只猫中心缩放。
	for row: int in PIXELS.size(): # 只画轮廓和一颗黄眼睛。
		for col: int in PIXELS[row].length(): # 每个精灵像素不受过滤影响。
			if PIXELS[row][col] == "1":
				var tile := Rect2(center + Vector2(col - 7, row - 4) * px, Vector2.ONE * (px + 0.35)) # 邻格少许重合避免断线。
				front.draw_rect(tile, Color("372433") if row == 3 and col == 12 else light)
