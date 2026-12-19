## V5：原版撕裂重力光场桥接。仅用于独立过场原型，不执行伤害与传送。
## 保持原有场景着色器和 EnergyFX 实例；每个落点独占尾迹，不随本体移走。
extends RefCounted
const NativeFx=preload("res://scripts/character/zombie_boss/john/energy_fx.gd")
const NativeField=preload("res://shaders/character/john/stomp.gdshader")
const NativePose=preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
const Interaction=preload("res://scripts/character/zombie_boss/john/scene_interaction.gd")
const StandAnchors=[Vector2(120,89),Vector2(365,80),Vector2(73,256),Vector2(409,279),Vector2(220,249)]
const AirAnchors=[Vector2(123,79),Vector2(364,78),Vector2(79,250),Vector2(403,252),Vector2(233,252)]
const LandAnchors=[Vector2(110,86),Vector2(358,82),Vector2(76,274),Vector2(410,282),Vector2(224,277)]
const TAIL_SECONDS=3.65
var h
var layer:CanvasLayer
var slots:Array[Dictionary]=[]
var _active:bool=false
var _last_impact:int=-1
var _receiver_registered:bool=false
var return_root:Node2D
var return_rect:ColorRect
var return_mat:ShaderMaterial

func bind(host:Node)->void:
	h=host
	layer=CanvasLayer.new();layer.name=&"NativeGravityCinematic";layer.layer=7
	layer.follow_viewport_enabled=true;h.game.add_child(layer)
	var noise:Texture2D=h.actor.bank.resource(h.ROOT+"plasma_noise.png") as Texture2D
	for i:int in range(4):
		var root:=Node2D.new();root.name="NativeGravityStrike%d"%(i+1)
		layer.add_child(root);root.scale=h.actor.scale
		var rect:=ColorRect.new();rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;rect.z_index=2
		var material:=ShaderMaterial.new();material.shader=NativeField
		material.set_shader_parameter("noise_tex",noise);rect.material=material;root.add_child(rect)
		var energy:=NativeFx.new();energy.event_catalog=h.energy_catalog;energy.mode=&"stomp";energy.z_index=3;root.add_child(energy)
		var lights:=Interaction.new();lights.bind(root,h.furnace)
		root.hide()
		slots.append({"root":root,"field":rect,"mat":material,"fx":energy,"lights":lights,
			"last_clock":-1.,"feet":Vector4.ZERO,"points":PackedVector2Array(),"core":Vector2.ZERO})
	return_root=Node2D.new();layer.add_child(return_root);return_root.scale=h.actor.scale
	return_rect=ColorRect.new();return_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;return_root.add_child(return_rect)
	return_mat=ShaderMaterial.new();return_mat.shader=NativeField;return_mat.set_shader_parameter("noise_tex",noise)
	return_rect.material=return_mat;return_root.hide()
	print("NATIVE_GRAVITY_READY original_shader=",NativeField.resource_path," original_geometry=",(slots[0].fx.get_script() as Script).resource_path," slots=",slots.size())

## Keep the V4 anticipation and descent timing, retime only the native semantic clock.
func _source_time(t:float,begin:float,jump:float,impact:float)->float:
	if t<jump-.10:return lerpf(0.,4.2,clampf((t-begin)/(jump-.10-begin),0.,1.))
	if t<jump:return lerpf(4.2,4.33,clampf((t-jump+.10)/.10,0.,1.))
	if t<jump+.19:return lerpf(4.33,4.70,clampf((t-jump)/.19,0.,1.))
	if t<impact:return lerpf(4.70,5.10,clampf((t-jump-.19)/(impact-jump-.19),0.,1.))
	# After landing, source time advances in real seconds: preserve all native decay waves.
	return 5.10+(t-impact)

func _current_anchors(root:Node2D,clip:String)->PackedVector2Array:
	var points:Array=StandAnchors
	if clip=="stomp_air":points=AirAnchors
	elif clip=="stomp_land":points=LandAnchors
	var result:=PackedVector2Array()
	for p:Vector2 in points:
		result.append(root.to_local(h.actor.to_global(h.actor.pose.anchor(p/Vector2(500.,550.)))))
	return result

func _ground_feet(root:Node2D,airborne:bool)->Vector4:
	var a:Vector2;var b:Vector2
	if airborne:
		a=root.to_global(Vector2(-105.,-4.));b=root.to_global(Vector2(110.,-4.))
	else:
		a=h.actor.to_global(h.actor.pose.anchor(Vector2(.255,.982)))
		b=h.actor.to_global(h.actor.pose.anchor(Vector2(.68,.982)))
	return Vector4(a.x,a.y,b.x,b.y)

func advance(t:float)->void:
	var first:float=h.EARTH_END
	var last_end:float=h.ATTACK_START+3.*h.INTERVAL+1.40+TAIL_SECONDS
	if t<first or t>=last_end:
		if _active:_finish()
		return
	if not _active:
		_active=true
		var materials:Array[ShaderMaterial]=[h.actor.mat,h.actor.arm_mat]
		h.furnace.call("register_skill_light_receiver",h.actor,materials,h.actor.get_instance_id())
		_receiver_registered=true
	var latest_shock:=Vector4(-10000.,-10000.,-1.,0.)
	var body_feet:=Vector4.ZERO;var body_light:=Vector4(-10000.,-10000.,0.,0.)
	var has_body:bool=false;var contact:float=1.
	var body_flash:float=0.
	var body_opacity:float=1.
	for i:int in range(slots.size()):
		var record:Dictionary=slots[i]
		var start:float=h.ATTACK_START+float(i)*h.INTERVAL
		var begin:float=first if i==0 else start
		var jump:float=start+.76;var impact:float=jump+.64
		var root:Node2D=record.root
		var effect:NativeFx=record.fx
		var field:ColorRect=record.field;var material:ShaderMaterial=record.mat
		var lights:Interaction=record.lights
		if t<begin or t>=impact+TAIL_SECONDS:
			if root.visible:root.hide();h.furnace.call("clear_skill_lights",root.get_instance_id())
			continue
		var age:float=t-impact
		var source:Vector2=h.home if i==0 else h.targets[i-1]
		root.global_position=source if t<jump else h.targets[i]
		root.show()
		var nt:float=_source_time(t,begin,jump,impact)
		var airborne:bool=t>=jump and t<impact
		var owns_body:bool=t>=begin and t<minf(start+h.INTERVAL,h.RETURN_HOME)
		var q:float=pow(clampf((t-begin)/(jump-begin),0.,1.),1.15) if t<jump else 0.
		var altitude:float=-h.actor.pose.position.y if airborne and owns_body else 0.
		if owns_body:
			record.points=_current_anchors(root,h.actor.actual_pose)
			record.feet=_ground_feet(root,airborne)
			record.core=record.points[4] if record.points.size()>4 else Vector2(0.,-275.-altitude)
		elif record.points.is_empty():
			record.points=PackedVector2Array([Vector2(-105,-465),Vector2(115,-465),Vector2(-140,-260),Vector2(140,-260),Vector2(0,-275)])
			var a:Vector2=root.to_global(Vector2(-105.,-4.));var b:Vector2=root.to_global(Vector2(110.,-4.))
			record.feet=Vector4(a.x,a.y,b.x,b.y);record.core=record.points[4]
		effect.clock=nt;effect.live_clock=t-begin;effect.power=q
		effect.altitude=altitude;effect.points=record.points
		effect.queue_redraw()
		material.set_shader_parameter("clock",nt);material.set_shader_parameter("motion_clock",t-begin)
		material.set_shader_parameter("charge",q);material.set_shader_parameter("height",altitude)
		material.set_shader_parameter("core",record.core)
		NativePose.fit_field(root,field)
		# Original bridge lighting logic uses the same source time and physical foot anchors.
		var core_world:Vector2=root.to_global(record.core)
		var burst:float=maxf(exp(-pow((nt-4.2)/.09,2.)),exp(-pow((nt-4.33)/.09,2.)))
		var light:=Vector4(core_world.x,core_world.y,75.,q*q*.8+burst*1.15)
		lights.apply(&"stomp",t-begin,record.feet,light,effect)
		if age>=0.:
			latest_shock=Vector4(root.global_position.x,root.global_position.y,age,1.7)
			if i>_last_impact:
				_last_impact=i
				print("NATIVE_GRAVITY_IMPACT strike=",i+1," source_clock=",nt," ground=",root.global_position," original_shader=true geometry=true environment=true")
		if owns_body:
			has_body=true;body_feet=record.feet;body_light=light;contact=.12 if airborne else 1.
			# Native disappearance interval with a narrow eased opacity hand-off.
			body_opacity=1.-smoothstep(jump-.10,jump-.025,t) if t<jump else smoothstep(jump,jump+.065,t)
			for cue:float in [4.2,4.33,5.1]:
				body_flash=maxf(body_flash,exp(-pow((nt-cue)/.043,2.)))
		record.last_clock=nt
	# Final return uses the original 8.75 and 9.35 exposure events.
	var relative:float=t-h.RETURN_HOME
	return_root.visible=relative>-.20 and relative<.20
	if return_root.visible:
		return_root.global_position=h.targets[3] if relative<0. else h.return_home
		var source:float=8.75+relative+.035 if relative<0. else 9.35+relative-.035
		return_mat.set_shader_parameter("clock",source);return_mat.set_shader_parameter("motion_clock",t)
		return_mat.set_shader_parameter("charge",0.);return_mat.set_shader_parameter("height",0.)
		return_mat.set_shader_parameter("core",Vector2(0.,-275.))
		NativePose.fit_field(return_root,return_rect)
		body_flash=maxf(body_flash,exp(-pow((relative+(.035 if relative<0. else -.035))/.047,2.)))
		body_opacity=1.-smoothstep(-.10,-.025,relative) if relative<0. else smoothstep(0.,.065,relative)
	if t<h.STAR_ENTRY:
		h.actor.pose.self_modulate.a=body_opacity
	if not has_body:
		var p:Vector2=h.actor.global_position
		body_feet=Vector4(p.x-59.,p.y-2.,p.x+62.,p.y-2.)
	# The existing renderer holds one John contact/shock slot. The latest shock is the
	# physical surface lease; older impacts retain their independent native fields and light leases.
	h.furnace.call("set_john_visual",h.actor.get_instance_id(),body_feet,contact,body_light,Vector2.ZERO,latest_shock)
	for mat:ShaderMaterial in [h.actor.mat,h.actor.arm_mat]:mat.set_shader_parameter("erasure",body_flash)

func _finish()->void:
	for record:Dictionary in slots:
		var root:Node2D=record.root
		root.hide()
		h.furnace.call("clear_skill_lights",root.get_instance_id())
	h.furnace.call("clear_john_visual",h.actor.get_instance_id())
	for mat:ShaderMaterial in [h.actor.mat,h.actor.arm_mat]:mat.set_shader_parameter("erasure",0.)
	if _receiver_registered:
		h.furnace.call("unregister_skill_light_receiver",h.actor.get_instance_id());_receiver_registered=false
	return_root.hide()
	_active=false
	print("NATIVE_GRAVITY_COMPLETE impacts=",_last_impact+1," full_tail_seconds=",TAIL_SECONDS)

func cleanup()->void:
	if _active:_finish()
	for record:Dictionary in slots:
		var lights:Interaction=record.lights
		lights.release()
	if is_instance_valid(layer):layer.queue_free()
	slots.clear();return_mat=null;return_rect=null;return_root=null;layer=null;h=null

