## 近爆只压低战场和配乐，预警直通现有音效总线。新总线随关卡移除。
extends Node

## 警报、引擎和落弹沿用同一时标。
const Plan := preload("res://scripts/adventure/haze/plan.gd")

## 关卡自己的音色库。编号与交火事件对应。
const SOUNDS := {
	&"pins": preload("res://resources/adventure/audio/haze/pins.ogg"),
	&"valve": preload("res://resources/adventure/audio/haze/valve.ogg"),
	&"star": preload("res://resources/adventure/audio/haze/star.ogg"),
	&"battery": preload("res://resources/adventure/audio/haze/battery.ogg"),
	&"report": preload("res://resources/adventure/audio/haze/report.ogg"),
	&"silk": preload("res://resources/adventure/audio/haze/silk.ogg"),
	&"treads": preload("res://resources/adventure/audio/haze/treads.ogg"),
	&"projector": preload("res://resources/adventure/audio/haze/projector.ogg"),
	&"frag": preload("res://resources/adventure/audio/haze/frag.ogg"),
	&"grind": preload("res://resources/adventure/audio/haze/grind.ogg"),
	&"echo": preload("res://resources/adventure/audio/haze/siren.ogg"),
	&"razor": preload("res://resources/adventure/audio/haze/razor.ogg"),
	&"onslaught": preload("res://resources/adventure/audio/haze/onslaught.ogg"),
	&"lumber": preload("res://resources/adventure/audio/haze/lumber.ogg"),
	&"outcry": preload("res://resources/adventure/audio/haze/outcry.ogg"),
	&"clods": preload("res://resources/adventure/audio/haze/clods.ogg"),

	&"step": preload("res://resources/adventure/audio/haze/step.ogg"),
	&"splash": preload("res://resources/adventure/audio/haze/splash.ogg"),
	&"drag": preload("res://resources/adventure/audio/haze/drag.ogg"),
	&"whip": preload("res://resources/adventure/audio/haze/whip.ogg"),
	&"catch": preload("res://resources/adventure/audio/haze/catch.ogg"),
	&"beyond": preload("res://resources/adventure/audio/haze/beyond.ogg"),
	&"rubble": preload("res://resources/adventure/audio/haze/rubble.ogg"),
	&"thump": preload("res://resources/adventure/audio/haze/thump.ogg"),
	&"lancaster": preload("res://resources/adventure/audio/haze/lancaster.ogg"),
	&"break": preload("res://resources/adventure/audio/haze/rupture.ogg"),
	&"bolt": preload("res://resources/adventure/audio/haze/bolt.ogg"),
	&"shot": preload("res://resources/adventure/audio/haze/shot.ogg"),
	&"auto": preload("res://resources/adventure/audio/haze/auto.ogg"),
	&"shell": preload("res://resources/adventure/audio/haze/slam.ogg"),
	&"distant": preload("res://resources/adventure/audio/haze/distant.ogg"),
	&"siren": preload("res://resources/adventure/audio/haze/warning.ogg"),
	&"fall": preload("res://resources/adventure/audio/haze/incoming.ogg"),
	&"scatter": preload("res://resources/adventure/audio/haze/scatter.ogg"),
	&"whistle": preload("res://resources/adventure/audio/haze/whistle.ogg"),
	&"boots": preload("res://resources/adventure/audio/haze/rush.ogg"),
	&"fly": preload("res://resources/adventure/audio/haze/fly.ogg"),
	&"wounded": preload("res://resources/adventure/audio/haze/wounded.ogg"),
	&"ring": preload("res://resources/adventure/audio/haze/pressure.ogg"),
	&"radio": preload("res://resources/adventure/audio/haze/radio.ogg"),
	&"punch": preload("res://resources/adventure/audio/haze/punch.ogg")
}
## 旋律只在进入战斗场景时准备。
var song := AudioStreamPlayer.new()
## 雨幕连续衔接。
var rain := AudioStreamPlayer.new()
## 限定同时发声的近景物体数。
var pool: Array[AudioStreamPlayer2D] = []
## 环境、配乐与近爆各走一条本关总线，离场时同时回收。
var buses: Array[StringName] = []
## 将原生种植、攻击和啃食声送往同一近爆滤波器，给军哨和枪声留出余量。
var combat_bus: StringName
## 滤波器与总线同序。
var filters: Array[AudioEffectLowPassFilter] = []
## 受冲击程度，连续落点取较强的包络。
var deaf := 0.0
## 冲击声抵达后的秒数，先让爆点瞬态穿过，再收窄听觉。
var onset := 1.
## 自动压低配乐给口令让位。
var duck := 0.0
## 事件第一声出现时让日常枪声、雨和植物射击短暂退后，单位秒。
var signal_left := .0
## 清场时的配乐衰减量。
var decay := 0.0
## 第一发近弹临空时压下前一轮声场，保留直达的尖啸声。
var brace := .0
## 选择音高使用本地序列。
var rng := RandomNumberGenerator.new()
## 同帧多个同类爆炸或开火合并。
var last := {}
## 以防空警报起转为零点，只有本次袭击能触发对应的引擎和弹啸。
var alarm_age := -1.
## 机群横过屏幕时的起点，左右两种航向各有不同的声像。
var approach := 1.
## 下一个会扫过听者的声部，记录起点与沿屏运动所需时间。
var passes: Array[Dictionary] = []
## 声源复用时令旧的声像运动立即失效。
var voices := PackedInt32Array()
## 局内听觉时钟。
var elapsed := 0.0

## 预置本局混音路由与声源。原有音量偏好位于发送目标上。
func _ready() -> void:
	for target: StringName in [&"SFX", &"BGM", &"SFX"]: # 分别收纳战斗和电吉他。
		var index := AudioServer.bus_count # 可与前后场景短暂重叠。
		var local := StringName("Haze%d%s%d" % [get_instance_id(),target,index]) # 按实例隔离。
		var filter := AudioEffectLowPassFilter.new() # 只压制远处尖锐声。
		AudioServer.add_bus()
		AudioServer.set_bus_name(index,local)
		AudioServer.set_bus_send(index,target)
		AudioServer.add_bus_effect(index,filter)
		filters.append(filter)
		buses.append(local)
	if SoundManager.spatial_sfx_bus() == &"SFX":
		var combat := AudioServer.bus_count # 新发送必须排在接收总线之后。
		combat_bus = StringName("Haze%dCombat" % get_instance_id())
		AudioServer.add_bus()
		AudioServer.set_bus_name(combat,combat_bus)
		AudioServer.set_bus_send(combat,buses[0])
		AudioServer.set_bus_volume_db(combat,-7.8)
		SoundManager.set_environment_routes(self,combat_bus,buses[0])
	song.bus = buses[1]
	song.stream = preload("res://resources/adventure/audio/haze/rave.mp3")
	song.volume_db = -10.
	add_child(song)
	rain.bus = buses[0]
	rain.stream = preload("res://assets/audio/sounds/rain.ogg")
	rain.volume_db = -16.
	add_child(rain)
	rain.play()
	for i: int in 35: # 口令、近爆、长音和普通战斗音效分别保留声道。
		var source := AudioStreamPlayer2D.new() # 复用声道，近景随战场位置轻微偏移。
		source.max_distance = 3400.
		source.attenuation = .7
		source.panning_strength = .66
		source.bus = &"SFX" if i<7 else (buses[2] if i<14 else buses[0])
		add_child(source)
		pool.append(source)
		voices.append(0)

## 在 [param point] 播放 [param key] 并使用 [param db] 分贝和 [param speed] 倍速。
## [param sweep] 非零时用其绝对值作为跨屏秒数，正值从左至右。
func cue(key: StringName, point := Vector2(383,300), db := -8., speed := 1., sweep := .0) -> void:
	var gap := .055 if key==&"auto" else .16 # 同类声源的最短重触发间隔，单位秒。
	if key in [&"step",&"splash",&"drag"]:
		gap = .074
	elif key in [&"rubble",&"thump",&"whip"]:
		gap = .41
	elif key in [&"wounded",&"outcry"]:
		gap = 8.5
	elif key in [&"treads",&"projector",&"report",&"grind"]:
		gap = 3.28 if key==&"treads" else (1.48 if key==&"projector" else .55)
	elif key in [&"clods",&"ring"]:
		gap = 2.14
	if elapsed - float(last.get(key,-10.)) < gap:
		return
	last[key] = elapsed
	var warning := key in [&"pins",&"valve",&"star",&"battery",&"silk"] # 只在各自事件的第一拍出现。
	var urgent := warning or key in [&"echo",&"whistle",&"siren",&"scatter",&"fall",&"ring",&"radio"] # 关键预警无需随耳鸣消失。
	if warning:
		signal_left = 2.03 if key in [&"silk",&"battery"] else 1.58
	if urgent:
		duck = maxf(duck,3.3 if key==&"siren" else (2.43 if warning else 1.6))
	var sustained := key in [&"treads",&"projector",&"lumber",&"lancaster",&"onslaught",&"fly",&"razor"] # 长音不被密集机枪挤走。
	var direct := urgent or key==&"punch" # 暂时听不清远景时，保留口令和近处撞击的起音。
	var near := key in [&"report",&"grind",&"frag",&"break",&"shell",&"wounded",&"outcry",&"clods"] # 耳鸣下保留近处打击和低声的伤员。
	var use := 0 if direct else (7 if near else (14 if sustained else 21)) # 先取空闲声道，必要时回收播放最久的同组声源。
	var end := 7 if direct else (14 if near else (21 if sustained else pool.size())) # 声道互不抢占。
	for i: int in range(use,end): # 当组内比较。
		if not pool[i].playing:
			use = i
			break
		if pool[i].get_playback_position() > pool[use].get_playback_position():
			use = i
	var src := pool[use] # 本次独占至结束。
	voices[use] += 1
	src.position = point
	src.panning_strength = 1.37 if sweep!=0. else .71
	if sweep!=0.:
		passes.append({"id":use,"voice":voices[use],"time":elapsed,"span":sweep})
	src.volume_db = db
	src.pitch_scale = speed if warning or key in [&"siren",&"scatter",&"fall"] else speed*rng.randf_range(.967,1.036)
	src.stream = SOUNDS[key]
	src.play()

## [param forward] 为本次编队的投弹顺序。防空笛转动后，第一道机影和发动机才陆续压来。
func alarm(forward: bool) -> void:
	alarm_age = .0
	approach = 1. if forward else -1.
	cue(&"siren",Vector2(492,186),-6.5)

## 近爆造成短暂听觉缺失。连续落弹只能延长余音，不再把同一个人的喘息钉在镜头前。
func concussion() -> void:
	if deaf<.46:
		onset = .0
		cue(&"ring",Vector2(504,300),-17.9)
	deaf = 1.

## [param delta] 为未暂停的局部秒数。多架低空来机由慢到快切过左右声场。
func _crossing(delta: float) -> void:
	if alarm_age>=.0:
		var prev := alarm_age-Plan.APPROACH # 本帧越过哪一次掠顶。
		alarm_age += delta
		var pass_age := alarm_age-Plan.APPROACH # 沿用机腹掠过的频移，把长鸣和远处回应放在前面。
		if alarm_age>=2.57 and alarm_age-delta<2.57:
			cue(&"echo",Vector2(566.-approach*323.,106),-10.6,.905)
		if alarm_age>=3.38 and alarm_age-delta<3.38:
			cue(&"lancaster",Vector2(518.+approach*202.,104),-14.45,.809)
		for mark: float in [.56,1.74,2.55,3.061,4.73,5.927,7.28,8.16]: # 与机影、群弹和最后的远处呼救对齐。
			if prev>=mark or pass_age<mark:
				continue
			if mark==.56:
				cue(&"lumber",Vector2(531,106),-8.74,.949,-3.81)
			elif mark==1.74:
				cue(&"lancaster",Vector2(491,228),-12.4,1.056,-3.97)
			elif mark==2.55:
				cue(&"razor",Vector2(410,151),-9.01,.92,-approach*1.7)
			elif mark==3.061:
				cue(&"onslaught",Vector2(522,311),-12.6,1.11)
			elif mark==4.73:
				cue(&"outcry",Vector2(757,274),-13.7,.948)
			elif mark==5.927:
				cue(&"razor",Vector2(661,156),-9.45,1.29,approach*.93)
			elif mark==7.28:
				cue(&"wounded",Vector2(271,378),-15.2,1.04)
			else:
				cue(&"boots",Vector2(836,364),-13.2,.877)
		if alarm_age>Plan.APPROACH+11.3:
			alarm_age = -1.
	for i: int in range(passes.size()-1,-1,-1): # 以秒为单位更新，不与帧率绑定。
		var motion := passes[i] # 只移动本次发声的对象。
		var src := pool[int(motion.id)] # 可能已经分配给另一架飞机。
		var f := (elapsed-float(motion.time))/absf(motion.span) # 掠顶进度。
		if voices[motion.id]!=motion.voice or f>1. or not src.playing:
			passes.remove_at(i)
			continue
		src.position.x = 533.+signf(motion.span)*652.*(2.*smoothstep(.04,.96,f)-1.)

## [param delta] 为未暂停的局部秒数。警报起音时先让背景退下，炮震先放过起爆尖峰，再压低外界。
func _process(delta: float) -> void:
	elapsed += delta
	onset += delta
	_crossing(delta)
	duck = maxf(0.,duck-delta)
	signal_left = maxf(.0,signal_left-delta)
	var space := smoothstep(.0,.89,signal_left) # 警报有更长的呼吸间隔，其他五种声音只保护第一次起音。
	deaf = maxf(0.,deaf-delta*.402)
	if not rain.playing:
		rain.play()
	var loss := smoothstep(.0,.894,deaf)*smoothstep(.081,.186,onset) # 比低频更晚恢复的中高频。
	var hush := 1.-smoothstep(3.04,5.804,alarm_age) if alarm_age>=0. else .0 # 第一声警报压低环境。
	var flight := smoothstep(.0,.84,alarm_age)*(1.-smoothstep(7.65,10.36,alarm_age-Plan.APPROACH)) # 机群占据主声场。
	var gap := smoothstep(-.52,-.16,alarm_age-Plan.IMPACT)*(1.-smoothstep(-.04,.21,alarm_age-Plan.IMPACT)) # 第一枚近弹前让机群的轰鸣先塌下去。
	song.volume_db = -9.2-7.*gap-minf(duck*7.,6.5)-19.*loss-decay-17.2*hush-6.8*flight-14.*brace
	rain.volume_db = -15.5 if not song.playing else -20.
	for i: int in buses.size(): # 两条受炮震影响的发送。
		filters[i].cutoff_hz = 18600.*pow(.147 if i==2 else .013,loss)
		if i==0:
			AudioServer.set_bus_volume_db(AudioServer.get_bus_index(buses[i]),-13.9*loss-12.4*hush-10.8*brace-8.74*gap-6.73*space)
		elif i==2:
			AudioServer.set_bus_volume_db(AudioServer.get_bus_index(buses[i]),-4.7*loss-6.4*hush-6.4*brace)
	if combat_bus!=&"":
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(combat_bus),-7.8-8.74*hush-4.36*flight-2.8*space)

## 退出重来或返回地图都释放临时发送。
func _exit_tree() -> void:
	SoundManager.clear_environment_routes(self)
	var combat := AudioServer.get_bus_index(combat_bus) # 环境未接管时没有这一路。
	if combat>0:
		AudioServer.remove_bus(combat)
	for local: StringName in buses: # 总线序号会随其它场景移除而变化。
		var index := AudioServer.get_bus_index(local) # 仅释放属于自己的实例。
		if index>0:
			AudioServer.remove_bus(index)
