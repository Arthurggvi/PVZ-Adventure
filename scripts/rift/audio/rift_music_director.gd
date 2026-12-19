## 模式级同步播放器。所有声部只在入场起播一次；排程与淡变均读取解码时钟。
extends Node

## 纯配置，不静态引用音频资源。
const Mix := preload("res://scripts/rift/audio/rift_music_mix.gd")
## 专用子总线始终追加至现有总线之后。
const BUS := &"Rift Music"
## 唯一播放器及当前请求的编曲状态。
var player := AudioStreamPlayer.new()
## 语义状态立即接受，播放端可以等待下一个兼容强拍。
var state: StringName = &"lobby"
## 交还城镇时拒绝迟到请求。
var leaving := false
## 各解码器由一个同步流统一拉取。
var _score := AudioStreamSynchronized.new()
## 本模式独有的滤波器。
var _filter := AudioEffectLowPassFilter.new()
## 当前实际增益与排程关键帧，每帧只更新正在变化的声部。
var _gains := Vector4(1, 0, 0, 0)
## 当前插值起点的绝对音频时间及增益。
var _from_time := 0.0
## 上一排程点的线性电平。
var _from_gain := Vector4(1, 0, 0, 0)
## 未来关键帧按解码时间排好序，后来的业务目标替换整组。
var _keys: Array[Dictionary] = []
## 截止频率动画使用真实时间且只在换状态时创建。
var _filter_tween: Tween
## 最近一次重击所在的音频时间，秒。
var _impact := -10.0
## 交响包缺失时，三条核心声部仍接管整个模式。
var _has_orchestra := false

## 只由 SoundManager 为正式 Rift 创建；返回 false 表示音频缺失，玩法照常。
## [param paused] 继承在异步加载期间已发生的失焦或后台状态。
func start_session(paused: bool = false) -> bool:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	_score.stream_count = Mix.STEMS.size()
	for i: int in Mix.STEMS.size(): # 每轨只持有压缩分组，交给 Vorbis 边播边解。
		var path := "res://assets/rift/audio/%s.ogg" % Mix.STEMS[i] # 安装包内的压缩轨。
		var track := load(path) as AudioStreamOggVorbis if ResourceLoader.exists(path) else null # O 为可选装配。
		if track == null:
			if i == 3: continue
			return false
		if i == 3: _has_orchestra = true
		track.loop = true
		_score.set_sync_stream(i, track)
		_score.set_sync_stream_volume(i, linear_to_db(_gains[i]))
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1 # 既有 Bus 枚举及环境总线保持其顺序。
	AudioServer.set_bus_name(index, BUS)
	AudioServer.set_bus_send(index, &"BGM")
	AudioServer.set_bus_volume_db(index, Mix.LOUDNESS_DB)
	_filter.cutoff_hz = 2600.0
	AudioServer.add_bus_effect(index, _filter)
	player.bus = BUS
	player.stream = _score
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.play()
	player.stream_paused = paused
	return true

## 返回连续的音频秒；包含已完整播放的循环数，暂停期间时钟冻结。
func music_time() -> float:
	if not player.has_stream_playback(): return 0.0
	var playback := player.get_stream_playback() # 所有轨共用一次拉取位置。
	return playback.get_loop_count() * Mix.PERIOD + playback.get_playback_position()

## [param target] 来自已确认的业务事件；快速重选从当前实际增益继续。
func request(target: StringName) -> void:
	if target == &"boss" and not _has_orchestra: target = &"battle"
	if leaving or target == state or not Mix.GAINS.has(target): return
	var now := music_time() # 不受暂停树、帧率和 2x 影响。
	_advance(now)
	_keys.clear()
	_from_gain = _gains
	_from_time = now
	state = target
	var gain: Vector4 = Mix.GAINS[target] # 最终调度点。
	if target == &"boss" and _gains.w > 0.0:
		# 战果退桥尚未收完又接到真实登场时，直接从鼓/交响电平回升，避免两种满编叠播。
		_key(now + 8.0 * Mix.BEAT, gain, true)
	elif target == &"boss":
		# 第一或第五小节进入；留足一小节鼓桥，再用两小节缓慢展开交响。
		var entry := ceilf((now + 4.0 * Mix.BEAT + .24) / (16.0 * Mix.BEAT)) * 16.0 * Mix.BEAT
		_key(now + .24, Mix.GAINS[&"battle"])
		_key(entry - 4.0 * Mix.BEAT, Mix.GAINS[&"battle"])
		_key(entry, Mix.BRIDGE, true)
		_key(entry + 8.0 * Mix.BEAT, gain, true)
	elif _gains.w > .001:
		# 战果立刻撤下高潮；最近一拍落回母题，游戏不等待音乐。
		var beat := ceilf((now + .34) / Mix.BEAT) * Mix.BEAT
		_key(now + .32, Mix.BRIDGE, true)
		_key(beat, Mix.BRIDGE)
		_key(beat + .18, gain)
	elif target == &"battle":
		var beat := ceilf(now / Mix.BEAT) * Mix.BEAT # 阵容和宿主均已提交。
		_key(beat, _gains)
		_key(beat + .18, gain)
	else:
		_key(now + .24, gain)
	var cutoff := 2600.0 if target == &"lobby" else (5400.0 if target == &"event" else 20500.0) # 大厅和事件的专用低通截止频率，Hz。
	if _filter_tween != null: _filter_tween.kill()
	_filter_tween = create_tween().set_ignore_time_scale(true)
	_filter_tween.tween_property(_filter, "cutoff_hz", cutoff, .26)

## [param time] 为目标音频秒；[param gain] 为线性电平，[param gentle] 令两端斜率为零。
func _key(time: float, gain: Vector4, gentle: bool = false) -> void:
	_keys.append({"time": time, "gain": gain, "gentle": gentle})

## [param now] 是本次解码位置。掉帧时按时间消费所有越过的排程点。
func _advance(now: float) -> void:
	if _keys.is_empty(): return
	while not _keys.is_empty() and now >= float(_keys[0].time):
		var reached: Dictionary = _keys.pop_front() # 成为下一段新的插值起点。
		_from_time = reached.time
		_from_gain = reached.gain
	var result := _from_gain # 最后一个点过后保持其增益。
	if not _keys.is_empty():
		var next: Dictionary = _keys.front() # 正常与快速重选均使用线性互补增益。
		var fraction := clampf((now - _from_time) / maxf(.00001, next.time - _from_time), 0, 1) # 在真实拍点间插值。
		if next.gentle: fraction = smoothstep(0.0, 1.0, fraction)
		result = _from_gain.lerp(next.gain, fraction)
	for i: int in 4: # 单独调同步流的混音系数，不操作播放位置。
		if _gains[i] != result[i]: _score.set_sync_stream_volume(i, linear_to_db(result[i]))
	_gains = result

## 只接受真实重击；相邻的材质层合并。
func impact() -> void:
	var now := music_time() # 限制低音瞬态的重新触发频率。
	if not leaving and now - _impact > .25: _impact = now

## [param _delta] 不参与节拍计算；同一音频位置也驱动 3 dB 闪避包络。
func _process(_delta: float) -> void:
	if player.stream_paused or leaving or (_keys.is_empty() and _impact < 0): return
	var now := music_time() # 包络在最后一次更新后复位，无限循环期间不轮询。
	_advance(now)
	if _impact >= 0:
		var age := maxf(0, now - _impact) # 30 ms 下压、180 ms 恢复。
		player.volume_db = -3.0 * (minf(1, age/.03) if age < .03 else maxf(0, 1-(age-.03)/.18))
		if age >= .21: _impact = -10.0

## 模式退出时立即释放专用总线，其余总线按名字路由。
func _exit_tree() -> void:
	player.stop()
	player.stream = null
	var index := AudioServer.get_bus_index(BUS) # 环境总线可能已释放，按名字重新索引。
	if index >= 0: AudioServer.remove_bus(index)
