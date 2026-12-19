## TMC-507 的五秒读档。沿用原版对回溯批次、无敌来源与退场的跟踪，仅绘制本次提交的数据。
extends "res://scripts/adventure/skills/clockmaker_rewind_art.gd"

## 存档、指示光与小游戏角色。
const Game := preload("res://scripts/adventure/skills/city_life/arcade.gd")
## 径向光和本轮读档音。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 以棋盘边界为时间条的左右端。
var _field: Rect2

## 读取实际棋盘，只在成功回溯的本轮发出确认音。
func _ready() -> void:
	super()
	_field = BoardQueries.bounds(_source.board.cells())
	var audio := create_tween() # 与本次读档卡拉出同步。
	audio.tween_interval(0.80)
	audio.tween_callback(Fx.sound.bind(self, "resume"))

## 先画档位与扫线，再在真实恢复、删除与仍有免疫的植株位置补上独立回执。
func _draw() -> void:
	var alpha := Fx.gate(_age, 0.28, 0.92, 1.64, SHOW_END) # 读档滑块随切入收起而进入。
	var progress := smoothstep(0.74, 1.64, _age) # 从最右一格沿过去五秒倒回。
	if alpha > 0.005:
		_timeline(progress, alpha)
		for point: Vector2 in _restored: # 状态已提交，亮起时只回放存档提示。
			_recall(point, progress, alpha)
		for point: Vector2 in _erased: # 不给移除的植物补画保护圈。
			_erase_branch(point, alpha)
	if _release_age < 0.0:
		for point: Vector2 in _locks: # 脱离真实保护就移除锁定。
			var box := Rect2(point + Vector2(-31, -69) * _fit, Vector2(62, 71) * _fit) # 头顶与根系均留一道空气。
			Game.corners(self, box, 14 * _fit, 5 * _fit, Color(Game.DARK, 0.8))
			Game.corners(self, box.grow(-_fit), 10 * _fit, 2.5 * _fit, Game.MINT)
			Game.star(self, box.position + Vector2(box.size.x * 0.5, -3.0), 6 * _fit, Game.MOON)
	elif _release_age < 0.43:
		var lift := _release_age / 0.43 # 实际保护结束时拆成四块，和回溯亮光独立。
		for point: Vector2 in _locks: # 只使用锁定时记住的最后位置。
			var end := Rect2(point + Vector2(-31, -69) * _fit, Vector2(62, 71) * _fit).grow(18 * lift) # 向四角松开。
			Game.corners(self, end, 12 * (1.0 - lift), 3.4 * _fit, Color(Game.MINT, 1.0 - lift))

## 在 [param progress] 处显示当前倒放档位。[param alpha] 同步淡出猫、磁盘和扫过场地的灯。
func _timeline(progress: float, alpha: float) -> void:
	var x := lerpf(_field.end.x, _field.position.x, progress) # 扫线从右向左。
	var y := _field.position.y + _field.size.y * 0.37 # 投影上移避开大部分植物。
	var beam := alpha * sin(PI * progress) # 边缘不留直线。
	Fx.glow(self, Vector2(x, _center.y), Vector2(155, _field.size.y * 1.9), Color(Game.MINT, beam * 0.6))
	draw_line(Vector2(x, _field.position.y), Vector2(x, _field.end.y), Color(Game.MINT, beam), 3.0)
	for i: int in 14: # 逆向掠过的短数据条。
		var bar_y := _field.position.y + _field.size.y * ((i + 0.5) / 14.0) # 平分高度。
		var length := 22.0 + 64.0 * absf(sin(i * 10.3 + progress * 7.6)) # 局部余迹。
		draw_rect(Rect2(x, bar_y, length, 2 + i % 3), Color(Game.SKY, beam * 0.56))
	var center := Vector2(_center.x, y) # 悬停读档卡。
	var size := _fit * (0.83 + 0.17 * alpha + 0.09 * sin(PI * progress)) # 插卡时的回弹。
	Fx.glow(self, center, Vector2(286, 221) * size, Color(Game.DARK, alpha * 0.82))
	Fx.glow(self, center, Vector2(183, 160) * size, Color(Game.MINT, 0.65 * alpha))
	for j: int in 14: # 在磁盘后画一条逆向卷动的像素轨道，两侧留出猫跳过的弧线。
		var rad := (j - progress * 5.0) * TAU / 14.0 # 五个格位分别对应倒流的一秒。
		var ray := Vector2.from_angle(rad) # 每个点在椭圆环上的位置。
		var dot := center + (ray * Vector2(119, 47)).rotated(-0.23) * size # 画面两端分散露出。
		var power := 0.42 + 0.58 * pow(0.5 + 0.5 * cos(rad * 3.0 - _age * 7.0), 3.0) # 交错呼吸，避免整环闪烁。
		Game.star(self, dot, (j % 3 * 2 + 4) * size, Color(Game.MINT if j % 3 else Game.COIN, alpha * power))
	for j: int in 5: # 只画五格历史，滑块经过后依次熄灯。
		var lit := j < ceilf((1.0 - progress) * 5.0) # 余量由本次读档进度决定。
		var p := center + Vector2((j - 2) * 31, 64) * size # 逆向五格条。
		draw_rect(Rect2(p - Vector2(16, 8) * size, Vector2(32, 16) * size), Color(Game.DARK, alpha))
		draw_rect(Rect2(p - Vector2(13, 5) * size, Vector2(26, 10) * size), Color(Game.COIN if lit else Game.SKY, alpha))
	var unit := 6.2 * size # 磁盘中点在第八个像素。
	draw_set_transform(center - Vector2(8.5, 8.5) * unit, 0, Vector2.ONE * unit)
	Game.sprite(self, Game.SAVE, Color(Color.WHITE, alpha))
	# 读写灯按逆向数据流闪动，槽口的金属反射随滑块移动。
	draw_rect(Rect2(2, 1, 2, 1), Color(Game.SKY, alpha))
	draw_rect(Rect2(2, 2, 1, 4), Color(Game.SKY, 0.65 * alpha))
	draw_rect(Rect2(7, 1, 3, 1), Color(Game.MOON, 0.74 * alpha))
	draw_rect(Rect2(4, 6, 10, 1), Color(Game.SKY, 0.46 * alpha))
	draw_rect(Rect2(13, 3, 1, 1), Color(Game.LIFE, alpha * (0.55 + 0.45 * sin(_age * 21.0))))
	draw_rect(Rect2(1, 15, 15, 1), Color(Game.SKY, 0.33 * alpha))
	draw_set_transform(Vector2.ZERO)
	var pounce := center + Vector2(100.0 - 200.0 * progress, 35.0 - 23.0 * sin(PI * progress)) * size # 显示器的小猫反向跳回。
	Game.cat(self, pounce, 3.0 * size, _age, alpha, -1.0)

## 只按 [param p] 相对扫线 [param progress] 的位置点亮一颗复归星，[param alpha] 控制收束。
func _recall(p: Vector2, progress: float, alpha: float) -> void:
	var lag := (_field.end.x - p.x) / maxf(1.0, _field.size.x) # 同列同步回亮。
	var rise := smoothstep(lag - 0.15, lag + 0.1, progress) # 复生与未改变的植株都在实际恢复列表中。
	var center := p - Vector2(0, 12 + 33 * rise) * _fit # 提示从根部抬起。
	Fx.glow(self, center, Vector2(74, 118) * _fit, Color(Game.MINT, alpha * rise * 0.72))
	Game.star(self, center, 13.0 * _fit * rise, Color(Game.MOON, alpha))
	for i: int in 3: # 左右两段小短光伴随上升。
		var at := center + Vector2((i - 1) * 19, 28 - i * 13) * _fit # 远离植物正面。
		draw_rect(Rect2(at, Vector2(4, 10) * _fit), Color(Game.MINT, rise * alpha))

## 从 [param p] 抽走紫色像素片；[param alpha] 与存档卡同一时间收起。
func _erase_branch(p: Vector2, alpha: float) -> void:
	var u := smoothstep(0.78, 1.92, _age) # 向内收拢并排出屏幕。
	for i: int in 8: # 不复制原植株。
		var q := p + Vector2((i - 3.5) * (8.5 - u * 6), -13 - (i % 3) * 14 - 55 * u * u) * _fit # 擦除碎片。
		draw_rect(Rect2(q, Vector2.ONE * (8 - u * 5) * _fit), Color(GHOST, alpha))
