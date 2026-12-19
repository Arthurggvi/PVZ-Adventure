## TMC-112 的关卡运行标记。显示器和敌方暂停台读取同一行动倍率，不扫描第二份敌人列表。
extends "res://scripts/adventure/skills/midnight_clockmaker_dials.gd"

## 当前小游戏的像素语汇。
const Game := preload("res://scripts/adventure/skills/city_life/arcade.gd")
## 柔光和专属短音。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 像素猫跨越的实际战场投影。
var _field: Rect2
## 只在第一次起跳发声，暂停不重新开始。
var _jumped := false

## 在 [param clock] 的世界层上投影 [param field]，尺寸跟随战场。
func _init(clock: Slowdown, field: Rect2) -> void:
	super(clock)
	_field = field

## [param delta] 交还表盘的原生刷新。不在画图回调中创建音频节点。
func _process(delta: float) -> void:
	super(delta)
	if not _jumped and _clock.elapsed >= 0.81:
		_jumped = true
		Fx.sound(self, "pause")

## 以原生时间进度收回每个停顿台。受控首领使用自己的脚点。
func _draw() -> void:
	var elapsed := _clock.elapsed # 真实行动秒。
	var left := _clock.remaining_fraction() # 剩余时长占比。
	var fade := pow(_clock.slowdown_strength(), 0.43) * smoothstep(0.08, 0.60, elapsed) # 末段逐渐恢复。
	for target: Character000Base in _clock.targets_for_visual(): # 与本次效果共用实际名单。
		if not is_instance_valid(target) or target.is_death or target.is_hypno or not target.is_visible_in_tree() or target.is_queued_for_deletion():
			continue
		var boss := target is ZB000Base # 大体型使用首领锚点。
		var foot := target.to_global(Vector2(0, target.get_boss_feet_offset_y())) if target is ZB000Base else target.global_position # 脚底世界位置。
		var point := to_local(foot) - Vector2(0, 6) # 贴近鞋底而不盖住血量。
		var unit := 1.58 if boss else 1.0 # 普通停顿台接近原表盘的宽度。
		Fx.glow(self, point, Vector2(68, 28) * unit, Color(Game.MINT, fade * 0.49))
		draw_set_transform(point.round(), 0, Vector2.ONE * unit)
		draw_rect(Rect2(-15, -3, 30, 10), Color(Game.DARK, 0.86 * fade))
		draw_rect(Rect2(-13, -5, 26, 14), Color(Game.DARK, 0.86 * fade))
		draw_rect(Rect2(-13, 5, 26 * left, 2), Color(Game.MINT, fade))
		for j: int in 2: # 暂停符号在后方没有暗影时也可读。
			draw_rect(Rect2(-5 + j * 7, -5, 3, 8), Color(Game.MOON, fade))
		draw_set_transform(Vector2.ZERO)
	if elapsed >= 0.63 and elapsed < 2.52:
		_platforms(elapsed)

## 读取 [param t] 秒的两段跳。落脚时在砖面留下逆行星屑，天边的月亮在最后亮成暂停键。
func _platforms(t: float) -> void:
	var origin := to_local(_field.position + _field.size * Vector2(0.04, 0.76)) # 三座跳台随地图宽高调整。
	var span := _field.size * Vector2(0.90, -0.47) # 朝刷怪侧落下。
	var fit := clampf(minf(_field.size.x / 700.0, _field.size.y / 440.0), 0.58, 1.24) # 保持小地图空隙。
	var travel := clampf((t - 0.80) / 1.29, 0.0, 1.0) # 以两个不同高度的落脚点分割。
	var alpha := Fx.gate(t, 0.63, 0.90, 2.10, 2.51) # 短演出结束后退回足下提示。
	for i: int in 3: # 每次落脚时，跳台短促弹起。
		var step := i * 0.5 # 平台在路径上的位置。
		var glow := 1.0 - smoothstep(0.0, 0.18, absf(travel - step)) # 只有当前落脚点提亮。
		var at := origin + step * span + Vector2(0, 5 * glow * fit) # 实际投影位置。
		var a := alpha * (0.44 + 0.56 * glow) # 离开的平台保持暗色底。
		Fx.glow(self, at, Vector2(168, 55) * fit, Color(Game.SKY, a * 0.64))
		draw_set_transform(at, 0, Vector2.ONE * fit)
		draw_rect(Rect2(-51, -3, 102, 16), Color(Game.DARK, a))
		for n: int in 6: # 每块砖的高光单独留缝。
			draw_rect(Rect2(-48 + n * 16, 0, 14, 9), Color(Game.COIN, a))
			draw_rect(Rect2(-48 + n * 16, 0, 14, 3), Color(Game.MOON, a))
		draw_set_transform(Vector2.ZERO)
	var end := origin + span - Vector2(0, 68 * fit) # 终点月亮背后由冷蓝过渡到金色。
	var lock := smoothstep(1.84, 2.08, t) # 收起猫时在月面压出暂停键。
	_moon(end, fit, t, alpha)
	for i: int in 2: # 最后一跳落地后反白。
		draw_rect(Rect2(end + Vector2(-19 + 25 * i, -22) * fit, Vector2(13, 44) * fit), Color(Game.DARK, alpha * lock))
	for i: int in 13: # 追踪跳跃经过的点，短尾限定在六分之一个屏幕内。
		var u := travel - i * 0.015 # 依次回溯。
		if u < 0.0:
			break
		var p := origin + span * u - Vector2(0, fit * (35 + 85 * absf(sin(u * TAU)))) # 重心与落脚点共用弧线。
		if i == 0:
			Game.cat(self, p, fit * 4.5, t, alpha * (1.0 - lock))
		else:
			var power := alpha * (1.0 - lock) * (1.0 - i / 13.0) # 后方逐次熄灭。
			Game.star(self, p + Vector2(-49, 12 * sin(i * 1.3)) * fit, (4 + (i % 3) * 2) * fit, Color(Game.MINT if i % 2 else Game.MOON, power))

## [param center] 处的终点月亮。以 [param fit] 等比绘制阶梯弦、月坑和云纹，[param time] 驱动云的平移，[param alpha] 控制退场。
func _moon(center: Vector2, fit: float, time: float, alpha: float) -> void:
	Fx.glow(self, center, Vector2.ONE * 256 * fit, Color(Game.COIN, alpha * 0.83))
	draw_set_transform(center.round(), 0, Vector2.ONE * fit * 4.0)
	for i: int in range(-13, 14): # 按像素行画外轮廓和金色月缘。
		var span := floorf(sqrt(185.0 - i * i)) # 用较大像素构成弧形。
		draw_rect(Rect2(-span, i, 2 * span + 1, 1.04), Color(Game.DARK, alpha))
		if absi(i) < 13:
			draw_rect(Rect2(-span + 1, i, 2 * span - 1, 1.04), Color(Game.COIN, alpha))
	for i: int in range(-11, 12): # 高光弧比阴影向左上方移一格。
		var span := floorf(sqrt(139.0 - i * i)) # 可见月面的半宽。
		var glow := 0.8 * smoothstep(-8.0, 13.0, float(i)) # 亮橘月影。
		draw_rect(Rect2(-span - 1, i - 1, 2 * span + 1, 1.04), Color(Game.MOON.lerp(Game.COIN, glow), alpha))
	for crater: Vector3 in [Vector3(-8,-4,3), Vector3(-6,-7,2), Vector3(6,4,2), Vector3(-4,7,2), Vector3(4,-7,3)]: # 小片陨坑。
		draw_rect(Rect2(crater.x, crater.y, crater.z, crater.z), Color("de823b", 0.35 * alpha))
	for j: int in 2: # 两段错向穿过月面的夜云。
		var drift := roundf(6.0 * sin(time * 2.0 + j * 1.5)) # 保持像素整数位移。
		var p := Vector2((-21 if j == 0 else 10) + drift, 7 - 16 * j) # 不压住暂停键。
		draw_rect(Rect2(p, Vector2(14, 1)), Color(Game.SKY, alpha))
		draw_rect(Rect2(p + Vector2(3,-1), Vector2(9,1)), Color(Game.MINT, alpha))
		draw_rect(Rect2(p + Vector2(5,-2), Vector2(4,1)), Color(Game.MOON, alpha))
	draw_set_transform(Vector2.ZERO)
	for i: int in 9: # 伴随最后一步飞起的亮星。
		var ray := Vector2.from_angle(i * 2.399 + time * 0.1) # 黄金角分散。
		var pulse := pow(0.5 + sin(time * 6 + i * 1.7) * 0.5, 2.0) # 错开明灭。
		Game.star(self, center + ray * (67.0 + (i % 4) * 10.0) * fit, (3.0 + 6.0 * pulse) * fit, Color(Game.MOON, alpha * pulse))
