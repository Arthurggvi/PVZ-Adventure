## 局部剧院混音台。四个独立的演出通道，复用全局 BGM / SFX 音量，不写滑杆或跨关缓存。
extends Node

## 资源由战斗场景声明，切场预备后常驻到散场，不在扔道具的帧读盘。
const LIBRARY := {
	&"howlround": preload("res://assets/adventure/carnival/rush/howlround.ogg"),
	&"cranium": preload("res://assets/adventure/carnival/rush/cranium.ogg"),
	&"crashbar": preload("res://assets/adventure/carnival/rush/crashbar.ogg"),
	&"sprout": preload("res://assets/adventure/carnival/rush/sprout.ogg"),
	&"buckle": preload("res://assets/adventure/carnival/rush/buckle.ogg"),
	&"snag": preload("res://assets/adventure/carnival/rush/snag.ogg"),
	&"aftershock": preload("res://assets/adventure/carnival/rush/aftershock.ogg"),
	&"licorice": preload("res://assets/adventure/carnival/rush/licorice.ogg"),
	&"plush": preload("res://assets/adventure/carnival/rush/plush.ogg"),
	&"shellgame": preload("res://assets/adventure/carnival/rush/shellgame.ogg"),
	&"bonbon": preload("res://assets/adventure/carnival/rush/bonbon.ogg"),
	&"spitfire": preload("res://assets/adventure/carnival/rush/spitfire.ogg"),
	&"lostmarbles": preload("res://assets/adventure/carnival/rush/lostmarbles.ogg"),
	&"sceptre": preload("res://assets/adventure/carnival/rush/sceptre.ogg"),
	&"counterweight": preload("res://assets/adventure/carnival/rush/ratchet.ogg"),
	&"twirl": preload("res://assets/adventure/carnival/rush/twirl.ogg"),
	&"lidfall": preload("res://assets/adventure/carnival/rush/lidfall.ogg"),
	&"tripwire": preload("res://assets/adventure/carnival/rush/tripwire.ogg"),
	&"trapfloor": preload("res://assets/adventure/carnival/rush/trapfloor.ogg"),
	&"bath": preload("res://assets/adventure/carnival/rush/bath.ogg"),
	&"stretch": preload("res://assets/adventure/carnival/rush/stretch.ogg"),
	&"sag": preload("res://assets/adventure/carnival/rush/sag.ogg"),
	&"locker": preload("res://assets/adventure/carnival/rush/locker.ogg"),
	&"nail": preload("res://assets/adventure/carnival/rush/nail.ogg"),
	&"rupture": preload("res://assets/adventure/carnival/rush/rupture.ogg"),
	&"fuzz": preload("res://assets/adventure/carnival/rush/fuzz.ogg"),
	&"clack": preload("res://assets/adventure/carnival/rush/clack.ogg"),
	&"ribcage": preload("res://assets/adventure/carnival/rush/ribcage.ogg"),
	&"blip": preload("res://assets/adventure/carnival/rush/blip.ogg"),
	&"flatline": preload("res://assets/adventure/carnival/rush/flatline.ogg"),
	&"perforate": preload("res://assets/adventure/carnival/rush/perforate.ogg"),
	&"coupon": preload("res://assets/adventure/carnival/rush/coupon.ogg"),
	&"clutch": preload("res://assets/adventure/carnival/rush/clutch.ogg"),
	&"glasses": preload("res://assets/adventure/carnival/rush/glasses.ogg"),
	&"latch": preload("res://assets/adventure/carnival/rush/latch.ogg"),
	&"jaws": preload("res://assets/adventure/carnival/rush/jaws.ogg"),
	&"pricegun": preload("res://assets/adventure/carnival/rush/pricegun.ogg"),
	&"folding": preload("res://assets/adventure/carnival/rush/folding.ogg"),
	&"chairs": preload("res://assets/adventure/carnival/rush/chairs.ogg"),
	&"turncoat": preload("res://assets/adventure/carnival/rush/turncoat.ogg"),
	&"crockery": preload("res://assets/adventure/carnival/rush/crockery.ogg"),
	&"flutter": preload("res://assets/adventure/carnival/rush/flutter.ogg"),
	&"flyball": preload("res://assets/adventure/carnival/rush/flyball.ogg"),
	&"nectar": preload("res://assets/adventure/carnival/rush/nectar.ogg"),
	&"envelope": preload("res://assets/adventure/carnival/rush/envelope.ogg"),
	&"capstan": preload("res://assets/adventure/carnival/rush/capstan.ogg"),
	&"buckling": preload("res://assets/adventure/carnival/rush/buckling.ogg"),
	&"guywire": preload("res://assets/adventure/carnival/rush/guywire.ogg"),
	&"mint": preload("res://assets/adventure/carnival/rush/mint.ogg"),
	&"lastcent": preload("res://assets/adventure/carnival/rush/lastcent.ogg"),
	&"tumbler": preload("res://assets/adventure/carnival/rush/tumbler.ogg"),
	&"chute": preload("res://assets/adventure/carnival/rush/chute.ogg"),
	&"unsnap": preload("res://assets/adventure/carnival/rush/unsnap.ogg"),
	&"puncture": preload("res://assets/adventure/carnival/rush/puncture.ogg"),
	&"openwire": preload("res://assets/adventure/carnival/rush/openwire.ogg"),
	&"pickup": preload("res://assets/adventure/carnival/rush/pickup.ogg"),
	&"hangup": preload("res://assets/adventure/carnival/rush/hangup.ogg"),
	&"paperwork": preload("res://assets/adventure/carnival/rush/paperwork.ogg"),
	&"eject": preload("res://assets/adventure/carnival/rush/eject.ogg"),
	&"klaxon": preload("res://assets/adventure/carnival/rush/klaxon.ogg"),
	&"fanbelt": preload("res://assets/adventure/carnival/rush/fanbelt.ogg"),
	&"squeegee": preload("res://assets/adventure/carnival/rush/squeegee.ogg"),
	&"rime": preload("res://assets/adventure/carnival/rush/rime.ogg"),
	&"tapglass": preload("res://assets/adventure/carnival/rush/tapglass.ogg"),
	&"teardrop": preload("res://assets/adventure/carnival/rush/teardrop.ogg"),
	&"ballast": preload("res://assets/adventure/carnival/rush/ballast.ogg"),
	&"shallot": preload("res://assets/adventure/carnival/rush/shallot.ogg"),
	&"bottomless": preload("res://assets/adventure/carnival/rush/bottomless.ogg"),
	&"plop": preload("res://assets/adventure/carnival/rush/plop.ogg"),
	&"squeak": preload("res://assets/adventure/carnival/rush/squeak.ogg"),
	&"unzip": preload("res://assets/adventure/carnival/rush/unzip.ogg"),
	&"satin": preload("res://assets/adventure/carnival/rush/satin.ogg"),
	&"hush": preload("res://assets/adventure/carnival/rush/hush.ogg"),
	&"elastic": preload("res://assets/adventure/carnival/rush/elastic.ogg"),
	&"brush": preload("res://assets/adventure/carnival/rush/brush.ogg"),
	&"gaffer": preload("res://assets/adventure/carnival/rush/gaffer.ogg"),
	&"rigged": preload("res://assets/adventure/carnival/rush/rigged.ogg"),
	&"turn": preload("res://assets/adventure/carnival/rush/turn.ogg"),
	&"sling": preload("res://assets/adventure/carnival/rush/sling.ogg"),
	&"squash": preload("res://assets/adventure/carnival/rush/squash.ogg"),
	&"dribble": preload("res://assets/adventure/carnival/rush/dribble.ogg"),
	&"thwack": preload("res://assets/adventure/carnival/rush/thwack.ogg"),
	&"through": preload("res://assets/adventure/carnival/rush/through.ogg"),
	&"mouse": preload("res://assets/adventure/carnival/rush/mouse.ogg"),
	&"chew": preload("res://assets/adventure/carnival/rush/chew.ogg"),
	&"hand": preload("res://assets/adventure/carnival/rush/hand.ogg"),
	&"rewind": preload("res://assets/adventure/carnival/rush/rewind.ogg"),
	&"crayon": preload("res://assets/adventure/carnival/rush/crayon.ogg"),
	&"iris": preload("res://assets/adventure/carnival/rush/iris.ogg"),
	&"shutter": preload("res://assets/adventure/carnival/rush/shutter.ogg"),
	&"popper": preload("res://assets/adventure/carnival/rush/popper.ogg"),
	&"catchlight": preload("res://assets/adventure/carnival/rush/catchlight.ogg"),
	&"underwood": preload("res://assets/adventure/carnival/rush/underwood.ogg"),
	&"blink": preload("res://assets/adventure/carnival/rush/blink.ogg"),
	&"knock": preload("res://assets/adventure/carnival/rush/knock.ogg"),
	&"hinge": preload("res://assets/adventure/carnival/rush/hinge.ogg"),
	&"lid": preload("res://assets/adventure/carnival/rush/lid.ogg"),
	&"stamp": preload("res://assets/adventure/carnival/rush/stamp.ogg"),
	&"swoop": preload("res://assets/adventure/carnival/rush/swoop.ogg"),
	&"snap_zoom": preload("res://assets/adventure/carnival/rush/snap_zoom.ogg"),
	&"tap_mic": preload("res://assets/adventure/carnival/rush/tap_mic.ogg"),
	&"chomp": preload("res://assets/adventure/carnival/rush/chomp.ogg"),
	&"boot": preload("res://assets/adventure/carnival/audio/boot.ogg"),
	&"clap": preload("res://assets/adventure/carnival/audio/clap.ogg"),
	&"curtain": preload("res://assets/adventure/carnival/audio/curtain.ogg"),
	&"cut": preload("res://assets/adventure/carnival/audio/cut.ogg"),
	&"test": preload("res://assets/adventure/carnival/audio/test.ogg"),
	&"zap": preload("res://assets/adventure/carnival/audio/zap.ogg"),
	&"swish": preload("res://assets/adventure/carnival/audio/swish.ogg"),
	&"poof": preload("res://assets/adventure/carnival/audio/poof.ogg"),
	&"bang": preload("res://assets/adventure/carnival/audio/bang.ogg"),
	&"wind": preload("res://assets/adventure/carnival/audio/wind.ogg"),
	&"blade": preload("res://assets/adventure/carnival/audio/blade.ogg"),
	&"hail": preload("res://assets/adventure/carnival/audio/hail.ogg"),
	&"click": preload("res://assets/adventure/carnival/audio/click.ogg"),
	&"phone": preload("res://assets/adventure/carnival/audio/phone.ogg"),
	&"step": preload("res://assets/adventure/carnival/audio/step.ogg"),
	&"lens": preload("res://assets/adventure/carnival/audio/lens.ogg"),
	&"ding": preload("res://assets/adventure/carnival/audio/ding.ogg"),
	&"ratchet": preload("res://assets/adventure/carnival/audio/ratchet.ogg"),
	&"laugh": preload("res://assets/adventure/carnival/audio/laugh.ogg"),
	&"ovation": preload("res://assets/adventure/carnival/audio/ovation.ogg"),
	&"boo": preload("res://assets/adventure/carnival/audio/boo.ogg"),
	&"cough": preload("res://assets/adventure/carnival/audio/cough.ogg"),
	&"wings": preload("res://assets/adventure/carnival/audio/wings.ogg"),
	&"bow": preload("res://assets/adventure/carnival/audio/bow.ogg"),
	&"victory": preload("res://assets/adventure/carnival/audio/victory.ogg"),
	&"lastcall": preload("res://assets/adventure/carnival/audio/lastcall.ogg"),
	&"roll": preload("res://assets/adventure/carnival/audio/roll.ogg"),
}
## 随主曲进度读出的节拍和灯控。换节目、反应、主动停奏时都不重新起拍。
var needle := preload("res://scripts/adventure/carnival/conductor.gd").new()
## 主持人独立干音。未绑定真实 take 时一直为空，不发行任何合成语音。
var voice: AudioStreamPlayer
## 乐队短曲与鼓滚。
var score: AudioStreamPlayer
## 观众反应彼此替换，不重复堆叠。
var seats: AudioStreamPlayer
## 固定大小的舞台拟音池，允许叠加落地、啸叫等声音。
var _foley: Array[AudioStreamPlayer] = []
## 循环选用固定拟音池内的下一个空位。
var _head := 0
## 已让位的主曲电平，只暂时控制正在播放的本场三首曲目。
var _attenuation := 0.0
## 改动前的播放器电平，离场还原。
var _reference := 0.0
## 临时抑制期间持有的曲目，避免碰到其他场景的音量。
var _owner_stream: AudioStream
## 临时空拍在当前小节里的进度，走完一小节即回到原混音。
var _dip := 1.0
## 发起空拍时实测的四拍时长，跨越曲尾也不重置计时。
var _bar := 1.8
## 仅给谢幕断电用。演出中的错拍不影响追光和节奏。
var muted := false
## 冷场的临时衰减量，分贝为正，保留原主曲播放头。
var pause_for_laughs := 0.0
## 菜单暂停时连同现场同期声一起暂停。
var _frozen := false

## 只接收台下战斗声的临时总线，不持有全局音量或易变的总线编号。
var _floor_bus: StringName
## 台口观众、主持人与机关给战斗混音提供侧链。
var _front_bus: StringName
## 仅在本关主动停奏和高密度配乐时调低战斗层。
var _floor_gain: AudioEffectAmplify

## 只创建现场用到的物理声道。字幕和实景角色不会产生第二份人声。
func _ready() -> void:
	score = _channel(&"Band",&"BGM")
	seats = _channel(&"Audience",&"SFX")
	voice = _channel(&"CV",&"SFX")
	for i: int in 8: # 道具同时落地时有独立的尾音。
		_foley.append(_channel(StringName("Foley%d"%i),&"SFX"))

## 创建名为 [param title] 的本场声道，送往原工程的 [param bus]。
func _channel(title: StringName, bus: StringName) -> AudioStreamPlayer:
	var node := AudioStreamPlayer.new() # 现场声不跨战斗复用。
	node.name = title
	node.bus = bus
	add_child(node)
	return node

## 用工程原有的环境路由区分台下战斗和台口同期声。私有声道都回到 SFX，菜单操作始终直达原总线。
## 已有其他环境持有音场时保留原混音。开幕只申请一次，跨幕和普通暂停均不重建。
func seat_orchestra() -> void:
	if _floor_gain != null or AudioServer.get_bus_index(&"SFX")<0:
		return
	if SoundManager.spatial_sfx_bus()!=&"SFX" or SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)!=&"SFX":
		return
	_floor_bus = _new_bus("CarnivalFloor")
	_front_bus = _new_bus("CarnivalFront")
	# 舞台声道在右边先被混合，让角色、观众和机关的实际波形压低战斗声，闭嘴时不会一直抽动。
	var compressor := AudioEffectCompressor.new() # 控制连射与鼓点重叠的峰值，不处理音乐或交互提示。
	compressor.sidechain = _front_bus
	compressor.threshold = -21.5
	compressor.ratio = 2.3
	compressor.attack_us = 1700.0
	compressor.release_ms = 180.0
	compressor.gain = 0.0
	var index := AudioServer.get_bus_index(_floor_bus) # 本次安装期间的临时索引。
	AudioServer.add_bus_effect(index,compressor)
	_floor_gain = AudioEffectAmplify.new()
	_floor_gain.volume_db = -3.8
	AudioServer.add_bus_effect(index,_floor_gain)
	for track: AudioStreamPlayer in get_children(): # 短曲沿用 BGM 音量。
		if track!=score:
			track.bus = _front_bus
	SoundManager.set_environment_routes(self,_floor_bus,_floor_bus)

## 在音频表末尾追加一条以 [param prefix] 和本次场景实例号命名的子总线，返回稳定名称。
func _new_bus(prefix: String) -> StringName:
	var name_id := StringName("%s_%s"%[prefix,get_instance_id()]) # 交叠切场时也不重名。
	var index := AudioServer.bus_count # 低索引的全局音乐、音效顺序不变。
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,name_id)
	AudioServer.set_bus_send(index,&"SFX")
	return name_id

## 先交还原生战斗池和啃咬分组，再从右向左移除本场创建的两条总线。
func _leave_pit() -> void:
	if _floor_gain == null:
		return
	SoundManager.clear_environment_routes(self)
	for track: AudioStreamPlayer in get_children(): # 角色随场景离场，短音效可以由项目清退流程接手。
		if track!=score:
			track.bus = &"SFX"
	for bus_name: StringName in [_front_bus,_floor_bus]: # 名称核对后再撤销，其他环境可能已经移走自己的声道。
		var index := AudioServer.get_bus_index(bus_name) # 动态定位。
		if index>0:
			AudioServer.remove_bus(index)
	_floor_gain = null
	_floor_bus = &""
	_front_bus = &""

## [param key] 为无台词的机关声，使用 [param db] 分贝增益和 [param pitch] 的回放音高。
func fx(key: StringName, db: float = -3.5, pitch: float = 1.0) -> void:
	if key.is_empty():
		return
	var slot := _foley[_head] # 在重复动作中优先让刚响过的声音保留尾部。
	_head = (_head+1)%_foley.size()
	slot.stream = LIBRARY[key]
	slot.volume_db = db
	slot.pitch_scale = pitch
	slot.play()

## [param key] 为导演让观众发出的反应。冷场只停观众，不关背景音乐和战斗声。
func audience(key: StringName) -> void:
	seats.stop()
	if LIBRARY.has(key):
		seats.stream = LIBRARY[key]
		seats.volume_db = -2.3 if key == &"cough" else -4.0
		seats.play()

## [param key] 只用于谢幕旧乐队与抽签鼓滚。空名解除主动停奏，主曲期间不叠第二条旋律。
## [param fast] 用于台词停乐后精确接回原曲重音，保留约十分之一秒的电平恢复。
func sting(key: StringName, fast := false) -> void:
	score.stop()
	if fast and muted:
		_attenuation = minf(_attenuation,6.0)
	muted = false
	if not key.is_empty():
		score.stream = LIBRARY[key]
		score.volume_db = -5.5 if key == &"roll" else -0.5
		score.play()

## 停掉独立的滚鼓，主唱片只在一小节内渐弱再恢复。不挂起唱针、舞步或舞台灯。
func take_breath() -> void:
	score.stop()
	_dip = 0.0
	if needle.sheet:
		_bar = needle.sheet.time_of(needle.beat+4.0)-needle.sheet.time_of(needle.beat)
	else:
		_bar = 1.8

## 谢幕空台熄屏时关闭残留的短乐。
func stop_band() -> void:
	muted = true
	score.stop()
	duck(0.0)

## 只在 [param take] 存在时启用 CV 声道，绝不自动用拟声代替对白。
func speak(take: AudioStream) -> void:
	voice.stop()
	voice.stream = take
	if take != null:
		voice.play()

## 进入普通菜单或选卡暂停时冻结正在播放的台口声，[param active] 为暂停状态。
func freeze(active: bool) -> void:
	needle.freeze(active)
	if _frozen == active:
		return
	_frozen = active
	for track: AudioStreamPlayer in get_children(): # 节目由同一只舞台钟恢复。
		if track.playing or track.stream_paused:
			track.stream_paused = active

## 以 [param dt] 秒推动本场背景音乐避让。通道电平独立于用户音量总线。
func duck(dt: float) -> void:
	if _floor_gain!=null:
		var floor_db := -12.8 if muted else (-6.2 if score.playing or voice.playing else -3.8) # 停奏时仍能听见咀嚼和命中。
		var slope := 110.0 if floor_db<_floor_gain.volume_db else 24.0 # 压低快，回到普通音量慢。
		_floor_gain.volume_db = move_toward(_floor_gain.volume_db,floor_db,dt*slope)
	var main := SoundManager.bgm_play # 正式阶段音乐仍由主战斗管理器换轨。
	if not is_instance_valid(main):
		return
	if main.stream != _owner_stream:
		release_music()
		if main.stream == null or not main.stream.resource_path.begins_with("res://assets/adventure/carnival/"):
			return
		_owner_stream = main.stream
		_reference = main.volume_db
	if _owner_stream == null:
		return
	var target := 6.0 if voice.playing else (4.0 if score.playing else 0.0) # 滚奏压低主乐，台词只给真实干音让位。
	target = maxf(target,pause_for_laughs)
	if _dip<1.0:
		_dip = minf(1.0,_dip+dt/_bar)
		# 前半拍后退，第二拍起归还音乐。与人声取较大值，不能重复扣电平。
		var arc := smoothstep(0.0,0.14,_dip)*(1.0-smoothstep(0.32,1.0,_dip))
		target = maxf(target,5.0*arc)
	if muted:
		_attenuation = 72.0
	else:
		_attenuation = move_toward(_attenuation,target,dt*(32.0 if target>_attenuation else 13.0))
	main.volume_db = _reference-_attenuation

## 只交还自己改动过的播放增益，避免串到下一关或菜单。
func release_music() -> void:
	if _owner_stream != null and is_instance_valid(SoundManager.bgm_play):
		if is_equal_approx(SoundManager.bgm_play.volume_db,_reference-_attenuation):
			SoundManager.bgm_play.volume_db = _reference
	_owner_stream = null
	_attenuation = 0.0

## 抢占节目或跳过片段时收回所有演出声道。
## 正常说完时 [param tails] 允许观众和拟音放完尾声。过场、跳过、结算均立即归零。
func clear(tails := false) -> void:
	pause_for_laughs = 0.0
	_dip = 1.0
	muted = false
	for track: AudioStreamPlayer in get_children(): # 跨幕不遗留观众声。
		if not tails or track==score or track==voice:
			track.stop()
		track.stream_paused = false
	_frozen = false
	# 同一唱片上的自然收场由下一帧继续回推电平，换场或跳过才立即归还。
	if not tails:
		release_music()

## 随关卡实例离场，确保全局播放器不会被留在停机状态。
func _exit_tree() -> void:
	needle.release()
	_leave_pit()
	release_music()
