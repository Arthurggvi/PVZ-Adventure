## 原型专用编舞：复用原震击逆向 UV 关节动画和原恒星姿态交接。
extends RefCounted

const Inverse=preload("res://scripts/character/zombie_boss/john/inverse_pose.gd")
const EarthFx=preload("res://scripts/character/zombie_boss/john/earthbreaker_fx.gd")
const NativeStellarPose=preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
var stellar_driver:NativeStellarPose=NativeStellarPose.new()
const Transition=preload("res://scripts/character/zombie_boss/john/pose_transition.gd")
const InverseShader=preload("res://scripts/character/zombie_boss/john/phase_two/earth_cinematic.gdshader")
var h
var inverse:Inverse
var earth_fx:EarthFx
var transition:Transition
var disk:Texture2D
var earth_running:bool=false
var earth_prepared:bool=false
var transition_mode:int=0
var foot:Vector2
var foot_local:Vector2
var native_time:float=0.
var inverse_mat:ShaderMaterial
var _foot_power:float=0.

func bind(host:Node)->void:
	h=host
	disk=h.furnace.call("john_disk_texture")
	inverse=Inverse.new()
	inverse.z_index=1
	h.actor.add_child(inverse)
	inverse.begin(&"earthbreaker",h.actor.pose,h.actor.bank)
	var old:ShaderMaterial=inverse.material as ShaderMaterial
	inverse_mat=ShaderMaterial.new();inverse_mat.shader=InverseShader
	for u:Dictionary in old.shader.get_shader_uniform_list():
		var name:String=u.name
		var value:Variant=old.get_shader_parameter(name)
		if value!=null:inverse_mat.set_shader_parameter(name,value)
	inverse.material=inverse_mat
	inverse_mat.set_shader_parameter("furnace_enabled",true)
	inverse_mat.set_shader_parameter("furnace_disk",disk)
	inverse.hide()
	earth_fx=EarthFx.new();h.actor.add_child(earth_fx);earth_fx.setup(h.actor,h.game,false)
	transition=Transition.new();transition.bank=h.actor.bank;transition.set_furnace_disk(disk)
	h.actor.add_child(transition);transition.z_index=2
	transition.hide();stellar_driver.configure(h.actor.pose,transition)
	earth_prepared=true

## Only prime the rigid-arm material when the stellar chapter is ready.
func prepare_stellar()->void:
	transition.prepare();transition.hide()

func curve(x:float,a:float,b:float)->float:
	return smoothstep(a,b,x)

## Timing: the 7.5–8.2 s lifted-foot segment has its own anticipation and hold.
func earth_time(t:float)->float:
	var start:float=h.EARTH_START
	var raise_at:float=h.FOOT_RAISE
	var peak:float=h.FOOT_HOLD
	var dive:float=h.FOOT_DIVE
	var hit:float=h.IMPACT
	if t<raise_at:return lerpf(0.,7.48,clampf((t-start)/(raise_at-start),0.,1.))
	if t<peak:return lerpf(7.48,8.02,curve(t,raise_at,peak))
	if t<dive:return lerpf(8.02,8.21,curve(t,peak,dive))
	if t<hit:return lerpf(8.21,8.4,pow(clampf((t-dive)/(hit-dive),0.,1.),1.35))
	if t<hit+3.6:return 8.4+(t-hit)
	return lerpf(12.0,15.48,clampf((t-hit-3.6)/maxf(.01,h.EARTH_END-hit-3.6),0.,1.))

func earth(t:float,over:float)->void:
	if not earth_running:
		earth_running=true;inverse._capture(h.actor.pose);inverse.show()
		print("NATIVE_EARTHBREAKER_BEGIN inverse_pose=earthbreaker_pose.res")
	native_time=earth_time(t)
	inverse.sample(native_time)
	var a:Dictionary=inverse.anchors
	foot_local=(Vector2(a.ltoe)+Vector2(a.lheel))*.5
	foot=h.actor.to_global(foot_local)
	h.actor.core=h.actor.to_global(a.core)
	h.actor.face=h.actor.to_global(a.eye)
	h.actor.wrist=h.actor.to_global(a.rhand)
	h.actor.shoulders=PackedVector2Array([h.actor.to_global(a.ltank),h.actor.to_global(a.rtank)])
	var weight:float=curve(t,h.FOOT_RAISE,h.FOOT_HOLD)*(1.-curve(t,h.IMPACT,h.IMPACT+.22))
	_foot_power=weight
	inverse_mat.set_shader_parameter("foot_uv",(foot_local-inverse.position)/inverse.size)
	inverse_mat.set_shader_parameter("foot_perspective",weight*1.50)
	inverse_mat.set_shader_parameter("overload_gain",over)
	inverse_mat.set_shader_parameter("clock",t)
	inverse_mat.set_shader_parameter("energy",.45+over*1.4)
	inverse_mat.set_shader_parameter("light_power",.25+weight*.8+exp(-maxf(0.,t-h.IMPACT)*3.)*float(t>=h.IMPACT)*1.9)
	inverse_mat.set_shader_parameter("light_center",foot_local)
	inverse_mat.set_shader_parameter("light_radius",130.)
	var entrance:float=curve(t,h.EARTH_START,h.EARTH_START+.50)
	var exit:float=curve(t,h.EARTH_END-.55,h.EARTH_END)
	inverse_mat.set_shader_parameter("presentation_opacity",entrance*(1.-exit))
	h.actor.pose.visible=entrance<.999 or exit>.001
	h.actor.pose.self_modulate.a=maxf(1.-entrance,exit)
	var world:Dictionary={}
	for key:String in a:world[key]=h.actor.to_global(a[key])
	earth_fx.advance(native_time,world)
	# Original physical light propagation, anchored to the native actual foot.
	var left:Vector2=foot
	var right:Vector2=h.actor.to_global((Vector2(a.rtoe)+Vector2(a.rheel))*.5)
	var shock:Vector4=Vector4(left.x,left.y,t-h.IMPACT,3.1) if t>=h.IMPACT else Vector4(-10000.,-10000.,-1.,0.)
	h.furnace.call("set_john_visual",h.actor.get_instance_id(),Vector4(left.x,left.y,right.x,right.y),1.,Vector4(h.actor.core.x,h.actor.core.y,260.,1.6),Vector2.ZERO,shock)
	if h.event(h.IMPACT,"native_earthbreaker_foot_contact"):
		print("NATIVE_EARTHBREAKER_CONTACT source_time=",native_time," foot=",foot)
	if h.event(h.IMPACT+1.02,"native_earthbreaker_eruption"):
		print("NATIVE_EARTHBREAKER_ERUPTION source_time=",native_time)

func end_earth()->void:
	if not earth_running:return
	earth_running=false;inverse.release();inverse_mat=null
	earth_fx.stop();h.actor.pose.show();h.actor.pose.self_modulate.a=1.
	h.furnace.call("clear_john_visual",h.actor.get_instance_id())

## 原生双 UV 姿态过渡，机械臂和头部连续交接，不做整张图片跳切。
func stellar(t:float,over:float)->void:
	# Reuse the approved driver's exact occlusion, rigid-arm order and endpoint weights.
	if t<h.STAR_CHARGE:
		transition_mode=1
		var u:float=clampf((t-h.STAR_ENTRY)/(h.STAR_CHARGE-h.STAR_ENTRY),0.,1.)
		stellar_driver.entry(u*1.5)
		var a:float=smoothstep(0.,1.,u)
		h.actor.wrist=h.actor.wrist.lerp(h.actor.global_position+Vector2(-116.,-139.),a*.12)
	elif t<h.STAR_RECOVER:
		transition_mode=2
		var live:float=clampf(t-h.STAR_CHARGE,0.,14.4)+maxf(t-h.RELEASE,0.)
		stellar_driver.charge(live)
		var recoil:float=0.
		if t>=h.RELEASE:recoil=.60*exp(-(t-h.RELEASE)*3.4)*cos((t-h.RELEASE)*13.)
		h.actor.sample(t,"stellar",live,0.,over,.08*smoothstep(0.,14.4,live),recoil)
	else:
		transition_mode=3
		var u:float=clampf((t-h.STAR_RECOVER)/(h.STAR_END-h.STAR_RECOVER),0.,1.)
		stellar_driver.recover(lerpf(8.3,11.,u))
		if u>.92:
			h.actor.actual_pose="idle"
			h.actor.core=h.actor.to_global(h.actor.pose.anchor(Vector2(.44,.45)))
			h.actor.face=h.actor.to_global(h.actor.pose.anchor(Vector2(.39,.26)))
	for m:ShaderMaterial in transition.materials:
		m.set_shader_parameter("energy",.8+over*.9)
		m.set_shader_parameter("light_power",.3+over*.4)
		m.set_shader_parameter("clock",t)

func end_stellar()->void:
	if transition_mode==0:return
	transition_mode=0;stellar_driver.finish();stellar_driver.reset()
	h.actor.pose.show();h.actor.pose.self_modulate.a=1.

func cleanup()->void:
	end_earth();end_stellar()
	if is_instance_valid(inverse):inverse.release()
	h=null

