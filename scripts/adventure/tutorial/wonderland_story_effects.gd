## 奇境戴夫演出的局部绘制。烟尘、海沫和乱流跟随剧情时钟，离场立即回收。
extends Node2D

## 多层乱流的共同开口位置，单位为 1066×600 设计像素。
const PORTAL := Vector2(208, 316)
## 环形辉光与浪沫的冷暖颜色。
const MINT := Color("8ff9dd")
const VIOLET := Color("9a8cfa")
const FOAM := Color("dfefd5")
## 机器触地坐标。
var ground: Vector2
## 触地后秒数；负值表示还未出现。
var dust_age := -1.0
## 海沫卷起后的秒数；负值表示未触发。
var wake_age := -1.0
## 电弧充能强度，范围 0 至 1。
var charge := 0.0
## 传送启动后秒数；负值表示未启动。
var fire_age := -1.0
## 整段画面的连续时钟。
var seconds := 0.0

## 绘制时背面电弧、正面火花与扭曲门脉冲随同一时间坐标推进。
func _draw() -> void:
	if dust_age >= 0.0:
		draw_set_transform(ground + Vector2(0, 2), -0.037, Vector2(1.0, 0.15))
		draw_circle(Vector2.ZERO, 94, Color(0.09, 0.10, 0.07, 0.23), true, -1.0, true)
		draw_circle(Vector2(-4, -7), 66, Color(0.10, 0.08, 0.07, 0.26), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		if dust_age < 0.76:
			_draw_dust()
	if wake_age >= 0.0 and wake_age < 0.86:
		_draw_wake()
	if fire_age >= 0.0:
		if fire_age < 1.8:
			_draw_portal()
	elif charge > 0.0:
		_draw_charge()

## 机器落地时，低矮烟尘在接触面两侧抖开。
func _draw_dust() -> void:
	var flight: float = dust_age / 0.76 # 从碰地到尘埃稀释的归一化时间。
	for grain: int in range(18): # 每颗尘粒的初速由固定相位决定，录制与运行一致。
		var drift: float = sin(grain * 3.173) # 左右速度分量。
		var rise: float = 0.45 + 0.55 * absf(cos(grain * 4.37)) # 烟尘顶点分布。
		var point := ground + Vector2(drift * (35 + flight * 113), -rise * sin(flight * PI * 0.73) * 41 + grain % 4 * 4)
		draw_circle(point, lerpf(3.0, 9.5, flight) * rise, Color(0.88,0.81,0.55,0.64 * pow(1.0 - flight, 2)), true, -1.0, true)
	draw_set_transform(ground + Vector2(0, 5), 0.0, Vector2(1.0, 0.20))
	draw_arc(Vector2.ZERO, 50 + 90 * flight, 0, TAU, 52, Color(0.86,0.72,0.43,(1.0 - flight) * 0.43), 3, true)
	draw_set_transform(Vector2.ZERO)

## 左边框的急转气流和溅开的海沫给角色冲出画面提供方向与重量。
func _draw_wake() -> void:
	var time: float = wake_age / 0.86 # 溅起时增长，重力拖回画面边缘。
	for drop: int in range(19): # 每滴飞沫的起飞偏移与重力弧。
		var lane: float = float(drop) / 19.0 # 从边缘扩散成两束。
		var point := Vector2(-7 + lane * 220 * time, 438 - sin(lane * 2.8) * 155 * time + time * time * 71)
		draw_circle(point, (3 + 5 * sin(lane * PI)) * (1 - time * 0.7), Color(FOAM, 0.80 * (1.0 - time)), true, -1.0, true)
	for streak: int in range(5): # 速度线随气流向左卷起后散去。
		var y: float = 274 + streak * 19.0 # 五条错落的线各占一段高度。
		var x: float = (1.0 - time) * (156 - streak * 17) # 速度线从人物身边回收。
		draw_polyline(PackedVector2Array([Vector2(x,y),Vector2(x+45,y-11),Vector2(x+101,y-13)]),
			Color(FOAM, 0.27 * (1.0 - time)), 2.1, true)

## 逐束出现的引线和灯丝呼吸，最后收束到手里的线圈。
func _draw_charge() -> void:
	for spark: int in range(22): # 每条粒子有独立的发光延迟。
		var phase: float = fposmod(seconds * (0.66 + spark % 4 * 0.09) + spark * 0.37, 1.0)
		var angle: float = spark * 2.39996 + seconds * 0.58 # 黄金角间隔避免放射线成对机械重复。
		var direction: Vector2 = Vector2.from_angle(angle) * Vector2(1.0, 0.72) # 与镜头中的道具视角一致。
		var distance: float = (1.0 - phase) * lerpf(36, 180, charge) + 15.0 # 从外侧吸向线圈。
		var tip: Vector2 = PORTAL + direction * distance # 粒子末端位置。
		var opacity: float = charge * sin(phase * PI) * 0.82 # 首尾柔化。
		draw_line(tip, tip + direction.rotated(0.46) * (7 + 23 * charge), Color(MINT, opacity), 1.8, true)
		if spark % 5 == 0:
			draw_circle(tip, 2.6, Color(Color("fff4bf"), opacity), true, -1.0, true)

## 启动时先撕开折线环，再让旋涡吸入戴夫。余波留在原地并快速回落。
func _draw_portal() -> void:
	var age: float = fire_age # 门体存续时间（秒）。
	var open: float = smoothstep(0.0, 0.36, age) * (1.0 - smoothstep(0.66, 1.28, age)) # 门径打开后迅速坍缩。
	if open > 0.0:
		var radius: float = 24 + open * 160 # 门缘在最大开口达到约 370 像素。
		draw_circle(PORTAL, radius * 0.83, Color(0.04,0.15,0.18,0.46 * open), true, -1.0, true)
		for strand: int in range(5): # 不同相位的断裂线构成有深度的门缘。
			var curve := PackedVector2Array() # 每条描边的扭转折线。
			var phase: float = age * (1.5 + strand * 0.4) + strand * 1.23
			for tick: int in range(44): # 偏离完美圆形以表现不稳定裂口。
				var turn: float = float(tick) / 43.0 # 从裂口外缘绕向内侧。
				var angle: float = phase + turn * TAU * 0.82
				var jag: float = 1.0 + sin(angle * 7.0 + strand) * 0.08 + sin(tick * 2.33) * 0.025
				var axis: Vector2 = Vector2.from_angle(angle) * Vector2(1.13, 0.88)
				curve.append(PORTAL + axis * radius * jag * lerpf(1.0, 0.44, turn))
			var color: Color = MINT.lerp(VIOLET, float(strand) / 4.0)
			draw_polyline(curve, Color(color, 0.24 * open), 13.0 - strand, true)
			draw_polyline(curve, Color(color, 0.85 * open), 3.5 - strand * 0.42, true)
	var travel: float = clampf(age / 1.28, 0, 1) # 断裂碎光的径向速度随时间衰减。
	for spark: int in range(37): # 粗短的火花搭配边缘细丝，避免均匀闪屏。
		var angle: float = spark * 2.39996 + age * 0.38
		var rate: float = 0.48 + 0.52 * absf(sin(spark * 3.37))
		var radius: float = (28 + 332 * ease(travel, 0.4)) * rate
		var axis: Vector2 = Vector2.from_angle(angle) * Vector2(1.15,0.86)
		var tip: Vector2 = PORTAL + axis * radius
		var opacity: float = (1.0 - smoothstep(0.16, 1.0, travel)) * rate
		draw_line(tip, tip - axis.rotated(0.3) * (7 + 42 * opacity), Color(MINT.lerp(Color("fff0a4"), rate), opacity),
			1.0 + 3.0 * opacity, true)
	var ring: float = smoothstep(0.51, 1.61, age) # 门坍缩后才发起最后一道细纹。
	if ring > 0.0 and ring < 1.0:
		draw_set_transform(PORTAL, -0.18, Vector2(1.23,0.79))
		draw_arc(Vector2.ZERO, 22 + 308 * ring, 0, TAU, 74, Color(MINT, sin(ring * PI) * 0.6), 1.8, true)
		draw_set_transform(Vector2.ZERO)
