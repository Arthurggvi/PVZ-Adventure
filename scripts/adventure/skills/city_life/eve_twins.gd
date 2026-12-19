## 交警的双子星。两盏巡逻灯沿原版双星弧线落地，四颗冰徽依照真实分裂终点和代伤者修正飞行。
extends RefCounted

## 提取既有弧线函数，沿用双星接触前的偏移和分裂惯性。
const Path := preload("res://scripts/adventure/skills/eve_meteor_debug_visual.gd")
## 指挥灯与冰星画材。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 光带和接触短闪。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 在 [param c] 上按 [param clock] 绘制 [param shots]，子星接触时点由 [param split_time] 指定。
static func draw(c: Node2D, shots: Array, clock: float, split_time: float) -> void:
	for shot: Variant in shots: # 被动仅提交本次已经发射的流星。
		if clock < shot.launch:
			continue
		if not shot.done:
			var u: float = (clock - shot.launch) / (shot.impact - shot.launch) # 与原版共用起落时间。
			_beacons(c, shot.origin, shot.aim, u)
		elif not shot.impact_cells.is_empty():
			var age: float = clock - shot.impact # 分裂从真正命中起算。
			if age < split_time + 0.24:
				_split(c, shot, age, split_time)

## [param c] 的红蓝灯从 [param origin] 飞往 [param target]，按 [param u] 保持成对的切向间距。
static func _beacons(c: Node2D, origin: Vector2, target: Vector2, u: float) -> void:
	var a := smoothstep(0.0, 0.14, u) # 入场亮度。
	for side: int in [-1, 1]: # 两颗星共用一条轴线。
		var path := PackedVector2Array() # 保留最近一段弧线。
		var tone := Patrol.RED if side == 1 else Patrol.BLUE # 远端红蓝分色，命中时合为星徽。
		for i: int in 8: # 取原版动作的历史位置。
			var t := lerpf(maxf(0, u - 0.28), u, i / 7.0) # 短尾采样点。
			var point := Path._fall_path(origin, target, t) # 星对中心。
			var axis := Path._fall_path(origin, target, t - 0.01).direction_to(point) # 飞行切向。
			path.append(point + Path._twin_offset(axis) * side)
		var tip := path[-1] # 当前灯心。
		Fx.ribbon(c, path, 28, Color(tone, 0), Color(tone, a))
		Fx.ribbon(c, path, 4, Color(tone, 0), Color(Patrol.SNOW, a))
		Fx.glow(c, tip, Vector2.ONE * 91, Color(tone, a * 0.97))
		Fx.stamp(c, Patrol.SHEET, 4, tip, 47, side * 3.4 * u, Color(Color.WHITE, a))
		Fx.glint(c, tip, 14, Color(tone, a), u * 2.2)

## [param c] 根据 [param shot] 的真实回执修正末段。飞行 [param age] 秒，在 [param contact] 秒仅对落到承伤者的子星闪光。
static func _split(c: Node2D, shot: Variant, age: float, contact: float) -> void:
	var center: Vector2 = shot.landing # 已完成的主落点。
	var approach := Path._fall_path(shot.origin, center, 0.975).direction_to(center) # 最后的冲入方向。
	var phase := clampf((age - 0.017) / maxf(0.01, contact - 0.017), 0, 1) # 对齐双星原始分离时刻。
	var flare := 1.0 - smoothstep(0.03, 0.19, age) # 主灯爆光，仅出现一次。
	Fx.glint(c, center, 41 * flare, Color(Patrol.AMBER, flare), -0.19)
	for i: int in shot.split_ends.size(): # 可空射的分裂方向。
		var point: Vector2 = shot.split_ends[i] # 末端跟随前一帧目标。
		var real: Vector2 = shot.split_recipients.get(i, point) # 实际接伤者仍按原技能回执取。
		var from := center - approach * 17.0 + Path._twin_offset(approach) * (1.0 if i % 2 == 0 else -1.0) # 从两盏灯的位置分别散开。
		var tone := Patrol.RED if i % 2 == 0 else Patrol.BLUE # 同一侧继承主灯色。
		var a := smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(contact, contact + 0.12, age)) # 错开接触脉冲。
		if shot.split_ids[i] == 0:
			a *= 1.0 - smoothstep(0.76, 0.98, phase)
		if a > 0.005:
			var path := PackedVector2Array() # 当前子星沿弧线的拖尾。
			for j: int in 7: # 只用原轨迹，代伤修正也在原函数里处理。
				var t := lerpf(maxf(0, phase - 0.72), phase, j / 6.0) # 末段由真实目标轻微修正。
				path.append(Path._split_path(from, point, i, t, real - point))
			Fx.ribbon(c, path, 18, Color(tone, 0), Color(tone, a))
			Fx.stamp(c, Patrol.SHEET, 4, path[-1], 35, phase * 2.10, Color(Color.WHITE, a))
		if shot.split_recipients.has(i):
			var hit := 1.0 - smoothstep(0.04, 0.23, age - contact) # 对应敌人有实际损血。
			Fx.glint(c, real, 23 * hit, Color(Patrol.SNOW, hit), 0.29)
