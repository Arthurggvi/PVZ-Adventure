## 仲裁者定点闪现。先压成青蓝光隙，显形后把余压推开并留下一层散雾。
extends Node2D

## 就地复用软光和烟雾贴图，兼容档也保留能读到的闪现轮廓。
const GLOW: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")
const SMOKE: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_smoke.png")
## 机身出现前可见的局部折光秒数。
const INTAKE := 0.16
## 闪现结束后剩余的风环和碎光寿命。
const LIFETIME := 0.59

## 零秒为真实机壳开始显形的时点。
var _age: float


## 在 [param host] 机舱的世界坐标 [param center] 预置 [param delay] 秒后击发的光隙。
static func start(host: Node2D, center: Vector2, delay: float) -> void:
	var effect := new() # 依附实战实体，切场和死亡同时释放。
	effect.name = &"ArbiterFlashArrival"
	effect.z_index = 2
	effect.position = host.to_local(center)
	effect._age = -delay
	host.add_child(effect)


## 随所属战场的 [param delta] 推进，首次亮光和机壳共用秒数。
func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
	elif _age >= -INTAKE:
		queue_redraw()


## 负时钟只显示薄的空间切口，零秒之后亮芯先熄，再让外层折光膨胀。
func _draw() -> void:
	if _age < -INTAKE:
		return
	if _age < 0.0:
		var entry: float = smoothstep(-INTAKE, -0.022, _age) # 光缝迅速沿水平撕开。
		draw_texture_rect(GLOW, Rect2(-98.0 * entry, -7.0, 196.0 * entry, 14.0), false,
			Color(0.29, 0.89, 1.0, 0.78 * entry))
		draw_line(Vector2(-75.0 * entry, 0.0), Vector2(73.0 * entry, 0.0),
			Color(0.70, 0.99, 1.0, 0.82 * entry), 1.9, true)
		return
	var expansion: float = 1.0 - exp(-10.4 * _age) # 闪现产生的外压先急后缓。
	var flash: float = 1.0 - smoothstep(0.015, 0.155, _age) # 白芯只在机身着色的很短瞬间。
	var airy: float = 1.0 - smoothstep(0.09, LIFETIME, _age) # 后半段保留青色卷光。
	var scale_at: Vector2 = Vector2(114.0, 42.0).lerp(Vector2(229.0, 111.0), expansion) # 横向压力掠过机身。
	draw_texture_rect(SMOKE, Rect2(-scale_at, scale_at * 2.0), false, Color(0.27, 0.51, 0.62, airy * 0.34))
	draw_texture_rect(GLOW, Rect2(Vector2(-180.0, -26.0), Vector2(360.0, 52.0)), false,
		Color(0.31, 0.96, 1.0, flash * 0.95))
	draw_texture_rect(GLOW, Rect2(Vector2(-62.0, -6.0), Vector2(124.0, 12.0)), false,
		Color(0.86, 1.0, 1.0, flash))
	for side: float in [-1.0, 1.0]: # 左右外压弧与机身两侧形成开口。
		var marks := PackedVector2Array() # 端点细、中心外扩，避免满圆遮住飞机。
		var ink := PackedColorArray() # 外压用断续的冷光晕，远端消隐。
		var edge := PackedColorArray() # 亮纹随波形衰减。
		for index: int in 20:
			var u: float = float(index) / 19.0 # 弧沿舰体的两侧逸散。
			var angle: float = lerpf(-1.42, 1.30, u) # 两端软化，中央外缘最清楚。
			var ripple: float = 1.0 + 0.037 * sin(13.0 * u + side - 19.0 * _age) # 扭曲随风环扩张而滚动。
			var light: float = airy * sin(PI * u) * (0.69 + 0.30 * sin(u * 14.0 + side * 2.0)) # 同一段落留出少量冷色缺口。
			marks.append(Vector2(side * cos(angle), sin(angle)) * scale_at * ripple)
			ink.append(Color(0.065, 0.36, 0.53, light * 0.54))
			edge.append(Color(0.50, 0.97, 1.0, light * 0.94))
		draw_polyline_colors(marks, ink, 6.0 - 3.1 * expansion, true)
		draw_polyline_colors(marks, edge, 2.3 - 0.7 * expansion, true)
	for index: int in 15: # 少量电离碎光顺着压力弧飞散。
		var offset: Vector2 = Vector2.from_angle(index * 2.4) # 固定错位，重绘时不闪烁。
		var point: Vector2 = offset * scale_at * (0.79 + 0.15 * sin(float(index))) # 机壳周围的短弧切片。
		var flick: float = airy * (0.52 + 0.36 * sin(float(index) * 2.7 + 18.0 * _age)) # 明度随余压自然掉落。
		draw_line(point - offset * (10.0 + _age * 13.0), point, Color(0.54, 0.96, 1.0, flick), 1.65, true)
