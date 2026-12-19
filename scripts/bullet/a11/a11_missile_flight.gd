## 花园飞艇 A11 导弹 V2 的刚性弹体、推力喷流和脱离的凝结轨迹。
extends Node2D

## 只在实际导弹登场时使用的原画，与 V2 爆炸碎片共享。
const BODY_PATH := "res://assets/adventure/projectiles/a11/missile_body.png"
## 600×169 的弹体按 960×288 母版的实际摆放位置对齐共同枢轴。
const BODY_RECT := Rect2(-300.0, -84.0, 600.0, 169.0)
## 为局部折线共用着色三角带，只有两个绘制命令。
const Geometry := preload("res://scripts/bullet/a11/a11_missile_flight_geometry.gd")
## 烟体和鼻尖光均使用战场已有的软纹理。
const SMOKE: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_smoke.png")
const NOSE_GLOW: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")
## 现有战斗资源租约负责同场弹体复用，并在离开战斗后释放。
const ResourceScope := preload("res://scripts/autoload/global/battle_resource_scope.gd")
## 以战斗秒记录喷出姿态，十个左右的火星在同一时刻处于有效寿命。
const SAMPLE_SECONDS: float = 0.029
## 每发至多保存十二个历史姿态，降帧时也只补算该窗口。
const HISTORY_CAPACITY: int = 12
## 脱离粒子的最长可见时间，单位为战斗秒。
const WAKE_LIFE: float = 0.28
## 起爆后允许脱离轨迹在三分之一战斗秒内收尾。
const RESIDUE_LIFE: float = 0.34
## 经过该推力比例时只抛出一团亮脉冲。
const BOOST_THRESHOLD: float = 0.31

## 只为正在运行的有效战斗登记该纹理，不在城镇或启动路径持有。
static var _texture_scope := ResourceScope.new()

## 本发当前绑定的共享弹体纹理。
var _body: Texture2D
## 本发的固定容量绘制缓冲。
var _geometry := Geometry.new()
## 历史喷出姿态，世界坐标和喷出方向在记录之后保持不变。
var _emitted_poses: Array[Transform2D] = []
## 各样本出生时累计的风位移，用于只累计脱离后的部分。
var _emitted_wind := PackedVector2Array()
## 本轮记录的首个采样编号，用于限制起步和时钟回退时的遍历。
var _first_sample: int = 0
## 上次写入的历史采样编号。
var _latest_sample: int = -1
## 当前和上次展示时钟使用同一源，单位为战斗秒。
var _seconds: float = -INF
## 上个可用帧的喷口姿态，补算跨过的采样点时用于两帧之间插值。
var _previous_pose := Transform2D.IDENTITY
## 当前战场风量的累计积分，单位为世界像素。
var _wind_travel := Vector2.ZERO
## 公共飞行枢轴外的轻微摆动，只作用于精灵和尾焰。
var _jitter := Transform2D.IDENTITY
## 降低附属火星、风切线与喷流分段密度，保留机体和热芯。
var _reduced: bool = false
## 当前已缓动至 0 到 1 的真实推力比例。
var _throttle: float = 0.0
## 已脱离压缩脉冲的出生时刻。INF 为本发尚未抛出。
var _boost_born: float = INF
## 亮脉冲出生时的固定世界姿态。
var _boost_pose := Transform2D.IDENTITY
## 脉冲出生时的风积分，以免累计在出生前的漂移。
var _boost_wind := Vector2.ZERO
## 最后一次取样的世界风速，起爆后的短尾沿此风场继续推进。
var _last_wind := Vector2.ZERO
## 起爆后已经经过的战斗秒，负值仍有机体和跟随喷流。
var _residue_age: float = -1.0


## 为 [param source] 所处战斗解析共享弹体，可由该战斗的预热入口调用。
static func body_texture(source: Node) -> Texture2D:
	var battle: MainGameManager = Global.main_game # 只给来源确实所在的活跃战斗分配租约。
	var owned: bool = is_instance_valid(source) and is_instance_valid(battle) and (source == battle or battle.is_ancestor_of(source)) # 独立引用只走原生缓存。
	var owner: Node = battle if owned else null # 战斗结束时释放共同的强引用。
	return _texture_scope.resolve(owner, BODY_PATH) as Texture2D


## 为本发绑定弹体并分配固定数量的历史位置。
func _ready() -> void:
	_body = body_texture(self)
	_emitted_poses.resize(HISTORY_CAPACITY)
	_emitted_wind.resize(HISTORY_CAPACITY)
	set_process(false)
	queue_redraw()


## 返回帧内真实美术枢轴的世界姿态，包括轻微抖动和父节点给定的尺寸。
func art_pose() -> Transform2D:
	return global_transform * _jitter


## 按发射后的绝对战斗时刻 [param seconds] 采样。[param wind_world] 为世界像素/战斗秒。
## [param reduced] 调整附属几何密度，[param throttle] 为已缓动的归一推力。先更新本节点的原生飞行变换。
func update_pose(seconds: float, wind_world: Vector2, reduced: bool = false, throttle: float = 0.0) -> void:
	if _emitted_poses.is_empty() or _residue_age >= 0.0 or not is_finite(seconds):
		return
	var facing: float = 1.0 if global_transform.x.x >= 0.0 else -1.0 # 反向时仍让机鼻在世界坐标微微抬起。
	_jitter = Geometry.departure_pose(seconds, facing)
	_reduced = reduced
	_throttle = clampf(throttle, 0.0, 1.0)
	_last_wind = wind_world
	var sampled: Transform2D = art_pose() # 从实际机体取尾迹出生位置。
	var current: int = floori(seconds / SAMPLE_SECONDS) # 绝对时钟越过的最后一个固定采样。
	if not is_finite(_seconds) or seconds < _seconds:
		_seconds = seconds
		_previous_pose = sampled
		_first_sample = current
		_latest_sample = current - 1
		_wind_travel = Vector2.ZERO
		_boost_born = INF
	var elapsed: float = seconds - _seconds # 战斗暂停时为零，不能自行积累真实时钟。
	var wind_origin: Vector2 = _wind_travel # 留下本帧范围内插值的起点。
	_wind_travel += wind_world * elapsed
	for tick: int in range(maxi(_latest_sample + 1, current - HISTORY_CAPACITY + 1), current + 1): # 丢弃掉帧后早已消散的旧样本。
		var slot: int = posmod(tick, HISTORY_CAPACITY) # 刚绕回的历史姿态覆盖最早的尾迹。
		var weight: float = clampf((tick * SAMPLE_SECONDS - _seconds) / maxf(elapsed, 0.00001), 0.0, 1.0) # 恢复采样秒附近的真实中间姿态。
		_emitted_poses[slot] = _previous_pose.interpolate_with(sampled, weight)
		_emitted_wind[slot] = wind_origin.lerp(_wind_travel, weight)
	if is_inf(_boost_born) and _throttle >= BOOST_THRESHOLD:
		_boost_born = seconds
		_boost_pose = sampled
		_boost_wind = _wind_travel
	_latest_sample = current
	_previous_pose = sampled
	_seconds = seconds
	queue_redraw()


## 起爆时停止机体与新喷射，在 [param world] 下只保留既有世界尾迹和原弹体层级。
func detach_wake(world: Node2D) -> void:
	if _residue_age >= 0.0:
		return
	_residue_age = 0.0
	_body = null
	queue_redraw()
	var missile := get_parent() as Node2D # 原弹体的绘制深度随表现转交。
	if missile == null or not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion():
		return
	var inherited: int = z_index + (missile.z_index if z_as_relative else 0) # 脱离后得到同一实际层级。
	var relative: bool = z_as_relative and missile.z_as_relative # 原弹体为绝对层时继续使用绝对值。
	reparent(world, true)
	z_as_relative = relative
	z_index = inherited
	set_process(true)


## 脱离部分随 [param delta] 战斗秒自然消散，复用起爆点最后一份环境风。
func _process(delta: float) -> void:
	_residue_age += delta
	if _residue_age >= RESIDUE_LIFE:
		queue_free()
		return
	_wind_travel += _last_wind * delta
	_seconds += delta
	queue_redraw()


## 喷流与世界尾迹共用顶点色批次，最后盖上保持刚性的原始弹体。
func _draw() -> void:
	if _body != null:
		_geometry.plume(_jitter, _seconds if is_finite(_seconds) else 0.0, _reduced, _throttle)
	else:
		_geometry.clear()
	var from_world: Transform2D = global_transform.affine_inverse() # 飞行及起爆均从同一世界变换采样。
	if _latest_sample >= _first_sample:
		_draw_wake(from_world)
	if _body != null:
		draw_set_transform_matrix(_jitter)
		# 暖色软反光给明亮天空里的短尾焰一个较长的可读形状。
		draw_texture_rect(NOSE_GLOW, Rect2(Geometry.NOZZLE - Vector2(426.0, 60.0), Vector2(486.0, 120.0)),
			false, Color(1.0, 0.51, 0.13, lerpf(0.47, 0.72, _throttle)))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if is_finite(_boost_born) and _seconds - _boost_born < Geometry.PULSE_SECONDS:
		_geometry.separation(from_world * _boost_pose, from_world.basis_xform((_wind_travel - _boost_wind) * 0.30),
			_seconds - _boost_born, _reduced)
	_geometry.submit(get_canvas_item())
	if _body != null:
		draw_set_transform_matrix(_jitter)
		draw_texture_rect(_body, BODY_RECT, false)
		var glint: float = 0.73 + 0.14 * sin(_seconds * 18.0) # 鼻锥上的短反光和真正接触锚点重合。
		draw_texture_rect(NOSE_GLOW, Rect2(Geometry.NOSE - Vector2(70.0, 34.0), Vector2(96.0, 68.0)),
			false, Color(1.0, 0.55, 0.20, glint))
		var lead := PackedVector2Array([Geometry.NOSE - Vector2(82.0, 24.0), Geometry.NOSE,
			Geometry.NOSE - Vector2(82.0, -24.0)]) # 描的是锥面轮廓，尖端和扫掠仍共用同一点。
		draw_polyline(lead, Color(1.0, 0.87, 0.47, glint), 6.5, true)
		draw_set_transform_matrix(Transform2D.IDENTITY)


## 在本画布按 [param from_world] 重投影已脱离的粒子，转向后仍保持原喷出世界位置。
func _draw_wake(from_world: Transform2D) -> void:
	var stride: int = 4 if _reduced else 2 # 两个方向的机翼风切线隔若干固定样本发一条。
	for tick: int in range(maxi(_first_sample, _latest_sample - HISTORY_CAPACITY + 1), _latest_sample + 1): # 只绘制仍存活的出生点。
		var age: float = clampf((_seconds - tick * SAMPLE_SECONDS) / WAKE_LIFE, 0.0, 1.0) # 对寿命归一化的冷却进度。
		if age >= 1.0 or age <= 0.0:
			continue
		var slot: int = posmod(tick, HISTORY_CAPACITY) # 这个采样的世界姿态和初始风程。
		var pose: Transform2D = _emitted_poses[slot] # 只有初始喷口朝向参与投影。
		var drift: Vector2 = _wind_travel - _emitted_wind[slot] # 关卡真实风已经在离体时间内积分。
		var axis: Vector2 = from_world.basis_xform(pose.x) # 转回画布后的旧喷出轴，保留世界方向。
		var variation: float = fposmod(float(tick) * 0.618034, 1.0) # 均匀错开火星的离散尺寸和速度。
		var fade: float = smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(0.30, 1.0, age)) # 火星快亮，风切线延迟散去。
		if posmod(tick, 2 if _reduced else 1) == 0:
			var smoke_at: Vector2 = from_world * (pose * (Geometry.NOZZLE - Vector2(60.0 + age * 408.0, 0.0)) + drift * 0.36) # 烟的寿命和已排出的火星共用。
			var size := Vector2(325.0 + age * 385.0, 61.0 + age * 134.0) # 初生贴焰，后半段乌烟卷厚。
			draw_set_transform_matrix(Transform2D(axis.angle(), smoke_at))
			draw_texture_rect(SMOKE, Rect2(-size * 0.5, size), false, Color(0.20, 0.18, 0.24, fade * 0.78))
			draw_set_transform_matrix(Transform2D.IDENTITY)
		if not _reduced or posmod(tick, 2) == 0:
			var side: float = -1.0 if variation < 0.5 else 1.0 # 高温与喷口两侧同时分离。
			var spread := Vector2(-311.0 - (175.0 + 63.0 * variation) * age * (0.51 + 0.49 * age), side * (13.0 + (19.0 + 24.0 * variation) * age)) # 母版空间的焰后加速运动。
			var spark: Vector2 = from_world * (pose * spread + drift * 0.27 * age) # 新火星的初速强于关卡横向风。
			var hot := Color(1.0, 0.79 - 0.43 * age, 0.43 - 0.33 * age, 0.97 * fade) # 暖金逐步冷却到暗橙。
			_geometry.streak(spark, spark - axis * (21.0 + 47.0 * age), 2.7 + 1.35 * variation, hot)
		if posmod(tick, stride) == 0:
			var side: float = -1.0 if posmod(tick, stride * 2) == 0 else 1.0 # 固定交替经过机翼上下两侧。
			var fin := Vector2(-203.0 - (189.0 + 80.0 * variation) * age, side * (74.0 + 38.0 * age + 20.0 * variation)) # 风切线出生于原版尾翼边缘。
			var vapor: Vector2 = from_world * (pose * fin + drift * 0.54) # 较轻的水汽更明显顺风。
			_geometry.contrail(vapor, vapor - axis * (82.0 + 166.0 * age), variation, fade)
