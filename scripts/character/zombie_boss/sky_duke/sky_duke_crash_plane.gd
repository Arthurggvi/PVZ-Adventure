## 单架号令俯冲机的轨迹、落点标记和真实原画渲染。
extends RefCounted

## 近景机队已经复用的原战斗机帧、旋翼和局部锚点。
const Art := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_flyby_plane.gd")
## 加速出现在末段。到达落点时沿同一速度继续下坠。
const CURVE_ACCEL: float = 0.38
## 机尾烟迹与喷口的共用画笔。
const Smoke := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_dive_smoke.gd")

## 澄清本次真正触地或穿过去的固定世界落点。
var point: Vector2
## 本架仍在排队、接近或落向视野外时为真。
var active: bool = true
## 首次经过固定落点时标记。继续下坠不会再次申请命中。
var reached: bool = false
## 越过落点瞬间的世界速度，用于空坠延伸和原生击毁效果。
var arrival_velocity: Vector2
## 本架入场至落点的战斗秒数。
var _duration: float
## 自号令触发起到本架入场的战斗秒数。
var _delay: float
## 当帧相对入场的战斗秒。负值时只允许画早期预警。
var _elapsed: float = -INF
## 曲线起点在画幅顶部以外。
var _start: Vector2
## 初期水平移出高空编队的控制点。
var _turn: Vector2
## 最后的压低机头控制点。
var _approach: Vector2
## 接近棋盘时机体的原画缩放倍率。
var _size: float
## 原旋翼的独立旋转初相。
var _rotor_phase: float
## 临终雨幕用远冷近亮区分深度，普通俯冲沿用原画颜色。
var _tint := Color.WHITE
## 烟的透视密度，远机烟更薄，免得多条航迹遮住甲板。
var _smoke_strength := 0.92
## 当前屏幕计算共用的机体世界姿态。
var _pose := Transform2D.IDENTITY
## 只有整架接近画幅之后才提交机身和尾迹。
var _in_view: bool = false
## 停止排烟的相对战斗秒。触地和飞出画面都能留下已经排出的烟。
var _wake_stop := INF
var _wake_history := Smoke.History.new()


## [param target] 是此架的世界落点，[param view_top] 是画幅顶部世界 Y。
## [param board_width] 用于水平拉开起点，[param order] 让各架错峰，[param random] 固定该次样式。
## [param finale_arrival] 非负时按死亡编队的触地节拍倒推起飞时间。
func configure(target: Vector2, view_top: float, board_width: float, order: int, random: RandomNumberGenerator,
		finale_arrival: float = -1.0) -> void:
	point = target
	if finale_arrival >= 0.0:
		_configure_rain(view_top, board_width, finale_arrival, random)
	else:
		_duration = random.randf_range(0.76, 0.93)
		_delay = 0.24 + order * 0.128 + random.randf_range(-0.018, 0.018)
		_size = random.randf_range(0.37, 0.47)
		_rotor_phase = random.randf_range(0.0, TAU)
		var width: float = board_width * random.randf_range(0.20, 0.30) # 常规行动从右侧斜切向棋盘。
		var height: float = minf(view_top - 78.0, point.y - random.randf_range(535.0, 655.0)) # 在实际画幅外起步。
		_start = Vector2(point.x + width, height)
		_turn = _start + Vector2(-width * random.randf_range(0.51, 0.73), random.randf_range(86.0, 148.0))
		_approach = point + Vector2(random.randf_range(51.0, 91.0), -random.randf_range(169.0, 238.0))
	arrival_velocity = 3.0 * (1.0 + CURVE_ACCEL) / _duration * (point - _approach)


## 为临终雨幕布置一架近垂直、略吃横风的战机。[param view_top] 和 [param board_width] 使用世界像素。
## [param contact_at] 固定触地秒数，[param random] 随机化远近、角度和入场速度。
func _configure_rain(view_top: float, board_width: float, contact_at: float, random: RandomNumberGenerator) -> void:
	var proximity: float = random.randf() # 近机更大、更快，远机留在空中更久。
	_duration = minf(contact_at - 0.045, lerpf(1.53, 0.80, proximity) + random.randf_range(-0.14, 0.15))
	_delay = contact_at - _duration
	_size = lerpf(0.29, 0.53, proximity)
	_rotor_phase = random.randf_range(0.0, TAU)
	_tint = Color(0.76, 0.80, 0.87).lerp(Color.WHITE, proximity)
	_smoke_strength = lerpf(0.51, 0.83, proximity)
	var drift: float = board_width * clampf(random.randfn(0.028, 0.105), -0.22, 0.23) # 主要向下，横风可向两侧。
	var bend: float = board_width * random.randf_range(-0.027, 0.027) # 同一倾向仍有轻微弯折。
	var height: float = minf(view_top - random.randf_range(38.0, 120.0), point.y - 305.0) # 保证从顶边外进入。
	var drop: float = point.y - height # 两个控制点分在降段，中途保持下降。
	_start = Vector2(point.x + drift, height)
	_turn = _start + Vector2(-0.34 * drift + bend, 0.19 * drop)
	_approach = point + Vector2(0.17 * drift - 0.48 * bend, -0.54 * drop)


## 采样 [param seconds] 及当前 [param view]、[param to_view]，首次抵达落点时返回 true。
## 未触地的飞机继续在原切线上飞出画幅，之后才释放槽位。
func advance(seconds: float, view: Rect2, to_view: Transform2D) -> bool:
	_elapsed = seconds - _delay
	if _elapsed < 0.0:
		return false
	_pose = _pose_at(_elapsed)
	_in_view = view.grow(112.0).has_point(to_view * _pose.origin)
	if _elapsed >= _duration and not reached:
		reached = true
		return true
	if reached:
		var excess: float = _elapsed - _duration # 给持续下坠的轮廓留出完整离开边缘的空间。
		if excess > 0.08 and (not _in_view or excess >= 2.8):
			active = false
			_wake_stop = _elapsed
	return false


## 真实命中后停止喷口和机体，已经在空中的烟交给原航迹自然散开。
func stop_at_impact() -> void:
	active = false
	_wake_stop = _duration


## 返回 [param seconds] 对应时刻，此架是否仍有可扩散的尾烟。
func has_wake(seconds: float) -> bool:
	return seconds < _delay + _wake_stop + Smoke.LIFE


## 用 [param seconds] 推进烟雾。船体风速为 [param wind]，[param reduced] 是兼容画质。
## [param item] 的 [param from_world] 将机后留在世界中的烟映射到战场。
func draw_smoke(item: CanvasItem, from_world: Transform2D, seconds: float, wind: Vector2, reduced: bool) -> void:
	Smoke.draw_wake(item, from_world, _wake_history, _pose_at, seconds - _delay, _wake_stop, Art.EXHAUST, wind, _smoke_strength, reduced)


## 在 [param item] 绘制逐步收束的落点预警。[param from_world] 将固定点转入当前画布。
func draw_warning(item: CanvasItem, from_world: Transform2D) -> void:
	if reached or _elapsed < -0.21:
		return
	var approach: float = clampf((_elapsed + 0.21) / (_duration + 0.21), 0.0, 1.0) # 由排队到触地渐近。
	var fade: float = smoothstep(0.0, 0.24, approach) # 预警亮度连续进入。
	var radius: float = lerpf(33.0, 17.0, approach) # 留出对格位和棋盘植株的视线。
	var turn: float = 0.22 + 0.45 * approach # 开口斜向，中心不画实色大圆。
	item.draw_set_transform_matrix(from_world * Transform2D(turn, point))
	for side: int in 2: # 两道相对的弧在晴天和暗色甲板上都可见。
		var start: float = float(side) * PI + 0.16 # 前后弧之间留空。
		var finish: float = start + 2.30 # 轻量预警不会变成满格遮罩。
		item.draw_arc(Vector2.ZERO, radius, start, finish, 12, Color(0.22, 0.07, 0.07, 0.86 * fade), 4.8, true)
		item.draw_arc(Vector2.ZERO, radius, start, finish, 12, Color(1.0, 0.70, 0.29, 0.88 * fade), 2.2, true)
	item.draw_line(Vector2(-4.0, 0.0), Vector2(4.0, 0.0), Color(1.0, 0.84, 0.55, fade), 2.0, true)
	item.draw_line(Vector2(0.0, -4.0), Vector2(0.0, 4.0), Color(1.0, 0.84, 0.55, fade), 2.0, true)


## 在 [param item] 内按 [param from_world] 提交原 [param body]、[param rotor] 和机尾火光。
func draw_fighter(item: CanvasItem, from_world: Transform2D, body: Texture2D, rotor: Texture2D) -> void:
	if _elapsed < 0.0 or not _in_view or body == null:
		return
	Smoke.draw_heat(item, from_world * _pose, Art.EXHAUST, _elapsed)
	item.draw_set_transform_matrix(from_world * _pose)
	item.draw_texture_rect_region(body, Art.BODY_RECT, Art.BODY_UV, _tint)
	if rotor != null:
		var spin: float = _rotor_phase + _elapsed * 53.0 # 与原机同一轴心，俯冲时旋转更急。
		var blade := Transform2D(spin, Vector2(1.65, 1.75), 0.0, Art.ROTOR_CENTER) # 保留战斗机原始旋翼尺寸。
		item.draw_set_transform_matrix(from_world * _pose * blade)
		item.draw_texture_rect(rotor, Art.ROTOR_RECT, false, Color(_tint, 0.86))


## 返回经过 [param seconds] 后机体的世界姿态。机头随着真实切线接触预定点。
func _pose_at(seconds: float) -> Transform2D:
	var progress: float = clampf(seconds / _duration, 0.0, 1.0) # 有界主曲线，空坠由末速延续。
	var t: float = lerpf(progress, progress * progress, CURVE_ACCEL) # 渐加速切入，段尾没有减速。
	var left: float = 1.0 - t # 三次曲线切线的剩余系数。
	var tangent: Vector2 = (_turn - _start) * left * left + 2.0 * left * t * (_approach - _turn) + (point - _approach) * t * t # 精灵机鼻始终朝运动方向。
	var nose: Vector2 = _start.bezier_interpolate(_turn, _approach, point, t) + arrival_velocity * maxf(0.0, seconds - _duration) # 以旋翼轴作为触地锚点。
	var size: float = _size * lerpf(0.78, 1.0, smoothstep(0.06, 0.80, progress)) # 只缩放原画，不影响落点。
	var pose := Transform2D(tangent.angle() - PI, Vector2.ONE * size, 0.0, nose) # 原机头向左，转到当前俯冲角。
	pose.origin -= pose.basis_xform(Art.ROTOR_CENTER)
	return pose
