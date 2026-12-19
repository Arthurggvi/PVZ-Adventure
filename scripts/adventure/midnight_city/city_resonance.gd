## 车内、廊道和隔岸投影的独立声场。所有声部经本局 SFX 出声，退出后撤销附加效果。
extends Node

## 连续的电驱轴承声。
var _motor: AudioStreamPlayer
## 风挡近雨，和既有的湿路、远雨分开混合。
var _glass: AudioStreamPlayer
## 伸缩缝前后轮错开的两次触发。
var _axles: Array[AudioStreamPlayer]=[]
## 对岸游动的声源。
var _song: AudioStreamPlayer
## 本局专有的隧道反射和表面低通。
var _tunnel:=AudioEffectReverb.new()
## 室内声反射的额外低通。
var _muffle:=AudioEffectLowPassFilter.new()
## 鲸鸣水平声像，不影响其余音轨。
var _bearing:=AudioEffectPanner.new()
## 只给本关的城市环境总线挂载隔音效果。
var _exterior:=AudioEffectLowPassFilter.new()
## 局部环境总线名，未安装城市混音时留空。
var _outside: StringName
## 车队和广播两个私有声道，退出场景一并撤销。
var _buses: Array[StringName]=[]
## 上帧米数。暂停和预览跳转不补播路缝声。
var _last: float=-1.
## 近雨潮汐的平滑包络。
var _wet:=0.
## 一次掠过只触发一声，直至离开投影区。
var _heard:=false


## [param prefix] 只区分本局两路声场。返回已接入 SFX 的混音组。
func _bus(prefix: String) -> StringName:
	var key:=StringName(prefix+str(get_instance_id())) # 不借用共享总线的效果槽。
	AudioServer.add_bus()
	var index:=AudioServer.bus_count-1 # 新声道在最右端，向左混入 SFX。
	AudioServer.set_bus_name(index,key)
	AudioServer.set_bus_send(index,&"SFX")
	_buses.append(key)
	return key


## [param clip] 音源只在本关装载。[param looped] 为循环声部，[param mix] 指定本地发送目标。
func _source(clip: AudioStreamOggVorbis,looped: bool,mix: StringName) -> AudioStreamPlayer:
	var voice:=AudioStreamPlayer.new() # 每路独立调整速度和包络。
	var take:=clip.duplicate() as AudioStreamOggVorbis # 不改共享资源的循环标记。
	take.loop=looped
	voice.stream=take
	voice.bus=mix
	voice.volume_db=-80.
	add_child(voice)
	return voice


## 安装本局声场。[param street] 允许缺少单独的城市音轨，保留前景音效。
func setup(street: Node) -> void:
	var cabin:=_bus("DriftCabin") # 电驱、轮缝和玻璃共用隧道声。
	var broadcast:=_bus("DriftHorizon") # 对岸鲸鸣。
	_tunnel.room_size=.77
	_tunnel.damping=.56
	_tunnel.predelay_msec=47.
	_tunnel.wet=.035
	_tunnel.dry=.98
	_muffle.cutoff_hz=12400.
	AudioServer.add_bus_effect(AudioServer.get_bus_index(cabin),_muffle)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(cabin),_tunnel)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(broadcast),_bearing)
	if is_instance_valid(street) and street.has_method(&"configure"):
		_outside=street.get("_ambience_bus")
		var ambient:=AudioServer.get_bus_index(_outside) # 门架以外的车流和广播隔着墙衰减。
		if ambient>=0:
			_exterior.cutoff_hz=17300.
			AudioServer.add_bus_effect(ambient,_exterior)
	_motor=_source(preload("res://assets/adventure/midnight_city/cinema/drift_drive.ogg"),true,cabin)
	_glass=_source(preload("res://assets/adventure/midnight_city/cinema/drift_canopy.ogg"),true,cabin)
	_song=_source(preload("res://assets/adventure/midnight_city/cinema/drift_call.ogg"),false,broadcast)
	for i: int in range(2): # 前后轮组触缝相距二十米。
		_axles.append(_source(preload("res://assets/adventure/midnight_city/cinema/drift_joint.ogg"),false,cabin))


## [param drive] 提供实际行程、时钟、雨量和洞内位置，[param speed] 是米速。
## [param echo] 使用鲸的真实横向位置与功率，[param loss] 失守时切断电机，[param dt] 为演出秒数。
func advance(drive: Vector4,speed: float,echo: Vector2,loss: float,dt: float) -> void:
	if dt<=0.:
		return
	var roof:=drive.w # 门洞处按车身进入长度混合声场。
	var fade:=1.-smoothstep(.16,.64,loss) # 保留警报和通用失败音乐的空间。
	var pace:=clampf(speed/40.,.12,1.42) # 各档位在同一个速度域插值。
	_exterior.cutoff_hz=lerpf(17300.,780.,roof)
	_muffle.cutoff_hz=lerpf(12400.,2800.,roof)
	_tunnel.wet=.035+.41*roof
	_motor.pitch_scale=clampf(.5+.53*pace,.58,1.28)
	_motor.volume_db=linear_to_db(maxf(.0001,(.093+.061*pace+.063*roof)*fade))
	if not _motor.playing and fade>.01:
		_motor.play()
	_wet=lerpf(_wet,drive.z*(1.-roof*.96),1.-exp(-dt*4.32))
	_glass.volume_db=linear_to_db(maxf(.0001,_wet*(.26+.093*pace)*(.16+.84*fade)))
	if _wet>.015 and not _glass.playing:
		_glass.play()
	elif _wet<=.01 and _glass.playing:
		_glass.stop()
	if _last>=0. and drive.x>_last and drive.x-_last<4. and fade>.54:
		for i: int in range(2): # 用与伸缩缝材质相同的 42 米模数，不靠独立音效定时器。
			var offset:=12.4 if i==0 else -7.65 # 前沿和尾轴世界位置的反向偏移。
			if floorf((_last+offset+21.)/42.)!=floorf((drive.x+offset+21.)/42.):
				var impact:=_axles[i] # 后轴经过接缝时稍近，音高略低。
				impact.pitch_scale=1.16+pace*.094-float(i)*.21
				impact.volume_db=-20.6+2.5*roof+float(i)*1.45
				impact.play()
	_last=drive.x
	if echo.y>.055:
		_bearing.pan=clampf(echo.x/23.,-.81,.81)
		if not _heard and loss<0.:
			_heard=true
			_song.play()
		_song.volume_db=linear_to_db(maxf(.0001,.34*(.46+.54*echo.y)*fade))
	elif _heard:
		_heard=false
		_song.stop()


## 在场景离树时撤掉自己安装的低通，不触碰用户音量或其它关卡的混音器。
func _exit_tree() -> void:
	var ambient:=AudioServer.get_bus_index(_outside) if _outside!=&"" else -1 # 原生城市音轨可能已先行释放。
	if ambient>=0:
		for i: int in range(AudioServer.get_bus_effect_count(ambient)-1,-1,-1): # 仅按效果实例身份移除。
			if AudioServer.get_bus_effect(ambient,i)==_exterior:
				AudioServer.remove_bus_effect(ambient,i)
	for channel: StringName in _buses: # 两个独立子混音器。
		var idx:=AudioServer.get_bus_index(channel) # 移除前重新查询，防止索引移动。
		if idx>0:
			AudioServer.remove_bus(idx)
	_buses.clear()
