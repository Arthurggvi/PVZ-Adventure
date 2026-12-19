## 进阶状态的教学图形。仅在本地舞台 draw 回调内使用，不创建真实攻击。
extends RefCounted

## 电链各目标脚点与舞台的原生样本位置共享，避免画出无目标电弧。
static func shock_feet(left: float, index: int) -> Vector2:
	var offsets: Array[Vector2] = [Vector2(112, 205), Vector2(167, 153), Vector2(122, 104)]
	return Vector2(left, 0) + offsets[index]

## [param canvas] 当前覆盖层；[param frame] 是纯教学快照。
static func draw(canvas: Node2D, frame: Dictionary, chest: Vector2, feet: Vector2, left: float) -> void:
	var special: String = str(frame["special"])
	var age: float = float(frame["aux"])
	match special:
		"shock":
			var hops: int = mini(3, ceili(age)) if float(frame["hit"]) > 0.0 and age > 0.0 else 0
			var hits: int = int(frame.get("shock_hits", 0))
			for index: int in range(3):
				var foot: Vector2 = shock_feet(left, index)
				var received: int = maxi(0, hits - 1) + (1 if age > float(index) and hits > 0 else 0)
				canvas.draw_rect(Rect2(foot + Vector2(-18, 2), Vector2(36, 4)), Color("132923"))
				canvas.draw_rect(Rect2(foot + Vector2(-18, 2), Vector2(36 * clampf(1.0 - received * 0.1, 0.0, 1.0), 4)), Color("8cc66c"))
			var origin: Vector2 = chest
			for index: int in hops:
				var destination: Vector2 = shock_feet(left, index) + Vector2(0, -15)
				_bolt(canvas, origin, destination)
				origin = destination
		"thunder":
			if float(frame["hit"]) > 0.0:
				_bolt(canvas, Vector2(chest.x + 9, 53), chest)
		"wound":
			for index: int in 5:
				var start: Vector2 = chest + Vector2(-16 + (index % 3) * 15, -17 + (floori(index / 3.0)) * 21)
				canvas.draw_line(start, start + Vector2(8, -12), Color("e3c28d"), 2.5)
		"cactus_flood":
			if age >= 0.0 and age < 1.2:
				for index: int in 12:
					var direction: Vector2 = Vector2.RIGHT.rotated(index * TAU / 12.0)
					var tip: Vector2 = chest + direction * minf(56.0, 12.0 + age * 47.0)
					canvas.draw_line(tip - direction * 12.0, tip, Color(0.72, 0.92, 0.38, 1.0 - age / 1.2), 3.0)
		"starfruit_refraction":
			if age >= 0.0 and age < 1.5:
				for index: int in range(10):
					var direction: Vector2 = Vector2.RIGHT.rotated(index * TAU / 10.0 + 0.22)
					var center: Vector2 = chest + direction * minf(63.0, 10.0 + age * 46.0)
					_star(canvas, center, 6.0, Color(1.0, 0.83, 0.34, 1.0 - age / 1.5))
		"damage_reflection":
			var target: Vector2 = Vector2(left + 149.0, feet.y - 43.0)
			canvas.draw_rect(Rect2(target + Vector2(-22, -39), Vector2(44, 5)), Color("132923"))
			canvas.draw_rect(Rect2(target + Vector2(-22, -39), Vector2(44 * clampf(age / 1000.0, 0.0, 1.0), 5)), Color("8cc66c"))
			if int(frame.get("reflected", 0)) > 0 and float(frame["hit"]) > 0.0:
				var origin: Vector2 = chest + Vector2(12, 10)
				var direction: Vector2 = (target - origin).normalized()
				canvas.draw_line(origin, target, Color("ecb969"), 3.0)
				canvas.draw_line(target, target - direction.rotated(0.55) * 10.0, Color("ecb969"), 3.0)
				canvas.draw_line(target, target - direction.rotated(-0.55) * 10.0, Color("ecb969"), 3.0)
		"time_contract":
			for index: int in range(3):
				var rect := Rect2(left + 20.0 + 53.0 * index, 100, 43, 60)
				var available: bool = float(frame["counter"]) > 0.0 and index >= int(age)
				canvas.draw_rect(rect, Color("446d6a") if available else Color("2d373b"))
				canvas.draw_rect(rect, Color("dfc58b") if available else Color("788184"), false, 2.0)
				if not available and index < int(age):
					canvas.draw_line(rect.position + Vector2(6, 6), rect.end - Vector2(6, 6), Color("c68a7e"), 2.0)
		"floor":
			var y: float = 245.0
			var x: float = left + 9.0 + 168.0 * clampf(age / 1000.0, 0.0, 1.0)
			canvas.draw_line(Vector2(x, y - 4.0), Vector2(x, y + 10.0), Color("f3d779"), 2.0)
		"card_clock":
			var rect := Rect2(feet + Vector2(-34, -104), Vector2(68, 86))
			canvas.draw_rect(rect, Color("223937"))
			canvas.draw_rect(rect, Color("b3d8cc"), false, 2.0)
			var fill: float = clampf(float(frame["counter"]), 0.0, 1.0)
			canvas.draw_rect(Rect2(rect.position + Vector2(5, 5 + 76 * (1.0 - fill)), Vector2(58, 76 * fill)), Color("78bba7"))

## 固定段数的折线，仅表示跳跃方向；实战表现仍完全由原电弧节点负责。
static func _bolt(canvas: Node2D, start: Vector2, finish: Vector2) -> void:
	var normal: Vector2 = (finish - start).normalized().orthogonal()
	var points := PackedVector2Array([start])
	for index: int in range(1, 5):
		points.append(start.lerp(finish, index / 5.0) + normal * (5.0 if index % 2 else -5.0))
	points.append(finish)
	canvas.draw_polyline(points, Color(0.3, 0.7, 1.0, 0.6), 5.0, true)
	canvas.draw_polyline(points, Color("d5faff"), 1.8, true)


## 教学星弹轮廓：真实来源的十向轨迹，不涉及碰撞。
static func _star(canvas: Node2D, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index: int in range(10):
		var r: float = radius if index % 2 == 0 else radius * 0.43
		points.append(center + Vector2.UP.rotated(index * TAU / 10.0) * r)
	canvas.draw_colored_polygon(points, color)
