## V4 电影时间轴：观察、蓄力、爆发、后果分别有独立时段。
extends RefCounted
var h
var gravity_dir:Vector2=Vector2.LEFT
var gravity_charge:float=0.
var gravity_target:Vector2
func bind(host:Node)->void:h=host
func sample()->void:
	var t:float=h.t
	var overload:float=smoothstep(h.CRUSH,h.CRUSH+.85,t)
	var reach:float=smoothstep(3.45,5.45,t)
	var squeeze:float=smoothstep(5.55,h.CRUSH,t)
	var grab:float=reach*(1.-smoothstep(h.CRUSH+.18,h.EARTH_START-.12,t))
	var force:float=h.impulse(h.CRUSH,.065)+h.impulse(h.IMPACT,.07)+h.impulse(h.RELEASE,.075)
	var tear:float=.11*squeeze*(1.-overload)+.95*h.impulse(h.CRUSH+.04,.16)+1.10*h.impulse(h.IMPACT+.035,.15)+.95*h.impulse(h.RELEASE+.04,.20)
	var direction:=Vector2.DOWN if t>=h.FOOT_RAISE and t<h.EARTH_END else Vector2(-1.,.12)
	var pose_name:String="idle"
	var pose_t:float=fposmod(t*.88,27.)
	var persp:float=0.
	var recoil:float=h.decay(h.CRUSH,4.8)*.90*cos((t-h.CRUSH)*12.)
	var altitude:float=0.
	gravity_charge=0.
	h.actor.grief=smoothstep(.8,3.45,t)*(1.-smoothstep(h.CRUSH+.2,h.EARTH_START,t))
	if h.event(.70,"joe_death"):
		h.sound(h.ROOT+"idle_vent_r.ogg",-10.,.67,0.,1.7)
	if h.event(3.45,"limiter_reach"):
		h.sound("res://assets/adventure/wonderland/battle/john_furnace/audio/scrape.ogg",-8.,.6,0.,1.2)
	if h.event(5.55,"limiter_pressure_hold"):
		h.sound(h.ROOT+"idle_core.ogg",-10.,.64,0.,1.9)
	if h.event(h.EARTH_START,"earthbreaker_charge_begin"):
		h.sound(h.ROOT+"earthbreaker.ogg",-5.,1.4,0.,h.FOOT_RAISE-h.EARTH_START)
	if h.event(h.FOOT_RAISE,"earthbreaker_foot_raise"):
		h.sound(h.ROOT+"idle_core.ogg",-5.,.72,0.,2.2)
	if h.event(h.FOOT_DIVE,"earthbreaker_foot_dive"):
		h.sound(h.ROOT+"idle_arc.ogg",-5.,1.2,0.,.33)
	if h.event(h.EARTH_END,"earthbreaker_recover_complete"):
		h.motion.end_earth()
	# Four deliberate gravity hits; every spatial relocation is a visible, separate cue.
	if t>=h.EARTH_END and t<h.ATTACK_START:
		pose_name="stomp_stand";pose_t=lerpf(0.,5.8,smoothstep(h.EARTH_END,h.ATTACK_START,t))
		gravity_charge=smoothstep(h.EARTH_END+.35,h.ATTACK_START,t)
		gravity_target=h.targets[0]
	if t>=h.ATTACK_START and t<h.ATTACK_START+4.*h.INTERVAL:
		var n:int=clampi(floori((t-h.ATTACK_START)/h.INTERVAL),0,3)
		var local:float=t-h.ATTACK_START-float(n)*h.INTERVAL
		var start:float=h.ATTACK_START+float(n)*h.INTERVAL
		var jump:float=start+.76
		var impact:float=jump+.64
		gravity_target=h.targets[n]
		if local<.76:
			gravity_charge=smoothstep(.0,.70,local)
			if n==0:
				pose_name="stomp_stand";pose_t=lerpf(5.8,8.25,smoothstep(0.,.76,local))
			else:
				pose_name="stomp_land";pose_t=minf(3.64,(t-(start-h.INTERVAL+1.40))*2.30)
		if h.event(jump,"gravity_rip_%d"%(n+1)):
			var source:Vector2=h.actor.global_position
			gravity_dir=(h.targets[n]-source).normalized()
			h.actor.echo(h.game,t,1.6,.85)
			h.fx.rip(source+Vector2(0,-165),h.targets[n]+Vector2(0,-180),t,1.15)
			h._last_pos=source;h.actor.global_position=h.targets[n]
			h.sound(h.ROOT+"stomp.ogg",-7.,1.40625,8.8,.64)
			h.sound(h.ROOT+"idle_arc.ogg",-9.,1.05+float(n)*.055,0.,.45)
		direction=gravity_dir
		if local>=.76 and local<1.40:
			var air:float=local-.76
			var fall:float=clampf((air-.19)/.45,0.,1.)
			pose_name="stomp_air";pose_t=lerpf(.02,.76,air/.64)
			altitude=(290.+float(n)*24.)*(1.-pow(fall,2.4))
			persp=.62+.42*fall
		elif local>=1.40:
			pose_name="stomp_land";pose_t=(local-1.40)*2.30
			recoil=h.decay(impact,5.)*.72*cos((t-impact)*16.)
		force=maxf(force,(.79+float(n)*.055)*h.impulse(impact,.065))
		tear=maxf(tear,.85*h.impulse(jump,.13)+.75*h.impulse(impact+.015,.12))
		if h.event(impact,"gravity_impact_%d"%(n+1)):
			h.fx.burst(h.targets[n],t,1.20+float(n)*.22)
			h.sound(h.ROOT+"stomp.ogg",-6.,1.,9.7,3.65)
			h.sound("res://assets/adventure/wonderland/battle/john_furnace/audio/backfire.ogg",-8.,.8+float(n)*.07,0.,.65)
	if t>=h.ATTACK_START+4.*h.INTERVAL and t<h.RETURN_HOME:
		pose_name="stomp_land";pose_t=minf(3.64,2.42+(t-h.ATTACK_START-4.*h.INTERVAL)*2.)
	if h.event(h.RETURN_HOME,"return_home"):
		h.actor.echo(h.game,t,1.35,.9)
		h.fx.rip(h.actor.global_position+Vector2(0,-155),h.home+Vector2(0,-155),t,1.2)
		h.actor.global_position=h.home
		h.sound(h.ROOT+"idle_arc_r.ogg",-5.,.76,0.,.65)
	tear=maxf(tear,.94*h.impulse(h.RETURN_HOME,.18))
	if t>=h.RETURN_HOME and t<h.STAR_ENTRY:pose_t=t-h.RETURN_HOME
	if t>=h.STAR_ENTRY and t<h.STAR_END:
		h.motion.stellar(t,overload)
	else:
		if t>=h.STAR_END:h.motion.end_stellar()
		# Before native inverse pose takeover and during its final handover, keep a genuine idle mesh.
		if t<h.EARTH_START or t>=h.EARTH_END-.55:
			h.actor.sample(t,pose_name,pose_t,grab,overload,persp,recoil,altitude)
		if t>=h.EARTH_START and t<h.EARTH_END:h.motion.earth(t,overload)
	if h.event(h.CRUSH,"limiter_shattered"):
		h.first_crush_point=h.actor.core
		h.fx.burst(h.actor.core,t,.82)
		h.sound(h.ROOT+"idle_core.ogg",-2.,.75,0.,2.1)
		h.sound("res://assets/adventure/wonderland/battle/john_furnace/audio/steel.ogg",-1.,.72,0.,.85)
	if h.event(h.IMPACT,"bridge_fracture"):
		var foot:Vector2=h.motion.foot
		h.structure.foot=foot
		h.fx.burst(foot,t,2.65)
		h.furnace.set("_target",1.0)
		h.furnace.set("_collapse_at",Vector2(float(h.furnace.get("_elapsed")),float(h.furnace.get("_elapsed"))+.38))
		h.sound(h.ROOT+"earthbreaker.ogg",-2.,1.,8.4,5.2)
		h.sound("res://assets/adventure/wonderland/battle/john_furnace/audio/backfire.ogg",-3.,.60,0.,1.7)
	if h.event(h.STAR_ENTRY,"stellar_pose_entry"):
		h.sound(h.ROOT+"idle_vent_l.ogg",-9.,.65,0.,1.5)
	if h.event(h.STAR_CHARGE-1.5,"native_stellar_audio_start"):
		h.sound(h.ROOT+"stellar.ogg",-5.,1.,0.,21.7)
	if h.event(h.STAR_CHARGE,"triple_stellar_charge_begin"):
		pass
	if h.event(h.RELEASE,"triple_stellar_release"):
		h.fx.burst(h.actor.wrist,t,1.3)
	if h.event(h.PHASE2,"phase2_persistent"):
		for layer:CanvasLayer in h.hud:layer.show()
	if t>=h.next_echo:
		h.actor.echo(h.game,t,3.65,.82,Vector2(-58.,-10.));h.next_echo+=3.
	h.actor.advance_echoes(t)
	var failure:float=smoothstep(h.IMPACT,h.IMPACT+.95,t)
	# Joe's fall and farewell hold are legible before the close-up moves to John.
	h.joe.sample(t,0.)
	h.joe.rotation=lerpf(0.,-1.28,smoothstep(.70,2.05,t))
	h.joe.global_position=h.joe_home+Vector2(-12.,15.)*smoothstep(.70,2.05,t)
	h.joe.modulate.a=1.-smoothstep(2.3,3.55,t)
	h.fx.core=h.actor.core;h.fx.face=h.actor.face;h.fx.wrist=h.actor.wrist
	h.fx.feet=h.actor.global_position;h.fx.shoulders=h.actor.shoulders
	h.fx.over=overload;h.fx.grip_pressure=squeeze*(1.-overload)
	h.fx.gravity_charge=gravity_charge;h.fx.gravity_target=gravity_target
	h.fx.advance(t)
	h.structure.update(t,failure);h.limiter.core=h.actor.core if t<h.CRUSH else h.first_crush_point
	h.limiter.crush=squeeze;h.limiter.update(t,failure)
	h.collapse.advance(t,failure)
	h.camera_rig._apply_camera(t,force,tear,direction)
	h.camera_rig._post(force,tear,direction)

