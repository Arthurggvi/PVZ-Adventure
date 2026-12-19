## 本关雨的唯一表现端。天气强度来自 BattleWeatherDirector；雨滴时钟与行程独立。
extends Node2D

const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
const RAIN_SHADER := preload("res://shaders/adventure/midnight_city/city_rain_volume.gdshader")
const RAIN_TRACK := preload("res://assets/audio/sounds/rain.ogg")
const ROAD_TRACK := preload("res://resources/audio/sfx/storm_rain.ogg")
var _world: Node
var _optics: ShaderMaterial
var _planes: Array[Polygon2D] = []
var _materials: Array[ShaderMaterial] = []
var _rain: float=0.0
var _lens: float=0.0
var _clock: float=0.0
## 普通阶段保留部分旧湿路，不产生正在落下的水滴。
var _wetness: float=.32
var _rain_audio: AudioStreamPlayer
var _road_audio: AudioStreamPlayer
var _audio_bus: StringName
var _filter: AudioEffectLowPassFilter
var _audio_gain: float=0.0
var _reduced: bool=false

func setup(world: Node, optics: ShaderMaterial) -> void:
	_world=world
	_optics=optics
	var front:=CanvasLayer.new()
	front.name="NearRainBeforeOcclusion"
	front.layer=2 # 真实近景遮挡层为 3，最终光学层为 7，卡槽为 8。
	front.follow_viewport_enabled=true
	add_child(front)
	var left:=Deck.grid_point(0,0)
	var right:=Deck.grid_point(Deck.COLUMNS,0)
	var near_left:=Deck.grid_point(0,Deck.ROWS)
	var near_right:=Deck.grid_point(Deck.COLUMNS,Deck.ROWS)
	for band: int in range(3):
		var plane:=Polygon2D.new()
		plane.name=["FarRain","MidRain","NearRain"][band]
		plane.polygon=PackedVector2Array([Vector2(-400,-260),Vector2(1822,-260),Vector2(1822,1060),Vector2(-400,1060)])
		var material:=ShaderMaterial.new()
		material.shader=RAIN_SHADER
		material.set_shader_parameter("band",band)
		material.set_shader_parameter("road_irradiance",world.road_field_texture())
		material.set_shader_parameter("scene_light_data",world.light_data_texture())
		material.set_shader_parameter("board_edges",Vector4(left.x,right.x,near_left.x,near_right.x))
		material.set_shader_parameter("board_y",Vector2(left.y,near_right.y))
		plane.material=material
		plane.visible=false
		if band==2:
			front.add_child(plane)
		else:
			plane.z_index=band+1
			add_child(plane)
		_planes.append(plane)
		_materials.append(material)
	_make_audio()

func _make_audio() -> void:
	# 两个已有音频资产，独立场景总线与原生 SFX 设置共存；不修改全局音量。
	_audio_bus=StringName("MidnightRain_%s"%get_instance_id())
	AudioServer.add_bus()
	var index:=AudioServer.bus_count-1
	AudioServer.set_bus_name(index,_audio_bus)
	AudioServer.set_bus_send(index,&"SFX")
	AudioServer.set_bus_volume_db(index,-7.0)
	_filter=AudioEffectLowPassFilter.new()
	_filter.cutoff_hz=5300.0
	AudioServer.add_bus_effect(index,_filter)
	_rain_audio=_voice(RAIN_TRACK,&"RainOnDeck")
	_road_audio=_voice(ROAD_TRACK,&"WetRoadHiss")

func _voice(source: AudioStream, label: StringName) -> AudioStreamPlayer:
	var voice:=AudioStreamPlayer.new()
	var stream:=source.duplicate() as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop=true
	voice.name=label
	voice.stream=stream
	voice.bus=_audio_bus
	voice.volume_db=-80.0
	add_child(voice)
	return voice

## [param strength] 是唯一阶段时间轴的雨势和湿镜头值。
func set_weather_strength(strength: Vector2) -> void:
	_rain=clampf(strength.x,0.0,1.0)
	_lens=clampf(strength.y,0.0,1.0)

func set_reduced(reduced: bool) -> void:
	_reduced=reduced
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("reduced_quality",reduced)

## 真实秒数推进雨滴、水膜和声音；运动斜率读取车辆速度。
func advance(seconds: float,speed: float,distance: float,foot: Vector2,rotor: float,spot: Vector2,head: Vector2,lamp: float) -> void:
	if not is_instance_valid(_world):
		return
	_clock+=maxf(0.0,seconds)
	var target:=clampf(.32+_rain*.86,.32,.94)
	_wetness=lerpf(_wetness,target,1.0-exp(-seconds*(.22 if target>_wetness else .055)))
	_world.set_city_weather(_rain,_wetness,_clock)
	for band: int in range(_planes.size()):
		var plane:=_planes[band]
		plane.visible=_rain>.002 and (not _reduced or band==1)
		if not plane.visible:
			continue
		var material:=_materials[band]
		material.set_shader_parameter("rain_amount",_rain)
		material.set_shader_parameter("clock_seconds",_clock)
		material.set_shader_parameter("travel",distance)
		material.set_shader_parameter("speed",speed)
		material.set_shader_parameter("rotor_foot",foot)
		material.set_shader_parameter("rotor_strength",rotor)
		material.set_shader_parameter("lamp_source",head)
		material.set_shader_parameter("spot",spot)
		material.set_shader_parameter("lamp_energy",lamp)
	if _optics!=null:
		_optics.set_shader_parameter("rain_lens",0.0 if _reduced else _lens)
		_optics.set_shader_parameter("rain_clock",_clock)
	_mix_audio(seconds,speed)

func _mix_audio(seconds: float,speed: float) -> void:
	if not is_instance_valid(_rain_audio):
		return
	_audio_gain=lerpf(_audio_gain,_rain,1.0-exp(-seconds*3.0))
	var cover: float=_world.rain_cover()
	_filter.cutoff_hz=lerpf(5700.0,2200.0,cover)
	_set_voice(_rain_audio,_audio_gain*.34*(1.0-cover*.62))
	_set_voice(_road_audio,_audio_gain*_wetness*.18*clampf(speed/420.0,.12,1.25))

func _set_voice(voice: AudioStreamPlayer,gain: float) -> void:
	voice.volume_db=linear_to_db(maxf(.0001,gain))
	if gain>.001 and not voice.playing:
		voice.play()
	elif gain<.0005 and voice.playing:
		voice.stop()

func surface_wetness() -> float:
	return _wetness

func diagnostics() -> Dictionary:
	return {"rain":_rain,"wetness":_wetness,"lens":_lens,"clock":_clock,
		"visible_layers":_planes.filter(func(p: Polygon2D)->bool:return p.visible).size(),
		"rain_audio":is_instance_valid(_rain_audio) and _rain_audio.playing,
		"wheel_sources":_world._rain_wake._sources.size(),
		"wheel_spray_instances":_world._rain_wake._mesh.visible_instance_count if _world._rain_wake.visible else 0}

func _exit_tree() -> void:
	for voice: AudioStreamPlayer in [_rain_audio,_road_audio]:
		if is_instance_valid(voice):
			voice.stop()
	if _audio_bus!=&"":
		var index:=AudioServer.get_bus_index(_audio_bus)
		if index>=0:
			AudioServer.remove_bus(index)
