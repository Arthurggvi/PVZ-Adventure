## Six spatial city voices feed a dedicated ambience group under SFX.
## Only this group receives fixed headroom trim; BGM and battle SFX retain their levels.
extends Node
const ART := "res://assets/adventure/midnight_city/cinema/"
const TRACKS := ["city_road_air","city_vehicle_pass","city_rail_rumble","city_commercial_pa","city_shop_pa","city_station_pa"]
var _channels: Array[Dictionary]=[]
var _world: Node
var _elapsed: float=0.0
var _activity: float=0.0
const AMBIENCE_TRIM_DB := -3.5
const MASTER_CEILING_DB := -2.0
var _ambience_bus: StringName = &""
var _limiter: AudioEffectHardLimiter
var _quiet: float=0.0
var _district_mix:=Vector3.ZERO
var _running: bool=false

func configure(world: Node) -> void:
	_world=world
	if _ambience_bus != &"":
		return # Configuration owns exactly one group and one final peak guard.
	# Reserve headroom on the city-owned group rather than the shared Master.
	# Append the group before its source buses so every send flows left to SFX.
	_ambience_bus = StringName("MidnightCityAmbienceGroup_%s" % get_instance_id())
	AudioServer.add_bus()
	var group_index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(group_index, _ambience_bus)
	AudioServer.set_bus_send(group_index, &"SFX")
	AudioServer.set_bus_volume_db(group_index, AMBIENCE_TRIM_DB)
	# Final peak protection only; no fixed attenuation of BGM or combat SFX.
	var master := AudioServer.get_bus_index(&"Master")
	_limiter = AudioEffectHardLimiter.new()
	_limiter.ceiling_db = MASTER_CEILING_DB
	_limiter.release = .09
	AudioServer.add_bus_effect(master, _limiter)
	for index: int in range(TRACKS.size()):
		var stream:=load(ART+TRACKS[index]+".ogg") as AudioStreamOggVorbis
		assert(stream!=null)
		stream=stream.duplicate() as AudioStreamOggVorbis
		stream.loop=true
		var bus:=StringName("MidnightCityAmbience_%s_%d"%[get_instance_id(),index])
		AudioServer.add_bus()
		var bi:=AudioServer.bus_count-1
		AudioServer.set_bus_name(bi,bus)
		AudioServer.set_bus_send(bi, _ambience_bus)
		var filter:=AudioEffectLowPassFilter.new()
		filter.cutoff_hz=4200.0
		var panner:=AudioEffectPanner.new()
		AudioServer.add_bus_effect(bi,filter,0)
		AudioServer.add_bus_effect(bi,panner,1)
		var voice:=AudioStreamPlayer.new()
		voice.name=TRACKS[index]
		voice.stream=stream
		voice.bus=bus
		voice.volume_db=-80.0
		add_child(voice)
		_channels.append({"bus":bus,"filter":filter,"panner":panner,"voice":voice,"gain":0.0})
	process_mode=Node.PROCESS_MODE_PAUSABLE

func _mix(index: int, gain: float, pan: float, cutoff: float, pitch: float,dt: float) -> void:
	var entry: Dictionary=_channels[index]
	var voice: AudioStreamPlayer=entry["voice"]
	var filter: AudioEffectLowPassFilter=entry["filter"]
	var panner: AudioEffectPanner=entry["panner"]
	var k:=1.0-exp(-dt*3.8)
	var level:=lerpf(float(entry["gain"]),gain,k)
	entry["gain"]=level
	voice.volume_db=linear_to_db(maxf(.0001,level))
	panner.pan=lerpf(panner.pan,clampf(pan,-.88,.88),k)
	filter.cutoff_hz=lerpf(filter.cutoff_hz,cutoff,k)
	voice.pitch_scale=lerpf(voice.pitch_scale,clampf(pitch,.75,1.30),k)
	if not voice.playing and level>.002:
		voice.play()
	elif voice.playing and level<.0005:
		voice.stop()

func advance(seconds: float,speed: float) -> void:
	if seconds<=0.0 or not is_instance_valid(_world) or _channels.is_empty():
		return
	_elapsed+=seconds
	if _elapsed<1.0/18.0:
		return
	var dt:=minf(_elapsed,.18)
	_elapsed=0.0
	var traffic: Dictionary=_world.transport_sound_activity()
	var retail: Dictionary=_world.commercial_sound_activity()
	var car_x: float=float(traffic["car_x"])
	var car_near: float=float(traffic["car_near"])
	var rail_x: float=float(traffic["rail_x"])
	var rail_near: float=float(traffic["rail_near"])
	var density: float=float(retail["density"])
	_quiet=lerpf(_quiet,float(retail["quiet"]),1.0-exp(-dt*2.0))
	_activity=lerpf(_activity,density*(1.0-.88*_quiet),1.0-exp(-dt*1.9))
	var relative:=speed/420.0
	# The moving listener hears continuous air and tyres. In quiet sections
	# a slight bass-led cabin bed replaces the dense commercial noise.
	_mix(0,lerpf(.23,.32,_quiet)*clampf(relative,.55,1.25),0.0,lerpf(4300.0,1850.0,_quiet),.97+.05*relative,dt)
	# Radial velocity in m/s, from actual relative source geometry. Doppler
	# is independent of the arbitrary left/right pan sign.
	var car_doppler:=343.0/maxf(240.0,343.0+float(traffic["car_radial"]))
	var rail_doppler:=343.0/maxf(240.0,343.0+float(traffic["rail_radial"]))
	_mix(1,.28*car_near,car_x/38.0,lerpf(720.0,3900.0,car_near),car_doppler,dt)
	_mix(2,.21*rail_near*float(retail.get("transit_gain",1.0)),rail_x/180.0,lerpf(420.0,1500.0,rail_near),rail_doppler,dt)
	var desired: Vector3=retail["district_mix"]
	_district_mix=_district_mix.lerp(desired,1.0-exp(-dt*2.3))
	var gain:=lerpf(.43,.26,_quiet)*_activity
	# Separate entertainment, shopping, and public transit sources. Their
	# relative volumes are spatially located and smoothly crossfaded.
	var pans: Vector3=retail["district_pan"]
	_mix(3,gain*_district_mix.x,pans.x*.76,lerpf(520.0,2250.0,_activity),1.0,dt)
	_mix(4,gain*_district_mix.y,pans.y*.76,lerpf(560.0,2500.0,_activity),1.0,dt)
	_mix(5,gain*_district_mix.z,pans.z*.68,lerpf(420.0,1780.0,_activity),1.0,dt)
	_running=true

func diagnostics() -> Dictionary:
	return {"voices":_channels.size(),"active":_running,"retail_density":_activity,
		"quiet":_quiet,"district_mix":str(_district_mix),"master_trim_db":0.0,
		"ambience_trim_db":AMBIENCE_TRIM_DB,"limiter_ceiling_db":MASTER_CEILING_DB}

func _exit_tree() -> void:
	for entry: Dictionary in _channels:
		var voice: AudioStreamPlayer=entry["voice"]
		if is_instance_valid(voice):
			voice.stop()
		var i:=AudioServer.get_bus_index(entry["bus"])
		if i>=0:
			AudioServer.remove_bus(i)
	_channels.clear()
	# Remove source buses before their send target; never touch another scene bus.
	if _ambience_bus != &"":
		var group_index := AudioServer.get_bus_index(_ambience_bus)
		if group_index >= 0:
			AudioServer.remove_bus(group_index)
		_ambience_bus = &""
	var master:=AudioServer.get_bus_index(&"Master")
	if master>=0:
		for i: int in range(AudioServer.get_bus_effect_count(master)-1,-1,-1):
			var effect:=AudioServer.get_bus_effect(master,i)
			if effect == _limiter:
				AudioServer.remove_bus_effect(master,i)
	_limiter = null
	_running = false
