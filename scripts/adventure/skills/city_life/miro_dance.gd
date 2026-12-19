## 雨中舞的水彩写生。画笔扫过真实卡槽，保留每张卡自己的冷却刻度和本次增益倒计时。
extends "res://scripts/adventure/skills/rainy_postman_dance_art.gd"

## 水粉笔触和透明图集。
const Paint := preload("res://scripts/adventure/skills/city_life/miro_paint.gd")
## 画面节拍控制。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 仅在卡片加速真正注册之后入树，起笔短音与雨声叠在一起。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Fx.sound(self, "wash", -5.0)

## 在 [param view] 的两侧近景按 [param fit] 生长几簇绣球。[param opacity] 随降雨和吸干变化。
func _draw_waterwork(view: Rect2, fit: float, opacity: float) -> void:
	if _reduced:
		return
	for i: int in 2: # 两侧依次上色，给中间战场留白。
		var side := 1.0 if i == 1 else -1.0 # 右侧降低，留出波次读数。
		var bloom := smoothstep(0.05 + i * 0.19, 1.18 + i * 0.19, _age) # 随笔锋打开。
		var root := Vector2(view.end.x if i else view.position.x, view.end.y) # 始终贴视口两侧下角。
		var point := root - Vector2(side * (24 + i * 4), (119 - i * 27) * bloom - 43) * fit # 近景簇的中心。
		var wave := 0.12 * sin(_age * 1.68 + i * 2.1) # 雨点打落花瓣的轻摇。
		var span := (111.0 - 14.0 * i) * fit # 只露出半簇花。
		Fx.stamp(self, Paint.SHEET, 4, point, span, wave, Color(Color.WHITE, 0.86 * opacity), Vector2(side, 1))
		Fx.stamp(self, Paint.SHEET, 4, point + Vector2(10 * side, -52) * fit, span * 0.58, -0.72 + wave, Color(Color.WHITE, 0.65 * opacity))
		for n: int in 4: # 花上落雨形成交错水光。
			var u := fposmod(_age * 0.71 + 0.24 * n + 0.39 * i, 1.0) # 液滴短暂被花朵接住。
			var at := point - Vector2(side * n * 13, (n % 2) * 29 + u * 73) * fit # 在两侧亮起。
			Fx.glint(self, at, 8 * fit * sin(u * PI), Color(Paint.PEARL, opacity * sin(u * PI)), u * 1.26)

## [param view] 内沿 [param bounds] 绘出第一道弧形笔迹，[param fit] 保证横竖屏时笔尖始终落在卡槽下方。
func _draw_dispatch(view: Rect2, bounds: Rect2, fit: float) -> void:
	var a := Fx.gate(_age, 0.0, 0.15, 1.13, 1.69) # 横扫完成后收走画笔，持续期不遮卡。
	if a < 0.005:
		return
	var center := Vector2(bounds.get_center().x, bounds.end.y) # 按真实卡槽局部摆位。
	var left := Vector2(maxf(view.position.x + 34 * fit, bounds.position.x - 7.0 * fit), center.y + 48.0 * fit) # 左端蘸水。
	var right := Vector2(minf(view.end.x - 95 * fit, bounds.end.x + 115.0 * fit), center.y + 62.0 * fit) # 右端提笔。
	var path := PackedVector2Array() # 弧线只保留笔刷走过的部分。
	var u := smoothstep(0.04, 1.22, _age) # 蓄力、抹过卡槽和上挑。
	for i: int in 18: # 逆向回溯真实画笔路径。
		var v := lerpf(maxf(0.0, u - 0.68), u, i / 17.0) # 颜料逐段变薄。
		path.append(left.lerp(right, v) + Vector2(0, 43.0 * sin(v * PI * 1.49) + 7.0 * v) * fit)
	var tip := path[-1] # 把受力点钉在弧线末端。
	if u > 0.03:
		Paint.stroke(self, path, 55.0 * fit, 2, a)
	Fx.stamp(self, Paint.SHEET, 0, left + Vector2(-5, 21) * fit, 111 * fit, -0.31 + u * 0.68, Color(Color.WHITE, a * (1.0 - smoothstep(0.10, 0.55, u))))
	if not _reduced:
		Paint.flecks(self, tip, 72 * fit, u, a)
	Paint.brush(self, tip, 155 * fit, 1.39 - 0.40 * sin(u * PI), a)

## [param center] 随原卡片边缘上行。以 [param radius]、[param rotation] 和 [param opacity] 让花朵替换小邮戳。
func _draw_seal(center: Vector2, radius: float, rotation: float, opacity: float) -> void:
	Fx.glow(self, center, Vector2.ONE * radius * 5.5, Color(Paint.TONES[1], opacity))
	Fx.stamp(self, Paint.SHEET, 4, center, radius * 3.0, rotation, Color(Color.WHITE, opacity))

## 使用 [param view]、[param bounds]、[param fit] 和 [param remaining] 绘制原生读数，把色盘钉在卡栏右下角。
func _draw_timer(view: Rect2, bounds: Rect2, fit: float, remaining: float) -> void:
	super(view, bounds, fit, remaining)
	var a := smoothstep(0.29, 0.65, _age) * smoothstep(0.0, 0.24, remaining) # 与读数共同收束。
	var pos := Vector2(bounds.end.x + 19.0 * fit, bounds.end.y + 14.0 * fit) # 放在卡槽的右下角。
	pos.x = minf(view.end.x - 18.0 * fit, pos.x)
	Fx.stamp(self, Paint.SHEET, 0, pos, 42.0 * fit, -0.20 + 0.13 * sin(3.0 * _age), Color(Color.WHITE, a))
