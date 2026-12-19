## V4 镜头：空间构图随真实关节运动，单独保留冲击后的广角观察。
extends RefCounted
var h
var tracked_center:Vector2
var tracking_ready:bool=false
const StarBounds=preload("res://tests/adventure/john_phase2_preview/star_camera_bounds.gd")
var star_bounds:StarBounds=StarBounds.new()
var board:Sprite2D
var board_center:Vector2
func bind(host:Node)->void:
	h=host
	board=h.game.get_node("CanvasLayerBG/BoardArt")
	board_center=board.to_global(board.get_rect().get_center())
	star_bounds.bind(board,h.cam)
func shot_ease(t:float,a:float,b:float)->float:return smoothstep(a,b,t)
func _apply_camera(time:float,force:float,tear:float,dir:Vector2=Vector2.LEFT)->void:
	var center:Vector2=h.full_center
	var zoom_factor:float=1.0
	var roll:float=0.
	var john_mid:Vector2=h.home+Vector2(-75,-140)
	var joe_mid:Vector2=h.joe_home+Vector2(-90,-96)
	var torso:Vector2=h.actor.core+Vector2(-30,-31)
	var body:Vector2=h.home+Vector2(-55,-150)
	if time<1.05:
		center=h.full_center.lerp(joe_mid,.20*shot_ease(time,0.,1.05));zoom_factor=1.+.08*shot_ease(time,0.,1.05)
	elif time<2.6:
		var a:float=shot_ease(time,1.05,2.25)
		center=h.full_center.lerp(joe_mid,.20+.80*a);zoom_factor=lerpf(1.08,1.58,a);roll=.022*a
	elif time<3.85:
		var a:float=shot_ease(time,2.6,3.85);center=joe_mid.lerp(john_mid,a);zoom_factor=lerpf(1.58,1.65,a);roll=lerpf(.022,-.018,a)
	elif time<h.CRUSH:
		var a:float=shot_ease(time,3.85,5.55)
		var b:float=shot_ease(time,5.55,h.CRUSH)
		center=john_mid.lerp(torso,a)+Vector2(-10,-4)*b
		zoom_factor=lerpf(1.65,2.28,a)+.29*b;roll=-.018-.056*a
	elif time<h.EARTH_START:
		var a:float=shot_ease(time,h.CRUSH+.22,h.EARTH_START)
		center=torso.lerp(body,a);zoom_factor=lerpf(2.57,1.56,a);roll=lerpf(-.074,0.,a)
		center+=Vector2(-38,18)*h.decay(h.CRUSH,4.)
	elif time<h.FOOT_RAISE:
		var a:float=shot_ease(time,h.EARTH_START,h.FOOT_RAISE)
		center=body.lerp(h.home+Vector2(-50,-110),a*.48);zoom_factor=1.56+.10*a;roll=-.028*a
	elif time<h.FOOT_HOLD:
		# The native toe/heel anchor rises while the viewer is pulled towards the sole.
		var a:float=shot_ease(time,h.FOOT_RAISE,h.FOOT_HOLD)
		var foot:Vector2=h.motion.foot+Vector2(-5,-12)
		center=(h.home+Vector2(-52,-131)).lerp(foot,a)
		zoom_factor=lerpf(1.66,3.55,a);roll=lerpf(-.028,.085,a)
	elif time<h.FOOT_DIVE:
		var a:float=shot_ease(time,h.FOOT_HOLD,h.FOOT_DIVE)
		center=h.motion.foot+Vector2(lerpf(-5.,0.,a),lerpf(-12.,-19.,a))
		zoom_factor=lerpf(3.55,4.75,a);roll=lerpf(.085,.045,a)
	elif time<h.IMPACT:
		var a:float=pow(clampf((time-h.FOOT_DIVE)/(h.IMPACT-h.FOOT_DIVE),0.,1.),1.55)
		center=h.motion.foot+Vector2(0,lerpf(-19.,-7.,a))
		zoom_factor=lerpf(4.75,5.6,a);roll=lerpf(.045,-.025,a)
	elif time<h.IMPACT+.72:
		# Start at the foot, then crash-dolly away from it on contact.
		var a:float=clampf((time-h.IMPACT)/.72,0.,1.)
		var u:float=1.-pow(1.-a,3.15)
		center=(h.motion.foot+Vector2(0,-7)).lerp(h.full_center,u)
		zoom_factor=lerpf(5.6,.96,u)-.10*sin(PI*u)
		roll=-.025*(1.-u)+.13*sin(PI*u)*(1.-u)
	elif time<h.EARTH_END:
		var a:float=shot_ease(time,h.IMPACT+.72,h.IMPACT+2.0)
		center=h.full_center;zoom_factor=lerpf(.96,1.,a)
		var shock:float=h.decay(h.IMPACT+.72,1.6)
		center+=Vector2(sin(time*30.)*9.,cos(time*26.)*10.)*shock
	elif time<h.RETURN_HOME:
		var target:Vector2=h.timeline.gravity_target
		var intent:float=h.timeline.gravity_charge
		if target==Vector2.ZERO:target=h.home
		var focus:Vector2=h.full_center.lerp(target+Vector2(0,-90),.16*intent)
		focus=focus.lerp(h.actor.global_position+Vector2(0,-80),.09)
		# A damped follow path keeps the camera readable when the actor teleports.
		if not tracking_ready:tracked_center=h.full_center;tracking_ready=true
		tracked_center=tracked_center.lerp(focus,.10)
		center=tracked_center;zoom_factor=1.0+.075*intent+.10*tear;roll=.065*sin(time*3.4)*tear
	elif time<h.STAR_CHARGE:
		var a:float=shot_ease(time,h.RETURN_HOME,h.STAR_CHARGE)
		var start:Vector2=tracked_center if tracking_ready else h.full_center
		center=start.lerp(h.home+Vector2(-210,-122),a)
		zoom_factor=1.+.43*a;roll=-.026*a
	elif time<h.RELEASE:
		var a:float=shot_ease(time,h.STAR_CHARGE,h.RELEASE-1.2)
		var wide:float=shot_ease(time,h.RELEASE-1.2,h.RELEASE)
		center=(h.home+Vector2(-210,-122)).lerp(board_center,a)
		zoom_factor=lerpf(1.43,1.10,a)-.065*wide
		roll=lerpf(-.026,0.,a)
	elif time<h.STAR_END:
		var age:float=time-h.RELEASE
		var expansion:float=shot_ease(age,0.,.45)
		var recover:float=shot_ease(age,1.40,3.6)
		# The largest shot is the actual authored board, never an imaginary extension.
		# Preserve the violent impulse; bounds enforcement retains only legal travel.
		center=(board_center+Vector2(-40.*expansion,-8.*expansion)).lerp(h.full_center,recover)
		zoom_factor=lerpf(1.035-.015*expansion,1.04,recover)
		roll=0.
	var impact:float=force*.9+tear*.4
	var motion:Vector2=dir*impact*32.+Vector2(sin(time*70.),cos(time*57.))*impact*15.
	h.cam.zoom=h.base_zoom*zoom_factor;h.cam.rotation=roll+tear*.017*sin(time*47.)
	h.cam.global_position=center+motion+h.collapse.camera_impulse(h.cam.zoom);h.cam.force_update_scroll()

func _post(force:float,tear:float,dir:Vector2)->void:
	var cinematic:float=smoothstep(0.,.45,h.t)*(1.-smoothstep(h.STAR_END,h.PHASE2,h.t))
	h.post_mat.set_shader_parameter("clock",h.t)
	h.post_mat.set_shader_parameter("tear",tear)
	h.post_mat.set_shader_parameter("flash",minf(1.0,force*1.15))
	h.post_mat.set_shader_parameter("cinematic",cinematic)
	h.post_mat.set_shader_parameter("strain",smoothstep(h.CRUSH,h.CRUSH+.85,h.t))
	h.post_mat.set_shader_parameter("direction",dir)
	if h.t>=h.IMPACT:
		var r:Node=h.game.get_node("CanvasLayerBG/BoardArt")
		var material:ShaderMaterial=r.get("_composite") as ShaderMaterial
		var sh:Vector2=Vector2(sin(h.t*5.7)*4.+sin(h.t*14.3)*1.8,cos(h.t*7.1)*3.4)
		# Keep the approved first impact as-is; afterwards only depth planes shake.
		var legacy:float=1.-smoothstep(h.EARTH_END-.55,h.EARTH_END+.35,h.t)
		r.position=h.board_art_position+(sh+Vector2(0,force*13.))*legacy
		h.collapse.align()
		if material!=null:
			var shake:Vector2=Vector2(sin(h.t*5.1)*.004+sin(h.t*13.7)*.0018,cos(h.t*6.3)*.0036)
			material.set_shader_parameter("view_shift",shake+h.cam.offset/Vector2(1500,750))
		h.furnace.set("_strength",1.75)
		var light:Vector4=Vector4(h.actor.core.x,h.actor.core.y,260.,1.5+force*2.)
		var lights:Array[Vector4]=[light]
		h.furnace.call("set_skill_lights",h.actor.get_instance_id(),lights,.75,Color(.78,.16,1.))
	# Enforce after moving the background so the test uses the same transform as rendering.
	var stellar_guard:bool=h.t>=h.RETURN_HOME
	if stellar_guard:star_bounds.enforce(h.t)
	h.post_mat.set_shader_parameter("constrain_screen_uv",stellar_guard)
	h.post_mat.set_shader_parameter("subject",(h.game.get_viewport().get_canvas_transform()*h.actor.core)/h.viewport_size)
func _restore_camera()->void:
	star_bounds.report()
	if not is_instance_valid(h.cam):return
	h.cam.zoom=h.base_zoom;h.cam.anchor_mode=h._base_anchor;h.cam.ignore_rotation=h._base_ignore
	h.cam.rotation=h._base_rotation;h.cam.global_position=h._base_pos;h.cam.offset=h._base_offset
	h.cam.limit_left=h._camera_limits.x;h.cam.limit_top=h._camera_limits.y;h.cam.limit_right=h._camera_limits.z;h.cam.limit_bottom=h._camera_limits.w
	h.cam.force_update_scroll()
	for layer:CanvasLayer in h.hud:
		if is_instance_valid(layer):layer.show()
	if is_instance_valid(h.game):h.game.get_node("CanvasLayerBG/BoardArt").position=h.board_art_position
	if is_instance_valid(h.furnace):
		h.furnace.call("clear_skill_lights",h.actor.get_instance_id())
		h.furnace.call("clear_john_visual",h.actor.get_instance_id())

