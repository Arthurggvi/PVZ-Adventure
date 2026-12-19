## Shot design follows energy direction, then holds both releases in frame.
## No unmotivated jumps, periodic camera oscillation or arbitrary orbit.
extends RefCounted
var rig:RefCounted
var original:Dictionary={}
var final:bool
var lens:Vector4=Vector4(0.,0.,1.,0.)
var shot:int=-1
var source_lock:Vector2
var locked:bool=false
var arrival:Vector2
var first_lock:Vector2

func bind(native_rig:RefCounted,is_final:bool,record:Dictionary)->void:
	rig=native_rig;final=is_final;original=record

func _shot(index:int,t:float)->void:
	if shot==index:return
	shot=index
	print("D3_SHOT id=",shot," at=",t)

func _kick(a:float,strength:float)->Vector2:
	if a<0. or a>.58:return Vector2.ZERO
	var hit:float=(1.-exp(-a*110.))*exp(-a*9.)
	var rebound:float=sin(a*15.)*exp(-a*13.)
	return Vector2(-strength*hit+strength*.12*rebound,-strength*.18*hit)

func sample(q:Dictionary,core:Vector2,cam:Camera2D)->void:
	var t:float=q.t;var a:float=q.age;var l:float=q.launch;var la:float=q.launch_age
	if not final:
		lens=Vector4(0.,0.,1.,0.)
		cam.offset=Vector2(original.offset)+_kick(la,13.)+_kick(a,28.)
		cam.force_update_scroll();return
	var start:float=5.10;var arrive:float=10.65
	if not locked and t>=start:
		locked=true;source_lock=core
		# Allow the full column to read, with its throat away from the right border.
		arrival=Vector2(core.x-45.,core.y+28.)
	var target:Vector2=rig.centre
	var factor:float=1.;var pitch:float=0.;var yaw:float=0.;var dolly:float=1.;var roll:float=0.
	if t<start:
		_shot(0 if t<q.command else 1,t)
		var command:float=smoothstep(.25,1.4,t)*(1.-smoothstep(q.command+.18,start-.22,t))
		target=rig.centre.lerp(core+Vector2(-120.,45.),command*.66)
		factor=1.+.30*command
	elif t<l:
		_shot(2 if t<arrive else 3,t)
		var u:float=smoothstep(start,arrive,t)
		var oblique:float=smoothstep(start,start+2.4,t)
		target=rig.centre.lerp(arrival,u)
		factor=lerpf(1.,1.82,u)
		pitch=.21*oblique;yaw=-.15*oblique
		dolly=lerpf(1.,.96,oblique)
		roll=-.013*oblique
	elif a<0.:
		_shot(4 if la<1.55 else 5,t)
		# First keep the exact source position through initial discharge.
		# Widen only when the shaft has physically propagated into the arena.
		var u:float=smoothstep(.42,2.65,la)
		var wide:Vector2=rig.centre.lerp(arrival,.43)
		target=arrival.lerp(wide,u)
		factor=lerpf(1.82,1.21,u)
		pitch=lerpf(.21,.085,u);yaw=lerpf(-.15,-.06,u)
		dolly=lerpf(.96,.985,u);roll=lerpf(-.013,-.005,u)
		target+=_kick(la,53.)
	elif a<1.05:
		_shot(6,t)
		var wide:Vector2=rig.centre.lerp(arrival,.43)
		var u:float=smoothstep(.05,1.05,a)
		target=wide.lerp(rig.centre,u)+_kick(a,91.)
		factor=lerpf(1.21,1.,u)
		pitch=.085*(1.-u);yaw=-.06*(1.-u)
		dolly=lerpf(.985,1.,u);roll=-.005*(1.-u)
	else:
		_shot(7,t)
		target=rig.centre
	lens=Vector4(pitch,yaw,dolly,0.)
	rig.cam.stop_shake()
	rig.cam.global_position=target
	rig.cam.zoom=rig.zoom*factor
	rig.cam.rotation=roll
	rig.cam.force_update_scroll();rig.bounds.enforce(maxf(t,0.))
