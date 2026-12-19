## 关节电气故障、真实接触点火花、体积汇流和失重残迹。无全屏径向闪电贴片。
extends Node2D

const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const COOL:=Color(.25,.65,1.)
const HOT:=Color(.90,.96,1.)
var g:Batch=Batch.new()
var bolt:Bolt=Bolt.new()
var rig:Node2D
var stage_two:bool
var t:float
var origin:Vector2
var joints:Dictionary={}
var sources:Array[Vector4]=[]
var flash:float=0.
var seed:float=0.
var sparks:Array[Dictionary]=[]
var capture_sparks:Array[Dictionary]=[]

func bind(body:Node2D,p2:bool)->void:
	rig=body;stage_two=p2
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	material=mat;z_index=3960
	for i:int in range(96):
		var q:float=Depth.rand(i*19.23+3.)
		var angle:float=Depth.rand(i*73.1+7.)*TAU
		var d:=Vector2.from_angle(angle)
		sparks.append({"dir":d,"q":q,"vel":55.+q*320.,"delay":Depth.rand(i*9.7)*.19,"life":.32+q*.85})
	for i:int in range(46):
		capture_sparks.append({"p":Vector2(Depth.rand(i*23.+9.)-.5,Depth.rand(i*3.9+17.)-.5),"q":Depth.rand(i*17.1)})

## 真实碰撞/电弧时序，以胸腔和机械关节世界坐标驱动光照。
func sample(time:float)->void:
	t=time
	joints=rig.anchors
	var c:Vector2=joints.chest
	var p:float=float(rig.state.power)
	var off:float=float(rig.state.off)
	sources.clear()
	flash=0.
	if stage_two:
		var intake:float=smoothstep(1.65,4.7,t)*(1.-smoothstep(4.94,5.14,t))
		var hit:float=exp(-pow((t-5.28)/.071,2.))
		var tail:float=exp(-maxf(0.,t-5.28)*7.)*float(t>=5.28)
		flash=hit*.86
		sources.append(Vector4(c.x,c.y,138.+intake*68.,p*.56+hit*3.1))
		if intake>.01:
			for side:String in ["left","right"]:
				var a:Vector2=joints[side+"_hand"]
				sources.append(Vector4(a.x,a.y,100.,intake*.8))
		if t>=5.20 and t<=5.28:origin=c
		if t>=5.28 and t<5.8:
			sources.append(Vector4(origin.x,origin.y,250.,hit*1.8+tail*.9))
	else:
		var hit:float=exp(-pow((t-2.64)/.115,2.))
		flash=.10*hit
		sources.append(Vector4(c.x,c.y,96.,p*.55*(1.-off)+hit*.55))
	# 膝部/桥面的灯光只在承重触地时短暂出现。
	var contact:float=exp(-pow((t-(6.16 if stage_two else 3.48))/.15,2.))
	if contact>.01:
		var f:Vector2=joints.feet
		sources.append(Vector4(f.x-15.,f.y-7.,92.,contact*.65))
	sources.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if sources.size()>4:sources.resize(4)
	queue_redraw()

func _arc(a:Vector2,b:Vector2,energy:float,seed_id:float,width:float)->void:
	if energy<.015:return
	bolt.stroke(g,a,b,energy,seed_id,t,width,.06,false)

func _flow(c:Vector2,level:float)->void:
	# 螺旋轨迹沿三维椭圆压缩，粒子逐渐加速接近身体。
	for i:int in range(86):
		var a:float=fposmod(t*(.7+Depth.rand(i*31.)*.25)+Depth.rand(i*12.3),1.)
		var angle:float=i*2.39996+t*.8+(1.-a)*1.8
		var r:float=(60.+Depth.rand(i*4.39)*195.)*pow(1.-a,1.45)
		var d:=Vector2(cos(angle),sin(angle)*.68)
		var cur:Vector2=c+d*r
		var old:Vector2=c+Vector2(cos(angle-.065),sin(angle-.065)*.68)*(r+8.+28.*a*a)
		var strength:float=level*sin(PI*a)*(.25+.75*Depth.rand(i*7.1))
		g.ribbon(old,cur,.55+strength*1.3,2.+strength*2.5,Color(COOL,strength*.16))
		g.ribbon(old.lerp(cur,.4),cur,.27,.7+strength*.8,Color(HOT,strength*.62))
		if i%9==0:bolt.halo(g,cur,Vector2(11.,7.),COOL,strength*.30)
	# 连续弯曲的长流束跟随同一个向心场，而非从画面边缘画直线。
	for i:int in range(14):
		var u:float=fposmod(t*.62+float(i)/14.,1.)
		var amount:float=level*sin(PI*u)*(.5+.5*Depth.rand(i*31.2))
		if amount<.02:continue
		var lastp:=Vector2.ZERO
		for k:int in range(10):
			var v:float=maxf(0.,u-(1.-float(k)/9.)*.19)
			var radius:float=(128.+Depth.rand(i*15.7)*145.)*pow(1.-v,1.7)
			var theta:float=i*2.39996+t*.65+(1.-v)*2.6
			var pos:Vector2=c+Vector2(cos(theta),sin(theta)*.70)*radius
			if k>0:
				var fall:float=float(k)/9.
				g.ribbon(lastp,pos,.22+fall*.6,.32+fall*1.1,Color(.41,.71,1.,amount*fall*.37))
			lastp=pos

func _burst(c:Vector2,age:float,amp:float,contact:bool=false)->void:
	for i:int in range(sparks.size()):
		var r:Dictionary=sparks[i]
		var a:float=age-float(r.delay)*(0.4 if contact else 1.)
		if a<0. or a>float(r.life):continue
		var d:Vector2=r.dir
		if contact:d=Vector2(d.x*1.4,-absf(d.y)*.35)
		var v:Vector2=d*float(r.vel)*(0.7 if contact else 1.)
		var cur:Vector2=c+v*a+Vector2(0.,128.)*a*a
		var old:Vector2=cur-(v+Vector2(0.,256.)*a)*(.025+float(r.q)*.05)
		var f:float=amp*pow(1.-a/float(r.life),2.)
		var color:Color=Color(1.,.63,.22,f*.82) if contact or i%5==0 else Color(.68,.86,1.,f*.9)
		g.ribbon(old,cur,.18+float(r.q),.6+float(r.q)*1.65,color)
		g.ribbon(old,cur,1.3+float(r.q)*1.8,3.+float(r.q)*3.,Color(color,f*.15))

func _capture()->void:
	if rig.route==null:return
	var age:float=(t-float(rig.capture_time))
	var duration:float=2.65 if stage_two else 2.75
	var s:float=clampf(age/duration,0.,1.)
	if float(rig.depth)>.88 or s>.97:return
	# 从真实躯体轨迹取得切向，不生成独立绕圈的虚假残影。
	var tt:float=age*rig.route.life/duration
	for i:int in range(capture_sparks.size()):
		var r:Dictionary=capture_sparks[i]
		var delay:float=.06+float(r.q)*.40
		var path_age:float=maxf(0.,tt-delay)
		var p:Vector2=rig.route.position(path_age)
		var v:Vector2=rig.route.velocity(path_age)
		var dir:Vector2=v.normalized()
		var off:Vector2=Vector2(r.p)*Vector2(74.,130.)*(1.-s*.8)
		var a:float=sin(PI*clampf(s*1.30,0.,1.))*(1.-smoothstep(.4,.88,float(rig.depth)))
		var q:Vector2=p+off
		var tail:Vector2=q-dir*(6.+minf(v.length()*.08,24.))
		g.ribbon(tail,q,.18,.7,Color(.52,.73,.9,a*.42))

func _draw()->void:
	g.clear()
	if joints.is_empty():return
	var c:Vector2=joints.chest
	var h:Vector2=joints.head
	var p:float=float(rig.state.power)
	var off:float=float(rig.state.off)
	var local:float=(1.-off)*p
	if stage_two:
		var level:float=smoothstep(1.7,4.6,t)*(1.-smoothstep(4.94,5.14,t))
		if level>.005:
			_flow(c,level)
			bolt.halo(g,c,Vector2(70.,88.),COOL,level*.48)
			for side:String in ["left","right"]:
				var a:Vector2=joints[side+"_shoulder"]
				var b:Vector2=joints[side+"_elbow"]
				var hand:Vector2=joints[side+"_hand"]
				var run:float=level*(.33+.67*pow(.5+.5*sin(t*9.3+float(side=="right")*2.),3.))
				_arc(a,b,run*.52,13.+float(side=="right")*18.,.48)
				_arc(b,hand,run*.60,17.+float(side=="right")*21.,.48)
				bolt.halo(g,hand,Vector2(24.,25.),COOL,run*.48)
		var age:float=t-5.28
		if age>=0. and age<1.30:
			var peak:float=exp(-age*13.)
			bolt.halo(g,origin,Vector2(165.,135.),Color(.32,.60,1.),peak*.85)
			bolt.halo(g,origin,Vector2(49.,52.),HOT,peak*1.7)
			_burst(origin,age,1.)
	else:
		var pulse:float=exp(-pow((t-.16)/.15,2.))+.60*exp(-pow((t-1.06)/.18,2.))+.90*exp(-pow((t-2.64)/.14,2.))
		if pulse>.015:
			bolt.halo(g,c,Vector2(35.,42.),COOL,pulse*.60)
			_arc(c,c.lerp(h,.47),pulse*.55,31.,.45)
			_arc(c,joints.right_elbow,pulse*.50,45.,.42)
		if t>=2.64 and t<3.1:_burst(c,t-2.64,.42)
	# 接地金属摩擦火花，位置与脚点一致。
	var contact:float=t-(6.16 if stage_two else 3.48)
	if contact>=0. and contact<.85:
		_burst(Vector2(joints.feet)+Vector2(-22.,-6.),contact,.65 if stage_two else .22,true)
	_capture()
	g.flush(self)
