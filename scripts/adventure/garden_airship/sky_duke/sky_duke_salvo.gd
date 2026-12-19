## 花园飞艇两层天空的苍穹公爵齐射。飞行和凝结尾迹都是与战斗弹体分开的局部演出。
extends Node2D

## 单发轨迹和批量绘制缓冲。
const Visuals := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_salvo_visual.gd")
## 花田投影及能够接住点火光的天空材质。
const Backdrop := preload("res://scripts/adventure/garden_airship_backdrop.gd")
## 全队点火共用的一张低分辨率直射、散射和余辉纹理。
const LightField := preload("res://scripts/adventure/garden_airship/sky_duke/air_support_light_field.gd")
## 先完成云海发射，再把画面交接给真实导弹。
const Timeline := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_air_support_timeline.gd")
## 一阶段支援与普通指天使用关卡原有的短冲击。
const LAUNCH_AUDIO: AudioStream = preload("res://assets/adventure/wonderland/battle/garden_airship/audio/burst_impact_r7.ogg")
## 普通指天动作保留敌舰附近的几处小型发射。X/Y 是视口，Z 是虚拟纵深。
const FLEET: Array[Vector3] = [
	Vector3(0.792, 0.287, 0.63), Vector3(0.871, 0.322, 0.24), Vector3(0.726, 0.321, 0.46),
	Vector3(0.664, 0.294, 0.83), Vector3(0.902, 0.368, 0.37), Vector3(0.756, 0.381, 0.32),
	Vector3(0.833, 0.349, 0.60),
]
## 一阶段、二阶段各一轮空袭的数量。兼容画质仍保留两层云深与三批队形。
const NORMAL_SUPPORT := Vector2i(36, 48)
const REDUCED_SUPPORT := Vector2i(24, 30)
## 支援与普通指天各自保留发射记录，避免多个公爵同帧指天时挤掉另一技能。
const SUPPORT_CAPACITY: int = 48
const SIGNAL_CAPACITY: int = 7
## 卡顿后允许稍晚补播的发射声窗口，单位为战斗秒。
const AUDIO_GRACE := 0.13

## 贯穿本关复用的发射记录。
var _launches: Array[Visuals.Launch] = []
## 只供当次演出布局的随机序列，从指令帧种子开始。
var _rng := RandomNumberGenerator.new()
## 两层顺序绘制并复用的几何缓存。
var _visuals := Visuals.new()
## 近些的弹群位于远云与船下近云之间，两层弹群都在飞艇框架后。
var _cloud_front: Node2D
## 提供花田随航迹的实际投影和天边的瞬间染色。
var _backdrop: Backdrop
## 本关的定位瞬态声音池。
var _audio: GardenAirshipSpatialAudio
## 待点火、在途和烟迹未退场记录的总数。
var _pending_count := 0
## 最近驱动帧的绝对战斗时间。
var _seconds := 0.0
## 最近从现有花园飞艇风场取样的世界速度。
var _wind_world := Vector2.ZERO
## 一阶段空中支援仍为背景提供原有的短时云影。
var _support_issued := -INF
## 只在首次二阶段支援时分配，之后复用到本局结束。
var _light_field: LightField
## 公爵死亡后，已在空中的远弹可以散去，但不再提交光源。
var _accept_light_sources := false
## 尚在传播或回落的光场允许被天空和前景取样。
var _field_visible := false


## 进入战场前分配有界记录池，后续指令只重用到期记录。
func _init() -> void:
	for index: int in SUPPORT_CAPACITY + SIGNAL_CAPACITY: # 包括待点火的编队成员。
		_launches.append(Visuals.Launch.new())


## 注入 [param audio] 并在远云后、近云前之间建立第二层，无独立计时或摄像机。
func setup(audio: GardenAirshipSpatialAudio) -> void:
	_audio = audio
	_backdrop = get_parent() as Backdrop
	_cloud_front = Node2D.new()
	_cloud_front.name = &"SkyDukeCloudMiddle"
	_cloud_front.draw.connect(_draw_layer.bind(_cloud_front, true))
	_backdrop.add_child(_cloud_front)
	_backdrop.move_child(_cloud_front, _backdrop.get_node("BelowPort").get_index())


## 在 [param seconds] 接纳指令。[param phase] 区分两阶段的强度，
## [param seed_value] 固定布局，[param reduced] 使用兼容预算，[param support] 启用整轮空袭。
func start(seconds: float, phase: int, seed_value: int, reduced: bool, support: bool = false) -> void:
	_rng.seed = seed_value
	var phase_two: bool = phase >= 2 # 所有排程记录保留触发当下的色调。
	var count: int = (5 if reduced else FLEET.size()) if phase_two else 3 # 普通指天的轻演出。
	var site_from_uv := Transform2D.IDENTITY # 只在空中支援时使用实际花田的画布变换。
	if support:
		var density: Vector2i = REDUCED_SUPPORT if reduced else NORMAL_SUPPORT # 三批各自始终有远近两列。
		count = density.y if phase_two else density.x
		if phase_two:
			if _light_field == null:
				_light_field = LightField.new()
			_light_field.configure(reduced)
			_accept_light_sources = true
			if is_instance_valid(_audio):
				_audio.prepare_sky_duke_launch_audio()
		else:
			_support_issued = seconds
		var viewport: Viewport = get_viewport() # 两个云层与花田共用这一个视口。
		var view: Rect2 = viewport.get_visible_rect() # 把发射区域的归一化坐标先换回实际图像。
		var view_from_uv := Transform2D(Vector2(view.size.x, 0.0), Vector2(0.0, view.size.y), view.position) # 归一位置到画幅的平移和缩放。
		site_from_uv = _backdrop_to_view(viewport).affine_inverse() * view_from_uv
	var first: int = 0 if support else SUPPORT_CAPACITY # 两个技能各自从保留段的空闲槽开始。
	var capacity: int = SUPPORT_CAPACITY if support else SIGNAL_CAPACITY # 普通指令不会占去空袭尾队的预算。
	var index := 0 # 成功占用的编队序号，复用弹体时只重写该槽。
	for position: int in range(first, first + capacity): # 只重用此技能的会话槽。
		var launch: Visuals.Launch = _launches[position] # 与实际绘图批次共用原记录。
		if launch.active and not launch.is_expired(seconds):
			continue
		if not launch.active:
			_pending_count += 1
		launch.phase_two = phase_two
		launch.reduced = reduced
		launch.support = support
		launch.active = true
		launch.ignition_energy = Vector3.ZERO
		if support:
			_set_support(launch, index, count, seconds, site_from_uv)
		else:
			_set_small_launch(launch, index, count, seconds)
		index += 1
		if index == count:
			break


## 为 [param launch] 生成一条从云海上升的发射曲线。按 [param index] 和 [param count] 编队，
## [param seconds] 是放招时刻，[param site_from_uv] 将选中的花田画面位置还原至背景画布。
func _set_support(launch: Visuals.Launch, index: int, count: int, seconds: float, site_from_uv: Transform2D) -> void:
	@warning_ignore("integer_division")
	var wave_size: int = count / Timeline.SKY_WAVES # 三批数量相同且硬上限已预留。
	@warning_ignore("integer_division")
	var wave: int = index / wave_size # 前导、主群、后续。
	var slot: int = index % wave_size # 同批的横向航路，由左至右。
	var lane: float = float(slot) / float(wave_size - 1) # 每批覆盖较宽的云带。
	launch.cloud_front = slot % 3 == 1
	launch.depth = _rng.randf_range(0.19, 0.45) if launch.cloud_front else _rng.randf_range(0.53, 0.92)
	var launch_y: float = _rng.randf_range(0.87, 0.97) if launch.cloud_front else _rng.randf_range(0.78, 0.91) # 云下花田的近、远区各自铺开。
	var start := Vector2(lerpf(0.06, 0.94, lane) + 0.014 * wave + _rng.randf_range(-0.017, 0.017),
		launch_y) # 每批从甲板下方可见的花田选址。
	var top: float = _rng.randf_range(-0.17, -0.05) # 弹头始终向上飞出画面。
	launch.origin_uv = start
	launch.flower_site = _backdrop.pin_flower_site(site_from_uv * start)
	var outlet: float = lerpf(0.789, 0.632, launch.depth) + 0.26 * (launch_y - 0.87) # 云口处接住最先可见的暖焰，近层更低。
	launch.cloud_lift_uv = maxf(0.0, start.y - outlet) if launch.phase_two else 0.0
	launch.rise_uv = start.y - top - launch.cloud_lift_uv
	var travel_seconds: float = _rng.randf_range(0.91, 1.13) if launch.cloud_front \
		else _rng.randf_range(1.57, Timeline.SKY_LONGEST_FLIGHT) # 远近两档的爬升速度明显分离。
	launch.duration = travel_seconds
	var jitter: float = _rng.randf_range(0.0, Timeline.SKY_JITTER) # 延用同一随机流和每批最大时间窗。
	var offset: float = lane * Timeline.SKY_LATERAL_GAP + jitter # 一阶段保持原有队列节拍。
	if launch.phase_two:
		var interval: float = (Timeline.SKY_LATERAL_GAP + Timeline.SKY_JITTER) / wave_size # 每发各占一个不重叠的起飞窗口。
		offset = (float(slot) + 0.13 + 0.20 * jitter / Timeline.SKY_JITTER) * interval
	launch.ignition_at = seconds + Timeline.SKY_FIRST + wave * Timeline.SKY_WAVE_GAP + offset
	launch.major = slot == 1 + (wave * 3) % (wave_size - 2) # 每批突出一个领弹，所有二阶段弹体各自有发射声。
	launch.sound_at = launch.ignition_at + 0.145 + 0.14 * launch.depth if launch.major else INF
	if launch.phase_two:
		launch.sound_at = launch.ignition_at + lerpf(0.027, 0.064, launch.depth)
	launch.swirl = _rng.randf_range(0.0, TAU)


## 以 [param index]、[param count] 和 [param seconds] 为 [param launch] 预置小型远端齐射。
func _set_small_launch(launch: Visuals.Launch, index: int, count: int, seconds: float) -> void:
	var layout: Vector3 = FLEET[index] # 原舰队附近少量翘升，不占云前层。
	var bend: float = _rng.randf_range(-0.83, 0.96) # 普通指天的水平力道。
	var cadence: float = 0.410 / float(count - 1) if launch.phase_two else 0.096 # 保留小齐射节奏。
	launch.cloud_front = false
	launch.major = true
	launch.depth = layout.z
	launch.origin_uv = Vector2(layout.x, layout.y) + Vector2(_rng.randf_range(-0.008, 0.008), _rng.randf_range(-0.022, 0.022))
	launch.cloud_lift_uv = 0.0
	launch.velocity = Vector2(28.0 * bend, -lerpf(191.0, 134.0, layout.z))
	launch.acceleration = Vector2(169.0 * bend, -lerpf(830.0, 640.0, layout.z))
	launch.duration = lerpf(0.64, 0.76, layout.z)
	launch.ignition_at = seconds + 0.086 + cadence * index + _rng.randf_range(-0.006, 0.009)
	launch.sound_at = launch.ignition_at + lerpf(0.055, 0.220, layout.z) if count <= 3 or index % 2 == 0 else INF


## 跟随 [param seconds] 驱动弹群。[param wind_world] 推动尾迹，[param step] 为本帧战斗秒。
func update_frame(seconds: float, wind_world: Vector2, step: float) -> void:
	if _pending_count == 0:
		return
	_seconds = seconds
	_wind_world = wind_world
	var viewport: Viewport = get_viewport() # 与发射时使用同一画布体系。
	var view: Rect2 = viewport.get_visible_rect() # 世界锚点在实际可见画幅内的位置。
	var backdrop_to_view: Transform2D = _backdrop_to_view(viewport) # 本帧相机姿态下的花田变换。
	var collect_light: bool = _accept_light_sources and _light_field != null # 一阶段及普通指天不取光场。
	var wind_uv := Vector2.ZERO # 云海余辉只跟随低幅度的视口风。
	if collect_light:
		_light_field.begin_frame(view.size.x / maxf(1.0, view.size.y))
		wind_uv = _visible_wind(viewport) / view.size.max(Vector2.ONE)
	var view_to_world: Transform2D = (viewport.get_global_canvas_transform() * viewport.get_canvas_transform()).affine_inverse() # 复用本帧的发射口到声场换算。
	var audio_ready: bool = is_instance_valid(_audio) # 退出时无声场可提交。
	var audible: Visuals.Launch # 一阶段和普通指天仍保留最近的短冲击。
	for launch: Visuals.Launch in _launches: # 过期后回到池中，后续帧不计算路径。
		if not launch.active:
			continue
		if launch.is_expired(seconds):
			launch.active = false
			_pending_count -= 1
			continue
		if launch.support and seconds >= launch.ignition_at:
			var screen: Vector2 = backdrop_to_view * _backdrop.project_flower_site(launch.flower_site) # 尾迹起点和当帧花田一起移动。
			launch.origin_uv = (screen - view.position) / view.size
			if collect_light and launch.phase_two:
				var age: float = seconds - launch.ignition_at # 保持光源、核心和原远弹共用点火时间。
				launch.ignition_energy = LightField.response(age, step, launch.depth, launch.major)
				if launch.ignition_energy != Vector3.ZERO:
					_light_field.add_source(launch.origin_uv, launch.ignition_uv(), launch.depth,
						launch.ignition_energy, age, wind_uv)
		if seconds >= launch.sound_at:
			if audio_ready and seconds - launch.sound_at <= AUDIO_GRACE:
				if launch.support and launch.phase_two:
					var mouth: Vector2 = view.position + launch.ignition_uv() * view.size # 发射声留在云口，避免追着升空目标漂移。
					_audio.play_sky_duke_launch(view_to_world * mouth, launch.depth, sin(launch.swirl) * 0.032, launch.major)
				elif audible == null or launch.depth < audible.depth:
					audible = launch
			launch.sound_at = INF
	if audible != null:
		_play_launch(audible)
	if collect_light and _pending_count == 0:
		clear_air_support_light() # 跳过整段齐射后不再留下无人推进的余辉。
	elif collect_light:
		var display_step: float = step / maxf(0.001, Engine.time_scale) # 播放倍速只推动发射，大片光照按显示秒软化。
		_field_visible = _light_field.finish_frame(display_step)
		_backdrop.set_air_support_light(_light_field.texture if _field_visible else null)
	_queue_layers()

## [param viewport] 的背景画布变换，使发射点与花田和云的相机移动一致。
func _backdrop_to_view(viewport: Viewport) -> Transform2D:
	return viewport.get_global_canvas_transform() * _backdrop.get_global_transform_with_canvas()

## 将 [param viewport] 当前的世界风量转换为实际视口像素每秒。
func _visible_wind(viewport: Viewport) -> Vector2:
	return (viewport.get_global_canvas_transform() * viewport.get_canvas_transform()).basis_xform(_wind_world).limit_length(180.0)

## 返回当前可以供船体和平台反射使用的光场。
func current_air_support_light() -> LightField:
	return _light_field if _field_visible else null

## 交还天光并清掉所有点火能量，保留已在空中自然散去的装饰弹道。
func clear_air_support_light() -> void:
	_accept_light_sources = false
	_field_visible = false
	if _light_field != null:
		_light_field.clear()
	if is_instance_valid(_backdrop):
		_backdrop.set_air_support_light(null)
	for launch: Visuals.Launch in _launches: # 阻止未结束的局部点火继续提亮云海。
		launch.ignition_energy = Vector3.ZERO


## 返回本场待播放与仍需绘制的发射槽总数。
func active_count() -> int:
	return _pending_count


## 返回 [param seconds] 时背景的云影权重，升空的几批尾流经过时短暂盖过云带。
func cloud_cover(seconds: float) -> float:
	var age: float = seconds - _support_issued # 点火曝光后再过渡到短时压暗。
	return 0.61 * smoothstep(0.16, 0.55, age) * (1.0 - smoothstep(1.65, 2.82, age))


## 关卡退出后同步停止两个画层，短声由现有局内音频池回收。
func clear() -> void:
	for launch: Visuals.Launch in _launches: # 保留容量并清完所有尚未点火的记录。
		launch.active = false
	_pending_count = 0
	_support_issued = -INF
	if is_instance_valid(_audio):
		_audio.stop_sky_duke_launch_audio()
	clear_air_support_light()
	_queue_layers()


## 隶属背景的云前画笔与本次演出一同回收。
func _exit_tree() -> void:
	clear_air_support_light()
	if is_instance_valid(_cloud_front) and not _cloud_front.is_queued_for_deletion():
		_cloud_front.hide()
		_cloud_front.queue_free()


## 同时刷新云后与云前的画笔。清场后再清空已提交的显示内容。
func _queue_layers() -> void:
	queue_redraw()
	if is_instance_valid(_cloud_front):
		_cloud_front.queue_redraw()


## 云后画层只承载较远的点火、烟线与弹头。
func _draw() -> void:
	_draw_layer(self, false)


## 将 [param cloud_front] 指定的云深层绘入 [param canvas]。
func _draw_layer(canvas: Node2D, cloud_front: bool) -> void:
	if _pending_count == 0:
		return
	var viewport: Viewport = get_viewport() # 天空画布与战斗世界共用窗口。
	var view: Rect2 = viewport.get_visible_rect() # 不把设备黑边计入轨迹。
	var global_canvas: Transform2D = viewport.get_global_canvas_transform() # 相机震动和变焦使用实际画布变换。
	var to_sky: Transform2D = (global_canvas * canvas.get_global_transform_with_canvas()).affine_inverse() # 视口到当前云层画布。
	var view_units: float = minf(view.size.x / 1066.0, view.size.y / 600.0) # 用于远近尺寸和像素带宽。
	var wind: Vector2 = _visible_wind(viewport) # 尾烟只取风向和速度。
	canvas.draw_set_transform_matrix(to_sky)
	_visuals.begin_trails()
	for launch: Visuals.Launch in _launches: # 同一云深层合批提交所有烟迹。
		if launch.active and launch.cloud_front == cloud_front and _seconds >= launch.ignition_at:
			var age: float = _seconds - launch.ignition_at # 新喷口与较老的烟羽分开接受反光。
			var light := Vector2.ZERO # X 是上方新烟，Y 是低处烟羽，逐截面插值连续过渡。
			if _field_visible and launch.support and launch.phase_two:
				var head: Vector2 = launch.point_at(maxf(0.0, age - 0.06), view) # 从实际喷口附近取样。
				var plume: Vector2 = launch.point_at(maxf(0.0, age - 0.65), view) # 仍较靠近云海的烟羽收到不同的光。
				var near_light: Vector3 = _light_field.sample((head - view.position) / view.size) # 上端场强。
				var low_light: Vector3 = _light_field.sample((plume - view.position) / view.size) # 下端场强。
				light = Vector2(near_light.y * 0.78 + near_light.z * 0.32,
					low_light.y * 0.78 + low_light.z * 0.32)
			_visuals.append_trail(launch, view, view_units, wind, age, light)
	_visuals.flush_trails(canvas)
	for launch: Visuals.Launch in _launches: # 弹身画在烟迹前方，喷口与当前曲线切线共用同一位置。
		if launch.active and launch.cloud_front == cloud_front and _seconds >= launch.ignition_at:
			_visuals.draw_launch(canvas, launch, view, view_units, to_sky, wind, _seconds - launch.ignition_at)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## 把 [param launch] 可见的点火朝向转成场地的定位短声。
func _play_launch(launch: Visuals.Launch) -> void:
	var viewport: Viewport = get_viewport() # 使用实战虚拟听者的画布。
	var view: Rect2 = viewport.get_visible_rect() # 与弹身一致的视口比例。
	var screen_to_world: Transform2D = (viewport.get_global_canvas_transform() * viewport.get_canvas_transform()).affine_inverse() # 转回 3D 声场输入的世界位置。
	var age: float = _seconds - launch.ignition_at if launch.support else 0.0 # 破云后声音才抵达。
	var source: Vector2 = screen_to_world * launch.point_at(age, view) # 残响从当前实际云带发出。
	var gain: float = lerpf(-13.0, -20.0, launch.depth) if launch.support else lerpf(-16.0, -24.0, launch.depth) # 空袭队列声音重一些，留清晰主层。
	var pitch: float = lerpf(0.92, 0.72, launch.depth) if launch.support else lerpf(0.96, 0.78, launch.depth) # 远处收到更低频的气浪。
	var depth: float = 3.6 + 8.0 * launch.depth if launch.support else 4.0 + 9.0 * launch.depth # 原小规模齐射沿用原声像距离。
	_audio.play_at(LAUNCH_AUDIO, source, gain, pitch, &"sky_duke_far_launch", depth)
