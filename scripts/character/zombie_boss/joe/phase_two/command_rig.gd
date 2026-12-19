## Native source body and joint curves; a preview clock retimes approved actions.
## Art switches only at their registered idle crossfade endpoints.
extends RefCounted
const Motion=preload("res://scripts/character/zombie_boss/joe/joe_motion.gd")
var body:Node2D
var prepared:Dictionary={}
## Continue the native breathing clock instead of restarting the body shader.
var clock_origin:float=0.
func bind(actor:Node2D,ready:Dictionary)->void:
	body=actor;prepared=ready;clock_origin=float(body.get("_clock"))
	print("JOE_NATIVE_ART_READY files=",prepared.size())
func _sample(action:StringName,source:float,t:float)->void:
	assert(body.select(action,prepared))
	body.sample(source,clock_origin+t)
func sample(t:float)->void:
	if t<4.0:
		# A restrained reaction on the actual survivor, settling into the existing command.
		assert(body.select(&"idle",prepared))
		var response:float=smoothstep(.15,1.65,t)*(1.-smoothstep(2.65,3.95,t))
		var state:Dictionary=Motion.pose(&"idle",0.)
		state.lean=-.026*response;state.sink=12.*response
		state.cloth+=1.8*response;state.energy+=.32*response;state.strain=.28*response
		body.apply_pose(state,clock_origin+t)
	elif t<12.10:
		var source:float=0.
		if t<5.55:source=lerpf(0.,.96,smoothstep(4.,5.55,t))
		elif t<10.4:source=lerpf(.96,1.07,smoothstep(5.55,10.4,t))
		else:source=lerpf(1.07,2.05,smoothstep(10.4,12.1,t))
		_sample(&"summon",source,t)
	elif t<15.0:_sample(&"idle",0.,t)
	elif t<20.82:
		var source:float=lerpf(0.,1.58,smoothstep(15.,16.75,t))
		if t>=16.75 and t<19.55:source=1.58+(t-16.75)*.36
		elif t>=19.55:
			# Original boundary lowering interval. No full-body linear rotation.
			source=lerpf(17.48,20.1,smoothstep(19.55,20.82,t))
		_sample(&"boundary",source,t)
	elif t<21.0:_sample(&"idle",0.,t)
	elif t<26.55:
		var index:int=clampi(floori((t-21.)/1.85),0,2)
		var local:float=t-(21.+index*1.85)
		_sample(&"voltage",clampf(local*2.35/1.85,0.,2.35),t)
	elif t<33.25:
		var source:float=lerpf(0.,.96,smoothstep(26.55,27.02,t))
		if t>=27.02 and t<31.48:source=1.03
		elif t>=31.48:source=lerpf(1.03,2.05,smoothstep(31.48,33.25,t))
		_sample(&"summon",source,t)
	elif t<38.85:_sample(&"summon",t-33.25,t)
	else:_sample(&"idle",0.,t)
	apply_energy(t)
func apply_energy(t:float)->void:
	# Joe remains a human-shaped engineer. Enhance existing silver conduits
	# and live joint aura only; do not reshape or recolor the silhouette.
	var load:float=smoothstep(15.4,17.4,t)*(1.-smoothstep(20.1,20.8,t))
	var permanent:float=smoothstep(18.8,20.5,t)
	var pulse:float=(.72+.28*sin(t*11.2))
	var energy:float=maxf(float(body.state.energy),permanent*(.52+.43*pulse))+load*1.22
	for mat:ShaderMaterial in body.lighting_materials():
		mat.set_shader_parameter("energy",energy)
		mat.set_shader_parameter("strain",maxf(float(body.state.strain),load*.88))
	if load>.01:
		var state:Dictionary=body.state.duplicate()
		state.energy=energy;state.strain=load
		body._aura.sample(body.anchors,state,t,body.body_height,true)

