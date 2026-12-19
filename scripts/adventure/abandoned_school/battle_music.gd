## 用原曲的单个解码器驱动本场 BGM。实时混音只在进入战斗后占用缓冲区。
extends Node

## 收音机在解码与现有 BGM 播放器之间处理样本。
const Radio := preload("res://scripts/adventure/abandoned_school/radio.gd")
## 缓冲目标为音频秒；覆盖正常渲染抖动，同时限制走片到声音变化的延迟。
const QUEUED_SECONDS := 0.115

## 来自走片时钟的湿声比例，0 为胶片原声，1 为黑白收音机。
var radio_mix := 1.0
## 当前阶段原曲，用于相同曲目的续播判断及响度校准。
var _source: AudioStream
## 唯一的原曲解码游标，含原资源的循环起点。
var _decoder: AudioStreamPlayback
## 此实例持有的输出流；校准、暂停、淡化仍由 SoundManager 管理。
var _output: AudioStreamGenerator
## 引擎音频线程读取的环形缓冲。
var _playback: AudioStreamGeneratorPlayback
## 空闲帧超过该值时补充音频，单位为输出采样帧。
var _refill_above := 0
## 同一解码流中的干湿混音器。
var _radio: Radio

## 选卡期间不解码曲目。
func _ready() -> void:
	set_process(false)


## [param stream] 为本阶段的循环曲。只有曲目变化或实际停止才建立新解码游标。
func play(stream: AudioStream) -> void:
	var player := SoundManager.bgm_play # 仍由全局门面处理音量、选曲和暂停。
	if stream == _source and player.stream == _output and player.playing:
		return
	_release()
	var decoder := stream.instantiate_playback() # 使用导入资源的原生解码和循环行为。
	if decoder == null:
		SoundManager.play_bgm_if_changed(stream)
		return
	var rate := AudioServer.get_mix_rate() # 原生解码输出与设备混音速率匹配。
	var output := AudioStreamGenerator.new() # 一次播放同时承载原曲和收音机效果。
	output.mix_rate = rate
	output.buffer_length = QUEUED_SECONDS * 1.6
	SoundManager.play_bgm(stream, output)
	if player.stream != output:
		return # 当前音乐所有权可能已被结算等流程接管。
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback # 原生环形缓冲的写入端。
	if playback == null:
		SoundManager.play_bgm_if_changed(stream)
		return
	_source = stream
	_decoder = decoder
	_output = output
	_playback = playback
	_refill_above = _playback.get_frames_available() - roundi(rate * QUEUED_SECONDS)
	_radio = Radio.new(rate, radio_mix)
	_decoder.start(0.0)
	_feed()
	set_process(true)


## 每帧补足固定水位，暂停期间由节点和原有播放器共同停止推进。
func _process(_delta: float) -> void:
	var player := SoundManager.bgm_play # 选卡、战果或其它场景可以先接管此播放器。
	if player.stream != _output or not player.playing:
		_release()
	elif not player.stream_paused:
		_feed()


## 仅解码本次可写入的部分。每组包含完整的降采样窗口。
func _feed() -> void:
	var frames := _playback.get_frames_available() - _refill_above # 需要追加的设备采样帧。
	frames -= posmod(frames, Radio.DECIMATION)
	if frames <= 0:
		return
	var pcm := _decoder.mix_audio(1.0, frames) # 原曲进度仅在此处前移，与走片无关。
	_radio.render(pcm, radio_mix)
	_playback.push_buffer(pcm)


## 停止本场的解码和播放，允许全局门面已切到其它音乐。
func _release() -> void:
	set_process(false)
	if _output != null and is_instance_valid(SoundManager.bgm_play) and SoundManager.bgm_play.stream == _output:
		SoundManager.bgm_play.stop()
		SoundManager.bgm_play.stream = null
	if _decoder != null:
		_decoder.stop()
	_source = null
	_decoder = null
	_output = null
	_playback = null
	_radio = null


## 切场和重开都会退出当前音乐渲染器。
func _exit_tree() -> void:
	_release()
