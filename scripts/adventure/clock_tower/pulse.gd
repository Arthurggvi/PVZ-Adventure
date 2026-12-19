## 以一秒一拍的音乐校准机械时间。引擎帧时钟持续运行，仅缓慢修正音频设备与画面之间的相差。
extends RefCounted

## 当前设备的播放延迟在开曲时采一次，避免逐帧向驱动查询。
var latency := 0.
## 真机以驱动混音进度为准。没有扬声器时只消除一次起拍误差，然后严格使用固定步长。
var measured := false
## 尚未补齐的零拍相位，单位秒；选卡的持续时间通常含有小数拍。
var onset := .0
## 一秒内允许调整的最大拍差。与战斗进度使用同一上限。
const SLEW := .116
## 当前音乐播放器只借用到本场结束。
var player: AudioStreamPlayer

## [param source] 为本阶段的音乐。[param dial] 为零拍开曲时的表盘秒数，随观景游标启动时保持默认零值。
func follow(source: AudioStreamPlayer, dial := .0) -> void:
	player = source
	measured = AudioServer.get_driver_name()!="Dummy"
	if measured:
		latency = AudioServer.get_output_latency()
	else:
		onset = wrapf(-dial,-.5,.5)

## [param time] 为累计秒拍，[param delta] 为去除战斗速度后的帧间隔。
## 对齐最近整数拍，忽略已循环的小节数。任一时刻即使音轨中止也不会倒放。
func step(time: float, delta: float) -> float:
	var next := time+delta # 秒轮始终正向。
	if not is_instance_valid(player) or not player.playing or player.stream_paused:
		return next
	if not measured:
		var travel := clampf(onset,-SLEW*delta,SLEW*delta) # 与战斗秒轮抵消同一段选卡时间，不能引入固定偏移。
		onset -= travel
		return next+travel
	var heard := player.get_playback_position()+AudioServer.get_time_since_last_mix()-latency # 扬声器当前秒数。
	var error := wrapf(heard-next,-.5,.5) # 两首曲目的循环区均为整数秒。
	return next+clampf(error*minf(3.2*delta,1.),-SLEW*delta,SLEW*delta)
