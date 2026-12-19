## A11 的水平预警、接触光和受击格反馈。所有位置取自实弹与伤害快照。
extends RefCounted

## 现有软光贴图只在弹头和接触点短暂出现。
const GLOW: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")


## 从 [param entry] 沿 [param far_end] 显示 [param age] 时刻的水平来袭提示。
## [param launch] 和 [param fade_seconds] 使用该枚实弹的点火与消隐时钟。
static func draw_approach(canvas: CanvasItem, entry: Vector2, far_end: Vector2,
		age: float, launch: float, fade_seconds: float) -> void:
	var aim: Vector2 = (far_end - entry).normalized() # 箭头和真实鼻尖朝向相同。
	var drawn: float = smoothstep(0.0, launch * 0.68, age) # 从近端快速把警告铺到左侧。
	var opacity: float = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(launch, launch + fade_seconds, age))
	var distance: float = entry.distance_to(far_end) * drawn # 只画已经扫过的那段。
	var tail: Vector2 = entry + aim * distance # 窄线上用暗边衬出暖色警告。
	canvas.draw_line(entry, tail, Color(0.17, 0.08, 0.04, 0.42 * opacity), 5.0, true)
	canvas.draw_line(entry, tail, Color(1.0, 0.54, 0.14, 0.65 * opacity), 1.6, true)
	for offset: int in range(27, int(distance), 64): # 每六十余像素显示一个行进方向。
		var point: Vector2 = entry + aim * offset # 开口向发射侧。
		var back: Vector2 = point - aim * 8.0 # 箭头两侧低对比，保留植物可读性。
		canvas.draw_polyline(PackedVector2Array([back - Vector2(0.0, 4.4), point, back + Vector2(0.0, 4.4)]),
			Color(1.0, 0.77, 0.38, opacity * 0.76), 1.75, true)
	var ignition: float = smoothstep(launch - 0.085, launch, age) # 点火光压在枪线消失附近。
	ignition *= 1.0 - smoothstep(launch + 0.025, launch + fade_seconds, age)
	canvas.draw_texture_rect(GLOW, Rect2(entry - Vector2(48.0, 13.0), Vector2(96.0, 26.0)), false,
		Color(1.0, 0.67, 0.29, ignition * 0.93))


## 在 [param point] 处画鼻尖第一次接触的亮点；[param age] 为爆炸后的战斗秒。
static func draw_contact(canvas: CanvasItem, point: Vector2, age: float) -> void:
	var flare: float = 1.0 - smoothstep(0.012, 0.155, age) # 爆破主火尚未扩展时先看见接触点。
	var half := Vector2(23.0, 12.0) * (0.76 + age * 4.8) # 局部白热，不遮蔽邻路。
	canvas.draw_texture_rect(GLOW, Rect2(point - half, half * 2.0), false, Color(1.0, 0.66, 0.24, flare))
	canvas.draw_circle(point, 3.7 + age * 9.0, Color(1.0, 0.96, 0.75, flare), true, -1.0, true)


## 给 [param rectangles] 中实际扫到的格子画短促火边。[param age] 按波峰先后分开冷却。
static func draw_impact_tiles(canvas: CanvasItem, rectangles: Array[Rect2], age: float) -> void:
	for index: int in rectangles.size(): # 顺序为命中格及弹道前方实际存在的格子。
		var local_age: float = age - float(index) * 0.038 # 火线推进时逐格展开。
		var alpha: float = smoothstep(0.0, 0.035, local_age) * (1.0 - smoothstep(0.12, 0.48, local_age))
		if alpha <= 0.0:
			continue
		var tile: Rect2 = rectangles[index].grow(-3.5) # 只描种植面内缘，空洞保持通透。
		canvas.draw_rect(tile, Color(1.0, 0.34, 0.055, alpha * 0.105))
		var corner: Vector2 = tile.size * 0.20 # 四角短边不挡植株轮廓。
		for offset: Vector2 in [Vector2.ZERO, Vector2(tile.size.x, 0.0), Vector2(0.0, tile.size.y), tile.size]:
			var at: Vector2 = tile.position + offset # 0 端向内为正，另一端向内为负。
			var x: float = corner.x if is_zero_approx(offset.x) else -corner.x # 水平线长度。
			var y: float = corner.y if is_zero_approx(offset.y) else -corner.y # 垂直线长度。
			var path := PackedVector2Array([at + Vector2(x, 0.0), at, at + Vector2(0.0, y)])
			canvas.draw_polyline(path, Color(0.34, 0.09, 0.035, 0.66 * alpha), 4.3, true)
			canvas.draw_polyline(path, Color(1.0, 0.76, 0.32, 0.92 * alpha), 2.0, true)
