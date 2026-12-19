## 独立世界光效：固定预算的冲击、定向裂缝、三重恒星及过载泄漏。
extends Node2D
const PURPLE := Color(.55,.10,1.0)
const HOT := Color(1.0,.80,1.0)
const BLUE := Color(.30,.40,1.0)
const Batch=preload("res://scripts/character/zombie_boss/john/aa_canvas_batch.gd")
var _batch:Batch=Batch.new()
var clock: float=0.0
var core: Vector2
var face: Vector2
var wrist: Vector2
var feet: Vector2
var shoulders: PackedVector2Array=PackedVector2Array()
var over: float=0.0
var grip_pressure:float=0.
var gravity_charge:float=0.
var gravity_target:Vector2
var collapse: float=0.0
var bursts: Array[Dictionary]=[]
var rips: Array[Dictionary]=[]
var glow: GradientTexture2D
var _next_draw:float=0.
var _draw_core:Vector2=Vector2.INF
func _ready() -> void:
	var m:=CanvasItemMaterial.new();m.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=m
	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.0,.12,.36,.72,1.0])
	grad.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,.73),Color(1,1,1,.27),Color(1,1,1,.038),Color(1,1,1,0)])
	glow=GradientTexture2D.new();glow.gradient=grad;glow.width=128;glow.height=128
	glow.fill=GradientTexture2D.FILL_RADIAL;glow.fill_from=Vector2(.5,.5);glow.fill_to=Vector2(1,.5)
func rand(seed: float) -> float:
	return fposmod(sin(seed*127.1+311.7)*43758.5453,1.0)
func pulse(t: float, w: float) -> float:
	return exp(-pow(t/maxf(w,.01),2.0))
func halo(p: Vector2,r: Vector2,c: Color) -> void:
	if r.x>0.0 and r.y>0.0: draw_texture_rect(glow,Rect2(p-r,r*2),false,c)
func beam(points: PackedVector2Array, width: float, alpha: float, color: Color=PURPLE) -> void:
	if points.size()<2 or alpha<=0.001:return
	_batch.polyline_layers(points,[Color(color.r,color.g,color.b,alpha*.10),Color(color.r,color.g,color.b,alpha*.27),Color(color.r,color.g,color.b,alpha*.8),Color(1,.91,1,alpha)],[width*5.5,width*2.6,width,maxf(.6,width*.23)])
func bolt(a: Vector2,b: Vector2,seed: float,width: float,alpha: float) -> void:
	var pts:=PackedVector2Array([a])
	var normal:Vector2=(b-a).orthogonal().normalized()
	var amplitude:float=minf(80.,(b-a).length()*.27)
	for j in range(1,8):
		var f:float=float(j)/8.
		pts.append(a.lerp(b,f)+normal*(rand(seed+j*3.7)-.5)*amplitude*sin(PI*f))
	pts.append(b);beam(pts,width,alpha)
func burst(p: Vector2,t: float,force: float) -> void:
	bursts.append({"p":p,"t":t,"force":force});_next_draw=0.
func rip(a: Vector2,b: Vector2,t: float,force: float) -> void:
	rips.append({"a":a,"b":b,"t":t,"force":force});_next_draw=0.
func advance(t: float) -> void:
	clock=t
	for list: Array in [bursts,rips]:
		for i in range(list.size()-1,-1,-1):
			if t-float(list[i].t)>2.2:list.remove_at(i)
	if t>=_next_draw or core.distance_squared_to(_draw_core)>10000.:
		_draw_core=core;_next_draw=t+1./45.-.001;queue_redraw()

func _draw() -> void:
	var started:int=Time.get_ticks_usec() if _fx_profile_enabled else 0
	_batch.begin(self)
	if grip_pressure>.001:
		var q:float=grip_pressure
		halo(core,Vector2(58,47)*(.6+q),Color(.65,.09,1.,.42*q))
		halo(wrist,Vector2(27,24),Color(1,.51,1,.5*q))
		for i:int in range(5):
			var seed:float=i*29.1+floor(clock*12.)
			bolt(core+Vector2.from_angle(rand(seed)*TAU)*17.,wrist+Vector2.from_angle(rand(seed+1.)*TAU)*10.,seed,1.+q*1.8,q*.7)
	if gravity_charge>.001:
		var q:float=gravity_charge
		halo(core,Vector2(95,105),Color(.52,.10,1.,q*.35))
		var r:float=lerpf(135.,24.,q)
		draw_arc(gravity_target,r,0.,TAU,60,Color(.73,.33,1.,q*.75),2.,true)
		for i:int in range(7):
			var a:float=float(i)*TAU/7.+clock*2.
			var pos:Vector2=core+Vector2.from_angle(a)*(110.-q*52.)
			bolt(pos,core,float(i)+floor(clock*16.),1.5,q*.62)
	# 自毁堆芯：亮核、分叉电弧、矢量喷流分别取样。
	if over>0.001:
		var instability:float=.56+.44*pow(absf(sin(clock*19.3+sin(clock*6.2))),2.)
		halo(core,Vector2(110,122)*over,Color(.69,.10,1.,.46*over))
		halo(core,Vector2(30,31)*instability,Color(1.,.6,1.,.92*over))
		halo(face,Vector2(68,47)*over,Color(.73,.17,1.,.43*over))
		for j in range(12):
			var seed:float=float(j)*27.31+floor(clock*(12.+float(j%3)*6.))
			var a:Vector2=core if j%3==0 or shoulders.size()<2 else shoulders[j%2]
			if j%4==0:a=face
			var theta:float=rand(seed)*TAU
			var direction:=Vector2.from_angle(theta)
			var length:float=lerpf(25.,150.,pow(rand(seed+1.),2.))*over
			bolt(a,a+direction*length,seed,lerpf(.9,3.0,rand(seed+2.)),.58*instability*over)
		# 长方向喷流：由反应堆口出发，而非漂浮圆光环。
		for j in range(2):
			if shoulders.size()<2:break
			var a:Vector2=shoulders[j]
			var side:float=-1. if j==0 else 1.
			for k in range(3):
				var pts:=PackedVector2Array([a])
				for n in range(1,9):
					var f:float=float(n)/8.
					pts.append(a+Vector2(side*f*(40.+k*16.)+sin(clock*17.+f*10.+j)*f*14.,-f*(108.+k*15.)))
				beam(pts,2.0+float(k)*.8,.23*over)
		for j in range(34):
			var seed:float=float(j)*3.177
			var age:float=fposmod(clock*(.55+rand(seed)*.8)+rand(seed+1.),1.)
			var ang:float=rand(seed+3.)*TAU
			var dir:=Vector2.from_angle(ang)
			var p:Vector2=core+dir*(18.+age*160.)+Vector2(0,-age*36.)
			_batch.line(p-dir*(5.+age*15.),p,Color(.85,.37,1.,(1.-age)*.6*over),1.5)
	for b:Dictionary in bursts:
		var age:float=clock-float(b.t);var p:Vector2=b.p;var f:float=b.force
		if age<0.:continue
		var fade:float=exp(-age*3.4);var radius:float=(25.+age*520.)*f
		halo(p,Vector2(230,120)*f,Color(.93,.26,1.,fade*.70))
		halo(p,Vector2(65,49)*f,Color(1,.96,1.,exp(-age*10.)*.94))
		for k in range(3):
			var rx:float=maxf(1.,radius-float(k)*46.)
			var path:=PackedVector2Array()
			for j in range(65):
				var a:float=TAU*float(j)/64.
				path.append(p+Vector2(cos(a)*rx,sin(a)*rx*.22))
			beam(path,3.5*fade+1.,fade*(1.-float(k)*.22))
		# 压裂金属的方向性放射带；不是规则烟花。
		for j in range(24):
			var seed:float=float(j)*9.77+float(b.t)*31.
			var dir:=Vector2.from_angle(rand(seed)*TAU)
			dir.y*=.64
			var dist:float=(50.+rand(seed+1.)*290.)*(1.-exp(-age*5.))*f
			var a:Vector2=p+dir*dist;var tail:Vector2=a-dir*(65.+rand(seed+2.)*100.)*fade
			beam(PackedVector2Array([tail,a]),1.3+rand(seed+3.)*3.,fade*.8,BLUE if j%3==0 else PURPLE)
	for r:Dictionary in rips:
		var age:float=clock-float(r.t)
		if age<0.:continue
		var fade:float=exp(-age*5.5);var a:Vector2=r.a;var b:Vector2=r.b
		var dir:Vector2=(b-a).normalized();var normal:Vector2=dir.orthogonal()
		for i in range(5):
			var off:Vector2=normal*(float(i)-2.)*13.
			bolt(a+off,b+off,float(i)*2.4+floor(clock*17.),3.0+float(i%2),fade*.7)
		halo(b,Vector2(150,90),Color(.8,.21,1.,fade*.65))
	_batch.end()
	if _fx_profile_enabled:_record_fx_time(started)

## Optional scene-owned probe, active only in explicit benchmark runs.
var _fx_profile_enabled:bool="--profile-furnace-fx" in OS.get_cmdline_user_args()
func _record_fx_time(started:int)->void:
	var elapsed:int=Time.get_ticks_usec()-started
	var game:MainGameManager=Global.main_game
	if not is_instance_valid(game):return
	var director:Node=game.get_node_or_null("FurnaceDirector")
	if not is_instance_valid(director):return
	var profile:Node=director.get("_cpu_profile")
	if is_instance_valid(profile):profile.record(&"john_world_draw",elapsed)
