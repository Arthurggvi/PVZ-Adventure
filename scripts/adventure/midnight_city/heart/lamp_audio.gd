## 灯架独立的机械声。跟踪实际打开的光闸，允许同一灯号熄灭、换位后再点亮。
extends Node

## 燃烧的预热时间由灯龄决定，横扫用与战场同步的时长。
const Score:=preload("heart_score.gd")
## 保留到最后的追光有独立断电尾音，供演出和灯架共同识别。
const LAST_LIGHT:=-33
## 开一盏、开整排、合闸、最后断电、预热、转台。
enum Sound { OPEN, BANK, CLOSE, DARK, PRIME, MOVE }
## 离线拟音均为单声道，交给实际机位定位。
const FOLEY:=[
	preload("res://assets/adventure/midnight_city/cinema/opus_iris.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_bank.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_shut.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_dark.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_charge.ogg"),
	preload("res://assets/adventure/midnight_city/cinema/opus_slew.ogg")]
## 五种滤色片的机械共振倍率，靛蓝灯的挡片最重。
const PITCH:=[.94,1.08,.89,.81,1.17]
## 同时保留扫灯电机、快门和外墙回声。只在这场遭遇占用声部。
const LIMIT:=16

## 保留前一帧实际受电的灯位。换场时沿用原灯号就不会重复点火。
class Fixture:
	extends RefCounted
	## 本帧仍有画面输出。
	var seen:=false
	## 已经过预热阶段，关灯时才应响一次止挡。
	var lit:=false
	## 触点声像在灯头和焦点之间，单位为战场像素。
	var x:=0.
	## 稳定的转台共振倍率。
	var pitch:=1.
	## 仅横向扫描需要持续跟随光斑，收闸时解除。
	var motor:AudioStreamPlayer2D

## 实灯编号到转台，和负责绘制的复用槽位无关。
var _lamps:Dictionary[int,Fixture]={}
## 同帧同类的事件累计横坐标、音高与数量，合并后只发声一次。
var _chords:Dictionary[int,Vector3]={}
## 声部只在需要时分配，不打断上一声的衰减。
var _voices:Array[AudioStreamPlayer2D]=[]
## 横扫途中仍由原灯号持有的声部，防止变速导致提前播完后误停下一盏灯。
var _driving:Dictionary[AudioStreamPlayer2D,bool]={}
## 秒计时，用于连续点灯的短间隔衰减。
var _clock:=0.
## 上次开闸和合闸的各自秒数，避免连续四行扫过时盖住主拍。
var _last:Dictionary[int,float]={}


## 在投射前调用。[param dt] 是灯阵推进的秒数，暂停时不计入两声间隔。
func begin_frame(dt:float) -> void:
	_clock+=dt
	_chords.clear()
	for lamp:Fixture in _lamps.values(): # 本帧没有再次投射说明锁定已失效。
		lamp.seen=false


## 在 [param x] 像素处播放 [param sound]，使用 [param db] 分贝和 [param pitch] 倍速。
## 返回转台能继续控制的声部。池满时丢弃新声，不强制切断尾音。
func _play(sound:int,x:float,db:float,pitch:float) -> AudioStreamPlayer2D:
	var voice:AudioStreamPlayer2D # 优先复用已完成的音轨。
	for available:AudioStreamPlayer2D in _voices: # 回收的声部仍隶属于本次战斗的 SFX 总线。
		if not available.playing and not _driving.has(available):
			voice=available
			break
	if voice==null:
		if _voices.size()>=LIMIT:
			return null
		voice=AudioStreamPlayer2D.new()
		voice.bus=&"SFX"
		voice.max_distance=8192.
		voice.attenuation=.12
		voice.panning_strength=1.72
		add_child(voice)
		_voices.append(voice)
	voice.global_position=Vector2(x,400.)
	voice.stream=FOLEY[sound]
	voice.volume_db=db
	voice.pitch_scale=pitch
	voice.play()
	return voice


## 灯头停转后解除 [param lamp] 对音源的独占，原声部可供下一次开闸使用。
func _stop_motor(lamp:Fixture) -> void:
	if lamp.motor!=null:
		lamp.motor.stop()
		_driving.erase(lamp.motor)
		lamp.motor=null


## 将 [param lamp] 的一次 [param sound] 机械动作计入当前灯组。
func _record(sound:int,lamp:Fixture) -> void:
	var sum:Vector3=_chords.get(sound,Vector3.ZERO) # 全组共同的声像与共振频率。
	_chords[sound]=sum+Vector3(lamp.x,lamp.pitch,1.)


## 收到 [param serial] 的真实投射。[param kind] 是技能或负值白灯，[param power] 为未降质的亮度。
## [param head] 与 [param point] 分别是灯口和脚点，单位为像素。[param age] 小于零时仅给燃烧电机预热。
func project(serial:int,kind:int,power:float,head:float,point:float,age:float) -> void:
	var warm:=kind==Score.Act.FIRE and age<0. # 红灯蓄力时挡片尚未完全打开。
	var lamp:Fixture=_lamps.get(serial) # 灯号不随渲染顺序变化。
	if lamp==null:
		if power<.185 and not warm:
			return
		lamp=Fixture.new()
		_lamps[serial]=lamp
		lamp.pitch=(PITCH[kind] if kind>=0 else .96)*(1.+.042*sin(float(serial)*4.26+_clock*3.7))
		lamp.x=head
		if warm:
			_record(Sound.PRIME,lamp)
	if power<.124 and not warm:
		return
	lamp.seen=true
	lamp.x=lerpf(head,point,.73)
	if warm:
		return
	if not lamp.lit:
		lamp.lit=true
		_record(Sound.OPEN,lamp)
		if kind==Score.Act.FIRE:
			lamp.motor=_play(Sound.MOVE,point,-17.8,1.)
			if lamp.motor!=null:
				_driving[lamp.motor]=true
	if lamp.motor!=null:
		if kind!=Score.Act.FIRE:
			_stop_motor(lamp)
		else:
			lamp.motor.global_position.x=point
			lamp.motor.pitch_scale=(3.25/Score.SWEEP)*clampf(Engine.time_scale,.5,2.)*(1.+.013*sin(float(serial)))


## 投射结束后统一处理失效、铲除、熄灭和转场。靛蓝灯每次熄灭都会释放编号。
func finish_frame() -> void:
	for serial:int in _lamps.keys(): # 先处理本帧消失的灯，再合并开闭声。
		var lamp:=_lamps[serial] # 熄灯使用它最后一次实际照到的位置。
		if lamp.seen:
			continue
		_stop_motor(lamp)
		if lamp.lit:
			_record(Sound.DARK if serial==LAST_LIGHT else Sound.CLOSE,lamp)
		_lamps.erase(serial)
	for event:int in _chords: # 同拍开四盏灯时只触发一次整排接触器。
		var chord:=_chords[event] # 递增相同能量会削波，因此只给成组的动作小幅补偿。
		var sound:=Sound.BANK if event==Sound.OPEN and chord.z>1. else event # 区分单灯与多灯合击。
		var gain:float=[-4.4,-3.7,-4.9,-5.1,-10.][sound] # 横扫电机单独发声。
		var gap:float=_clock-_last.get(event,-10.) # 不合并跨帧事件，保留依次熄灯的方向。
		_last[event]=_clock
		gain-=3.4*(1.-smoothstep(.045,.28,gap))
		_play(sound,chord.x/chord.z,gain,chord.y/chord.z)
