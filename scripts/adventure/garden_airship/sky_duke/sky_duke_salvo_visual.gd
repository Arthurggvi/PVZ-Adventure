## 无碰撞的远景弹道和尾迹。复用战斗导弹原画，两层云各提交一批尾流网格。
extends RefCounted

## 炮塔弹体原图，机头向量与同资源战斗弹一致。
const MISSILE: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/missile.png")
## 原画弹头指向，用于按真实切线修正旋转。
const ART_HEADING := Vector2(-0.94908, -0.31503)
## 原画中心到喷口的偏移，尾部采样与弹身保持连接。
const ART_TAIL := 28.0
## 空袭远弹省略硬边轮廓，用该比例的外围光和较小中心光表现景深。
const MISSILE_SCALE := 0.187
## 普通指天仍用原来几发翘升的位置、比例与色彩。
const SIGNAL_MISSILE_SCALE := 0.209
## 标准与兼容预算下，同一条尾迹使用相同曲线的不同采样密度。
const TRAIL_SEGMENTS := 13
const LOW_SEGMENTS := 8
## 羽化边、烟层、中心热芯、烟层、羽化边。
const TRAIL_RAILS := 5
## 云层和尾喷的日光反射色。
const VAPOR_COLOR := Color(0.68, 0.83, 0.95)
const WHITE_CORE := Color(0.96, 0.985, 1.0)
## 合批采样时使用的固定色温。暖色只在刚离开二阶段喷口的烟中出现。
const SUPPORT_CORE := Color("ffd59e")
const CRIMSON_COOL_VAPOR := Color("9aacbd")
const CRIMSON_LIT_VAPOR := Color("c89a8c")
const CRIMSON_PLUME_CORE := Color("ffe1c2")
## 普通指天保留原有偏蓝烟丝及点火核心。
const SIGNAL_VAPOR := Color(0.60, 0.80, 0.93)
const SIGNAL_CORE := Color(0.94, 0.98, 1.0)


## 一条可重用的空袭锚点。支援用画幅比例的升空曲线，小型开火沿用原来的敌舰弹道。
class Launch:
	## 起飞点的视口比例，允许在画外开始。
	var origin_uv := Vector2.ZERO
	## 花田上的固定起点，升空的 X 和 Y 仍随它投影。
	var flower_site := Vector2.ZERO
	## 花田投影到可见云口的高度差，以画幅高度为单位。一阶段为零。
	var cloud_lift_uv: float
	## 从云口到远景弹头离屏的画幅高度。
	var rise_uv: float
	## 普通指天的解析速度、加速度，单位为参考视口像素。
	var velocity := Vector2.ZERO
	var acceleration := Vector2.ZERO
	## 可见飞行时间，单位为战斗秒。
	var duration: float
	## 越大表示越远，决定烟线宽度、透明度和声音距离。
	var depth: float
	## 细小尾流涡卷的相位，不影响弹头路径。
	var swirl: float
	## 实际点火与声音抵达的绝对战斗秒。INF 代表本发不发声。
	var ignition_at: float
	var sound_at: float
	## 同一发当前的直射、散射与余辉包络，和共享光场使用一个战斗时钟。
	var ignition_energy := Vector3.ZERO
	## 表示支援队列及对应绘制深度，主队员额外承担一次爆鸣。
	var support: bool
	var cloud_front: bool
	var major: bool
	## 保持上一招独立颜色和采样成本。
	var phase_two: bool
	var reduced: bool
	## 尚未点火、在途或有尾气时占用该槽。
	var active: bool

	## 返回原轨迹余烟的留场时间。
	func vapor_span() -> float:
		if support:
			return lerpf(0.84, 1.05, depth) + (0.10 if phase_two else 0.0)
		return 0.40 if phase_two else 0.32

	## [param seconds] 到总截止时间时停止所有绘制。
	func is_expired(seconds: float) -> bool:
		return seconds >= ignition_at + duration + vapor_span()

	## [param age] 随起步和爬升逐渐加快，保留各层自己的飞行时长。
	func curve_time(age: float) -> float:
		var t: float = clampf(age / duration, 0.0, 1.0) # 支援入场后时间基准遵从战斗倍速。
		var initial: float = 0.64 if phase_two else 0.43 # 二阶段越过云口时已有初速，随后继续加速。
		return t * (initial + (1.0 - initial) * t)

	## [param age] 对应的弹体中心。[param view] 为同帧实际画幅。
	func point_at(age: float, view: Rect2, view_units: float = 1.0) -> Vector2:
		if not support:
			return view.position + origin_uv * view.size + (velocity + acceleration * 0.5 * age) * age * view_units
		var u: float = curve_time(age) # 同一解析路径供弹头和每一截历史尾喷使用。
		var v: float = 1.0 - u # 三次 Bézier 的配对时间。
		var rise: float = u * (3.0 * v * (0.23 * v + 0.52 * u) + u * u) # 相对花田锚点的 Bézier 升空高度。
		return view.position + (ignition_uv() - Vector2(0.0, rise_uv * rise)) * view.size

	## 返回随花田移动的发射口。弹头首个采样、核心光和远处发射声共用此位置。
	func ignition_uv() -> Vector2:
		return origin_uv - Vector2(0.0, cloud_lift_uv)

	## 点火后 [param age] 时弹头和新烟穿透发射点薄雾的程度。
	func emergence_at(age: float) -> float:
		if phase_two and support:
			return smoothstep(-0.035, 0.067 if cloud_front else 0.098, age)
		return smoothstep(0.018, 0.22 if cloud_front else 0.34, age)

	## [param age] 时的切线单位向量。支援弹始终正向天空。
	func heading_at(age: float) -> Vector2:
		return Vector2.UP if support else (velocity + acceleration * age).normalized()


## 两种尾迹精度的相邻横截面索引。
var _detail_pattern := PackedInt32Array()
var _compat_pattern := PackedInt32Array()
## 储存一个云层所有仍在活动的烟迹，画层间复用。
var _indices := PackedInt32Array()
var _points := PackedVector2Array()
var _colors := PackedColorArray()
## 32×32 的局部软光用于喷口、点火和压缩空气。
var _glow := GradientTexture2D.new()


## 初始化固定网格拓扑和所有弹群共享的径向光。
func _init() -> void:
	_detail_pattern = _make_pattern(TRAIL_SEGMENTS)
	_compat_pattern = _make_pattern(LOW_SEGMENTS)
	var ramp := Gradient.new() # 保留温和热点，避免在画面上打出硬几何边。
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.56, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.65),
		Color(1.0, 1.0, 1.0, 0.20), Color(1.0, 1.0, 1.0, 0.0)])
	_glow.width = 32
	_glow.height = 32
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.gradient = ramp


## 准备新云层中的所有尾迹。
func begin_trails() -> void:
	_indices.clear()
	_points.clear()
	_colors.clear()


## 为 [param launch] 采样整条尾迹，随后交给同一云层网格。
## [param view] 和 [param view_units] 保存画幅，[param wind] 为视口风，[param age] 为点火后的战斗秒。
## [param light] 含二阶段喷口附近和较低老烟的反光强度，其余动作传零。
func append_trail(launch: Launch, view: Rect2, view_units: float, wind: Vector2, age: float, light: Vector2) -> void:
	var span: float = launch.vapor_span() # 原画离场后只留下曾经真实形成的烟带。
	var end: float = minf(age, launch.duration) # 超过飞行时长就不再产生新烟。
	var begin: float = maxf(0.0, age - span) # 烟迹透明到零后从批次剔除。
	if end - begin < 0.005:
		return
	var segments: int = LOW_SEGMENTS if launch.reduced else TRAIL_SEGMENTS # 保留两种画质的宽度与路径。
	var start_index: int = _points.size() # 单条局部索引需要偏移到同云层总网格。
	var unit: float = _depth_scale(launch, view_units) # 世界远近同步影响弹身和烟带横截面。
	var strength: float = lerpf(0.80, 0.39, launch.depth) if launch.support else lerpf(0.83, 0.45, launch.depth) # 远云降低烟线对比。
	var drift: float = smoothstep(launch.duration - 0.06, launch.duration + 0.40, age) if launch.support else 1.0 # 弹头升完才让余烟明显吹散。
	var warm: bool = launch.support and launch.phase_two # 普通号令和一阶段使用原素材色温。
	var shade: float = lerpf(0.95, 0.56, launch.depth) # 远处烟色更容易融回冷色云层。
	for sample: int in range(segments + 1): # 从烟尾向当前喷口追溯时钟。
		var along: float = float(sample) / float(segments) # 烟尾起点只负责羽化延伸。
		var at: float = lerpf(begin, end, along) # 当前截面产生的实际时刻。
		var lapse: float = age - at # 去除已离体气流中最老的部分。
		var fresh: float = 1.0 - smoothstep(0.04 if launch.support else 0.0, span, lapse) # 核心比外层水汽更快退去。
		var heading: Vector2 = launch.heading_at(at) # 烟不会被当前弹头转向拖歪。
		var normal: Vector2 = heading.orthogonal() # 朝两边扩散。
		var center: Vector2 = _exhaust_at(launch, at, view, view_units, unit, heading) # 由实际生成在喷口处的点开始。
		var drag: float = 0.38 * drift if launch.support else lerpf(0.60, 0.28, launch.depth) # 老烟靠近局部风向。
		center += wind * lapse * (1.0 - fresh) * drag
		if launch.support and not warm:
			center += normal * (sin(launch.swirl + at * 11.5) * lapse * lapse * 6.0 * unit * drift) # 脱离之后在云里散开。
		var taper: float = smoothstep(0.0, 0.20 if launch.support else 0.24, along) # 尾端收成连续曲线。
		var width: float = lerpf(13.9, 5.8, fresh) if launch.support else lerpf(1.3, 6.3 if launch.phase_two else 4.1, fresh) # 空袭旧烟膨胀，普通发令保留原细尾。
		var alpha: float = taper * strength * fresh # 单个航道在云中仍能读到亮芯。
		if launch.support:
			alpha *= launch.emergence_at(at) # 云海遮住最初的直线，起点保留一团贴地余烟。
		var vapor: Color # 各时刻烟雾的外层散射色。
		var core: Color # 刚离开喷口的亮芯颜色。
		var shoulder: float # 烟缘相对于中心的透明度权重。
		var core_alpha: float # 截面中心压住背景的程度。
		if warm:
			var roll: float = sin(launch.swirl + at * 34.0 + lapse * 8.0) # 卷缘从同一批已脱离的烟气演进。
			var curl: float = sin(launch.swirl * 0.74 + at * 16.0 - lapse * 4.8) # 更长的侧风扰动打散均匀轮廓。
			var puff: float = 0.86 + 0.16 * roll + 0.08 * curl # 疏密让长带展开为相接的软云团。
			var growth: float = smoothstep(0.024, 0.66, lapse) # 烟离开喷口后扩散，弹头仍垂直上升。
			center += normal * ((roll * 7.5 + curl * 10.0) * growth * unit) + wind * lapse * growth * 0.17
			width = lerpf(4.3, 23.8, growth) * puff
			alpha *= (0.76 + 0.28 * puff) * (1.0 - 0.29 * growth)
			var warmth: float = clampf(lerpf(light.y, light.x, along), 0.0, 0.84) * shade # 同一烟带不同高度的环境色。
			var heat: float = fresh * (1.0 - smoothstep(0.02, 0.33, lapse)) # 软化远离喷口的白热芯。
			vapor = CRIMSON_COOL_VAPOR.lerp(CRIMSON_LIT_VAPOR, warmth * (0.35 + puff * 0.53))
			core = vapor.lerp(WHITE_CORE.lerp(CRIMSON_PLUME_CORE, warmth * 0.8), heat)
			shoulder = 0.70 + 0.13 * growth
			core_alpha = alpha * (0.61 + 0.32 * heat)
		else:
			vapor = VAPOR_COLOR.lerp(WHITE_CORE, fresh * 0.48) if launch.support \
				else SIGNAL_VAPOR.lerp(SIGNAL_CORE, fresh * 0.79)
			core = WHITE_CORE.lerp(SUPPORT_CORE, 0.94 * fresh * fresh) if launch.support else vapor
			shoulder = 0.43 if launch.support else 0.64
			core_alpha = alpha * (0.65 + 0.26 * fresh) if launch.support else alpha
		var half_width: float = width * unit * (0.25 + 0.75 * taper) # 随远近加宽截面。
		_append_section(center, half_width * normal, vapor, core, alpha * shoulder, core_alpha)
	var pattern: PackedInt32Array = _compat_pattern if launch.reduced else _detail_pattern # 贴近预算的三角连接。
	for local_index: int in pattern: # 同一云层尾迹用一个三角网格提交。
		_indices.append(start_index + local_index)


## 将一整层的尾烟一次性绘制到 [param canvas]。
func flush_trails(canvas: CanvasItem) -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices, _points, _colors)


## 在 [param canvas] 提交 [param launch] 的点火、弹头和喷焰。
## [param view]、[param view_units] 和 [param to_sky] 对齐同帧画布，
## [param wind] 推动普通点火余波，[param age] 为点火后时间。
func draw_launch(canvas: Node2D, launch: Launch, view: Rect2, view_units: float,
		to_sky: Transform2D, wind: Vector2, age: float) -> void:
	var unit: float = _depth_scale(launch, view_units) # 近层轮廓与远层冷光大小不同。
	if launch.support and age < 0.49:
		_draw_ignition(canvas, launch, launch.point_at(0.0, view, view_units), unit, wind, age)
	elif not launch.support and age < 0.27:
		_draw_signal_ignition(canvas, launch, launch.point_at(0.0, view), to_sky, unit, wind, age)
	if age >= launch.duration:
		return
	var progress: float = age / launch.duration # 飞出天空前降低轮廓对比。
	var opacity: float = lerpf(0.95 if launch.support else 0.92, 0.59 if launch.support else 0.58, launch.depth) \
		* (1.0 - smoothstep(0.80 if launch.support else 0.84, 1.0, progress)) # 景深和离场叠乘。
	if launch.support:
		opacity *= launch.emergence_at(age)
	var center: Vector2 = launch.point_at(age, view, view_units) # 与历史尾烟同一轨迹。
	var direction: Vector2 = launch.heading_at(age) # 取速度切线而不是指向某个棋盘格。
	var size: float = _missile_scale(launch, age, unit) # 每层保有独立原画比例。
	var exhaust: Vector2 = center - direction * (ART_TAIL * size) # 光焰从实际尾喷发出。
	if launch.support:
		_draw_distant_head(canvas, launch, center, exhaust, to_sky, opacity, size, age)
		return
	var glow: Vector2 = Vector2(12.0, 17.0) * unit # 普通指天沿用原来的竖直喷光。
	canvas.draw_texture_rect(_glow, Rect2(exhaust - glow * 0.5, glow), false, Color(SIGNAL_CORE, opacity * 0.72))
	canvas.draw_set_transform_matrix(to_sky * Transform2D(direction.angle() - ART_HEADING.angle(), center))
	var body: Vector2 = MISSILE.get_size() * size # 直接绘制原导弹而不另造远景模型。
	canvas.draw_texture_rect(MISSILE, Rect2(-body * 0.5, body), false, Color(0.78, 0.88, 0.99, opacity))
	canvas.draw_set_transform_matrix(to_sky)


## 从 [param canvas] 里看，[param launch] 只留下 [param center] 的柔边光点和 [param exhaust] 的淡余焰。
## [param to_sky] 对齐画布，[param opacity] 和 [param size] 恢复景深，[param age] 控制同一喷口露出时的余焰。
func _draw_distant_head(canvas: Node2D, launch: Launch, center: Vector2, exhaust: Vector2,
		to_sky: Transform2D, opacity: float, size: float, age: float) -> void:
	canvas.draw_set_transform_matrix(to_sky)
	var fog: Color = Color("ffe3c4") if launch.phase_two else Color("e4eff8") # 弹头亮点透过空气后的色温。
	var halo: Vector2 = Vector2(69.0, 130.0) * size # 远处的柔风反射比金属轮廓更醒目。
	var shade: Vector2 = Vector2(40.0, 97.0) * size # 弹头只有朦胧剪影，经过白云时仍保留一点明暗差。
	var core: Vector2 = Vector2(33.0, 73.0) * size # 中心光随高度缩小并加速离开。
	if launch.phase_two and age < 0.24:
		var flash: float = (1.0 - smoothstep(0.045, 0.24, age)) * opacity # 刚破云的推力和弹头用同一显形量。
		var flame := Vector2(82.0, 236.0) * size # 低处烟羽未完全形成时，先看到向下的软喷焰。
		var throat := Vector2(39.0, 156.0) * size # 正好贴在弹尾的白热细芯。
		canvas.draw_texture_rect(_glow, Rect2(exhaust - flame * Vector2(0.5, 0.19), flame), false,
			Color(Color("fa9d69"), flash * 0.72))
		canvas.draw_texture_rect(_glow, Rect2(exhaust - throat * Vector2(0.5, 0.30), throat), false,
			Color(Color("fff1d6"), flash))
	canvas.draw_texture_rect(_glow, Rect2(exhaust - halo * 0.5, halo), false, Color(fog, opacity * 0.25))
	canvas.draw_texture_rect(_glow, Rect2(center - shade * Vector2(0.5, 0.64), shade), false,
		Color(0.29, 0.34, 0.43, opacity * 0.30))
	if launch.phase_two and age < 0.44:
		var body: Vector2 = MISSILE.get_size() * (0.90 * size) # 破云时借用原画的小轮廓，随后淡进空气。
		var visibility: float = (1.0 - smoothstep(0.16, 0.44, age)) * opacity # 离开红光后让剪影退到景深中。
		var heading: float = Vector2.UP.angle() - ART_HEADING.angle() # 弹头严格垂直，旋转只补偿原图朝向。
		canvas.draw_set_transform_matrix(to_sky * Transform2D(heading, center))
		canvas.draw_texture_rect(MISSILE, Rect2(-body * 0.5, body), false,
			Color(0.59, 0.54, 0.53, visibility * (0.61 if launch.cloud_front else 0.43)))
		canvas.draw_set_transform_matrix(to_sky)
	canvas.draw_texture_rect(_glow, Rect2(center.lerp(exhaust, 0.36) - core * 0.5, core), false,
		Color(fog, opacity * (0.82 if launch.cloud_front else 0.66)))


## [param canvas] 上 [param origin] 的点火。低处蒸气跟随 [param wind] 向外卷，
## [param launch] 的虚拟距离以及 [param unit]、[param age] 决定点火亮度和余烟大小。
func _draw_ignition(canvas: Node2D, launch: Launch, origin: Vector2, unit: float, wind: Vector2, age: float) -> void:
	if launch.phase_two:
		_draw_crimson_ignition(canvas, origin, unit, wind, age, launch.ignition_energy)
		return
	var distance: float = lerpf(1.0, 0.57, launch.depth) # 远处弹群的地面反光更小。
	var heat: float = (1.0 - smoothstep(0.018, 0.21, age)) * distance # 点火比烟雾铺开的时间短。
	var flash := Color("dbeef9") # 一阶段保留原有浮白云光。
	var glare: Vector2 = Vector2(77.0, 25.0) * unit * (1.0 + 2.1 * age) # 低矮的光晕沿花田云面横向铺开。
	canvas.draw_texture_rect(_glow, Rect2(origin - glare * 0.5, glare), false,
		Color(flash, heat * 0.59))
	var growth: float = smoothstep(0.0, 0.45, age) # 挤开的雾先向两侧扩张，之后融回云海。
	var vapor_opacity: float = smoothstep(0.0, 0.075, age) * (1.0 - growth) * distance # 只在穿云时可见。
	var vapor: Color = VAPOR_COLOR.lerp(flash, heat * 0.54) # 雾本身持续吸收剩余的点火光。
	var spread: Vector2 = Vector2(56.0 + 78.0 * growth, 23.0 + 18.0 * growth) * unit # 云团高度远小于横向宽度。
	var drift: Vector2 = wind * age * 0.11 + Vector2(0.0, -8.0 * unit * growth) # 云海的尾气只轻微受甲板附近的风。
	canvas.draw_texture_rect(_glow, Rect2(origin + drift - spread * 0.5, spread), false, Color(vapor, vapor_opacity * 0.57))


## [param canvas] 在 [param origin] 以 [param energy] 绘制二阶段局部点火。
## [param unit] 保留景深比例，[param wind] 带走点火后 [param age] 秒的云气。
func _draw_crimson_ignition(canvas: Node2D, origin: Vector2, unit: float, wind: Vector2,
		age: float, energy: Vector3) -> void:
	if energy == Vector3.ZERO:
		return
	if energy.x > 0.003:
		var lip: Vector2 = Vector2(57.0 + age * 86.0, 17.0) * unit # 山谷地面沿云隙横向发亮。
		var core: Vector2 = Vector2(10.0, 23.0) * unit # 白热中心只占点火处很小的面积。
		canvas.draw_texture_rect(_glow, Rect2(origin - lip * Vector2(0.5, 0.56), lip), false,
			Color(Color("ef9e68"), minf(0.88, energy.x * 0.78)))
		canvas.draw_texture_rect(_glow, Rect2(origin - core * Vector2(0.5, 0.65), core), false,
			Color(Color("fff3da"), minf(1.0, energy.x * 1.35)))
	var growth: float = smoothstep(0.027, 0.48, age) # 尾气膨胀时压扁在云面附近。
	var spread: Vector2 = Vector2(48.0 + 74.0 * growth, 14.0 + 13.0 * growth) * unit # 云隙柔边由原画云层截断。
	var lift: Vector2 = wind * age * 0.095 + Vector2(0.0, -8.0 * unit * growth) # 吹开的雾脱离起火点。
	var mist: float = minf(0.68, energy.y * 0.72 + energy.z * 0.41) # 余辉寿命长于白热核心。
	canvas.draw_texture_rect(_glow, Rect2(origin + lift - spread * 0.5, spread), false,
		Color(Color("a0656c").lerp(Color("eaa473"), energy.x), mist))


## 还原普通指天的升空闪光。在 [param canvas] 中以 [param origin] 定位 [param launch]，
## [param to_sky] 映射到画布，[param unit]、[param wind]、[param age] 驱动扩张气弧。
func _draw_signal_ignition(canvas: Node2D, launch: Launch, origin: Vector2, to_sky: Transform2D,
		unit: float, wind: Vector2, age: float) -> void:
	var branch: Color = Color(1.0, 0.67, 0.57) if launch.phase_two else Color(0.65, 0.88, 1.0) # 普通号令在点火时变色。
	var flash: float = (1.0 - smoothstep(0.0, 0.135, age)) * lerpf(0.83, 0.44, launch.depth) # 核心远处更柔和。
	if flash > 0.0:
		var glare: Vector2 = Vector2(31.0, 49.0) * unit * (1.19 if launch.phase_two else 0.88) # 短竖向点火柱。
		canvas.draw_texture_rect(_glow, Rect2(origin - glare * Vector2(0.5, 0.65), glare), false, Color(branch, flash))
		canvas.draw_circle(origin, maxf(0.65, unit * 1.8), Color(SIGNAL_CORE, flash), true, -1.0, true)
	var pulse: float = smoothstep(0.0, 0.27, age) # 余压寿命独立于核心。
	var radius: float = unit * lerpf(6.0, 42.0 if launch.phase_two else 31.0, pulse) # 景深控制扩张规模。
	var center: Vector2 = origin + wind * age * 0.22 # 气弧沿已有风走。
	canvas.draw_set_transform_matrix(to_sky * Transform2D(0.0, Vector2(1.0, 0.36), 0.0, center))
	var opacity: float = (1.0 - pulse) * lerpf(0.49, 0.20, launch.depth) # 弧端自然散去。
	canvas.draw_arc(Vector2.ZERO, radius, 3.42, 5.90, 13, Color(SIGNAL_CORE, opacity), maxf(0.7, unit * 1.45), true)
	if launch.phase_two and not launch.reduced:
		canvas.draw_arc(Vector2.ZERO, radius * 0.82, 0.28, 2.10, 9, Color(branch, opacity * 0.55), maxf(0.7, unit), true)
	canvas.draw_set_transform_matrix(to_sky)


## 生成 [param segments] 段、五列横截面的局部连接方式。
static func _make_pattern(segments: int) -> PackedInt32Array:
	var pattern := PackedInt32Array() # 每相邻列组成两片三角形。
	for section: int in segments: # 相邻横截面使用同一组边缘和热芯。
		for rail: int in TRAIL_RAILS - 1: # 包括最外侧透明羽化面。
			var i: int = section * TRAIL_RAILS + rail # 当前四边形的左上点。
			pattern.append_array(PackedInt32Array([i, i + 1, i + TRAIL_RAILS, i + 1, i + TRAIL_RAILS + 1, i + TRAIL_RAILS]))
	return pattern


## 将 [param center]、[param edge] 对应的横截面向两侧羽化。[param vapor]、[param core] 区分烟气和热芯，
## [param vapor_alpha] 与 [param core_alpha] 分别控制余烟和热芯浓度。
func _append_section(center: Vector2, edge: Vector2, vapor: Color, core: Color,
		vapor_alpha: float, core_alpha: float) -> void:
	_points.append(center - edge)
	_points.append(center - edge * 0.36)
	_points.append(center)
	_points.append(center + edge * 0.36)
	_points.append(center + edge)
	_colors.append(Color(vapor, 0.0))
	_colors.append(Color(vapor, vapor_alpha))
	_colors.append(Color(core, core_alpha))
	_colors.append(Color(vapor, vapor_alpha))
	_colors.append(Color(vapor, 0.0))


## 返回 [param launch] 在 [param view_units] 下相对原画的远近比例。
static func _depth_scale(launch: Launch, view_units: float) -> float:
	return view_units * (lerpf(1.46, 0.67, launch.depth) if launch.support else lerpf(1.18, 0.63, launch.depth))


## 返回 [param launch] 在 [param age] 和 [param unit] 下的最终弹身比例。
static func _missile_scale(launch: Launch, age: float, unit: float) -> float:
	if not launch.support:
		return SIGNAL_MISSILE_SCALE * unit
	var scale: float = lerpf(1.12, 0.87, smoothstep(0.12, 1.0, age / launch.duration)) # 上升远离时略微缩小。
	return MISSILE_SCALE * unit * scale


## 返回 [param launch] 的 [param age] 时刻在 [param view] 的喷口像素。
## [param view_units] 为参考像素缩放，[param unit] 受景深影响，[param heading] 是同一时刻切线。
static func _exhaust_at(launch: Launch, age: float, view: Rect2, view_units: float, unit: float, heading: Vector2) -> Vector2:
	return launch.point_at(age, view, view_units) - heading * (ART_TAIL * _missile_scale(launch, age, unit))
