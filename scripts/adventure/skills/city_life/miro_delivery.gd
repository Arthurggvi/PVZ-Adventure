## 米露的战场速递。画盘调色后，每张实际派送卡带一对纸翼飞出，落笔时晕开绣球。
extends "res://scripts/adventure/skills/rainy_postman_delivery.gd"

## 画材与着色。
const Paint := preload("res://scripts/adventure/skills/city_life/miro_paint.gd")
## 笔触的柔光和声音。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 画盘刚被点亮时只蘸一次水粉，所有卡仍由原生派送管理。
func _ready() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	create_tween().set_ignore_time_scale(true).tween_callback(_dab).set_delay(LAUNCH - 0.12)

## 战局被撤销时不补发短音。
func _dab() -> void:
	if _battle.is_active() and not is_queued_for_deletion():
		Fx.sound(self, "bristle", -5.0, 1.08)

## 原投递口的 [param opacity] 仅控制画盘停留时间。笔尖跟着盘面从群青蘸到朱红。
func _draw_envelope(opacity: float) -> void:
	var u := smoothstep(LAUNCH - 0.15, LAUNCH + 0.38, _age) # 前段蘸色，后段拉笔。
	var pos := _origin + Vector2(-24 + 23 * u, 29 + 8 * cos(PI * u)) * _fit # 适当下移给卡栏留空。
	var radius := (101.0 + 32.0 * opacity) * _fit # 飞出第一张卡时已经展开。
	Fx.glow(self, pos, Vector2(220, 151) * _fit, Color(Paint.PEARL, opacity * 0.77))
	Fx.stamp(self, Paint.SHEET, 0, pos, radius, -0.24 + u * 0.5, Color(Color.WHITE, opacity))
	var tip := pos + Vector2(-12 + 78 * u, -10 + 25 * sin(u * PI)) * _fit # 提笔时绕过飞行中的卡片。
	Paint.brush(self, tip, 123 * _fit, 0.58 - 0.21 * u, opacity)

## [param index] 对应实卡，翅根、短尾和笔尖都由 [param t] 的原生飞行抛物线计算。
func _draw_ribbon(index: int, t: float) -> void:
	var a := Fx.gate(t, 0.02, 0.32, 0.80, 1.0) # 相邻出发的翅翼先后展开。
	if a < 0.002:
		return
	var path := PackedVector2Array() # 近端最后一段路径。
	for i: int in 11: # 以同一只卡的历史位置回溯。
		path.append(_flight_point(index, lerpf(maxf(0.0, t - 0.49), t, i * 0.1)))
	var point := path[-1] # 实际卡心。
	var roll := _bank[index] * sin(PI * t) # 跟随卡面的真实倾角。
	Paint.stroke(self, path, minf(42.0 * _fit, path[0].distance_to(point) * 0.57), index, a)
	Fx.glow(self, point, Vector2(184, 128) * _fit, Color(Paint.TONES[index], a * 0.74))
	Paint.wings(self, point, 18.0 * _fit, 80.0 * _fit, t * 13.0, a, roll)

## 在真实落点 [param center] 上落下一圈厚涂，按 [param t] 退去。卡片上方不盖图，落地后立即允许点击。
func _draw_stamp(center: Vector2, t: float) -> void:
	var a := Fx.gate(t, -0.02, 0.12, 0.55, 1.0) # 笔触先饱和再干透。
	var bloom := 1.0 - pow(1.0 - t, 3.0) # 短促落笔后减速。
	var span := (81.0 + 73.0 * bloom) * _fit # 水粉扩散边长。
	Fx.glow(self, center, Vector2(1.65, 1.33) * span, Color(Paint.TONES[3], a * 0.76))
	Fx.stamp(self, Paint.SHEET, 5, center, span, -1.11 + 2.54 * t, Color(Color.WHITE, a))
	Fx.stamp(self, Paint.SHEET, 4, center + Vector2(27, 32) * _fit, 0.42 * span, -0.60 + t * 0.86, Color(Color.WHITE, a))
	Paint.flecks(self, center, 94.0 * _fit, t, a)
