## 钟楼独奏声部。足尖、接触梁与井壁的发声位置和各自物理接触点一致。
extends Node2D

## 玻璃上的三组实录，按步交替。
const PANE := [
	preload("res://assets/adventure/clock_tower/audio/pane_a.ogg"),
	preload("res://assets/adventure/clock_tower/audio/pane_b.ogg"),
	preload("res://assets/adventure/clock_tower/audio/pane_c.ogg"),
]
## 同一对重足的三种承重声。脚尖真正接触平台才发声。
const CLAW := [
	preload("res://assets/adventure/clock_tower/audio/claw_a.ogg"),
	preload("res://assets/adventure/clock_tower/audio/claw_b.ogg"),
	preload("res://assets/adventure/clock_tower/audio/claw_c.ogg"),
]
## 轻触金属的短余震。
const HOOK := preload("res://assets/adventure/clock_tower/audio/latch.ogg")
## 梁端借力。
const RAIL := preload("res://assets/adventure/clock_tower/audio/bite_rail.ogg")
## 垂直落膝与压过障碍物。
const WEIGHT := preload("res://assets/adventure/clock_tower/audio/deadweight.ogg")
## 三种实录的风压包络，交替跟随主眼飞掠。
const WINGS := [
	preload("res://assets/adventure/clock_tower/audio/downstroke_a.ogg"),
	preload("res://assets/adventure/clock_tower/audio/downstroke_b.ogg"),
	preload("res://assets/adventure/clock_tower/audio/downstroke_c.ogg"),
]
## 七印内外铜片的两次真击，保留同一基频和不同的接触噪声。
const SEALS := [
	preload("res://assets/adventure/clock_tower/audio/seal_inner.ogg"),
	preload("res://assets/adventure/clock_tower/audio/seal_outer.ogg")
]
## 由远及近从升 F 下降至低八度升 F，主音 B 和五度环绕正中。
const PITCH := [1.4983,1.33484,1.12246,1.,.89089,.8409,.74915]
## 首领贴近声独享六个位置。钟声与六次掠翼不会被行尸、机械足尖或建筑回声抢占。
const SOLO := [&"eclipse",&"numen",&"plunge",&"bell_a",&"bell_b",&"ascend",&"wing",&"rays",&"rewind",&"silence",&"finale",&"break",&"bridle",&"ratchet",&"shutter"]
## 音源、分贝、同一类事件的最短间隔和基准采样比例。连续命中的音效不重复堆叠。
const BANK := {
	&"pane":[PANE[0],-14.2,.073,1.],
	&"talon":[HOOK,-22.6,.139,.961],
	&"grapple":[RAIL,-11.7,.271,1.073],
	&"stomp":[CLAW[0],-15.3,.111,1.],
	&"loom":[preload("res://assets/adventure/clock_tower/audio/unreel.ogg"),-12.2,1.184,1.],
	&"heave":[preload("res://assets/adventure/clock_tower/audio/cast_off.ogg"),-12.4,.321,.961],
	&"land":[WEIGHT,-9.4,.411,1.],
	&"crush":[RAIL,-16.7,.221,.733],
	&"seize":[RAIL,-12.8,.214,.853],
	&"engage":[HOOK,-15.2,.173,1.196],
	&"abrasion":[preload("res://assets/adventure/clock_tower/audio/abrasion.ogg"),-10.6,.23,1.],
	&"runout":[preload("res://assets/adventure/clock_tower/audio/runout.ogg"),-11.2,.29,1.],
	&"well":[preload("res://assets/adventure/clock_tower/audio/well.ogg"),-12.6,.59,1.],
	&"unhook":[preload("res://assets/adventure/clock_tower/audio/sever.ogg"),-11.2,.433,1.],
	# 每次过齿取同一组拨片。成片枯竭共享冷却间隔，停摆的低钟另留一个声部。
	&"notch":[preload("res://assets/adventure/clock_tower/audio/selector.ogg"),-16.91,.276,1.18921],
	&"standstill":[preload("res://assets/adventure/clock_tower/audio/timeglass.ogg"),-12.36,.514,.66742],
	&"clock":[preload("res://assets/adventure/clock_tower/audio/regulate.ogg"),-15.3,.317,1.],
	&"wind":[preload("res://assets/adventure/clock_tower/audio/escapement.ogg"),-13.4,.211,1.],
	&"watch":[preload("res://assets/adventure/clock_tower/audio/backdate.ogg"),-12.8,.279,1.],
	&"case":[preload("res://assets/adventure/clock_tower/audio/set_down.ogg"),-12.7,.237,1.],
	&"throw":[preload("res://assets/adventure/clock_tower/audio/sling.ogg"),-16.3,.166,1.],
	&"glass":[preload("res://assets/adventure/clock_tower/audio/timeglass.ogg"),-15.7,.181,1.],
	&"eclipse":[preload("res://assets/adventure/clock_tower/audio/transept.ogg"),-3.91,3.,1.],
	&"numen":[preload("res://assets/adventure/clock_tower/audio/first_light.ogg"),-4.17,2.,1.],
	&"bridle":[preload("res://assets/adventure/clock_tower/audio/bridle.ogg"),-3.16,.432,1.],
	&"bell_a":[preload("res://assets/adventure/clock_tower/audio/north_bell.ogg"),-4.78,.651,1.],
	&"bell_b":[preload("res://assets/adventure/clock_tower/audio/south_bell.ogg"),-4.78,.651,1.],
	&"ascend":[preload("res://assets/adventure/clock_tower/audio/rapture.ogg"),-6.26,.273,1.],
	&"break":[preload("res://assets/adventure/clock_tower/audio/apse.ogg"),-5.3,.621,1.],
	&"rubble":[preload("res://assets/adventure/clock_tower/audio/keystone.ogg"),-13.3,.119,1.],
	&"ratchet":[RAIL,-10.67,.981,.924],
	&"shutter":[HOOK,-5.87,1.06,.74915],
	&"plunge":[preload("res://assets/adventure/clock_tower/audio/severance.ogg"),-3.82,2.,1.],
	&"rewind":[preload("res://assets/adventure/clock_tower/audio/backagain.ogg"),-6.7,.474,1.],
	&"rays":[preload("res://assets/adventure/clock_tower/audio/rays.ogg"),-6.3,.781,1.],
	&"silence":[preload("res://assets/adventure/clock_tower/audio/arrest.ogg"),-5.27,1.,1.],
	&"finale":[preload("res://assets/adventure/clock_tower/audio/mercy.ogg"),-4.26,2.,1.],
	&"wing":[WINGS[0],-6.83,.297,1.],
}
## 机台本局建立的空间总线。准备工作完成之前已建立的播放器也一起接入。
var gallery := &"SFX":
	set(value):
		gallery = value
		for part: AudioStreamPlayer2D in channels: # 只改本局近声的去向。
			part.bus = value
		if response.bus==&"":
			for part: AudioStreamPlayer2D in leads: # 进入终章前的空间发声点。
				part.bus = value
## 在镜头内发出的钟、羽翼和本体近声。
var leads: Array[AudioStreamPlayer2D] = []
## 塔身应答不随发声位置衰减。与原来声部共享物理时钟和跳过语义。
var response := preload("res://scripts/adventure/clock_tower/eternity/antiphon.gd").new()
## 当前在飞的长羽。下一次扑击前让上一次的尾声留在远端。
var gust: AudioStreamPlayer2D
## 跳过钟廊时用短淡出收束仍在发声的穿门录音。
var skipped := -1.
## 击杀时一同收束仍在场的技能近声，防止长尾挤掉最后两声擒纵。
var dying := -1.
## 悬在实际场景内，不加入全局声音池。
var channels: Array[AudioStreamPlayer2D] = []
## 报时是否能再次触发取决于本局物理秒，暂停时不累加。
var last := {}
## 每种敲击各自的次序，避免用声音消耗抽选波次的随机数。
var counts := {}
## 局部物理时钟，和画面有相同的缩放与菜单行为。
var time := .0
## 只向这场降临借用播放器的原始电平。玩家的音乐、总音量和曲目归一化都保留在原总线。
var base_db := INF
## 门闸与降临切歌只留半拍前曲的余音，本局结束随声部一起撤销。
var ceding: AudioStreamPlayer
## 交接已经过去的墙钟秒数，不受局内加速影响。
var cross_time := .0
## 旧曲交接瞬间的播放器电平，母线继续按玩家的音量工作。
var cross_gain := 1.
## 当前仍由本声部扣下的分贝。若外部已交接播放器，退出时不覆盖它的新音量。
var attenuation := .0
## 按玩家音效推子折算的音乐让位幅度。负值代表还未听过本场的第一声。
var audible := -1.
## 致命一击可能恰好在钟口，收束从当时的音量开始。
var closing_db := -1.
## 听到的曲目必须与该镜头属于同一次播放。
var performance: AudioStream

## 战场持有回音节点，只有神降入场后才分配专属音轨。
func _ready() -> void:
	add_child(response)

## [param delta] 推进冷却与真实录音的尾音，不改变合唱的采样率。
func _physics_process(delta: float) -> void:
	time += delta
	if response.bus!=&"":
		var elapsed := delta/maxf(.001,Engine.time_scale) # 让位与恢复随录音走，不跟倍速走。
		response.advance(elapsed)
		var level := AudioServer.get_bus_volume_db(SoundManager.Bus.SFX) # 读取全局音效推子，不改混音器设置。
		var target := .0 if AudioServer.is_bus_mute(SoundManager.Bus.SFX) else smoothstep(-48.,-16.,level) # 静音时配乐连续。
		audible = target if audible<.0 else move_toward(audible,target,elapsed*6.93)
	if is_instance_valid(ceding):
		cross_time += delta/maxf(.001,Engine.time_scale)
		var tail := 1.-smoothstep(.0,.5,cross_time) # 半拍内连续收拢，第二声棘轮到来时已完全离开。
		ceding.volume_linear = cross_gain*tail*tail
		if cross_time>=.5 or not ceding.playing:
			ceding.queue_free()
			ceding = null
	if dying>=.0:
		dying += delta/maxf(.001,Engine.time_scale)
		for voice: AudioStreamPlayer2D in leads: # 只有终章的停表、送行声可延续。
			if voice.playing and voice.stream not in [BANK[&"silence"][0],BANK[&"finale"][0]]:
				if dying>=.214:
					voice.stop()
				else:
					voice.volume_db = minf(voice.volume_db,-5.-58.*pow(dying/.214,2.))
		if dying>=.214:
			dying = -1.
	if skipped>=.0:
		var u := (time-skipped)/.131 # 只收掉过场声，不牵动此时已触发的第一记钟。
		for voice: AudioStreamPlayer2D in leads: # 获得其它新任务的通道不再是过场声。
			if voice.playing and voice.stream in [BANK[&"eclipse"][0],BANK[&"numen"][0]]:
				if u>=1.:
					voice.stop()
				else:
					voice.volume_db = minf(voice.volume_db,float(BANK[&"numen"][1])-61.*u*u)
		if u>=1.:
			skipped = -1.

## 跨越入场长镜头。用局内时间淡去尾声。
func skip_aisle() -> void:
	skipped = time
	response.release(false)

## 让当前这一掠的风从镜外经过 [param point]，离画后留在对应的井壁上。
func cross(point: Vector2) -> void:
	if is_instance_valid(gust) and gust.playing and gust.stream in WINGS:
		gust.global_position = point.clamp(Vector2(42.,156.),Vector2(1381.,674.))

## [param featured] 为真时只借用主奏位置。机件占满时也允许双钟与俯冲同时发声。
func _voice(featured: bool) -> AudioStreamPlayer2D:
	var pool := leads if featured else channels # 分开上限，避免用完机件的余量。
	for part: AudioStreamPlayer2D in pool: # 优先利用已经停止的位置。
		if not part.playing:
			return part
	if pool.size()>=(6 if featured else 10):
		if not featured:
			return null
		var first := leads.front() as AudioStreamPlayer2D # 快进时回收最早结束的远去声部。
		for part: AudioStreamPlayer2D in leads: # 玩家的听点不改变紧急事件的优先级。
			if part.stream.get_length()-part.get_playback_position()<first.stream.get_length()-first.get_playback_position():
				first = part
		return first
	var fresh := AudioStreamPlayer2D.new() # 在当前战斗的实际画幅内平移。
	fresh.bus = gallery
	fresh.max_distance = 4681.
	fresh.panning_strength = 1.234
	add_child(fresh)
	pool.append(fresh)
	return fresh

## 眼印的近声只从普通机件池借位。音高取决于 [param row]，声像跟随 [param point]，让位给主钟和宣告。
func seal(row: int,point: Vector2) -> void:
	var voice := _voice(false) # 弹幕拥挤时跳过一次，保证下一个接触点同步。
	if voice==null:
		return
	var take := int(counts.get(&"seal",0)) # 两块不同的钢片交替受力。
	counts[&"seal"] = take+1
	voice.bus = gallery
	voice.global_position = point
	voice.stream = SEALS[take%2]
	voice.volume_db = (-8.53 if take%2==0 else -9.57)-.546*response.shelter
	voice.pitch_scale = PITCH[row]
	voice.play()

## 追光以战斗秒推进，快进时随主眼和副翼一起收声。由 [param t] 给出本次亮相的局部时间。
func sustain(t: float) -> void:
	var remaining := 1.-smoothstep(4.822,5.82,t) # 最后余辉不超过一次收翼。
	response.sustain((t-.991)/4.33,remaining)
	if remaining<1.:
		for voice: AudioStreamPlayer2D in leads: # 跟随圣光投影移动的近声留出半拍尾音。
			if voice.playing and voice.stream==BANK[&"rays"][0]:
				voice.volume_linear = db_to_linear(float(BANK[&"rays"][1]))*remaining

## [param cue] 表示机械动作，[param at] 为台面或观察窗上的落点。镜外声源留在画幅边缘。
func ring(cue: StringName,at: Vector2) -> void:
	if not BANK.has(cue):
		response.answer(cue)
		return
	var profile: Array = BANK[cue] # 格式由 [constant BANK] 固定。
	var pause := float(profile[2]) # 间隔默认按战斗秒。时标按观者秒显字，避免快进时把拨片声挤在一起。
	if cue in [&"notch",&"standstill"]:
		pause *= maxf(1.,Engine.time_scale)
	if time-float(last.get(cue,-90.))<pause:
		return
	if cue==&"silence":
		dying = .0
		response.release(true)
	else:
		response.answer(cue)
	var voice := _voice(cue in SOLO) # 重叠上限不会切走长钟。
	if voice==null:
		return
	last[cue] = time
	var take := int(counts.get(cue,0)) # 五种轻微的传动差异，仅施加在近处的机械击发。
	counts[cue] = take+1
	var variance := .0 # 有调性的钟声保持原调。
	if cue==&"bridle":
		variance = .022 if take%2==0 else -.039
	if cue in [&"pane",&"talon",&"stomp",&"crush"]:
		variance = [.0,.057,-.038,.027,-.059][take%5]
	voice.global_position = at.clamp(Vector2(121.,166.),Vector2(1301.,689.))
	# 首领的近声、立体回声先共享峰值保护，再送往本关机台总线。
	voice.bus = response.bus if cue in SOLO and response.bus!=&"" else gallery
	voice.stream = profile[0]
	if cue==&"pane":
		voice.stream = PANE[take%PANE.size()]
	elif cue==&"stomp":
		voice.stream = CLAW[take%CLAW.size()]
	elif cue==&"wing":
		voice.stream = WINGS[take%WINGS.size()]
		gust = voice
	voice.volume_db = float(profile[1])
	voice.pitch_scale = float(profile[3])+variance
	if cue==&"ratchet":
		# 让收紧的最后一段棘齿声赶在落锁之前。只调整这段短暂的机械滑音。
		voice.pitch_scale *= clampf(Engine.time_scale,1.,2.)
	voice.play()

## 当 [param player] 从本关的上一幕切到 [param incoming]，留半拍余音。新曲仍在原拍由战斗管理器启动。
## 不接管选卡、其他关卡、已停止的曲目或同一首歌的重复刷新。
func carry(player: AudioStreamPlayer,incoming: AudioStream) -> void:
	if not is_instance_valid(player) or not player.playing or player.stream==null or incoming==null or player.stream==incoming:
		return
	var old := player.stream.resource_path.get_file() # 对应前一首钟楼曲。
	var next := incoming.resource_path.get_file() # 只允许按升塔顺序交接。
	if not ((old=="clock_tower_normal.ogg" and next=="clock_tower_nightmare.ogg") \
			or (old=="clock_tower_nightmare.ogg" and next=="clock_tower_boss.ogg")):
		return
	if is_instance_valid(ceding):
		ceding.stop()
		ceding.queue_free()
	ceding = AudioStreamPlayer.new()
	ceding.bus = player.bus
	ceding.stream = player.stream
	ceding.pitch_scale = player.pitch_scale
	ceding.volume_db = player.volume_db
	cross_gain = player.volume_linear
	cross_time = .0
	add_child(ceding)
	ceding.play(player.get_playback_position())

## 以 [param moment] 登场秒、[param fall] 坠井秒及 [param ending] 退场秒为谱面。尚未到来的段落取负数。
## 第四拍前留出一次完整的吸气。胜利时，擒纵杆连响两次，音乐在合眼之前消散。
func temper(moment: float,fall: float,ending: float) -> void:
	var player := SoundManager.bgm_play # 沿用不日城的播放器借用方式。
	if not is_instance_valid(player) or not player.playing or player.stream==null:
		return
	if performance==null:
		if not player.stream.resource_path.ends_with("/clock_tower_boss.ogg"):
			return
		performance = player.stream
		base_db = player.volume_db
	if player.stream!=performance or not is_equal_approx(player.volume_db,base_db-attenuation):
		release_music()
		return
	if ending>=.0:
		if closing_db<.0:
			closing_db = attenuation
		if ending>=1.271:
			player.stop()
			release_music()
			return
		var arrest := smoothstep(.0,1.27,ending) # 减速后保留末尾的琴腹余震。
		attenuation = closing_db+9.*smoothstep(.0,.187,ending)+53.*arrest*arrest
	else:
		var inhale := smoothstep(2.547,3.61,moment)*(1.-smoothstep(3.964,5.346,moment)) # 齿圈停在 XII 的暗部。
		var entry := 1.-smoothstep(5.295,7.883,moment) # 焦点从主眼回到棋盘时还原原曲。
		var sever := smoothstep(.0,.23,fall)*(1.-smoothstep(.623,2.28,fall)) # 两根吊索断开。
		var bell := maxf(.0,1.-smoothstep(.0,1.067,time-maxf(last.get(&"bell_a",-24.),last.get(&"bell_b",-24.)))) # 钟口的泛音。
		attenuation = maxf(maxf(8.97*entry+14.81*inhale,9.21*sever),maxf(response.shelter,4.74*bell))
		if skipped>=.0:
			attenuation = maxf(attenuation,14.36*(1.-smoothstep(.0,.126,time-skipped)))
		attenuation *= maxf(.0,audible)
	player.volume_db = base_db-attenuation

## 自然淡出、切场和强制中断共用同一归还点，不回写用户设置。
func release_music() -> void:
	var player := SoundManager.bgm_play # 可能已经交还给选曲管理器。
	if is_finite(base_db) and is_instance_valid(player) and is_equal_approx(player.volume_db,base_db-attenuation):
		player.volume_db = base_db
	base_db = INF
	performance = null
	attenuation = .0
	closing_db = -1.

## 中途撤离也不能让下一场音乐在衰减状态启动。
func _exit_tree() -> void:
	release_music()
