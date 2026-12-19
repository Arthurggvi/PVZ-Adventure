## Borrow the actual battle camera only for the last living Boss.
## Existing V8 board bounds are enforced after every impulse.
extends RefCounted
const Bounds=preload("res://scripts/character/zombie_boss/john/phase_two/star_camera_bounds.gd")
const Post=preload("res://scripts/character/zombie_boss/john/death/death_post.gdshader")
## 甲片运动所用的真实原图炉眼坐标，镜头从演员切向同一个消失点。
## 剪流、肩部失控及炉芯闭合的真实时点。
const Charge = preload("charge_score.gd")
const Depth = preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
## 上次采样时间，用于低帧率时保住一次真正的内爆剪影。
var previous_time := -1.
var game:MainGameManager
var cam:MainGameCamera
var board:Sprite2D
var bounds:Bounds=Bounds.new()
var cinematic:bool=false
var layer:CanvasLayer
var mat:ShaderMaterial
var origin:Vector2
var base_zoom:Vector2
var centre:Vector2
var _pos:Vector2
var _offset:Vector2
var _rotation:float
var _anchor:int
var _ignore:bool
var _limits:Vector4i
var _huds:Array[CanvasLayer]=[]
var _visibility:Dictionary={}
var _active:bool=false

func bind(battle:MainGameManager,point:Vector2,solo:bool)->void:
	game=battle;cam=game.get_node("Camera2D");board=game.get_node("CanvasLayerBG/BoardArt")
	origin=point;cinematic=solo
	if cinematic:
		cam.stop_shake();_pos=cam.global_position;_offset=cam.offset;_rotation=cam.rotation;_anchor=cam.anchor_mode;_ignore=cam.ignore_rotation
		_limits=Vector4i(cam.limit_left,cam.limit_top,cam.limit_right,cam.limit_bottom)
		base_zoom=cam.zoom
		centre=game.get_viewport().get_canvas_transform().affine_inverse()*(game.get_viewport().get_visible_rect().size*.5)
		cam.anchor_mode=Camera2D.ANCHOR_MODE_DRAG_CENTER;cam.ignore_rotation=false;cam.offset=Vector2.ZERO
		cam.limit_left=-100000;cam.limit_top=-100000;cam.limit_right=100000;cam.limit_bottom=100000
		cam.global_position=centre;cam.force_update_scroll();bounds.bind(board,cam)
		for name:String in ["CanvasLayerCardSlot","CanvasLayerCardSlotFront","CanvasLayerUI"]:
			var h:CanvasLayer=game.get_node_or_null(name) as CanvasLayer
			if h!=null:_huds.append(h);_visibility[h.get_instance_id()]=h.visible;h.hide()
	layer=CanvasLayer.new();layer.name=&"JohnDeathOptics";layer.layer=55 if cinematic else 9
	game.add_child(layer)
	var back:=BackBufferCopy.new();back.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT;layer.add_child(back)
	var rect:=ColorRect.new();rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;layer.add_child(rect)
	mat=ShaderMaterial.new();mat.shader=Post;rect.material=mat
	mat.set_shader_parameter("local_only",0. if cinematic else 1.)
	_active=true
## [param t] 为声画共用时间，[param core]、[param face] 为原画形变后的锚点。[param phase_two] 增加终击力度。
## [param airborne] 区分空中死亡时早于跪地的原生桥面触点。双首领分支只更新局部光学。
## [param wall_time] 为实际声轨秒数，旧姿态预览默认只播放原镜头。[param tide] 是此刻场地牵引力。
## [param rail] 为进料一侧的桥面世界位置。
func advance(t:float,core:Vector2,phase_two:bool,airborne:bool=false,face:Vector2=Vector2.INF,
		wall_time:float=-1.,tide:float=0.,rail:Vector2=Vector2.ZERO)->void:
	if not _active:return
	var age := t-6.65 # 相对主内爆的秒数。
	var strike := previous_time<6.65 and age>=0. and age<.20 # 当前采样首次跨过主内爆。
	previous_time=t
	var compression := smoothstep(3.80,6.23,t)*(1.-smoothstep(6.43,6.65,t)) # 收向胸甲的视野与薄镜像。
	var winding := wall_time>=Charge.DRAW and wall_time<Charge.HIT # 时间拉长只发生在胸甲蓄力段。
	var framing := 0. # 离场前归零，以便原内爆的取景与图像连续。
	var scope := .0 # 从近景退到能同时看见炉眼、进料桥和约翰的位置。
	if winding:
		framing=smoothstep(Charge.DRAW,4.72,wall_time)*(1.-smoothstep(14.66,Charge.HIT,wall_time))
		scope=smoothstep(6.55,8.56,wall_time)*(1.-smoothstep(10.62,12.87,wall_time))
		compression=(.18+.70*tide+.24*smoothstep(12.58,14.50,wall_time))*framing
	var ink := float(strike) if age>=0. else 0. # 只在当帧出现刻印剪影。
	var flare := smoothstep(.029,.065,age)*(1.-smoothstep(.095,.17,age)) # 白金亮锋从剪影后方推出。
	var recoil := smoothstep(0.,.075,age)*exp(-maxf(0.,age-.075)*5.7) # 一次有方向的镜头后坐。
	var contact := exp(-pow((t-2.28)/.10,2.))+.54*exp(-pow((t-3.65)/.11,2.)) # 两次真实装甲砸地。
	if airborne:contact+=1.35*exp(-pow((t-.82)/.105,2.))
	if cinematic:
		var portrait := smoothstep(0.,1.85,t) # 对准仍能支撑头部的演员。
		var push := smoothstep(3.65,6.15,t) # 合闸时靠近面甲与嵌入点。
		var cut := smoothstep(.045,.34,age) # 内爆之后快速拉开以留出甲片的飞行空间。
		var pursuit := smoothstep(.68,3.37,age) # 沿真实甲片的切线视线移向炉口。
		var home := smoothstep(3.60,4.88,age) # 最后半拍把奖杯落点完整交回棋盘。
		var gaze := face if face.is_finite() else core-Vector2(0.,34.) # 支持旧的独立预览入口。
		var hole := board.to_global(Depth.HOLE) # 与甲片投影、原生发光盘统一。
		var portrait_center := gaze.lerp(core,.41)+Vector2(-51.,5.) # 预留左向重力锋和视线方向。
		var target := centre.lerp(portrait_center,portrait).lerp(gaze.lerp(core,.47)+Vector2(-23.,0.),push)
		var field_center := core.lerp(hole,.42) + Vector2(-42.,12.) # 使首轮抛出的重甲留在画内。
		target=target.lerp(field_center,cut).lerp(hole,pursuit).lerp(centre,home)
		var zoom := 1.+.66*portrait+.55*push # 入射端靠近演员，飞出端单独取景。
		zoom=lerpf(zoom,1.035,cut);zoom=lerpf(zoom,1.65,pursuit);zoom=lerpf(zoom,1.,home)
		if winding:
			var sightline := core.lerp(hole,.46).lerp(rail,.22) # 退开时两个供料起点与演员同时进入画面。
			target=target.lerp(sightline,scope*.94)
			zoom=lerpf(zoom,1.19,scope)
			var last_close := smoothstep(11.48,13.78,wall_time)*(1.-smoothstep(14.65,Charge.HIT,wall_time))
			zoom+=.21*last_close
			target+=Vector2(-17.*tide,-5.*last_close)*framing
		var settle := recoil*sin(maxf(0.,age)*27.) # 有限次数的机位反冲，不用随机全屏抖动。
		var kick := Vector2(-59.*recoil+15.*settle,15.*contact+12.*settle)
		cam.zoom=base_zoom*zoom
		cam.rotation=lerpf(-.025*portrait-.054*push,.022,cut)*(1.-home)+.031*recoil
		if winding:
			var counterweight := exp(-pow((wall_time-Charge.SHEAR)/.21,2.))-.83*exp(-pow((wall_time-Charge.BREAK)/.25,2.))
			kick+=Vector2(6.*counterweight,2.5*counterweight)
			cam.rotation+=framing*(.057*scope-.025*tide)
		cam.global_position=target+kick;cam.force_update_scroll();bounds.enforce(t)
	var width := 1. if cinematic else .68 # 局部场不盖住另一位演员或可交互 UI。
	mat.set_shader_parameter("clock",t)
	mat.set_shader_parameter("charge_time",wall_time if winding else 0.)
	mat.set_shader_parameter("pin_hold",smoothstep(14.03,15.02,wall_time) if winding else 0.)
	mat.set_shader_parameter("feed",tide*framing)
	mat.set_shader_parameter("flash",flare*width)
	mat.set_shader_parameter("strike",ink)
	mat.set_shader_parameter("tear",recoil*width*(1. if phase_two else .82))
	mat.set_shader_parameter("compression",compression)
	mat.set_shader_parameter("cinematic",smoothstep(0.,.42,t)*(1.-smoothstep(10.45,11.50,t)) if cinematic else 0.)
	mat.set_shader_parameter("subject",(game.get_viewport().get_canvas_transform()*core)/game.get_viewport().get_visible_rect().size)

## [param aftermath] 仅在正式终场移交两层操作牌栏。菜单、奖杯和普通战斗镜头使用各自原始可见性。
func cleanup(aftermath: Node=null)->void:
	if not _active:return
	_active=false
	if cinematic and is_instance_valid(cam):
		if bounds._frames>0:bounds.report()
		cam.zoom=base_zoom;cam.global_position=_pos;cam.offset=_offset;cam.rotation=_rotation
		cam.anchor_mode=_anchor;cam.ignore_rotation=_ignore
		cam.limit_left=_limits.x;cam.limit_top=_limits.y;cam.limit_right=_limits.z;cam.limit_bottom=_limits.w
		cam.force_update_scroll()
	for h:CanvasLayer in _huds:
		if not is_instance_valid(h):continue
		var was_visible := bool(_visibility.get(h.get_instance_id(),true)) # 两个操作层可独立显隐。
		if is_instance_valid(aftermath) and h.name in [&"CanvasLayerCardSlot",&"CanvasLayerCardSlotFront"]:
			aftermath.hold_cards(h,was_visible)
		else:
			h.visible=was_visible
	if is_instance_valid(layer):layer.hide();layer.queue_free()

