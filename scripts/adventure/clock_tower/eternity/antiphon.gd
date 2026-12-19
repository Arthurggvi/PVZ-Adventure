## 圣堂里经过塔壁二次传回的声音。原始声源仍在场景内移动，建筑回声和低频保留整幅立体声。
extends Node

## 飞掠越到最后，越接近承台。每对有独立的风口和滑音。
const WAKE := [
	preload("res://assets/adventure/clock_tower/audio/wake_a.ogg"),
	preload("res://assets/adventure/clock_tower/audio/wake_b.ogg"),
	preload("res://assets/adventure/clock_tower/audio/wake_c.ogg")
]
## 井风由实际坠速调度。循环首尾在素材中交叠，停表时独立淡出。
const AIR := preload("res://assets/adventure/clock_tower/audio/well_wind.ogg")
## 蓄力录音里距离松手的秒数。快进只缩短起音，保留真实的音高和收尾。
const PRELUDE := {&"summons":1.,&"coil":.694,&"gather":.991}
## 动作、远声、电平、原曲让位分贝和恢复时长（秒）。局部碰撞只占一个短空隙。
const REPLIES := {
	&"lock":[preload("res://assets/adventure/clock_tower/audio/last_tooth.ogg"),-3.1, .0, .0],
	&"numen":[preload("res://assets/adventure/clock_tower/audio/decree.ogg"),-.7, 11.1, 1.98],
	&"summons":[preload("res://assets/adventure/clock_tower/audio/summons.ogg"),-4.2, 4.67, 1.29],
	&"bell_a":[preload("res://assets/adventure/clock_tower/audio/abutment_left.ogg"),-.6, 7.82, 1.28],
	&"bell_b":[preload("res://assets/adventure/clock_tower/audio/abutment_right.ogg"),.0, 9.14, 1.77],
	&"coil":[preload("res://assets/adventure/clock_tower/audio/inhale.ogg"),-2.82, 5.11, .91],
	&"ascend":[preload("res://assets/adventure/clock_tower/audio/lift_off.ogg"),-.3, 6.84, 1.34],
	&"wake":[WAKE[0],-.64, 4.67, 1.083],
	&"moor":[preload("res://assets/adventure/clock_tower/audio/mantle.ogg"),-1.78, 4.52, 1.19],
	&"break":[preload("res://assets/adventure/clock_tower/audio/vault_crack.ogg"),1.16, 8.92, 2.13],
	&"pier":[preload("res://assets/adventure/clock_tower/audio/pier.ogg"),-1.21, 3.62, .719],
	&"shutter":[preload("res://assets/adventure/clock_tower/audio/deadbolt.ogg"),-4.73, 5.74, 1.064],
	&"plunge":[preload("res://assets/adventure/clock_tower/audio/cable_snap.ogg"),.33, 10.41, 2.86],
	&"rewind":[preload("res://assets/adventure/clock_tower/audio/remand.ogg"),-1.54, 8.91, 1.86],
	&"gather":[preload("res://assets/adventure/clock_tower/audio/gather.ogg"),-4.28, 5.11, 1.34],
	&"rays":[preload("res://assets/adventure/clock_tower/audio/three_voices.ogg"),-2.36, 6.41, 4.33],
	&"fracture":[preload("res://assets/adventure/clock_tower/audio/splinter.ogg"),-8.24, .0, .0],
	&"finale":[preload("res://assets/adventure/clock_tower/audio/release.ogg"),-2.34, .0, .0]
}
## 只供本局使用的受限总线。离开钟楼即归还，不改玩家的音乐、UI 或音效推子。
var bus := &""
## 独立的远场声部，开门时先准备好，不在第二阶段同时创建播放器。
var choir: Array[AudioStreamPlayer] = []
## 贴着下降井壁的底风。
var air: AudioStreamPlayer
## 下次飞掠在三对羽中的编号，不消耗关卡随机数。
var passage := 0
## 岩块落入同一时间窗时只保留一次低频，下一簇轻微改变落点音高。
var collapse := 0
## 每个持续声部自己的乐曲让位量、计时和释放时长，重叠时取峰值。
var holds := PackedVector3Array()
## 切断圣堂回音时只影响当时在唱的声音。
var tails: Dictionary[AudioStreamPlayer,Vector2] = {}
## 正在蓄力的播放头。快进在动作中途改变时由真实的松手时刻接管。
var intake: AudioStreamPlayer
## 蓄力截去的开头需要短淡入，避免从波腹启动。
var attack := -1.
## 截取开始后的目标线性幅度。
var gain := .0
## 合唱随圣光收束，不能因中途快进拖到下一招。
var rays: AudioStreamPlayer
## 跟随四秒追光进度的音乐让位分贝。
var sung := .0
## 当前音乐让位的分贝数，始终相对于当前音乐自己的起始电平。
var shelter := .0
## 是否已进入最终停表。停止新发风声，现有声部可自然收尾。
var ended := false

## [param gallery] 复用本战斗机件总线的侧链；空间总线不可用时同样走玩家 SFX 开关。
func mount(gallery: StringName) -> void:
	if bus!=&"":
		return
	var slot := AudioServer.bus_count # 总线要在接收它的机件总线右侧。
	bus = StringName("ClockChoir_%d"%get_instance_id())
	AudioServer.add_bus()
	AudioServer.set_bus_name(slot,bus)
	AudioServer.set_bus_send(slot,gallery if AudioServer.get_bus_index(gallery)>=0 else &"SFX")
	var ceiling := AudioEffectHardLimiter.new() # 大钟、裂缆与近声叠在一起时保留混音余量。
	ceiling.ceiling_db = -3.93
	ceiling.release = .119
	AudioServer.add_bus_effect(slot,ceiling)
	for i: int in range(9): # 最后一席是井风，其他位置容纳跨小节的钟尾。
		var part := AudioStreamPlayer.new() # 保留实录内部的声像，不再乘一次与听者的距离。
		part.bus = bus
		add_child(part)
		if i<8:
			choir.append(part)
		else:
			air = part
			air.stream = AIR

## 优先选择完全释放的声部。二倍速连击时才会取最接近结束的尾音。
func _seat() -> AudioStreamPlayer:
	var candidate := choir.front() as AudioStreamPlayer # 所有位置繁忙时淡出最长的钟尾已经接近底噪。
	var remaining := INF # 上一段余音尚未结束的真实秒数。
	for part: AudioStreamPlayer in choir: # 与十个近场机件和行尸播放器相互独立。
		if not part.playing:
			return part
		var left := (part.stream.get_length()-part.get_playback_position())/part.pitch_scale # 真实尾长。
		if left<remaining:
			candidate = part
			remaining = left
	return candidate

## [param cue] 为同一个受力事件的名字。改变连续动作的采样与电平，不改变出招时刻。
func answer(cue: StringName) -> void:
	if bus==&"" or not REPLIES.has(cue) or (ended and cue!=&"finale"):
		return
	if cue in [&"ascend",&"bell_a",&"rays"] and is_instance_valid(intake):
		if intake.playing:
			tails[intake] = Vector2(1.,intake.volume_linear)
		intake = null
		attack = -1.
	var spec: Array = REPLIES[cue] # 声部与让位使用同一包络起点。
	var part := _seat() # 每个应答独占播放头，长音和近击可以重叠。
	if part==rays:
		rays = null
	if part==intake:
		intake = null
		attack = -1.
	tails.erase(part)
	part.stream = spec[0]
	part.volume_db = float(spec[1])
	part.pitch_scale = 1.
	if cue==&"coil":
		passage = 0
	elif cue==&"wake":
		part.stream = WAKE[mini(passage/2,2)]
		part.pitch_scale = 1.017 if passage%2==0 else .968
		part.volume_db += -.753+.296*mini(passage,5)
		passage += 1
	elif cue==&"shutter":
		part.pitch_scale = .861 # 近处响起卡簧后，外筒以较低的频率共振。
	elif cue==&"pier":
		part.pitch_scale = [1.052,.938,1.119,.891][collapse%4]
		collapse += 1
	var offset := .0 # 反向吸气的尾端必须紧挨落点，即使在二倍速也不变成尖叫。
	if PRELUDE.has(cue):
		intake = part
		offset = float(PRELUDE[cue])*(1.-1./maxf(Engine.time_scale,1.))
		if offset>.001:
			attack = .0
			gain = part.volume_linear
			part.volume_linear = .0
	part.play(offset)
	if cue==&"rays":
		rays = part
		sung = float(spec[2])
	elif float(spec[2])>.0:
		holds.append(Vector3(float(spec[2]),.0,float(spec[3])))

## [param progress] 是实际追光进度，[param remaining] 是收翼后合唱尚存的比例。
func sustain(progress: float,remaining: float) -> void:
	var spec: Array = REPLIES[&"rays"] # 与蓄力和击打使用同一组电平。
	sung = float(spec[2])*(1.-smoothstep(.24,1.,progress))
	if is_instance_valid(rays) and rays.playing:
		rays.volume_linear = db_to_linear(float(spec[1]))*remaining

## [param delta] 为听者经历的秒数。低频先到，留给人声的空间在钟尾之前缓慢归还。
func advance(delta: float) -> void:
	if attack>=.0 and is_instance_valid(intake):
		attack += delta
		intake.volume_linear = gain*smoothstep(.0,.047,attack)
		if attack>=.047:
			attack = -1.
	var target := sung # 多招同一拍内不累计压低整条配乐。
	for i: int in range(holds.size()-1,-1,-1): # 已结束的包络从队尾回收。
		var envelope := holds[i] # 幅度、年龄、总长。
		envelope.y += delta
		if envelope.y>=envelope.z:
			holds.remove_at(i)
		else:
			holds[i] = envelope
			target = maxf(target,envelope.x*(1.-smoothstep(.24,1.,envelope.y/envelope.z)))
	shelter = lerpf(shelter,target,1.-exp(-delta*(51. if target>shelter else 9.)))
	for part: AudioStreamPlayer in tails.keys(): # 跳过或退场时，正在播放的声音单独释放。
		var level := tails[part] # 剩余时间比例和初始响度。
		level.x -= delta/.173
		if level.x<=.0 or not part.playing:
			part.stop()
			tails.erase(part)
		else:
			tails[part] = level
			part.volume_linear = level.y*level.x*level.x

## [param speed] 为吊台当前下坠速度与终端速度之比，[param seam] 是掠过井壁拱缝的权重。
func drift(speed: float,seam: float) -> void:
	if ended or not is_instance_valid(air):
		return
	if speed<.002:
		if air.playing:
			air.stop()
		return
	air.volume_linear = db_to_linear(-14.34+4.89*seam)*speed
	air.pitch_scale = .651+.353*speed+.027*seam
	if not air.playing:
		air.play()

## [param closing] 区分跳过降临与全曲结束。之后播放的最后一记钟声不受这次收束影响。
func release(closing: bool) -> void:
	ended = closing
	intake = null
	attack = -1.
	rays = null
	sung = .0
	holds.clear()
	for part: AudioStreamPlayer in choir: # 原有声部先渐弱，随后恢复普通战斗。
		if part.playing:
			tails[part] = Vector2(1.,part.volume_linear)
	if is_instance_valid(air) and air.playing:
		tails[air] = Vector2(1.,air.volume_linear)

## 不保留已离开的战斗总线，也不触碰其他关卡的声音。
func _exit_tree() -> void:
	if bus==&"":
		return
	var slot := AudioServer.get_bus_index(bus) # 此刻的索引可能和进场时不同。
	if slot>=0:
		AudioServer.remove_bus(slot)
	bus = &""
