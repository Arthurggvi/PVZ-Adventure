## 不日城画外新闻机。旋翼、尾桨与涡轮在同一条原创无缝声源中保持相位，随飞行位置改变声像和空气吸收。
extends Node

## 八秒四桨旋翼循环，单声道物理声源在最后的本场总线上进行立体声定位。
const ROTOR: AudioStream = preload("res://assets/adventure/midnight_city/cinema/news_rotor.ogg")
## 主战斗镜头听点在车台靠近观众的一侧，单位为世界像素。
const LISTENER: Vector2 = Vector2(710.0, 570.0)

## 只有一架新闻机，整场只持有一个播放器。
var _voice: AudioStreamPlayer
## 独占的旋翼混音分组，最终送往用户的SFX音量滑杆。
var _bus: StringName
## 仅作用于机声的空气吸收低通；不触碰豌豆、打击音和音乐。
var _filter: AudioEffectLowPassFilter
## 单声道声源在最后一级左右移动，保留同侧建筑的方位感。
var _panner: AudioEffectPanner
## 当前线性增益，低至听觉阈值后停止解码。
var _gain: float = 0.0
## 上次与听点的投影距离，用来判断接近或远离。
var _last_range: float = -1.0


## 服从场景树暂停，等飞行节目确实开始后才建立专属音频通道。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## [param ground] 为飞行器在道路上的世界投影，[param intensity] 为0至1的入场包络，[param seconds] 为去除战斗倍速的连续步长。
## 静音时停止唯一声源，重新抵达则由远处淡入；同一航程不重启八秒旋翼循环。
func set_flight(ground: Vector2, intensity: float, seconds: float) -> void:
	if seconds <= 0.0 or not ground.is_finite():
		return
	var power: float = clampf(intensity, 0.0, 1.0) # 情节音量独立于可选画面特效。
	if power <= 0.0 and _gain == 0.0:
		return
	if _voice == null:
		_build_channel()
	var step: float = minf(seconds, 0.15) # 切回窗口时保留惯性，避免长帧突然跳声。
	var displacement: Vector2 = (ground - LISTENER) * Vector2(1.0, 0.80) # 地面的纵向距离按路面投影视角折算。
	var distance: float = displacement.length() # 到听点的平面距离，空中高度由近场最小衰减保留。
	var near: float = 1.0 - smoothstep(80.0, 790.0, distance) # 到正上方保留旋翼高频，飞离街口则听见低频先到。
	var gain_target: float = power * lerpf(0.16, 0.86, near) # 远机与过顶机自然有约15dB的距离差。
	var smooth_mix: float = 1.0 - exp(-step * 3.4) # 转向和滤波的时间常数约0.30秒。
	_gain = lerpf(_gain, gain_target, 1.0 - exp(-step * (2.3 if gain_target > _gain else 3.2)))
	if power <= 0.0 and _gain < 0.001:
		_voice.stop()
		_gain = 0.0
		_last_range = -1.0
		return
	var pan_target: float = clampf(displacement.x / 690.0, -0.90, 0.90) # 两端保留少量对侧信号，声源不会贴死某个喇叭。
	var cutoff: float = exp(lerpf(log(880.0), log(7300.0), near * (0.68 + 0.32 * power))) # 远处传播先损失涡轮与叶尖高频。
	var radial_speed: float = 0.0 if _last_range < 0.0 else (_last_range - distance) / step # 向听者飞来为正，调速只影响声源，不改变游戏时钟。
	var pitch: float = 0.98 + 0.025 * near + clampf(radial_speed * 0.00016, -0.045, 0.045) # 过顶时短暂升调，离开时回落。
	_last_range = distance
	if not _voice.playing:
		_panner.pan = pan_target
		_filter.cutoff_hz = cutoff
		_voice.pitch_scale = pitch
	else:
		_panner.pan = lerpf(_panner.pan, pan_target, smooth_mix)
		_filter.cutoff_hz = lerpf(_filter.cutoff_hz, cutoff, smooth_mix)
		_voice.pitch_scale = lerpf(_voice.pitch_scale, pitch, smooth_mix)
	_voice.volume_db = -5.0 + linear_to_db(maxf(0.0001, _gain))
	if not _voice.playing:
		_voice.play()


## 建立一组只属于当前战场的滤波、立体声定位及SFX回送，不改变公共音效总线。
func _build_channel() -> void:
	_bus = StringName("MidnightRotor_%s" % get_instance_id())
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1 # 新分组位于队尾，只用名字在退出时查找。
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_send(index, &"SFX")
	_filter = AudioEffectLowPassFilter.new()
	_filter.db = AudioEffectFilter.FILTER_12DB
	_filter.resonance = 0.5
	_panner = AudioEffectPanner.new()
	AudioServer.add_bus_effect(index, _filter)
	AudioServer.add_bus_effect(index, _panner)
	_voice = AudioStreamPlayer.new()
	_voice.name = "OffscreenRotor"
	_voice.stream = ROTOR
	_voice.bus = _bus
	_voice.volume_db = -80.0
	add_child(_voice)


## 关卡退场立即停止机声，移除仅本实例持有的混音分组；其它场景和总音量保持原有状态。
func _exit_tree() -> void:
	if _voice == null:
		return
	_voice.stop()
	var index: int = AudioServer.get_bus_index(_bus) # 场景重叠退出时只归还本组。
	if index >= 0:
		AudioServer.remove_bus(index)
