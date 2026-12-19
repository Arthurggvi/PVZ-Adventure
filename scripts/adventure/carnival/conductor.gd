## 本场唱针。只跟随舞台正在使用的全局播放器，换曲、暂停、跳过、重开各自只有一个入口。
## 拍号以第一记四踩为零。三首录音分别追踪弱起、速度变化和尾奏。
extends RefCounted

## 按万分之一秒标过小节的灯控轨。
const Needle := preload("res://scripts/adventure/carnival/needle.gd")
## 普通场。这里只随剧院场景带进小节线和电平，不预载背景曲目。
const GUEST: Needle = preload("res://assets/adventure/carnival/audio/convidada_especial.tres")
## 深夜场。铜管在前半段已经开始抢拍。
const WILD: Needle = preload("res://assets/adventure/carnival/audio/noite_selvagem.tres")
## 压轴。钢琴先单独挑衅，从第一下钢琴到电鼓重拍间隔八十拍。
const PRIMA: Needle = preload("res://assets/adventure/carnival/audio/seu_otaku.tres")
## 对应正式关卡里三份经过预热的乐曲。
const CHARTS := {
	"res://assets/adventure/carnival/audio/footlights.ogg": GUEST,
	"res://assets/adventure/carnival/audio/curfew.ogg": WILD,
	"res://assets/adventure/carnival/audio/prima_donna.ogg": PRIMA
}
## 当前唱片。未开幕及谢幕时不持有正式乐曲。
var sheet: Needle
## 扬声器中正在听到的位置，秒。
var seconds := 0.0
## 含小数的拍号，小于零为引子。钢琴回环后再次为负。
var beat := 0.0
## 当前拍的整拍编号。负拍也要向下取整。
var step := 0
## 本拍进度，始终在零到一以内。
var phase := 0.0
## 只在跨过边界的这一帧为真。补帧不会补播过去的多次脚音。
var struck := false
## 低音、开镲、旋律与瞬态四路包络。只有一处读表，灯、影子与相机共用。
var levels := Vector4.ZERO
## 第几次回到开头。支持极长的战斗。
var loop := 0
## 只有掌管本场音乐的期间才允许修改这台播放器。
var _record: AudioStreamOggVorbis
## 循环点到末尾的距离，以实际导入的 Vorbis 流为准。
var _length := 0.0
## 混音线程已经回到前奏，但音箱里可能还在响最后一声。这里记住上一个混音块。
var _last_mix := 0.0
## 短暂设备切换或停摆期间保留一个连续的表演时钟。
var _stale := 0.0
## 设备停摆时不让刚才的旧音频块持续回拨。恢复后以新的混音位置为准。
var _relock := false
## 硬件的输出延迟，起播时只读一次。
var _latency := 0.0
## 无物理音频设备时，如离线写帧，音轨由引擎逐帧合成。此时墙钟没有听感上的意义。
var _offline := false
## 只有从续战暂停里起播深夜场时才临时接管全局播放器的处理模式。
var _previous_mode := -1
## 冻结时仅归还由本场按下的暂停。
var _paused := false
## 落针所在的处理帧。第一次采样后回到 -1，避免把入点留在两帧上。
var _placed_frame := -1

## [param stream] 由原生战斗阶段选出。只对已有节拍表的曲目取得同步控制，其他音乐仍由原播放器处理。
func start(stream: AudioStream) -> void:
	release()
	if stream==null:
		return
	SoundManager.play_bgm(stream)
	var player := SoundManager.bgm_play # 播放器若被另一个模式接管，不篡改其处理模式。
	if player.stream!=stream or not CHARTS.has(stream.resource_path):
		return
	_record = stream as AudioStreamOggVorbis
	sheet = CHARTS[stream.resource_path]
	hold_tree()
	_length = _record.get_length()
	_offline = AudioServer.get_driver_name()=="Dummy"
	_latency = maxf(0.0,AudioServer.get_output_latency())
	_place(0.0)

## 已在演出的曲目随专属镜头进入剧情暂停，不移动播放头。
func hold_tree() -> void:
	var player := SoundManager.bgm_play # 只在主曲确实仍由本关播放时持有。
	if _record==null or not is_instance_valid(player) or player.stream!=_record:
		return
	if player.get_tree().paused and player.process_mode!=Node.PROCESS_MODE_ALWAYS:
		_previous_mode = player.process_mode
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.stream_paused = false

## 续幕播完即恢复全局播放器的暂停行为。幕外不改变其他音乐的设置。
func hand_back() -> void:
	if _previous_mode>=0 and is_instance_valid(SoundManager.bgm_play):
		SoundManager.bgm_play.process_mode = _previous_mode as Node.ProcessMode
		_previous_mode = -1

## 清场仅归还本机，后继场景若已自行切曲不触碰其播放位置。
func release() -> void:
	hand_back()
	freeze(false)
	_record = null
	sheet = null
	struck = false
	levels = Vector4.ZERO

## [param active] 为战斗和剧院都应冻结的状态。普通暂停交给场景树，续幕期间额外弹窗才需要主动暂停。
func freeze(active: bool) -> void:
	var player := SoundManager.bgm_play # 生命周期与游戏一致，退出时可能已先行卸载。
	if _record==null or not is_instance_valid(player) or player.stream!=_record:
		_paused = false
		return
	if active and not player.stream_paused and player.playing:
		player.stream_paused = true
		_paused = true
	elif not active and _paused:
		player.stream_paused = false
		_paused = false

## 把 [param draw] 抽到的间歇靠到最近的小节线。只用 [param earliest] 到 [param latest] 实秒内的拍头。
## 跨越回环时只在尾端数一次重叠的弱起。主曲没有拍表或范围内无小节线时保留原间歇。
func intermission(draw: float, earliest: float, latest: float) -> float:
	if not sheet or not _record:
		return draw
	var winner := draw # 只有闲时演出以此起拍，战斗机关不依赖音频时刻。
	var error := INF # 离本次抽签的绝对误差，单位是秒。
	var span := _length-_record.loop_offset # 音频回到第二小节内，首拍在尾段已响过。
	for lap: int in (2 if seconds+latest>=_length else 1): # 允许下一幕跨曲尾。
		var start := seconds-lap*span # 把当前时间平移到要检索的循环。
		var index := sheet.bars.bsearch(ceili((start+earliest)*10000.0)) # 范围内第一小节。
		while index<sheet.bars.size():
			var at := sheet.bars[index]*0.0001 # 小节绝对秒数。
			var wait := at-start # 报幕前留窗。
			if wait>latest:
				break
			if wait>=earliest and (lap==0 or at>=_record.loop_offset) and absf(wait-draw)<error:
				winner = wait
				error = absf(wait-draw)
			index += 1
	return winner

## [param target] 为希望赶上的拍号。回访、短版换幕或主动跳过时可以快进，已经过去的拍不倒带。
func hurry(target: float) -> void:
	if sheet==null or beat>=target or loop>0 or SoundManager.bgm_play.stream!=_record:
		return
	var cue := sheet.time_of(target) # 在强拍前留出实际起音的几个毫秒。
	SoundManager.bgm_play.seek(cue)
	_place(cue)

## [param at] 为接下来第一格的确切秒数，上一段的落拍作废。
func _place(at: float) -> void:
	seconds = at
	loop = 0
	_last_mix = at
	_placed_frame = Engine.get_process_frames()
	_stale = 0.0
	_relock = false
	_sample()
	struck = false

## [param dt] 已剔除游戏倍率。正常设备以音频块、块内时差与硬件延迟校正。慢帧直接落在正播的那个音节上。
func advance(dt: float) -> void:
	struck = false
	if sheet==null:
		return
	var player := SoundManager.bgm_play # 其他阶段或 Boss 接管时自动退出拍表。
	if player.stream!=_record:
		release()
		return
	var pos := player.get_playback_position() # 混音线程已经送出的最后一块。
	var at := seconds+dt # 无硬件、静音预演或输出设备暂时不可用时的进度。
	var span := _length-_record.loop_offset # 回环不重播前四拍鼓滚。
	if _placed_frame>=0:
		# 揭幕的回调可能晚于本帧的导播。逐帧录制时这一格的混音已经写出，下一帧应直接走一步。
		# 同帧落针只取入点。有真实声卡时沿用延迟补偿，第一块尚未抵达听众。
		if not _offline or _placed_frame==Engine.get_process_frames():
			at = seconds
		_placed_frame = -1
	elif not _offline and player.playing:
		_stale = _stale+dt if is_equal_approx(pos,_last_mix) else 0.0
		if _stale>=0.24:
			_relock = true
		else:
			var now := pos+clampf(AudioServer.get_time_since_last_mix(),0.0,0.12)-_latency # 播放头补偿到观众耳边。
			if now-seconds < -span*0.5:
				now += span
			elif now-seconds > span*0.5:
				now -= span
			# 音频线程更新的瞬间可能略微倒退。消掉块内微抖，跨帧偏差则直接追上。
			if _relock and _stale==0.0:
				at = maxf(0.0,now)
				_relock = false
			else:
				at = maxf(seconds,now if absf(now-at)>0.028 else lerpf(at,now,0.36))
	_last_mix = pos
	if at>=_length:
		loop += 1
		at = _record.loop_offset+fposmod(at-_length,span)
	seconds = at
	_sample()

## 在同一时刻取拍和电平，避免一帧内不同部件分别读取声卡进度。
func _sample() -> void:
	beat = sheet.count_at(seconds)
	var next := floori(beat) # 起音时恰好为整数。
	struck = next!=step
	step = next
	phase = beat-step
	levels = sheet.read(seconds)
