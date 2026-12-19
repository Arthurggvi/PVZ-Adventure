## 两层原生世界光效。真实桥面端点、原有七带闪电、尾迹及捕获运动。
extends Node2D
const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
const Hole=Vector2(890.88,330.24)
var g:Batch=Batch.new()
var bolt:Bolt=Bolt.new()
var game:MainGameManager
var p2:bool
var t:float=0.
var anchors:Dictionary={}
var fixtures:PackedVector2Array
var flashes:float=0.
var lights:Array[Vector4]=[]
var start:Vector2
var impact_origin:Vector2
var impact_fixed:bool=false
var sparks:PackedVector2Array
func bind(battle:MainGameManager,phase_two:bool)->void:
	game=battle;p2=phase_two
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat
	for row:int in range(4):
		var cells:Array[PlantCell]=game.board.row_cells(row)
		var a:Vector2=cells[0].get_spawn_global_position();var b:Vector2=cells[10].get_spawn_global_position()
		fixtures.append(a+Vector2(-42.,-13.));fixtures.append(b+Vector2(28.,-13.))
	for i:int in range(96):
		sparks.append(Vector2.from_angle(i*2.399)*Vector2(95.+float(i%13)*18.,48.+float(i%9)*14.))
func pulse(x:float,w:float)->float:
	return exp(-pow((t-x)/w,2.))
func sample(time:float,a:Dictionary)->void:
	t=time;anchors=a
	if t<.04:start=a.chest
	var core:Vector2=a.chest
	if not impact_fixed and t>=(7.12 if p2 else 4.63):impact_origin=core;impact_fixed=true
	flashes=(pulse(7.12,.085)+pulse(7.38,.10)*.57+pulse(7.69,.15)*.35) if p2 else pulse(.18,.09)*.25+pulse(4.63,.12)*.17
	lights.clear()
	var glow:float=(smoothstep(2.0,6.5,t)*(1.-smoothstep(7.7,8.2,t))*1.6+flashes*2.9) if p2 else (.22+pulse(1.15,.26)*.7+pulse(3.4,.45)*.7+pulse(4.62,.12)*1.1)*(1.-smoothstep(4.8,5.6,t))
	lights.append(Vector4(core.x,core.y,115.+glow*75.,glow))
	if p2 and t>7.0:
		for row:int in range(4):
			var at:float=7.12+float(row)*.16
			var b:Vector2=fixtures[row*2].lerp(fixtures[row*2+1],.50)
			lights.append(Vector4(b.x,b.y,240.,pulse(at,.25)*2.1))
	if p2 and t>=8.1 and t<12.8:
		lights.append(Vector4(core.x-42.,core.y-24.,180.,.32*(1.-smoothstep(11.6,12.8,t))))
	lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if lights.size()>4:lights.resize(4)
	queue_redraw()
func _route(a:Vector2,b:Vector2,i:int,amount:float,u:float,inbound:bool)->void:
	if amount<.015:return
	var c:Vector2=a+Vector2((b.x-a.x)*.36,-58.-float(i%3)*21.)
	var d:Vector2=b+Vector2((a.x-b.x)*.22,26.+float(i%3)*16.)
	var head:float=clampf(u,0.,1.)
	var tail:float=maxf(0.,head-.42)
	var last:Vector2=a.bezier_interpolate(c,d,b,tail)
	for k:int in range(1,13):
		var q:float=float(k)/12.
		var x:Vector2=a.bezier_interpolate(c,d,b,lerpf(tail,head,q))
		g.ribbon(last,x,9.*q+1.,11.*q+1.,Color(.16,.49,1.,amount*.15*q))
		g.ribbon(last,x,1.+q*2.,1.+q*2.,Color(.59,.84,1.,amount*.74*q))
		last=x
	bolt.halo(g,last,Vector2(32.,19.),Color(.25,.65,1.),amount*.55)
	if head>.91:bolt.stroke(g,last,b,amount*.8,19.+i*7.,t,.9)
func _draw()->void:
	g.clear()
	if anchors.is_empty():return
	var chest:Vector2=anchors.chest
	var head:Vector2=anchors.head
	var death:float=7.12 if p2 else 4.63
	var local:float=(.25+.75*pow(.5+.5*sin(t*13.5),4.))*(1.-smoothstep(death,death+.72,t))*smoothstep(.10,.4,t)
	var stress:float=smoothstep(2.8,6.75,t) if p2 else .3
	for side:String in ["left","right"]:
		var elbow:Vector2=anchors[side+"_elbow"];var hand:Vector2=anchors[side+"_hand"]
		bolt.stroke(g,chest,elbow,local*stress*.8,21.+float(side=="right")*18.,t,.55)
		bolt.stroke(g,elbow,hand,local*stress,23.+float(side=="right")*18.,t,.68)
		bolt.halo(g,hand,Vector2(28.,23.),Color(.28,.67,1.),local*stress*.7)
	bolt.stroke(g,chest,head,local*.55,77.,t,.30)
	bolt.halo(g,chest,Vector2(58.,70.)*(1.+stress*.5),Color(.18,.50,1.),local*.6+flashes*.6)
	if p2:
		var intake:float=smoothstep(2.6,5.9,t)*(1.-smoothstep(6.86,7.07,t))
		for i:int in range(8):
			var f:float=fposmod(t*.92+i*.137,1.)
			_route(fixtures[i],chest,i,intake*(.4+.6*sin(f*PI)),f,true)
			var age:float=t-(7.12+i*.065)
			if age>=0. and age<1.12:
				var u:float=clampf(age/.32,0.,1.)
				var target:Vector2=chest.lerp(fixtures[i],u)
				var force:float=exp(-age*3.6)
				bolt.stroke(g,chest,target,force,50.+i*11.,t,1.8 if i%2==0 else 1.15,.3*smoothstep(.35,1.1,age))
				bolt.halo(g,target,Vector2(79.,44.),Color(.36,.72,1.),force*.85)
				if u>.9:
					var row_target:Vector2=fixtures[i^1]
					bolt.stroke(g,fixtures[i],fixtures[i].lerp(row_target,smoothstep(.32,.78,age)),force*.8,220.+i*9.,t,.86)
	# 沿风场移动的电离金属微粒；不是固定屏幕光点。
	var elapsed:float=t-death
	if elapsed>=0. and elapsed<2.4:
		for i:int in range(96 if p2 else 22):
			var v:Vector2=sparks[i]
			var age:float=elapsed-float(i%11)*.026
			if age<0.:continue
			var q:Vector2=impact_origin+v*age+Vector2(-28.,90.)*age*age
			var w:float=exp(-age*(1.6+float(i%5)*.33))
			var tail:Vector2=q-(v+Vector2(-56.,180.)*age)*.067
			g.ribbon(tail,q,.15,1.2,Color(.55,.82,1.,w*.85))
			g.ribbon(tail,q,2.1,4.0,Color(.21,.48,1.,w*.15))
	# 黑洞引力捕获尾迹跟随真正身体，而非贴背景线条。
	var catch_at:float=8.85 if p2 else 6.18
	if t>=catch_at and t<catch_at+3.6:
		var fade:float=1.-smoothstep(catch_at+2.1,catch_at+3.5,t)
		var dir:Vector2=(Hole-chest).normalized()
		for j:int in range(12):
			var u:float=float(j)/12.
			var x:Vector2=chest-dir*(10.+u*110.)+Vector2(-dir.y,dir.x)*sin(u*4.+j)*9.
			g.ribbon(x-dir*18.,x,1.,3.,Color(.43,.67,1.,fade*(1.-u)*.17))
	g.flush(self)
