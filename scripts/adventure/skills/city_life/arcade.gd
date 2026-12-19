## 柯洛开发中的夜间跳台游戏。按连续色块绘制像素猫、存档与生命，无需字体和逐帧纹理。
extends RefCounted

## 游戏显示器的深色描边。
const DARK := Color("16132e")
## 旧显示器的湖绿荧光。
const MINT := Color("59f8df")
## 月光下的亮边。
const MOON := Color("fff5c3")
## 机械手、金币和星屑的暖色。
const COIN := Color("ffb338")
## 读档中的冷光。
const SKY := Color("67b8ff")
## 生命槽消耗的粉色提示。
const LIFE := Color("ff5468")
## 猫眼和蝴蝶结的分色。点代表留空。
const PALETTE := {"+": MOON, "#": DARK, "o": COIN, "b": Color("41406d"), "r": LIFE, "w": Color.WHITE, "c": MINT}
## 以立绘里的跳台精灵为原型，身体与前后腿分开绘制。
const CAT := [
	"..............+.....+..",
	".............+#+...+#+.",
	".............+#o+++#o+.",
	"..+++........+#b#####+.",
	".+##+.......+##w##w###+",
	".+#+.......+###o##o###+",
	".+##+..+++++####+####+.",
	"..+#+++bbbb#r#######++.",
	"...+##bb####rr++rr++...",
	"....+#######r#oo#+.....",
	"....+#########oo#+.....",
	"....+#bb####+++++......",
	".....+++++++...........",
]
## 契约余量，暗格也保留完整轮廓。
const HEART := [
	"..###.###..",
	".#wrr#rrr#.",
	"#wwrrrrrrr#",
	"#wrrrrrrrr#",
	"#rrrrrrroo#",
	".#rrrrroo#.",
	"..#rrroo#..",
	"...#roo#...",
	"....#o#....",
	".....#.....",
]
## 五秒存档卡，中央嵌两块逆放指示。
const SAVE := [
	"..+++++++++++++..",
	".+###cccccc####+.",
	"+#bb#c##ccc#bb##+",
	"+#bb#c##ccc#bbb#+",
	"+#bb#cccccc#bbb#+",
	"+#bb########bbb#+",
	"+#bbbbbbbbbbbbb#+",
	"+#b###########b#+",
	"+#b####o####o#b#+",
	"+#b###+o###+o#b#+",
	"+#b##++o##++o#b#+",
	"+#b#+++o#+++o#b#+",
	"+#b##++o##++o#b#+",
	"+#b###+o###+o#b#+",
	"+#b####o####o#b#+",
	"+###############+",
	".+++++++++++++++.",
]

## 在 [param c] 当前局部坐标里逐行合并 [param rows] 的同色像素，乘以 [param color] 的显色。
static func sprite(c: CanvasItem, rows: Array, color: Color) -> void:
	for y: int in rows.size(): # 原点在左上方。
		var line: String = rows[y] # 每行只访问已有字符。
		var x := 0 # 下一个连续色块的左端。
		while x < line.length():
			var first := x # 当前块的第一个像素。
			var key := line[x] # 同色水平像素合批。
			x += 1
			while x < line.length() and line[x] == key:
				x += 1
			if key != ".":
				var ink: Color = PALETTE[key] # 保留描边和受光面。
				c.draw_rect(Rect2(first, y, x - first, 1), ink * color)

## [param c] 上的猫身以 [param point] 为中心，按 [param size] 的像素宽度和 [param alpha] 绘制。
## [param time] 驱动两对爪交替蹬伸。[param direction] 负值时朝左读档。
static func cat(c: CanvasItem, point: Vector2, size: float, time: float, alpha: float, direction: float = 1.0) -> void:
	var scale := Vector2(direction, 1.0) * size # 与跳台像素同宽。
	var phase := floori(time * 9.0) % 4 # 起跳、收腿、腾空、落地四帧。
	var foot := float([2, 0, -1, 0][phase]) # 前后爪在身体下交替。
	c.draw_set_transform((point - Vector2(11, 7) * scale).round(), 0.0, scale)
	for j: int in 2: # 前爪提前一拍落地。
		var x := 6.0 + j * 10.0 # 肩和胯的固定连接点。
		var drop := 1.0 if phase == 1 else 0.0 # 压低蓄力。
		var step := foot * (2.0 * j - 1.0) # 远离躯干的位移。
		c.draw_rect(Rect2(x - 1.0 + minf(step, 0.0), 10.0, 4.0 + absf(step), 4.0), Color(MOON, alpha))
		c.draw_rect(Rect2(x + step - 1, 12, 5, 3 + drop), Color(MOON, alpha))
		c.draw_rect(Rect2(x + step, 10.0, 2.0, 4.0 + drop), Color(DARK, alpha))
		c.draw_rect(Rect2(x + step, 13 + drop, 3, 1), Color(DARK, alpha))
	sprite(c, CAT, Color(Color.WHITE, alpha))
	c.draw_set_transform(Vector2.ZERO)

## 在 [param c] 的 [param center] 绘制像素心，半宽为 [param r]，[param alpha] 控制淡出，[param full] 为剩余名额。
static func heart(c: CanvasItem, center: Vector2, r: float, alpha: float, full: bool = true) -> void:
	var unit := r / 5.5 # 以十一格控制完整宽度。
	c.draw_set_transform((center - Vector2(5.5, 5) * unit).round(), 0.0, Vector2.ONE * unit)
	if full:
		sprite(c, HEART, Color(Color.WHITE, alpha))
	else:
		c.draw_rect(Rect2(0, 2, 11, 3), Color("3c3b60", alpha))
		for i: int in 4: # 耗尽后只留空心凹槽。
			c.draw_rect(Rect2(1 + i, 5 + i, 9 - i * 2, 1), Color("3c3b60", alpha))
		c.draw_rect(Rect2(2, 1, 3, 1), Color("777398", alpha))
		c.draw_rect(Rect2(6, 1, 3, 1), Color("777398", alpha))
	c.draw_set_transform(Vector2.ZERO)

## [param c] 上带暗边的十字星。[param p] 取整，尺寸 [param r] 和 [param color] 跟随本地演出。
static func star(c: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	if color.a < 0.01 or r < 0.5:
		return
	var size := maxf(1.0, roundf(r / 3.0)) # 最小时仍有一条整像素亮线。
	c.draw_rect(Rect2(p.round() - Vector2(size * 2.5, size * 0.5), Vector2(5, 1) * size), color)
	c.draw_rect(Rect2(p.round() - Vector2(size * 0.5, size * 2.5), Vector2(1, 5) * size), color)
	c.draw_rect(Rect2(p.round() - Vector2.ONE * size * 0.5, Vector2.ONE * size), Color(Color.WHITE, color.a))

## [param c] 在 [param box] 四角绘制 [param edge] 长、[param width] 宽、[param color] 色的选区折角。
static func corners(c: CanvasItem, box: Rect2, edge: float, width: float, color: Color) -> void:
	for i: int in 4: # 全部向卡面内部收口。
		var dir := Vector2(1 - 2 * (i % 2), 1 if i < 2 else -1) # 由角点朝里。
		var corner := box.get_center() - box.size * 0.5 * dir # 屏幕空间的卡角。
		c.draw_rect(Rect2(corner, Vector2(edge, width) * dir).abs(), color)
		c.draw_rect(Rect2(corner, Vector2(width, edge) * dir).abs(), color)
