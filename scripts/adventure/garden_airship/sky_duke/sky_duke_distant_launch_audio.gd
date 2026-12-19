## 背景空袭的短声部。每次点火拥有自己的 3D 声像，独立于实弹和其他攻击的瞬态槽。
extends RefCounted

## 为快进时可能重叠的多批齐射预留并发声部。
const CAPACITY := 32
## 沿用关卡的 SFX 总线、空间标尺和播放器配置。
const Space := preload("res://scripts/adventure/garden_airship/garden_airship_audio_space.gd")
## NASA 发现号发射实录，逐发使用较短的喷流段。
const LAUNCH_SOUND: AudioStream = preload("res://assets/adventure/wonderland/battle/garden_airship/audio/sky_duke_distant_launch.wav")
## 每批领弹播放带完整衰减的持续推力段，和其余弹体使用同一个声部池。
const LEAD_SOUND: AudioStream = preload("res://assets/adventure/wonderland/battle/garden_airship/audio/sky_duke_distant_launch_lead.wav")

## 播放器固定在本关的私有监听视口下，整轮复用。
var _voices: Array[AudioStreamPlayer3D] = []


## 在 [param audio_viewport] 创建固定的短声部。只在二阶段实际需要时预热。
func setup(audio_viewport: Viewport) -> void:
	for index: int in CAPACITY: # 分配时初始化资源，发射时只修改现有播放器。
		var voice := Space.make_player() # 没有场景的特例总线或遮挡节点。
		voice.name = "DistantSkyLaunch%d" % index
		voice.stream = LAUNCH_SOUND
		audio_viewport.add_child(voice)
		_voices.append(voice)


## 在 [param position] 播放单枚导弹的远处发射声。[param depth] 为 0 至 1 的远近，
## [param pitch_variation] 是缓解同素材叠放的小幅音高偏移，[param leader] 突出每批一枚领弹。
## 返回是否立即播放。齐射在正常速度和快进时都使用独立的声部池。
func play(position: Vector3, depth: float, pitch_variation: float, leader: bool) -> bool:
	var available: AudioStreamPlayer3D # 本发使用的第一个闲置声部。
	var overlap := 0 # 当前仍占有混音余量的声部数。
	for voice: AudioStreamPlayer3D in _voices: # 池的容量与实际导弹数量无关。
		if voice.playing:
			overlap += 1
		elif available == null:
			available = voice
	if available == null:
		return false
	var crowd: float = maxf(1.0, float(overlap + 1) / 4.0) # 密集时按叠放能量平滑让出峰值余量。
	var gain: float = lerpf(-4.1, -8.8, depth) + (8.3 if leader else 0.0) # 提高每批领弹的推力和余音，普通发射仍按叠放量衰减。
	available.stream = LEAD_SOUND if leader else LAUNCH_SOUND
	available.position = position
	available.pitch_scale = lerpf(1.03, 0.88, depth) + pitch_variation
	available.attenuation_filter_cutoff_hz = minf(Space.filter_frequency(position), lerpf(5100.0, 2180.0, depth))
	available.volume_db = gain + Space.distance_gain_db(position.length()) - linear_to_db(sqrt(crowd))
	available.play()
	return true


## 返回仍在播放的短声部，用于局内声音预算统计。
func active_count() -> int:
	var playing := 0 # 包括正在自然收下去的短反射。
	for voice: AudioStreamPlayer3D in _voices: # 空闲槽不占活动声部。
		playing += int(voice.playing)
	return playing


## 结束本轮或离场时立即归还短声部。
func stop_all() -> void:
	for voice: AudioStreamPlayer3D in _voices: # 有界池中没有排队的旧触发。
		voice.stop()
