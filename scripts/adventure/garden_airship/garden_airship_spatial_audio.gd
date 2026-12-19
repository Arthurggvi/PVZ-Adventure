## 花园飞艇独占的定位音效入口，负责实际战斗画布投影与局内音频池。
class_name GardenAirshipSpatialAudio
extends Node3D

## 可见战斗画布到虚拟听者的映射及原生音效标尺。
const Space := preload("res://scripts/adventure/garden_airship/garden_airship_audio_space.gd")
## 有保留槽的定位瞬态池。
const ShortPool := preload("res://scripts/adventure/garden_airship/garden_airship_short_audio_pool.gd")
## 跟随可见锚点的移动声源池。
const MovingPool := preload("res://scripts/adventure/garden_airship/garden_airship_moving_audio_pool.gd")
## 公爵的密集远射不会占用实际爆炸、攻击和预警的瞬态槽。
const DistantLaunches := preload("res://scripts/adventure/garden_airship/sky_duke/sky_duke_distant_launch_audio.gd")
## A11 单发直达音的源增益。同帧声部共同使用这份线性峰值额度。
const A11_IMPACT_GAIN_DB := -5.5
## 同帧最多为四个不同爆点保留声像。
const A11_IMPACT_VOICES := 4
## 紧接上一批爆炸时逐步释放预留的响度余量，单位微秒。
const A11_RECOVERY_USEC := 265000

## 整个关卡共用一个画布坐标采样。
var _space := Space.new()
## 花园飞艇中的瞬态声源。
var _short := ShortPool.new()
## 花园飞艇中的持续位置声源。
var _moving := MovingPool.new()
## SFX 总线可用并完成本局播放器初始化时置位。
var _pools_ready: bool = false
## 本关的私有监听视口与二阶段远射池。
var _audio_viewport: SubViewport
var _distant_launches: DistantLaunches
## 本局过程中同时占用的最大声源数，用于采集性能证据。
var _peak_voice_count: int = 0
## 等待本帧统一分配响度的 A11 世界爆点。
var _a11_pending := PackedVector2Array()
## 最近一批已提交的 A11 起爆时刻，负值表示未发过。
var _a11_last_usec: int = -1


## 创建音频专用监听视口。私有 World3D 使其它场景的监听器不参与本局混音。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	if AudioServer.get_bus_index(&"SFX") < 0:
		return
	var audio_viewport := SubViewport.new() # 仅用于 Godot 的原生 3D 音频混音，禁止渲染。
	audio_viewport.name = &"AudioSpace"
	audio_viewport.size = Vector2i(2, 2)
	audio_viewport.own_world_3d = true
	audio_viewport.disable_3d = true
	audio_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	audio_viewport.audio_listener_enable_3d = true
	add_child(audio_viewport)
	var camera := Camera3D.new() # 4.7.2 的 3D 音频先枚举活动相机；此节点仅用于登记监听视口。
	camera.cull_mask = 0
	audio_viewport.add_child(camera)
	camera.make_current()
	var listener := AudioListener3D.new() # 固定在音频空间原点并朝向 −Z。
	audio_viewport.add_child(listener)
	listener.make_current()
	_audio_viewport = audio_viewport
	_short.setup(audio_viewport)
	_moving.setup(audio_viewport)
	_pools_ready = true


## 场景离树时清除还在播放或等待接管的声音，监听视口随节点树退出。
func _exit_tree() -> void:
	set_process(false)
	_a11_pending.clear()
	stop_sky_duke_launch_audio()
	_distant_launches = null
	_audio_viewport = null
	_short.clear()
	_moving.clear()


## 用 [param stream] 在 [param world_position] 播放瞬态。该位置是可见锚点的战斗世界坐标。
## [param volume_db] 和 [param pitch] 是本次源增益和音高，[param family] 用于邻近合并。
## [param depth] 是额外虚拟纵深，[param priority] 大于零可占用关键瞬态保留槽。
func play_at(stream: AudioStream, world_position: Vector2, volume_db: float = 0.0,
		pitch: float = 1.0, family: StringName = &"attack", depth: float = 0.0, priority: int = 0) -> void:
	if not _can_play(stream, world_position, volume_db, pitch, depth):
		return
	_space.sample(get_viewport())
	var audio_position := _space.project(world_position, depth) # 一次性捕捉触发当帧位置。
	if audio_position.length_squared() >= Space.HEARING_RANGE * Space.HEARING_RANGE:
		return
	var spatial_gain: float = volume_db + Space.distance_gain_db(audio_position.length()) # 固定声在触发时锁定远近响度。
	if _short.play(stream, world_position, audio_position, spatial_gain, pitch, family, priority):
		_note_activity()


## 仅在苍穹公爵到二阶段或实际发起空袭时预热远射池。
func prepare_sky_duke_launch_audio() -> void:
	if _distant_launches == null and is_instance_valid(_audio_viewport):
		_distant_launches = DistantLaunches.new()
		_distant_launches.setup(_audio_viewport)


## 按 [param world_position] 的云口定位每枚背景导弹的远射声。
## [param depth] 给出归一化虚拟纵深，[param pitch_variation] 消除机械重复，[param leader] 是较突出的领弹。
func play_sky_duke_launch(world_position: Vector2, depth: float, pitch_variation: float, leader: bool) -> void:
	if _distant_launches == null or not can_process() or not world_position.is_finite():
		return
	_space.sample(get_viewport())
	var spatial: Vector3 = _space.project(world_position, 5.4 + 11.0 * depth) # 每发从自己的方向和距离抵达。
	if _distant_launches.play(spatial, depth, pitch_variation, leader):
		_note_activity()


## 支援结束或关卡卸载时回收已开始的发射声。
func stop_sky_duke_launch_audio() -> void:
	if _distant_launches != null:
		_distant_launches.stop_all()


## 在 [param world_position] 接收 A11 的 [param stream]，同一物理帧统一处理响度和声像。
func play_a11_impact(stream: AudioStream, world_position: Vector2) -> void:
	if not _can_play(stream, world_position, A11_IMPACT_GAIN_DB, 1.0, 0.0):
		return
	if _a11_pending.is_empty():
		_flush_a11_impacts.call_deferred(stream)
	_a11_pending.append(world_position)


## 将本帧 [param stream] 的多个爆点分配到现有短声部池。
func _flush_a11_impacts(stream: AudioStream) -> void:
	var positions: PackedVector2Array = _a11_pending # 清空队列后才提交播放，允许下一帧独立合批。
	_a11_pending = PackedVector2Array()
	if positions.is_empty() or not is_inside_tree() or not can_process():
		return
	var now: int = Time.get_ticks_usec() # 用真实播放秒数处理重叠，避免倍速延长声音让位。
	var recovery: float = 1.0 if _a11_last_usec < 0 else smoothstep(0.0, float(A11_RECOVERY_USEC), float(now - _a11_last_usec)) # 前一批的尾声仍占用余量。
	_a11_last_usec = now
	var voices: int = mini(positions.size(), A11_IMPACT_VOICES) # 密集命中时在队列中均匀保留不同声像。
	var gain_db: float = A11_IMPACT_GAIN_DB - linear_to_db(float(voices)) - 5.0 * (1.0 - recovery) # 同帧各声源共用一份线性增益。
	for index: int in voices: # 不开新总线，保留现有 SFX 音量、静音和空间标尺。
		var at: int = roundi(float(index * (positions.size() - 1)) / maxf(float(voices - 1), 1.0)) # 保留队列首尾的真实发声位置。
		var pitch: float = 1.0 if voices == 1 else lerpf(0.975, 1.025, float(index) / float(voices - 1)) # 轻微错开多发的金属尾音。
		play_at(stream, positions[at], gain_db, pitch, &"a11_impact", 0.1, 2)


## 续约 [param key] 对应的真实声源生命周期。每次更新提交 [param stream] 和实际 [param world_position]。
## [param volume_db] 与 [param pitch] 表达当前源状态，[param depth] 是额外虚拟纵深。
## [param doppler] 控制单路径径向多普勒，[param priority] 提高重要移动声音的选取权重。
## [param start_offset] 是分配新声部时的素材起点秒数；在已播放的声部上保持原进度。
## [param one_shot] 在同一租约只播放一次。[param allow_new] 为否时，已经退出的原身份不得重新占用槽位。
## 返回移动池的实际续约结果。
## 产生方停更、离场或调用 [method end_loop] 时，本池会淡出并释放声部。
func update_loop(key: int, stream: AudioStream, world_position: Vector2, volume_db: float,
		pitch: float = 1.0, depth: float = 0.0, doppler: bool = true, priority: int = 0,
		start_offset: float = 0.0, one_shot: bool = false, allow_new: bool = true) -> MovingPool.Lease:
	if stream == null:
		end_loop(key)
		return MovingPool.Lease.REJECTED
	if not _can_play(stream, world_position, volume_db, pitch, depth) or not is_finite(start_offset):
		return MovingPool.Lease.REJECTED
	_space.sample(get_viewport())
	var lease: MovingPool.Lease = _moving.update(key, stream, _space, world_position, volume_db, pitch, depth,
		doppler, priority, maxf(start_offset, 0.0), one_shot, allow_new) # 只有新获准的实际槽唤醒回收。
	if lease == MovingPool.Lease.STARTED:
		_note_activity()
	return lease


## 结束 [param key] 的生命周期，允许已开始的声音短淡出。
func end_loop(key: int) -> void:
	_moving.end(key)


## 返回当前活动的定位声源数，包括瞬态、持续与正在淡出的声音。
func get_active_voice_count() -> int:
	return _short.active_count() + _moving.active_count() + _sky_voice_count()


## 返回已预热的远射池活动量，普通关卡不做这次扫描。
func _sky_voice_count() -> int:
	return _distant_launches.active_count() if _distant_launches != null else 0


## 返回本局同时占用声源的峰值，包含瞬态和移动声源。
func get_peak_voice_count() -> int:
	return _peak_voice_count


## 按真实秒处理 [param delta] 内的音频淡变和生命周期；暂停时池跟随场景一同冻结。
func _process(delta: float) -> void:
	var step := minf(delta / maxf(Engine.time_scale, 0.01), 0.12) # 上限避免单次掉帧耗尽整段淡变。
	var active := _short.advance(step) + _moving.advance(step) + _sky_voice_count() # 声音结束后停止局内维护进程。
	_peak_voice_count = maxi(_peak_voice_count, active)
	if active == 0:
		set_process(false)


## 录入当前活动量，并唤醒有界的池维护。
func _note_activity() -> void:
	if not is_processing():
		set_process(true)
	_peak_voice_count = maxi(_peak_voice_count, get_active_voice_count())


## 确认 [param stream]、[param world_position]、[param volume_db]、[param pitch]、[param depth] 可安全提交给播放器。
func _can_play(stream: AudioStream, world_position: Vector2, volume_db: float, pitch: float, depth: float) -> bool:
	return _pools_ready and is_inside_tree() and can_process() and stream != null \
		and world_position.is_finite() and is_finite(volume_db) and is_finite(pitch) and pitch > 0.0 \
		and is_finite(depth)
