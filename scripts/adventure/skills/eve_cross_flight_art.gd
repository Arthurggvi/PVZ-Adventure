## 南十字星的飞行曲线和弥散彗尾。只消费落格坐标和技能照常推进的归一化时间。
extends RefCounted

## 复用伊芙现有透明星芒批次，不额外建立渲染层或计时器。
const Ink = preload("res://scripts/adventure/skills/eve_starlight_draw.gd")
## 常数宽度的曲线细分，七发齐射时仍限制顶点数。
const TRAIL_STEPS: int = 25
## 尾迹覆盖单发飞行的约半程，之后同一条弧线只短暂残留。
const TRAIL_SPAN: float = 0.53
const AFTERLIGHT: float = 0.25
## 取点历史只需覆盖尚可见的尾迹；移动平台最坏也有固定上限。
const MAX_LEGS: int = 18
## 小于此距离的落点抖动延至实际接触帧统一修正，单位为世界像素。
const RETARGET_MARGIN: float = 2.5
## 光尾由蓝紫暗晕、深海蓝与近星体的青白构成。
const SHADOW := Color("282c72")
const ULTRAMARINE := Color("537fff")
const AURORA := Color("7ef4f2")
const PEARL := Color("fff4dc")
## 随飞行进度重放的微小星屑数量，独立于实际帧率。
const MOTE_COUNT: int = 13

## 一段三次贝塞尔。其起始位置、导数在重新瞄准时从上一段的同一时刻取得。
class Leg:
	## 这段接手的归一化飞行时刻。
	var begin: float
	## 起点、两枚切线控制点，以及同一个实际落格的终点。
	var entrance: Vector2
	var depart_handle: Vector2
	var approach_handle: Vector2
	var landing: Vector2

	## [param phase] 是整个飞行的归一化时刻。返回该时刻的世界位置。
	func position_at(phase: float) -> Vector2:
		var t: float = (phase - begin) / (1.0 - begin) # 本段占的是剩余时间，不改变原来的落地时刻。
		return entrance.bezier_interpolate(depart_handle, approach_handle, landing, t)

	## [param phase] 是整个飞行的归一化时刻，返回每单位完整飞行比例的速度向量。
	func velocity_at(phase: float) -> Vector2:
		var t: float = clampf((phase - begin) / (1.0 - begin), 0.0, 1.0) # 端点也可读到真实切线。
		return entrance.bezier_derivative(depart_handle, approach_handle, landing, t) / (1.0 - begin)

## 已经飞过的段和当前预定段。改锁时完整保留已飞部分。
var _legs: Array[Leg] = []
## 初始棋盘顶边，用于让靠近上沿的落点也有清楚可见的入射。
var _board_top: float
## 只决定侧入距离和星尘花纹的稳定种子，绝不代替伤害的随机选择。
var _seed: int

## [param target] 为首个实际落格中心，[param board_top] 为世界坐标中棋盘的上沿，[param seed_value] 只用于演出参数。
func _init(target: Vector2, board_top: float, seed_value: int) -> void:
	_board_top = board_top
	_seed = seed_value
	_legs.append(_entry(target))

## [param target] 的上方入场段展开成连续的侧切和下潜。首段从横向巡航平滑过渡到陡入。
func _entry(target: Vector2) -> Leg:
	var across: float = lerpf(245.0, 306.0, Ink.sample(17, _seed)) # 多颗星从不同距离汇入各自轨道。
	var altitude: float = clampf(target.y - _board_top + 45.0, 111.0, 304.0) # 上排仍可见充分的星尾。
	var leg := Leg.new() # 控制柄定义缓入与接触时连贯的速度。
	leg.begin = 0.0
	leg.entrance = target - Vector2(across, altitude)
	leg.depart_handle = leg.entrance + Vector2(across * 0.31, altitude * 0.025)
	leg.approach_handle = target - Vector2(across * 0.12, altitude * 0.57)
	leg.landing = target
	return leg

## [param target] 是新落格，[param phase] 是发生改锁的时刻。[param final_contact] 要求末端精确到真实碰撞位置。
func follow(target: Vector2, phase: float, final_contact: bool = false) -> void:
	var previous: Leg = _legs.back() # 已经约定的本发落点。
	var threshold: float = 0.001 if final_contact else RETARGET_MARGIN # 暖余光从实际接触点收束。
	if previous.landing.distance_squared_to(target) <= threshold * threshold:
		return
	if phase <= 0.0:
		_legs.assign([_entry(target)])
		return
	var join: float = clampf(phase, previous.begin, 0.999) # 仍留最后一段接到真实位置。
	var time_left: float = 1.0 - join # 没有因为改变方向而延后接触。
	var position: Vector2 = previous.position_at(join) # 这一拍不挪动可见彗星。
	var speed: Vector2 = previous.velocity_at(join) # 同一拍的切线和速度继续作用。
	var delta: Vector2 = target - position # 转向后一段自然收向新落格。
	var outgoing: Vector2 = delta.normalized().lerp(Vector2(0.17, 0.98), 0.34).normalized() # 尾部仍向下切入。
	var leg := Leg.new() # 改锁只影响当下之后，已经画出的轨道保留。
	leg.begin = join
	leg.entrance = position
	leg.depart_handle = position + speed * time_left / 3.0
	leg.approach_handle = target - outgoing * minf(delta.length() * 0.41, 271.0 * time_left)
	leg.landing = target
	_legs.append(leg)
	while _legs.size() > 1 and (_legs.size() > MAX_LEGS or _legs[1].begin < join - TRAIL_SPAN):
		_legs.pop_front()

## [param phase] 为完整飞行时刻。由最新一段反向查找，以保留过去实际走过的路径。
func _leg_at(phase: float) -> Leg:
	for index: int in range(_legs.size() - 1, 0, -1): # 常见静止落点只有一个段，循环不进入。
		if phase >= _legs[index].begin:
			return _legs[index]
	return _legs[0]

## [param phase] 为原时间轴。入场前的尾尖沿初始切线延伸到屏幕外。
func _point_at(phase: float) -> Vector2:
	var leg: Leg = _leg_at(phase) # 采到过去时，服从当时的落点。
	if phase < leg.begin:
		return leg.entrance + leg.velocity_at(leg.begin) * (phase - leg.begin)
	return leg.position_at(phase)

## [param phase] 为原时间轴，返回当地的单位切线，用于稳定地接合每个横截面。
func _direction_at(phase: float) -> Vector2:
	var velocity: Vector2 = _leg_at(phase).velocity_at(phase) # 用解析导数避免帧间方向抖动。
	return velocity.normalized() if velocity.length_squared() > 0.04 else Vector2.DOWN

## 在 [param art] 的同一批次中加入 [param phase] 对应的星身、弧形尾和离轨星屑。
func draw(art: Ink, phase: float) -> void:
	var rise: float = smoothstep(0.0, 0.106, phase) # 最初几帧逐步亮起，而非半空弹出。
	if rise < 0.012:
		return
	_trail(art, phase, rise)
	_motes(art, phase, rise)
	var center: Vector2 = _point_at(phase) # 星芯就沿真实轨迹走到接触点。
	var axis: Vector2 = _direction_at(phase) # 星锋和近旁折射自然跟随俯冲。
	var compression: float = smoothstep(0.78, 1.0, phase) # 临近格心时收拢星臂。
	var span: Vector2 = Vector2(39.0 + 4.0 * compression, 24.0 - 7.0 * compression) # 圆润亮晕托住细长尖芒。
	var tint: Color = ULTRAMARINE.lerp(AURORA, 0.69 + compression * 0.31) # 白芯之外保留冷暖折射。
	art.light(center - axis * 12.0, Vector2(73.0, 51.0), Color(SHADOW, rise * 0.66), axis.angle())
	art.light(center, Vector2(51.0, 35.0), Color(tint, rise * 0.82), axis.angle())
	_leading_arc(art, center, axis, rise * smoothstep(0.20, 0.62, phase))
	art.star(center, span, axis.rotated(-0.17), Color("b5eaff"), rise, 0.46, PEARL)
	art.light(center, Vector2(19.0, 12.0), Color(PEARL, rise * 0.86), axis.angle())

## [param center] 前方的窄辉弧随 [param axis] 俯冲；[param strength] 只在加速段升高。
func _leading_arc(art: Ink, center: Vector2, axis: Vector2, strength: float) -> void:
	if strength < 0.012:
		return
	var normal: Vector2 = axis.orthogonal() # 用同一组局部轴避免侧切转直时闪动。
	var previous: Vector2 = center + axis * 20.0 - normal * 31.0 # “肩部”与星芯之间留出透明空间。
	for index: int in range(1, 13): # 法向上下两侧都汇向同一个亮尖。
		var t: float = float(index) / 12.0 # 从星体一侧滑向另一侧。
		var bow: float = sin(t * PI) # 弧心向前弯，边缘向尾部垂落。
		var at: Vector2 = center + axis * (20.0 + bow * 24.0) + normal * lerpf(-31.0, 31.0, t) # 极薄的前沿折射。
		var fade: float = bow * strength # 两端消失，保留干净的星体剪影。
		art.stroke(previous, at, 13.0, 13.0, Color(ULTRAMARINE, fade * 0.33), Color(AURORA, fade * 0.39))
		art.stroke(previous, at, 2.4, 2.4, Color(AURORA, fade * 0.69), Color(PEARL, fade * 0.76))
		previous = at

## 落点亮起的同时 [param art] 保留旧尾迹。[param age] 是实际接触后的战斗秒，[param flight_duration] 用于延续星屑的同一时间轴。
func afterglow(art: Ink, age: float, flight_duration: float) -> void:
	if age < 0.0 or age >= AFTERLIGHT:
		return
	var fade: float = 1.0 - smoothstep(0.0, AFTERLIGHT, age) # 终点不产生另一发，只让原轨迹退入接触光。
	_trail(art, 1.0, fade)
	_motes(art, 1.0 + age / flight_duration, fade) # 独立的星屑仍按其原速度散开。

## 将 [param a]、[param b] 的横截面拼成透明连续光带。
## [param normal_a]、[param normal_b] 是各自单位法线，[param width_a]、[param width_b] 是半宽，[param near]、[param far] 为两端亮度。
static func _span(art: Ink, a: Vector2, b: Vector2, normal_a: Vector2, normal_b: Vector2,
		width_a: float, width_b: float, near: Color, far: Color) -> void:
	if a.distance_squared_to(b) < 0.025 or maxf(near.a, far.a) < 0.012:
		return
	var left: Vector2 = normal_a * width_a # 两个相邻段共用同一份法线和宽度。
	var right: Vector2 = normal_b * width_b # 窄处仍有平滑透明余量。
	var empty_a := Color(near, 0.0) # 不沿每段铺不透明色片。
	var empty_b := Color(far, 0.0) # 外层可与下一道渐变叠加。
	art.triangle(a, a + left, b + right, near, empty_a, empty_b)
	art.triangle(a, b + right, b, near, empty_b, far)
	art.triangle(a, b, b - right, near, far, empty_b)
	art.triangle(a, b - right, a - left, near, empty_b, empty_a)

## [param phase] 所在的轨道始终用同一批次描画；[param fade] 把老尾与现场爆点平滑衔接。
func _trail(art: Ink, phase: float, fade: float) -> void:
	var start: float = phase - TRAIL_SPAN # 以战斗时钟控制可见轨迹长度。
	var previous: Vector2 = _point_at(start) # 第一截面与下一截面紧密相接。
	var previous_normal: Vector2 = _direction_at(start).orthogonal() # 前端单独计算法线以避免折角。
	for index: int in range(1, TRAIL_STEPS + 1): # 所有横截面来自同一条曲线。
		var u: float = float(index) / float(TRAIL_STEPS) # 从纤细尾尖到发光星芯。
		var before: float = float(index - 1) / float(TRAIL_STEPS) # 上一截面的色相与截面宽度。
		var now: float = lerpf(start, phase, u) # 该截面的原始出生时间。
		var point: Vector2 = _point_at(now) # 改锁后仍能顺着原来真实走过的位置取样。
		var normal: Vector2 = _direction_at(now).orthogonal() # 此截面相邻的两片分享这一法线。
		var head_energy: float = fade * pow(u, 1.34) # 尾部不是整段同色的实线。
		var tail_energy: float = fade * pow(before, 1.34) # 与前一段渐变接合。
		var flare: float = sin(u * PI) # 体积在中后段展开，再向星芯收拢。
		var prior_flare: float = sin(before * PI) # 与上一截面连续。
		_span(art, previous, point, previous_normal, normal, 2.2 + prior_flare * 33.0 + before * 25.0,
			2.2 + flare * 33.0 + u * 25.0, Color(SHADOW, tail_energy * 0.81), Color(SHADOW, head_energy * 0.81))
		_span(art, previous, point, previous_normal, normal, 1.2 + prior_flare * 14.0 + before * 18.0,
			1.2 + flare * 14.0 + u * 18.0, Color(Ink.IRIS.lerp(AURORA, before * before), tail_energy * 0.86),
			Color(Ink.IRIS.lerp(AURORA, u * u), head_energy * 0.86))
		_span(art, previous, point, previous_normal, normal, 0.8 + before * 5.5,
			0.8 + u * 5.5, Color(AURORA.lerp(PEARL, before * before), tail_energy * 0.91),
			Color(AURORA.lerp(PEARL, u * u), head_energy * 0.91))
		var drift: float = sin(now * 19.0 + float(_seed % 51) * 0.22) * flare * 13.0 # 外侧游离光丝只有一条，保留主要轮廓。
		var prior_drift: float = sin((now - TRAIL_SPAN / float(TRAIL_STEPS)) * 19.0 + float(_seed % 51) * 0.22) * prior_flare * 13.0 # 与前一截面对接。
		_span(art, previous + previous_normal * (prior_drift + prior_flare * 33.0),
			point + normal * (drift + flare * 33.0), previous_normal, normal,
			1.6 + prior_flare * 5.0, 1.6 + flare * 5.0,
			Color(Ink.IRIS, tail_energy * 0.52 * prior_flare), Color(AURORA, head_energy * 0.52 * flare))
		previous = point
		previous_normal = normal

## 为 [param art] 加入由原轨迹甩出的稀疏星屑；[param phase] 可在接触后继续增加，[param fade] 为余光包络。
func _motes(art: Ink, phase: float, fade: float) -> void:
	for index: int in MOTE_COUNT: # 固定采样数，星屑不按帧增殖。
		var variance: float = Ink.sample(index * 4 + 33, _seed) # 明暗、偏转和发射时刻使用稳定种子。
		var birth: float = (float(index) + 0.15 + variance * 0.74) / float(MOTE_COUNT) # 沿整条飞行曲线陆续甩出。
		var age: float = phase - birth # 装饰粒寿命为归一化飞行时刻单位。
		if age <= 0.015 or age > 0.44:
			continue
		var axis: Vector2 = _direction_at(birth) # 初始惯性取发射位置的真切线。
		var side: float = -1.0 if index % 2 == 0 else 1.0 # 少量星尘散开到尾流两侧。
		var progress: float = age / 0.44 # 生成后快速减速离开主体。
		var drift: Vector2 = axis * (32.0 + variance * 40.0) + axis.orthogonal() * side * (25.0 + variance * 31.0) # 不贴在主星上滑动。
		var position: Vector2 = _point_at(birth) + drift * (1.0 - exp(-progress * 2.2)) # 带阻尼的尾气。
		var opacity: float = fade * (1.0 - smoothstep(0.12, 1.0, progress)) * (0.43 + variance * 0.45) # 余光依次落回环境。
		var tone: Color = AURORA.lerp(Ink.IRIS, variance) # 星尘不使用爆点的亮度。
		art.stroke(position - drift.normalized() * (4.0 + 9.0 * (1.0 - progress)), position,
			0.8, 2.2 + variance * 1.35, Color(tone, 0.0), Color(PEARL, opacity))
