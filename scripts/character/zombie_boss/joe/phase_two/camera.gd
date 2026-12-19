## Preserve true map bounds through close-ups, blackout pullback and release recoil.
extends RefCounted
const Bounds=preload("res://scripts/character/zombie_boss/john/phase_two/star_camera_bounds.gd")
var game:MainGameManager
var cam:MainGameCamera
var board:Sprite2D
var bounds:Bounds=Bounds.new()
var centre:Vector2
var zoom:Vector2
var original:Dictionary={}
var last_t:float=0.
func bind(battle:MainGameManager)->void:
	game=battle;cam=game.get_node("Camera2D");board=game.get_node("CanvasLayerBG/BoardArt")
	cam.stop_shake();zoom=cam.zoom
	original={"pos":cam.global_position,"offset":cam.offset,"anchor":cam.anchor_mode,"ignore":cam.ignore_rotation,
		"roll":cam.rotation,"limits":Vector4i(cam.limit_left,cam.limit_top,cam.limit_right,cam.limit_bottom)}
	centre=game.get_viewport().get_canvas_transform().affine_inverse()*(game.get_viewport().get_visible_rect().size*.5)
	cam.anchor_mode=Camera2D.ANCHOR_MODE_DRAG_CENTER;cam.ignore_rotation=false;cam.offset=Vector2.ZERO
	cam.limit_left=-100000;cam.limit_top=-100000;cam.limit_right=100000;cam.limit_bottom=100000
	cam.global_position=centre;cam.force_update_scroll();bounds.bind(board,cam)
func advance(t:float,body:Node2D,flash:float,shock:float=0.)->void:
	var chest:Vector2=body.anchors.chest
	var foot:Vector2=body.global_position
	var look:Vector2=foot+Vector2(-60.,-146.)
	var factor:float=1.;var target:Vector2=centre;var roll:float=0.
	if t<8.0:
		# The sibling death used local optics, so this shot starts from the real wide frame.
		var a:float=smoothstep(.12,2.65,t);var b:float=smoothstep(4.0,7.8,t)
		target=centre.lerp(look,a).lerp(chest+Vector2(-36.,-25.),b)
		factor=1.+.64*a+.60*b;roll=.025*a-.045*b
	elif t<10.4:
		var a:float=smoothstep(8.0,10.4,t)
		target=(chest+Vector2(-36.,-25.)).lerp(centre,a)
		factor=lerpf(2.24,1.045,a);roll=lerpf(-.020,0.,a)
	elif t<16.0:
		factor=1.045
	elif t<20.5:
		var a:float=smoothstep(16.,18.8,t)*(1.-smoothstep(19.5,20.5,t))
		factor=1.045+.73*a;target=centre.lerp(look,a*.90);roll=-.026*a
	elif t<26.8:
		var a:float=smoothstep(20.5,21.2,t)*(1.-smoothstep(25.3,26.8,t))
		factor=1.045+.35*a;target=centre.lerp(look+Vector2(-118.,12.),a*.78)
	elif t<33.0:factor=1.045
	elif t<39.5:
		var a:float=smoothstep(33.,34.3,t)*(1.-smoothstep(35.,36.0,t))
		target=centre.lerp(look,a*.75);factor=1.045+.39*a
	else:factor=lerpf(1.045,1.,smoothstep(39.5,41.,t))
	var quake:float=exp(-pow((t-10.39)/.14,2.))*.75+exp(-pow((t-11.25)/.24,2.))*.4+flash*.35
	# A column gives one directional impulse, not four unrelated camera jolts.
	var blast:float=shock
	var k:=Vector2(sin(t*49.)*9.,cos(t*61.)*6.)*quake
	k+=Vector2(-8.0*blast+sin(t*54.)*blast*4.0,cos(t*62.)*blast*6.0)
	factor+=blast*.022
	cam.zoom=zoom*factor;cam.rotation=roll+quake*.012*sin(t*30.)
	cam.global_position=target+k;cam.force_update_scroll();bounds.enforce(t)
	last_t=t
func cleanup()->void:
	if not is_instance_valid(cam):return
	bounds.report()
	cam.global_position=original.pos;cam.zoom=zoom;cam.offset=original.offset
	cam.rotation=original.roll;cam.anchor_mode=original.anchor;cam.ignore_rotation=original.ignore
	var l:Vector4i=original.limits;cam.limit_left=l.x;cam.limit_top=l.y;cam.limit_right=l.z;cam.limit_bottom=l.w
	cam.force_update_scroll()

