## 溪面听点。两架钢琴只在交接时短暂重叠，风、水、飞沫走独立音效路线，所有临时声道随本场景归还。
extends Node

## 投影负责把世界里的破水点定位到左右声道。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 日光与蓝调时分的配乐由关卡引用，仅加载该场景时才会进入内存。
const DAY := preload("res://resources/adventure/audio/sunlit_stream_normal.ogg")
## 第二段保留原曲开头的四颗琴音。
const EVENING := preload("res://resources/adventure/audio/sunlit_stream_nightmare.ogg")
## 细流和叶声采用不同长度的循环，不共用相位。
const BROOK := preload("res://resources/adventure/audio/sunlit_stream_brook.ogg")
## 局部阵风会单独带起树梢声。
const LEAVES := preload("res://resources/adventure/audio/sunlit_stream_leaves.ogg")
## 遮阴最重时，叶面上的密集轻敲与水泡是单独一层。
const SHOWER := preload("res://resources/adventure/audio/sunlit_stream_shower.ogg")
## 掠过水面时连续抬起的短循环。
const SWISH := preload("res://resources/adventure/audio/sunlit_stream_swish.ogg")
## 叶尖和花瓣的小水珠。
const PEARL := preload("res://resources/adventure/audio/sunlit_stream_pearl.ogg")
## 角色、睡莲、爆炸同时会挤开较多的水。
const WADE := preload("res://resources/adventure/audio/sunlit_stream_wade.ogg")
## 两首琴曲的原始响度差只有 0.1 LU，统一留出战斗瞬态余量。
const PIANO_DB := -3.4
## 旧旋律先沉下去，再引入第二段动机，秒。
const BREATH := .91
## 两段录音入水前的自然余音，秒。
const CROSS := 2.42

## 关内战斗音效让出少量余量，保留种植与命中瞬态。观景直开不处理共享音效。
const HEADROOM := 6.4
## 只持有当前战场的瞬态压缩实例，从不覆盖用户的音量或其它效果。
var guard: AudioEffectCompressor

## 当前场景的相机，释放后不再使用。
var rig: Optics
## 本场钢琴、近场和远场的低通，仅修改新建的效果实例。
var filters: Array[AudioEffectLowPassFilter] = []
## 以实例 ID 区分场景重开时的两组总线。
var buses: Array[StringName] = []
## 交接的两只播放器，只有过渡时间才同时播放。
var duet: Array[AudioStreamPlayer] = []
## 当前占据主声部的播放器下标。
var voice := 0
## 两首曲子的交接秒数，负数表示无需过渡。
var blend := -1.
## 是否已切入第二段的音画。
var evening := false
## 进入交接前已准备好的目标，结束时清除。
var pending: AudioStream
## 沿溪观景期间暂存战场音乐位置；无切换时继续当前段落。
var bookmark := -1.
## 观景前正在播放的曲目。
var remembered: AudioStream
## 首次返回战场曲时，从原来的乐句继续。
var seek_to := 0.
## 交接尚未结束就折返时直接收回尚在响的声部，从此刻的两个分贝值继续。
var reversing := -1.
## 逆向交接开始时的主声部和余声分贝，避免反复按下按钮造成音量跳变。
var levels := Vector2.ZERO
## 林下的背景水声。
var water: AudioStreamPlayer
## 树叶和远风。
var wind: AudioStreamPlayer
## 雨区里的林梢，过了云隙后停播。
var canopy: AudioStreamPlayer
## 当前摄影点的降雨强度，范围 0 到 1。
var rain := 0.
## 手指划过时只留一个持续的声源。
var brush: AudioStreamPlayer2D
## 刷水声部的平滑力度。
var touch := 0.
## 刚采到的拨水能量，无输入时会很快衰减。
var pressure := 0.
## 并发飞溅的有限声部，每次只取空闲声部。
var droplets: Array[AudioStreamPlayer2D] = []
## 轻重两种声音独立冷却，用于吞掉同一帧的重复触水。
var quiet := Vector2.ZERO
## 声音时钟独立于倍速。
var age := 0.
## 气阀的极短双音，按关卡生命周期合成一次，和水滴共享近场声道。
var valve: AudioStreamWAV
## 仅在开声时查询一次设备输出延时，单位为秒。
var latency := 0.
## 退出淡出系数，1 表示已交回原战场结算。
var farewell := 0.
## 水下时增加高频损耗，1 表示完全潜下。
var submerged := 0.
## 阴晴、树影、夜色和阵风追随实际拍摄点。
var coverage := Vector4.ZERO
## 暂停时压低伴奏，面板试听仍有声音。
var still := 0.
## 落点音色独立取样，不消费战斗或漂浮物随机数。
var dice := RandomNumberGenerator.new()
## 收到真正揭幕信号后才运行。
var started := false
## 离岸只记旧声部的播放实例号。另一界面即使重播同一首曲子，也不会被这次淡出叫停。
var outgoing := 0
## 只暂借播放器的单曲增益，不动用户的音乐总线。
var original_db := .0
## 岸边余音已经释放的秒数。
var release_time := .0

## 安装 [param optics] 当前的声音听点，调用方先把本节点放进场景树，之后显式开声。
func install(optics: Optics) -> void:
	rig = optics
	process_mode = Node.PROCESS_MODE_ALWAYS
	dice.randomize()
	var piano := _route("Piano",&"BGM") # 绕开其他曲目遗留的单曲响度校准。
	var close := _route("Bank",&"SFX") # 植物命中与近处水声。
	var far := _route("Grove",&"SFX") # 远处的呼喊和树梢。
	if rig.scene.get_parent() is MainGameManager and SoundManager.spatial_sfx_bus()==&"SFX" and SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)==&"SFX":
		SoundManager.set_environment_routes(self,close,far)
		_tame()
	duet = [_player(piano),_player(piano)]
	water = _player(close)
	wind = _player(far)
	canopy = _player(far)
	canopy.stream = SHOWER
	brush = _source(close)
	brush.stream = SWISH
	for i: int in 6: # 即使同一行连续入水，额外混音也有上限。
		droplets.append(_source(close))

## 已经进入溪流场景，允许城镇曲留下很短的尾音。重开或直达时不启动额外的播放。
func cast_off() -> void:
	var player := SoundManager.bgm_play # 仅此一台全局主播放器可能仍在唱上一段。
	if not player.playing or SoundManager.owns_rift_music() or outgoing!=0:
		return
	outgoing = player.get_stream_playback().get_instance_id()
	original_db = player.volume_db
	release_time = .0

## 用 [param step] 秒延续原曲的尾音，露珠下落前恢复播放器。退出时调用一次足够大的步长即可归还。
func _release_town(step: float) -> void:
	var player := SoundManager.bgm_play # 保持原播放位置，避免通过二次起播产生两层相近的琴音。
	release_time += step
	var same := player.playing and player.get_stream_playback().get_instance_id()==outgoing # 只允许结束原来的声部。
	if same and release_time<.68:
		player.volume_db = original_db+linear_to_db(maxf(.0008,1.-smoothstep(.0,.68,release_time)))
		return
	if same:
		player.stop()
	player.volume_db = original_db
	outgoing = 0

## 同时落水、连射和原版操作提示叠加时，放松高峰。琴声不走这条路线，雨滴和风补回独立的余量。
func _tame() -> void:
	var slot := AudioServer.get_bus_index(&"SFX") # 原生种植与提示音都在这一组。
	if slot<0:
		return
	guard = AudioEffectCompressor.new()
	guard.threshold = -17.8
	guard.ratio = 2.61
	guard.attack_us = 874.
	guard.release_ms = 133.
	guard.gain = -HEADROOM
	AudioServer.add_bus_effect(slot,guard)

## [param label] 是本场唯一通道的用途，发送至 [param output] 对应的用户音量组，返回总线名称。
func _route(label: String, output: StringName) -> StringName:
	var bus := StringName("Stream%d%s" % [get_instance_id(),label]) # 不能依据下标长期持有总线。
	var i := AudioServer.bus_count # 新路线的发送目标必须在其左侧。
	AudioServer.add_bus()
	AudioServer.set_bus_name(i,bus)
	AudioServer.set_bus_send(i,output)
	var effect := AudioEffectLowPassFilter.new() # 低通只在单独的路线运行。
	effect.cutoff_hz = 18200.
	effect.resonance = .26
	AudioServer.add_bus_effect(i,effect)
	filters.append(effect)
	buses.append(bus)
	return bus

## 为 [param bus] 创建场景独占的非定位声部，初始静音，返回可复用的播放器。
func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new() # 仅由本镜头操作。
	p.bus = bus
	p.volume_db = -80.
	add_child(p)
	return p

## 为 [param bus] 生成一只左右定位的近场声源，返回时尚未绑定音色。
func _source(bus: StringName) -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new() # 跟随投影，而不是随镜头在世界里漂移。
	p.bus = bus
	p.position = Optics.FRAME*.5
	p.panning_strength = 1.44
	p.max_distance = 1640.
	p.attenuation = .62
	add_child(p)
	return p

## 开始本次航程，[param phase] 可来自正式战场，观赏场景默认使用日间原曲。
func start(phase: StagePhaseDefinition = null) -> void:
	if started:
		return
	started = true
	latency = AudioServer.get_output_latency()
	evening = phase!=null and phase.kind==StagePhaseDefinition.Kind.NIGHTMARE
	duet[voice].stream = _track(phase,null)
	duet[voice].volume_db = PIANO_DB
	duet[voice].play()
	flow()

## 备战时只听溪水和岸边的风，露珠开始滑动才加入第一段钢琴。
func flow() -> void:
	if water.playing:
		return
	water.stream = BROOK
	water.play(dice.randf_range(0.,BROOK.get_length()-.2))
	wind.stream = LEAVES
	wind.play(dice.randf_range(0.,LEAVES.get_length()-.2))

## 依次取 [param phase] 的实际曲目、战场投影 [param track] 或两段观景曲，返回本次需要的流。
func _track(phase: StagePhaseDefinition, track: AudioStream) -> AudioStream:
	if phase!=null and phase.battle_music!=null:
		return phase.battle_music
	if track!=null:
		return track
	return EVENING if evening else DAY

## 跟随已提交的 [param phase] 与可选的原生选曲 [param track]。相同目标不会把钢琴跳回开头。
func follow(phase: StagePhaseDefinition, track: AudioStream = null) -> void:
	if phase!=null:
		evening = phase.kind==StagePhaseDefinition.Kind.NIGHTMARE
	var target := _track(phase,track) # 续战与恢复一律按真实阶段选曲。
	if started and target!=_destination():
		_change(target)

## [param night] 用于独立观赏两首曲子，切换时也保留原有风、水和镜头。
func listen(night: bool) -> void:
	if not started or evening==night:
		return
	evening = night
	_change(EVENING if night else DAY)

## 返回当前听点最终会落到的声部，涵盖已发起切换但还没有响起的 .91 秒。
func _destination() -> AudioStream:
	return pending if pending!=null else duet[voice].stream

## 进入观景时记录战场曲。第一次换曲前仍允许原来的伴奏继续。
func remember() -> void:
	remembered = _destination()
	bookmark = -1.

## 观景收起时回到进入前那首曲目，已切回时保留当前播放进度。
func recall() -> void:
	if remembered==null:
		return
	evening = remembered==EVENING
	if remembered!=_destination():
		_change(remembered)
	remembered = null
	bookmark = -1.

## [param track] 替换前先收住旧旋律，环境声部不重播。
func _change(track: AudioStream) -> void:
	var alternate := duet[1-voice] # 尚未停止的旧钢琴可以直接接回。
	if duet[voice].stream==track or (alternate.playing and alternate.stream==track):
		if duet[voice].stream!=track:
			voice = 1-voice
		levels = Vector2(duet[voice].volume_db,duet[1-voice].volume_db)
		reversing = 0.
		pending = null
		blend = -1.
		seek_to = 0.
		return
	reversing = -1.
	if remembered!=null and duet[voice].stream==remembered:
		bookmark = phrase()
	seek_to = maxf(.0,bookmark) if remembered==track else .0
	pending = track
	blend = 0.

## 返回当前听到的曲目位置，单位为秒。先补足混音块内时间，再减去输出延时，异常值由镜头自行平滑。
func phrase() -> float:
	var p := duet[voice] # 与画面追随的主声部保持一致。
	if not started or not p.playing:
		return 0.
	return maxf(0.,p.get_playback_position()+AudioServer.get_time_since_last_mix()-latency)

## 生成短促的橡胶泄气声，前高后低，尾部收弱。只在本场第一次挤碰时分配约六千字节。
func _rubber() -> AudioStreamWAV:
	var wave := AudioStreamWAV.new() # 使用单声道，交给近场播放器定位。
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	var data := PackedByteArray() # 采样为十六位小端有符号数。
	var count := 2870 # 声音持续约 0.13 秒。
	data.resize(count*2)
	var phase := .0 # 瞬时频率的积分，滑音过程中保持波形连续。
	for i: int in count: # 鼻音泛音随泄气减弱。
		var x := float(i)/count # 归一化时间。
		var note := 725.+173.*sin(PI*x)-231.*x+13.*sin(x*21.) # 频率，赫兹。
		phase += TAU*note/wave.mix_rate
		var tone := sin(phase)+.4*sin(phase*2.)+.171*sin(phase*3.1) # 柔和的双簧哨。
		var envelope := smoothstep(.0,.092,x)*(1.-smoothstep(.24,1.,x)) # 淡出末端避免点击。
		data.encode_s16(i*2,roundi(16400.*envelope*tone))
	wave.data = data
	return wave

## 两只气圈在 [param point] 偶然挤碰。没有空闲声源时让位给入水、破筏和灰烬植物。
func squeak(point: Vector2) -> void:
	if not started or farewell>.1 or not Rect2(.0,.0,1067.,600.).has_point(rig.project(point)):
		return
	for p: AudioStreamPlayer2D in droplets: # 不新开常驻播放器。
		if p.playing:
			continue
		if valve==null:
			valve = _rubber()
		p.stream = valve
		p.position = rig.project(point)
		p.pitch_scale = dice.randf_range(.88,1.07)
		p.volume_db = -24.5+(HEADROOM if guard!=null else .0)
		p.play()
		return

## [param point] 是破水中心的米制坐标，[param force] 是强度，[param bead] 标出滴水。画外远处的事件只留下底层溪声。
func impact(point: Vector2, force: float, bead: bool) -> void:
	if not started or (quiet.x>0. if bead else quiet.y>0.) or farewell>.93:
		return
	var spot := rig.project(point) # 只接受画内或紧邻画面的落点。
	if not Rect2(-92.,-76.,1250.,752.).has_point(spot):
		return
	for p: AudioStreamPlayer2D in droplets: # 不打断已经响起的碰水声。
		if p.playing:
			continue
		var power := smoothstep(.25,1.81,force) # 对爆炸作软饱和。
		p.position = spot
		p.pitch_scale = dice.randf_range(.88,1.11)*lerpf(1.19,.77,power)
		p.stream = PEARL if bead else WADE
		p.volume_db = lerpf(-19.,-11.7,power)-(1. if bead else 0.)-farewell*13.+(HEADROOM if guard!=null else .0)
		if bead:
			quiet.x = .147
		else:
			quiet.y = .097
		p.play()
		return

## 在 [param spot] 逻辑位置持续划动时抬起近水声。[param strength] 是 0 到 1 的手速权重，不会逐事件发声。
func stroke(spot: Vector2, strength: float) -> void:
	pressure = maxf(pressure,strength)
	brush.position = spot

## 随 [param delta] 帧秒数平滑调整声场。由音乐自身的时钟驱动交接，暂停时仍可调音。
func _process(delta: float) -> void:
	var step := delta/maxf(.001,Engine.time_scale) # 一律按实际秒数混音。
	if outgoing!=0:
		_release_town(step)
	if not started and not water.playing:
		return
	age += step
	quiet -= Vector2.ONE*step
	var paused := get_tree().paused and not rig.scene.can_process() # 续战和落幕要继续听到水流。
	still = lerpf(still,1. if paused else 0.,1.-exp(-4.8*step))
	var shade := coverage.x # 听点处的荫蔽程度。
	var cloud := coverage.y # 淡云和厚云之间的渐变。
	var night := coverage.z # 环境色已到达的蓝调比例。
	var gust := coverage.w # 树冠阵风。
	var swell := smoothstep(0.,1.42,age) # 开场给第一颗音留白。
	var bed := 20.*log(maxf(.0001,swell))/log(10.)-still*7.8-farewell*33. # 琴声先停，岸边风水声接住退场。
	if guard!=null:
		bed += HEADROOM
	water.volume_db = -18.1+bed+shade*2.+cloud*1.6+night*1.2+submerged*3.
	wind.volume_db = -21.3+bed+gust*5.8+shade*3.2+cloud*1.8-night*3.3
	if rain>.004:
		canopy.volume_db = -10.1+bed+linear_to_db(rain*(1.+.14*shade))
		if not canopy.playing:
			canopy.play(dice.randf_range(.0,SHOWER.get_length()-.2))
	elif canopy.playing:
		canopy.stop()
	var music := PIANO_DB-still*5.7-smoothstep(.03,1.,farewell)*47. # 仅影响场内两个声部，不覆盖玩家选项。
	var near := clampf(.14*shade+.13*cloud+.09*night+.41*still+submerged,0.,1.) # 远处的气泡高频先消失。
	filters[0].cutoff_hz = 18200.*pow(.054,.62*still+.88*submerged+.08*shade)
	filters[1].cutoff_hz = 16200.*pow(.051,near)
	filters[2].cutoff_hz = 9800.*pow(.062,near)
	_crossfade(step,music)
	_fingers(step,paused)

## 用 [param step] 实秒推动进出，旧段最后的余响短暂覆盖新段起音。[param gain] 为当帧背景音乐分贝。
func _crossfade(step: float, gain: float) -> void:
	if reversing>=0.:
		reversing += step
		var f := smoothstep(.0,.64,reversing) # 已经压低的轻音，按剩余振幅接回。
		var fading := duet[1-voice] # 另一个声部有可能完全没有启动。
		duet[voice].volume_db = linear_to_db(lerpf(db_to_linear(levels.x),db_to_linear(gain),f))
		if fading.playing:
			fading.volume_db = lerpf(levels.y,gain-58.,f)
		if reversing>=.64:
			fading.stop()
			reversing = -1.
		return
	if blend<0.:
		duet[voice].volume_db = gain
		return
	blend += step
	if pending!=null and blend>=BREATH:
		voice = 1-voice
		duet[voice].stream = pending
		duet[voice].volume_db = gain-3.
		duet[voice].play(seek_to)
		seek_to = 0.
		pending = null
	var old := voice if pending!=null else 1-voice # 同一帧接力时保留旧声的释放段。
	var fade := smoothstep(0.,CROSS,blend) # 先迅速压低旧声的琴音，再保留尾韵。
	duet[old].volume_db = gain-53.*fade
	if pending==null:
		duet[voice].volume_db = gain-3.*(1.-smoothstep(BREATH,BREATH+.62,blend))
	if blend>=CROSS:
		duet[old].stop()
		blend = -1.

## [param step] 为实际秒数。[param paused] 或手指停下时，用更长的释放时间平滑消退，不留下空转的播放器。
func _fingers(step: float, paused: bool) -> void:
	var target := 0. if paused or farewell>0. else pressure # 菜单和收场时不接收上一次移动。
	touch = lerpf(touch,target,1.-exp(-step*(19. if target>touch else 6.7)))
	pressure *= exp(-step*10.)
	if touch<.009:
		if brush.playing:
			brush.stop()
		return
	brush.volume_db = -13.3+linear_to_db(touch)+(HEADROOM if guard!=null else .0)
	brush.pitch_scale = .86+.247*touch
	if not brush.playing:
		brush.play(dice.randf_range(0.,SWISH.get_length()-.23))

## 先还原路由，按身份撤下本场动态压缩，再逐一移除自己的总线。保留其它音效和用户音量。
func _exit_tree() -> void:
	if outgoing!=0:
		_release_town(1.)
	SoundManager.clear_environment_routes(self)
	var slot := AudioServer.get_bus_index(&"SFX") # 按实例检查，索引可能已被其它音频组件调整。
	if guard!=null and slot>=0:
		for i: int in AudioServer.get_bus_effect_count(slot): # 移除自己的那一项后马上停止枚举。
			if AudioServer.get_bus_effect(slot,i)==guard:
				AudioServer.remove_bus_effect(slot,i)
				break
		guard = null
	for bus: StringName in buses: # 本场的声道都有唯一实例名，跨场不会误删。
		var index := AudioServer.get_bus_index(bus) # 临时总线随音效归还可能变动下标。
		if index>0:
			AudioServer.remove_bus(index)
	buses.clear()
	filters.clear()
