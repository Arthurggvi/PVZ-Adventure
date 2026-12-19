## Preview-only additive gain leases. Respects player sliders; exact effect identity cleanup.
extends RefCounted
var effects:Dictionary={}
func bind(furnace:Node)->void:
	var buses:Array[StringName]=[&"BGM",furnace.call("boss_environment_audio_bus")]
	for bus:StringName in buses:
		if bus in [&"SFX",&"Master",&""] or effects.has(bus):continue
		var idx:int=AudioServer.get_bus_index(bus)
		if idx<0:continue
		var effect:=AudioEffectAmplify.new();effect.volume_db=0.
		AudioServer.add_bus_effect(idx,effect);effects[bus]=effect
func sample(q:Dictionary)->void:
	var t:float=q.t;var a:float=q.age
	var duck:float=(8.+8.*float(q.pressure))*smoothstep(.15,float(q.command)+.6,t)
	if not q.final:duck*=.64
	duck+=26.*float(q.hush)+4.*float(q.jet)
	duck*=1.-smoothstep(3.2,5.6,a) if not q.final else 1.
	for bus:StringName in effects:
		var e:AudioEffectAmplify=effects[bus]
		e.volume_db=-duck if bus==&"BGM" else -5.*float(q.pressure)-29.*float(q.hush)-5.*smoothstep(0.,.2,a)
func cleanup()->void:
	for bus:StringName in effects:
		var idx:int=AudioServer.get_bus_index(bus)
		if idx<0:continue
		for i:int in range(AudioServer.get_bus_effect_count(idx)-1,-1,-1):
			if AudioServer.get_bus_effect(idx,i)==effects[bus]:AudioServer.remove_bus_effect(idx,i)
	effects.clear()
