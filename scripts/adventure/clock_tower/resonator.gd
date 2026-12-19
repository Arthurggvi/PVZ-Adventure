## 塔内实录。只从当前场景的 SFX 总线发声，升程与滚轮按机械拍位定位，金属撞击和钟鸣保留完整尾响。
extends Node

## 内外桥的交会时刻。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 单次工序的总拍数和锁闩最低点。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 吊链起升，制动前三枚棘齿相继放行。
const HOIST := preload("res://assets/adventure/clock_tower/audio/hoist.ogg")
## 沿列进给，后架声像向内。
const WARP := preload("res://assets/adventure/clock_tower/audio/warp.ogg")
## 沿行进给，两座长桥向相反的侧面通过。
const WEFT := preload("res://assets/adventure/clock_tower/audio/weft.ogg")
## 二倍速下不升高起重链的音高。
const HOIST_FAST := preload("res://assets/adventure/clock_tower/audio/hoist_fast.ogg")
## 二倍速纵向过桥。
const WARP_FAST := preload("res://assets/adventure/clock_tower/audio/warp_fast.ogg")
## 二倍速横向过桥。
const WEFT_FAST := preload("res://assets/adventure/clock_tower/audio/weft_fast.ogg")
## 星仪手爪从靠站到换手、合拢的连续机械声，盘面翻过来时保留一次低频咬合。
const ARMILLARY := preload("res://assets/adventure/clock_tower/audio/armillary.ogg")
## 二倍速保持耳轴与铜爪的实际撞击音高。
const ARMILLARY_FAST := preload("res://assets/adventure/clock_tower/audio/armillary_fast.ogg")
## 侧轴与吊耳的花键嵌合。
const MOORING := preload("res://assets/adventure/clock_tower/audio/mooring.ogg")
## 两枚压齿与钢轨实际接触。
const DEADBOLT := preload("res://assets/adventure/clock_tower/audio/deadbolt.ogg")
## 玩家拨动行轮的机械声。
const SELECTOR := preload("res://assets/adventure/clock_tower/audio/selector.ogg")
## 出闩前提升钳座的回响。
const CALIPERS := preload("res://assets/adventure/clock_tower/audio/calipers.ogg")
## 夹爪、矿石与护栏的叠响。
const CARGO := preload("res://assets/adventure/clock_tower/audio/cargo.ogg")
## 熔炉浇铸时的风压和蒸汽。
const QUENCH := preload("res://assets/adventure/clock_tower/audio/quench.ogg")
## 擒纵钟室左锤敲响小钟，主分音与音乐里的 E4 对齐。
const TREBLE := preload("res://assets/adventure/clock_tower/audio/treble.ogg")
## 右锤以 B3 回答，使用另一处钟口实录。
const VESPERS := preload("res://assets/adventure/clock_tower/audio/vespers.ogg")
## 子午钟以大钟的最后一击收尾。
const MERIDIAN := preload("res://assets/adventure/clock_tower/audio/meridian.ogg")
## 连续行程与瞬态分开，行车换速不会切断仍在井壁间传递的钟声。
var runs: Array[AudioStreamPlayer] = []
## 复用瞬态播放器。两侧回声与反射已按声源打入录音。
var voices: Array[AudioStreamPlayer] = []
## 当前的瞬态声部。
var head := 0
## 上次求值的机械拍位。
var last := -1.
## 已听到的行轴方向。
var inverse := false
## 与引擎同步的上次倍速，零表示还没开始。
var gear := 0
## 本局借用的原生战斗声部，只在真实战斗场内安装。
var floor_bus: StringName
## 起重、钟鸣、落闩集中到独立的侧链。两条总线最终均送回玩家的 SFX。
var works_bus: StringName
## 手动观景暂停。
var held := false
## 防止重复暂停同一批声音。
var muted := false

## 帧末采样时间。起音检测使用半开区间，物理子步不会令音效加倍。
var current := .0

## 本场单独拥有播放器，退出战斗时所有空间尾响随塔卸载。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in range(3): # 吊链、纵桥、横桥有交叠衰减段。
		runs.append(_channel("Feed%d"%i))
	for i: int in range(12): # 往复式机械、瞬态和两声长钟可同时发声。
		voices.append(_channel("Chamber%d"%i))

## 以 [param label] 命名场内播放器。沿用游戏的音效音量和静音配置。
func _channel(label: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new() # 不驻留全局池。
	voice.name = label
	voice.bus = &"SFX"
	add_child(voice)
	return voice

## [param _delta] 不用于计时。只在战斗菜单或观景暂停切换时更新声道。
func _process(_delta: float) -> void:
	var waiting := held or get_tree().paused # 包含菜单、选项和原生暂停。
	if waiting==muted:
		return
	muted = waiting
	for voice: AudioStreamPlayer in voices+runs: # 保持自然衰减到暂停前的采样点。
		voice.stream_paused = muted

## 时间领主败退后只留井壁的余响。工作声中的下一次落闩不能随收桥再次触发。
func still() -> void:
	for voice: AudioStreamPlayer in runs: # 现有滚轮需经过短暂卸载，避免音频截断。
		if not voice.playing:
			continue
		var decay := create_tween().set_ignore_time_scale(true) # 按演出秒衰减。
		decay.tween_property(voice,"volume_db",-58.,.84)
		decay.tween_callback(voice.stop)

## 手动跳层时去除前一个工序的混响，不补播已错过的瞬态。
func reset() -> void:
	last = -1.
	gear = 0
	for voice: AudioStreamPlayer in voices+runs: # 重新播放时取消旧的暂停标记。
		voice.stop()

## 在 [param begin] 穿过当帧时，以 [param db] 分贝播放 [param sound]。[param ratio] 是两口钟的口径差。
func _cue(begin: float, sound: AudioStream, db: float, ratio := 1.) -> void:
	if last>=begin or current<begin:
		return
	var voice := voices[head] # 声音只在本轮过零时触发一次。
	head = (head+1)%voices.size()
	voice.stream = sound
	voice.pitch_scale = ratio
	voice.volume_db = db
	voice.play()

## [param slot] 处的 [param normal] 和 [param fast] 用同一个起点 [param begin]、同一个响度 [param db]。
## [param speed] 为一或二，切换后按时间接续。[param behind_bell] 令起音后的第一段行程为报时保留空间。
func _feed(slot: int, normal: AudioStream, fast: AudioStream, begin: float, db: float, speed: int, behind_bell := false) -> void:
	var age := current-begin # 到本次进给起点的相对时长。
	if age<.0:
		return
	var voice := runs[slot] # 每台卷扬机只保留自己的连续声。
	var resume := gear!=speed or last<begin # 初次带载或途中换速。
	if behind_bell and (resume or last<begin+1.41*speed):
		voice.volume_db = db-4.82*(1.-smoothstep(.181,1.41,age/float(speed)))
	elif resume:
		voice.volume_db = db
	if not resume:
		return
	var clip := fast if speed==2 else normal # 正常音高，保留每次棘爪起音。
	var at := age/float(speed) # 文件中与当前卡位对应的秒数。
	if at>=clip.get_length():
		voice.stop()
		return
	voice.stream = clip
	voice.play(at)

## [param now] 是绝对战斗时间，[param clock] 决定工序、压合和离合器。选卡时静止，普通观景可从任意位置跳入。
func advance(now: float, clock: Motion) -> void:
	if now<=.0 or now==last or held or clock.restoring or get_tree().paused:
		return
	if now<last or (last>=.0 and now-last>.79):
		reset()
	if last<.0:
		last = maxf(-.001,now-.12)
		if now<.37:
			last = -.001
		inverse = clock.inverse
	current = now
	var speed := 2 if Engine.time_scale>=1.55 else 1 # 两档正常战斗速度。
	var start := clock.turn*Deck.PERIOD # 换站时不补放前一工序。
	var station := posmod(clock.turn,8) # 八个不同的进给口。
	var level := -1.4 if speed==2 else .0 # 倍速下瞬态更密，留出余量。
	# 月食之后不再运送矿石或报普通楼层的钟。翻架、压齿仍有实体接触。
	if clock.unbound:
		level -= 3.47
	if inverse!=clock.inverse:
		_cue(now,SELECTOR,-7.7,1. if clock.inverse else .887)
		inverse = clock.inverse
	if clock.plunge:
		if runs[0].playing:
			runs[0].stop()
	else:
		_feed(0,HOIST,HOIST_FAST,start,-15.8+level,speed,(station==0 and clock.turn>0) or station==4)
	if clock.meridian:
		_feed(1,ARMILLARY,ARMILLARY_FAST,start+7.,-8.48+level,speed)
	else:
		_feed(1,WARP,WARP_FAST,start+Deck.OPEN,-9.8+level,speed,station==5)
		_feed(2,WEFT,WEFT_FAST,start+Motion.CROSS,-9.6+level,speed,station==5)
	if not clock.plunge:
		_cue(start+7.72-.576*speed,MOORING,(-18.8 if station==5 else -11.2)+level)
	_cue(start+14.082-1.17*speed,CALIPERS,-16.8+level)
	_cue(start+Deck.STRIKE-.025*speed,DEADBOLT,-7.4+level)
	match -1 if clock.unbound else station:
		0:
			_cue(start+8.28,CARGO,-15.6+level)
		1,2:
			_cue(start+(8.133 if station==1 else 10.927),QUENCH,-17.8+level)
		3:
			_cue(start+14.392,VESPERS,-11.74,.7937)
		5:
			_cue(start+7.733,TREBLE,-5.54+level)
			_cue(start+10.733,VESPERS,-5.31+level)
		7:
			_cue(start+14.365,MERIDIAN,-6.64+level)
	gear = speed
	last = now


## 以 [param role] 及场景实例号追加局内总线，返回离场时用于回收的名字。
func _bus(role: String) -> StringName:
	var channel := StringName("ClockTower%s_%s"%[role,get_instance_id()]) # 避免过渡时与上一场同名。
	var slot := AudioServer.bus_count # 新声部在共享 SFX 的右侧混音。
	AudioServer.add_bus()
	AudioServer.set_bus_name(slot,channel)
	AudioServer.set_bus_send(slot,&"SFX")
	return channel

## 每局战斗只建立一次反射声场。保护高倍率下成排齐射的峰值，让原生交互声继续直达 SFX。
func acoustics() -> void:
	if floor_bus!=&"" or AudioServer.get_bus_index(&"SFX")<0:
		return
	if SoundManager.spatial_sfx_bus()!=&"SFX" or SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)!=&"SFX":
		return
	floor_bus = _bus("Floor")
	works_bus = _bus("Works")
	var slot := AudioServer.get_bus_index(floor_bus) # 只在建立过程中使用索引。
	var volleys := AudioEffectCompressor.new() # 两次进给之间仍能保留零星命中的力度。
	volleys.threshold = -16.5
	volleys.ratio = 2.64
	volleys.attack_us = 1240.
	volleys.release_ms = 108.
	volleys.gain = .0
	AudioServer.add_bus_effect(slot,volleys)
	var walls := AudioEffectReverb.new() # 约十一米的第一道反射，短尾与金属母带留出纵深。
	walls.dry = 1.
	walls.wet = .093
	walls.predelay_msec = 32.
	walls.predelay_feedback = .0
	walls.damping = .793
	walls.room_size = .573
	walls.spread = .814
	AudioServer.add_bus_effect(slot,walls)
	var contact := AudioEffectCompressor.new() # 声源实际撞击才让位，不用固定倒计时压低整个声场。
	contact.sidechain = works_bus
	contact.threshold = -23.7
	contact.ratio = 2.36
	contact.attack_us = 1850.
	contact.release_ms = 188.
	contact.gain = .0
	AudioServer.add_bus_effect(slot,contact)
	AudioServer.set_bus_volume_db(slot,-4.37)
	for source: AudioStreamPlayer in runs+voices: # 机械母带已包含尾响，不再叠一次大厅。
		source.bus = works_bus
	SoundManager.set_environment_routes(self,floor_bus,floor_bus)

## 只撤下本场的临时分组。先移交原生声部，再释放被引用的侧链。
func _exit_tree() -> void:
	if floor_bus==&"":
		return
	SoundManager.clear_environment_routes(self)
	for source: AudioStreamPlayer in runs+voices: # 离场时先停掉本场余响。
		source.stop()
		source.bus = &"SFX"
	for channel: StringName in [floor_bus,works_bus]: # 其他场景可能同时创建总线，逐次按名称取号。
		var slot := AudioServer.get_bus_index(channel) # 总线删除后原有序号会重排。
		if slot>=0:
			AudioServer.remove_bus(slot)
	floor_bus = &""
	works_bus = &""
