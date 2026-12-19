## V6: Original full-scale stellar optics, geometry, charge and wake.
## Three branches share a release origin and the same physical radius.
extends RefCounted
const NativeFx=preload("res://scripts/character/zombie_boss/john/energy_fx.gd")
const NativeShader=preload("res://shaders/character/john/stellar.gdshader")
const NativePose=preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
const Interaction=preload("res://scripts/character/zombie_boss/john/scene_interaction.gd")
const POINTS=[Vector2(244,179),Vector2(286,280),Vector2(239,113),Vector2(419,107),Vector2(180,192),Vector2(379,207),Vector2(105,239),Vector2(225,249),Vector2(43,228),Vector2(124,230)]
const RELEASE_HAND=Vector2(-223.0679,-231.1201)
const RADIUS_LOCAL=550.0
const TAIL_SECONDS=5.5
const ANGLE=.39
var h
var layer:CanvasLayer
var slots:Array[Dictionary]=[]
var _active:bool=false
var _released:bool=false
var _release_hand_world:Vector2
var _release_origin:Vector2
var _release_points:PackedVector2Array
var _last_hand:Vector2=RELEASE_HAND
var _release_hand:Vector2=RELEASE_HAND
var _radius_proof:bool=false
var _registered:bool=false
var _tail_finished:bool=false
var _radius_world:float=0.

func bind(host:Node)->void:
	h=host
	layer=CanvasLayer.new();layer.name=&"NativeTripleStellar";layer.layer=7
	layer.follow_viewport_enabled=true;h.game.add_child(layer)
	var noise:Texture2D=h.actor.bank.resource(h.ROOT+"plasma_noise.png") as Texture2D
	for i:int in range(3):
		var root:=Node2D.new();root.name="NativeStellar%d"%(i+1)
		layer.add_child(root);root.scale=h.actor.scale;root.z_index=2 if i==1 else 1
		var rect:=ColorRect.new();rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;rect.z_index=2
		var m:=ShaderMaterial.new();m.shader=NativeShader;m.set_shader_parameter("noise_tex",noise);rect.material=m;root.add_child(rect)
		var fx:=NativeFx.new();fx.event_catalog=h.energy_catalog;fx.mode=&"stellar";fx.z_index=3;root.add_child(fx)
		var lighting:=Interaction.new();lighting.bind(root,h.furnace)
		root.hide()
		slots.append({"root":root,"rect":rect,"mat":m,"fx":fx,"lights":lighting})
	print("NATIVE_STELLAR_READY shader=",NativeShader.resource_path," radius_local=",RADIUS_LOCAL," instances=",slots.size())

func _points()->PackedVector2Array:
	var pts:=PackedVector2Array()
	for p:Vector2 in POINTS:
		pts.append(h.actor.pose.anchor(p/Vector2(600.,550.)))
	return pts

func _local_orb(hand:Vector2,r:float)->Vector2:
	return hand-Vector2(sqrt(maxf(0.,r*r-pow(r*.38,2.)))+1.25,r*.38)

func advance(t:float)->void:
	if t<h.STAR_CHARGE or t>=h.RELEASE+TAIL_SECONDS:
		if _active:_finish()
		return
	if not _active:
		_active=true
		var mats:Array[ShaderMaterial]=[h.actor.mat,h.actor.arm_mat]
		h.furnace.call("register_skill_light_receiver",h.actor,mats,h.actor.get_instance_id())
		_registered=true
	var age:float=t-h.RELEASE
	var live:float=NativePose.STELLAR_CHARGE*clampf((t-h.STAR_CHARGE)/(h.RELEASE-h.STAR_CHARGE),0.,1.)+maxf(age,0.)
	var nt:float=NativePose.event_time(live,NativePose.STELLAR_CHARGE,7.2)
	var q:float=NativePose.profile(live)/2.
	var radius:float=maxf(5.,q*RADIUS_LOCAL)
	var points:PackedVector2Array=_points() if age<0. else _release_points
	if age<0. and points.size()>8:_last_hand=points[8]
	var hand:Vector2=_last_hand if age<0. else _release_hand
	if age>=0. and not _released:
		_released=true
		_release_origin=h.actor.global_position
		_release_hand=_last_hand
		_release_hand_world=h.actor.to_global(_release_hand)
		hand=_release_hand
		_release_points=_points()
		_radius_world=RADIUS_LOCAL*absf(h.actor.global_scale.x)
		print("NATIVE_STELLAR_RELEASE branches=3 local_radius=",RADIUS_LOCAL," world_radius=",_radius_world," native_clock=",nt," source_live=",live)
	var body_center:Vector2=Vector2.ZERO
	var surface_light:=Vector4(-10000.,-10000.,0.,0.)
	var wake:=Vector2.ZERO
	for i:int in range(3):
		var side:float=float(i-1)
		var record:Dictionary=slots[i]
		var root:Node2D=record.root
		var fx:NativeFx=record.fx
		var rect:ColorRect=record.rect
		var m:ShaderMaterial=record.mat
		var lighting:Interaction=record.lights
		# Exact original charge. On release, two equally sized stars split out
		# of the original core, travelling on diverging (never crossing) rays.
		if age<0. and i!=1:
			root.hide();h.furnace.call("clear_skill_lights",root.get_instance_id());continue
		var local_q:float=q
		var local_radius:float=radius
		if local_q<.008 or live<=.5:
			root.hide();h.furnace.call("clear_skill_lights",root.get_instance_id());continue
		var separation:float=smoothstep(0.,.52,maxf(age,0.))
		var fork:float=-side*ANGLE*separation
		var spread:float=side*local_radius*.76*separation
		root.rotation=fork
		var pivot:Vector2=h.actor.to_global(hand) if age<0. else _release_hand_world
		# Rotation is about the real palm, not the grid centre.
		root.global_position=pivot-root.transform.basis_xform(hand)
		root.show()
		var orb:Vector2=_local_orb(hand,local_radius)+Vector2(0.,spread)
		if age>=0.:
			orb.x-=NativePose.travel(age)
			orb.y+=10.*smoothstep(0.,1.8,age)
		var pts:=PackedVector2Array()
		if age<0.:
			for p:Vector2 in points:pts.append(root.to_local(h.actor.to_global(p)))
		fx.clock=nt;fx.live_clock=live;fx.power=local_q
		fx.points=pts;fx.orb=orb;fx.radius=local_radius
		fx.wake_length=NativePose.travel(age)-NativePose.travel(age-1.7)
		fx.queue_redraw()
		m.set_shader_parameter("center",orb);m.set_shader_parameter("radius",local_radius)
		m.set_shader_parameter("palms",hand);m.set_shader_parameter("clock",nt)
		m.set_shader_parameter("motion_clock",live+absf(side)*.11)
		m.set_shader_parameter("power",local_q);m.set_shader_parameter("age",age)
		m.set_shader_parameter("trail_length",fx.wake_length*218./550.)
		NativePose.fit_field(root,rect)
		var intensity:float=pow(local_q,1.4)*1.48
		if age>=0.:intensity*=1.-.45*smoothstep(0.,4.2,age)
		var center:Vector2=root.to_global(orb)
		var light:=Vector4(center.x,center.y,local_radius*absf(root.global_scale.x),intensity)
		lighting.apply(&"stellar",live,Vector4.ZERO,light,fx)
		if age>=0.:h.resolve_stellar(i,center,light.z)
		if i==1:
			body_center=h.actor.to_local(center);surface_light=light
			if age>=0.:wake=Vector2(fx.wake_length*absf(root.global_scale.x),intensity*.75)
	if age>=.48 and not _radius_proof:
		_radius_proof=true
		var radii:Array[float]=[]
		var centres:Array[Vector2]=[]
		for rec:Dictionary in slots:
			var m:ShaderMaterial=rec.mat;var root:Node2D=rec.root
			var r:float=float(m.get_shader_parameter("radius"))
			assert(is_equal_approx(r,RADIUS_LOCAL) and root.visible)
			radii.append(r*absf(root.global_scale.x))
			centres.append(root.to_global(rec.fx.orb))
		assert(centres[0].y<centres[1].y and centres[1].y<centres[2].y)
		print("NATIVE_STELLAR_FAN_PROOF radii=",radii," centres=",centres," age=",age)
	# Native primary floor reflection and two extra independent light leases.
	var feet_a:Vector2=h.actor.to_global(h.actor.pose.anchor(Vector2(.18,.969)))
	var feet_b:Vector2=h.actor.to_global(h.actor.pose.anchor(Vector2(.86,.969)))
	h.furnace.call("set_john_visual",h.actor.get_instance_id(),Vector4(feet_a.x,feet_a.y,feet_b.x,feet_b.y),1.,surface_light,wake,Vector4(-10000.,-10000.,-1.,0.))
	var black:float=smoothstep(0.,.1,age)*(1.-smoothstep(2.3,4.9,age)) if age>=0. else 0.
	for mat:ShaderMaterial in [h.actor.mat,h.actor.arm_mat]:
		mat.set_shader_parameter("blackout",black)
		mat.set_shader_parameter("energy",maxf(h.actor.energy*.8,q*(1.-smoothstep(0.,.15,age))))
		mat.set_shader_parameter("light_power",q*q*2.3*exp(-maxf(0.,age)*.85))
		mat.set_shader_parameter("light_center",body_center);mat.set_shader_parameter("light_radius",radius)
	for mat:ShaderMaterial in h.motion.transition.materials:
		mat.set_shader_parameter("blackout",black)
		mat.set_shader_parameter("light_power",q*q*2.3*exp(-maxf(0.,age)*.85))
		mat.set_shader_parameter("light_center",body_center);mat.set_shader_parameter("light_radius",radius)

func _finish()->void:
	for record:Dictionary in slots:
		var root:Node2D=record.root
		root.hide();h.furnace.call("clear_skill_lights",root.get_instance_id())
	h.furnace.call("clear_john_visual",h.actor.get_instance_id())
	for mat:ShaderMaterial in [h.actor.mat,h.actor.arm_mat]:mat.set_shader_parameter("blackout",0.)
	if _registered:
		h.furnace.call("unregister_skill_light_receiver",h.actor.get_instance_id());_registered=false
	_active=false;_tail_finished=true
	print("NATIVE_STELLAR_COMPLETE three_full_radii=",_released," native_tail_seconds=",TAIL_SECONDS)

func cleanup()->void:
	if _active:_finish()
	for record:Dictionary in slots:
		var lighting:Interaction=record.lights
		lighting.release()
	if is_instance_valid(layer):layer.queue_free()
	slots.clear();h=null

