## 独立预览：使用正式乔的父体配准及真实肩肘裁片，不改动作库。
extends RefCounted
const Motion=preload("res://scripts/character/zombie_boss/joe/joe_motion.gd")
const Capture=preload("res://scripts/character/zombie_boss/john/death/capture_motion.gd")
var body:Node2D
var prepared:Dictionary={}
var foot:Vector2
var base:Vector2
var flight:Capture
var takeoff:float=0.
var flight_origin:Vector2
var flight_angle:float=0.
var flight_scale:Vector2
var last_angle:float=0.
var pieces:Array[Dictionary]=[]
var detached:bool=false
var p2:bool=false
func bind(actor:Node2D,phase_two:bool)->void:
	body=actor;p2=phase_two;foot=body.global_position;base=body.scale
	for path:String in body.resource_paths(&"voltage"):prepared[path]=load(path)
	assert(body.select(&"voltage",prepared))
func _curve(times:Array,values:Array,t:float)->float:
	return Motion.track(times,values,t)
func sample(t:float)->void:
	var ts:Array=[0.,.22,.7,1.25,2.15,3.0,3.9,4.8,5.35,6.05,6.5,7.10,7.55,8.25,8.9] if p2 else [0.,.18,.58,1.0,1.7,2.5,3.05,3.75,4.35,4.72,5.12,5.48,5.92,6.18]
	var stop:float=8.85 if p2 else 6.18
	var s:float=minf(t,stop)
	var lean:float=_curve(ts,[0.,-.045,.025,-.025,.04,-.045,.11,-.07,.08,.035,.12,-.16,.09,-.13,-.18] if p2 else [0.,-.07,.035,-.025,-.06,-.10,-.07,-.025,-.12,-.22,-.29,-.14,-.08,0.],s)
	var sink:float=_curve(ts,[0.,11.,2.,14.,17.,11.,9.,14.,6.,3.,8.,13.,20.,40.,16.] if p2 else [0.,16.,6.,18.,35.,42.,22.,18.,40.,67.,100.,86.,45.,35.],s)
	var roll:float=_curve(ts,[0.,-.04,.04,.0,-.04,.06,-.04,.03,-.07,.08,-.03,.16,-.24,-.40,-.7] if p2 else [0.,.02,-.035,.02,-.04,-.10,-.04,.03,-.11,-.23,-.58,-1.04,-1.45,-1.49],s)
	var right:float=_curve(ts,[110.,100.,71.,83.,52.,66.,25.,-2.,-35.,-52.,-54.,-65.,-26.,69.,105.] if p2 else [110.,105.,84.,50.,32.,56.,30.,5.,55.,87.,105.,117.,109.,108.],s)
	var left:float=_curve(ts,[-112.,-95.,-83.,-65.,-50.,-62.,-33.,-17.,8.,39.,55.,68.,21.,-68.,-105.] if p2 else [-112.,-100.,-62.,-88.,-38.,-29.,-85.,-92.,-65.,-36.,-82.,-110.,-119.,-109.],s)
	var re:float=_curve(ts,[14.,25.,-22.,-18.,-30.,-12.,-7.,-4.,14.,23.,-6.,18.,30.,-5.,5.] if p2 else [14.,13.,-22.,-57.,-73.,-61.,-12.,-22.,-53.,-12.,20.,16.,-5.,4.],s)
	var le:float=_curve(ts,[-14.,-25.,19.,20.,33.,12.,8.,4.,-14.,-26.,6.,-17.,-30.,6.,-5.] if p2 else [-14.,-24.,39.,55.,78.,62.,25.,14.,25.,25.,-20.,-24.,6.,-7.],s)
	var lift:float=0.
	var offset:Vector2=Vector2.ZERO
	var tremor:float=0.
	if p2:
		lift=125.*smoothstep(3.0,6.35,s)-98.*smoothstep(7.55,8.85,s)
		tremor=smoothstep(2.8,5.7,s)*(1.-smoothstep(7.5,8.6,s))
		offset=Vector2(5.*sin(s*12.)*tremor,-lift)
	else:
		tremor=smoothstep(.2,1.2,s)*(1.-smoothstep(4.,5.5,s))
		offset=Vector2(-22.*smoothstep(.8,2.5,s)+15.*smoothstep(2.6,3.6,s)-36.*smoothstep(4.4,6.18,s),-26.*smoothstep(4.8,5.8,s))
	var mix_value:float=smoothstep(.02,.42,s)
	var energy:float=(.25+.60*tremor+2.2*smoothstep(3.1,6.55,s))*(1.-smoothstep(7.25,7.85,s)) if p2 else (.13+.85*tremor)* (1.-smoothstep(4.15,5.65,s))
	var strain:float=tremor*(.68+.32*sin(s*26.))
	body.global_position=foot+offset
	body.rotation=roll+sin(s*37.)*.025*tremor
	body.scale=base
	body.modulate=Color.WHITE
	if t>=stop:
		if flight==null:
			flight=Capture.new();flight_origin=body.global_position;flight_angle=body.rotation;flight_scale=body.scale
			flight.setup(flight_origin,Vector2(-36.,-22. if p2 else -8.),1.25,0.,1)
			takeoff=stop
		var d:Dictionary=flight.sample((t-takeoff)*flight.life/(3.95 if p2 else 3.15))
		body.global_position=d.pos
		body.rotation=flight_angle+.72*float(d.pull)-.35*float(d.sink)
		body.scale=flight_scale*float(d.scale)*Vector2(1.+float(d.tide)*.65,1.-float(d.tide)*.28)
		body.modulate.a=float(d.alpha)
		if float(d.alpha)<.012:body.hide()
	# 先运行正式采样器，再替换独立预览的关节曲线；材质与锚点一致。
	body.sample(.72,s)
	body.state={"mix":mix_value,"lean":lean,"sink":sink,"cloth":1.5+12.*tremor,"energy":energy,"strain":strain,"left":left,"right":right,"le":le,"re":re}
	var mat:ShaderMaterial=body.get("_body")
	for k:String in ["lean","sink","cloth","energy","strain"]:mat.set_shader_parameter(k,body.state[k])
	mat.set_shader_parameter("pose_mix",mix_value)
	var arm:Dictionary=body.get("_arms")
	for side:String in ["left","right"]:
		var part:Dictionary=arm[side]
		part.upper.position=body.call("_bend",part.shoulder,lean,sink)
		part.upper.rotation=deg_to_rad(left if side=="left" else right)+lean*.4+sin(s*41.+float(side=="left"))*.045*tremor
		part.fore.rotation=deg_to_rad(le if side=="left" else re)
		part.upper.visible=mix_value>.015
		if detached:part.fs.hide()
		body.anchors[side+"_shoulder"]=part.upper.global_position
		body.anchors[side+"_elbow"]=part.fore.global_position
		body.anchors[side+"_hand"]=part.fore.to_global((Vector2(22.,154.) if side=="left" else Vector2(352.,112.))-part.elbow)
	body.anchors.chest=body.to_global(body.call("_bend",Vector2(143.,181.),lean,sink))
	body.anchors.head=body.to_global(body.call("_bend",Vector2(172.,47.),lean,sink))
	body.anchors.feet=body.global_position
	for m:ShaderMaterial in body.lighting_materials():
		m.set_shader_parameter("energy",energy);m.set_shader_parameter("strain",strain)
	body.get("_aura").sample(body.anchors,body.state,s,body.body_height,true)
	body.get_child(0).visible=t<4.0 if p2 else t<4.8
	body.queue_redraw()
func detach(world:Node2D,t:float)->void:
	if detached:return
	detached=true
	for side:String in ["left","right"]:
		var record:Dictionary=body.get("_arms")[side]
		var source:Sprite2D=record.fs
		var part:=Sprite2D.new();part.texture=source.texture;part.centered=false
		world.add_child(part);part.global_transform=source.global_transform
		var path:=Capture.new();path.setup(part.global_position,Vector2(-115. if side=="left" else 160.,-100.),.6,0.,2 if side=="left" else 3)
		pieces.append({"node":part,"path":path,"time":t,"scale":part.scale,"rot":part.rotation})
		source.hide()
func update_parts(t:float)->void:
	for rec:Dictionary in pieces:
		var n:Sprite2D=rec.node
		var path:Capture=rec.path
		var age:float=t-float(rec.time)
		var d:Dictionary=path.sample(age)
		n.global_position=d.pos;n.scale=rec.scale*float(d.scale)
		n.rotation=float(rec.rot)+age*2.5;n.modulate=Color(.75,.88,1.,float(d.alpha))
		n.visible=float(d.alpha)>.01
