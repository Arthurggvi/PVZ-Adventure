## 电气灾难的空间场：沿真实躯体蓄能、空间电离、定向爆轰及桥面余波。
## 无素材新图；批量几何由相同时间轴与世界锚点驱动。
extends Node2D
const Score=preload("../score.gd")
const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
const WHITE=Color(.95,.99,1.)
const BLUE=Color(.20,.72,1.)
const PURPLE=Color(.44,.18,1.)
var g:Batch=Batch.new()
var bolt:Bolt=Bolt.new()
var t:float=-1.
var main:float=6.65
var core:Vector2
var pts:Dictionary={}
var origin:Vector2
var frozen:Dictionary={}
var final:bool
var captured:bool=false
var power:float=0.
var floor_y:float
var fragment_nodes:Array[Dictionary]=[]
var light_out:Array[Vector4]=[]
var rails:Array[Vector2]=[]
var cells:Array[PackedVector2Array]=[]
var tracks:Array[Dictionary]=[]
func bind(p2:bool,game:MainGameManager,parts:Node2D)->void:
	final=p2;fragment_nodes=parts.pieces
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat
	for row:int in range(game.board.extent.x):
		var p:Vector2=game.board.row_cells(row)[0].get_spawn_global_position()
		rails.append(p)
		var line:=PackedVector2Array()
		var row_cells:Array[PlantCell]=game.board.row_cells(row)
		for i:int in range(row_cells.size()-1,-1,-1):
			line.append(row_cells[i].get_spawn_global_position()+Vector2(0.,-10.))
		cells.append(line)
	for i:int in range(64):
		var a:float=float(i)*2.399963
		tracks.append({"axis":Vector3(cos(a),sin(a)*.74,lerpf(-.48,1.1,rnd(i*8.1))).normalized(),
			"seed":i*13.7,"speed":lerpf(410.,1460.,rnd(i*19.2)),"delay":rnd(i*4.9)*.15})
func rnd(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func sample(time:float,state:Dictionary,parts:Node2D)->void:
	t=time;pts=state.world
	core=pts.chest;floor_y=pts.deck.y;power=Score.load_power(t)
	if t>=main and not captured:origin=core;frozen=pts.duplicate();captured=true
	light_out.clear()
	if t<0.:queue_redraw();return
	var a:float=t-main
	if a<0.:
		var gain:float=power*(.30+1.75*smoothstep(3.05,6.32,t))
		light_out.append(Vector4(core.x,core.y,135.+245.*power,gain))
		var neck:Vector2=pts.neck
		light_out.append(Vector4(neck.x,neck.y,95.+110.*power,gain*.72))
		var hand:Vector2=pts.right_hand
		light_out.append(Vector4(hand.x,hand.y,90.+90.*power,gain*.52))
	else:
		var p:float=exp(-maxf(0.,a-.07)*3.5)
		var f:float=p*(1.-smoothstep(1.1,2.0,a))
		if f>.015:
			light_out.append(Vector4(origin.x,origin.y,(680. if final else 510.)*f+130.,minf(4.,4.*f)))
			var front:Vector2=origin+Vector2(-1.,-.10)*520.*(1.-exp(-a*5.))
			light_out.append(Vector4(front.x,front.y,380.*f+90.,minf(4.,3.6*f)))
		# 终场级联从实际导轨传播，附加光仍在同一四源预算内。
		if final and a>.25 and a<2.6 and light_out.size()<3:
			var relay:Vector2=Vector2(origin.x-880.*smoothstep(.25,2.3,a),floor_y-10.)
			var relay_power:float=1.65*(1.-smoothstep(1.1,2.6,a))
			light_out.append(Vector4(relay.x,relay.y,220.,relay_power))
		for record:Dictionary in parts.pieces:
			if light_out.size()>=4:break
			var node:Node2D=record.node
			if not node.is_visible_in_tree():continue
			var q:float=exp(-a*.43)*(1.-smoothstep(3.2,4.3,a))*(.65+.35*sin(a*10.+float(light_out.size())*2.))
			if q>.025:
				var c:Vector2=node.global_position
				light_out.append(Vector4(c.x,c.y,85.+70.*q,q*1.35))
	queue_redraw()
func _proj(p:Vector3,centre:Vector2)->Vector2:
	var f:float=1./maxf(.42,1.+p.z/760.)
	return centre+Vector2(p.x,p.y)*f
func _stroke(a:Vector2,b:Vector2,w:float,level:float)->void:
	if level<.005:return
	g.ribbon(a,b,w*2.7,.15,Color(PURPLE,level*.13))
	g.ribbon(a,b,w*.78,.15,Color(BLUE,level*.45))
	g.ribbon(a,b,w*.16,.10,Color(WHITE,level*.82))
func _arc(a:Vector2,b:Vector2,seed:float,w:float,gain:float)->void:
	if gain<.015:return
	bolt.stroke(g,a,b,gain,seed,t,w,.09,false)
func _prelude()->void:
	var stage:float=smoothstep(3.05,5.65,t)
	var quiet:float=1.-smoothstep(6.43,6.57,t)
	var gain:float=stage*power*quiet
	# 重击穿是源点的局部事件；随后密度和光照持续积累。
	var strike:float=exp(-pow((t-3.06)/.115,2.))
	var shoulder:Vector2=pts.right_shoulder
	var elbow:Vector2=pts.right_elbow
	var neck:Vector2=pts.neck
	bolt.halo(g,core,Vector2(32.,44.),BLUE,power*.7+strike*.9)
	bolt.halo(g,core,Vector2(10.,14.),WHITE,power*.90+strike*.9)
	_arc(pts.right_hand,core,13.,1.5,power*.6+strike*1.2)
	_arc(core,shoulder,29.,1.8,gain*.95)
	_arc(shoulder,neck,45.,1.5,gain*.95)
	_arc(shoulder,elbow,77.,1.5,gain*.83)
	if gain<.006:return
	# 由躯体输出的椭圆电离云；带持续运动的曲线与真实深度，而非黑洞吸入。
	for i:int in range(26):
		var seed:float=i*17.3
		var u:float=fposmod(t*(.55+gain*1.6)+rnd(seed),1.)
		var angle:float=seed*2.399+t*.84+u*1.8
		var radius:float=lerpf(18.,195.,u)*(.70+gain*.45)
		var p:=Vector3(cos(angle)*radius,sin(angle)*radius*.81,cos(angle*.83)*80.)
		var old:=Vector3(cos(angle-.12)*maxf(8.,radius-25.-u*30.),sin(angle-.12)*maxf(8.,radius-25.-u*30.)*.81,p.z-8.)
		var envelope:float=sin(PI*u)*gain*(.5+.5*rnd(seed+1.))
		_stroke(_proj(old,core),_proj(p,core),1.8+gain*3.8,envelope*.9)
		if i%5==0:_arc(core,_proj(p,core),seed,1.5,envelope*.55)
	# 临界时压缩到胸舱窄光缝，最后约0.16s骤然失光。
	var critical:float=smoothstep(5.65,6.39,t)*quiet
	bolt.halo(g,core,Vector2(90.,69.),BLUE,critical*.84)
	bolt.halo(g,core,Vector2(44.,33.),WHITE,critical*1.2)
	_stroke(core+Vector2(-25.,4.),core+Vector2(25.,-4.),5.+critical*6.,critical)
func _blast(age:float)->void:
	var envelope:float=exp(-age*1.65)*(1.-smoothstep(2.15,3.25,age))
	if envelope>.004:
		for i:int in range(tracks.size()):
			var r:Dictionary=tracks[i];var a:float=age-float(r.delay)
			if a<0.:continue
			var dir:Vector3=r.axis
			dir.x*=1.7 if i%4!=0 else .75
			dir.y*=.72
			var speed:float=float(r.speed)*(1.1 if final else .85)
			var distance:float=speed*(1.-exp(-a*3.4))
			var head:Vector3=dir*distance+Vector3(0.,80.*a*a,0.)
			var tail:Vector3=head-dir*(60.+speed*.32)*exp(-a*1.45)
			var strength:float=envelope*(.50+.50*rnd(float(r.seed)+1.))
			_stroke(_proj(tail,origin),_proj(head,origin),lerpf(4.,18.,pow(rnd(float(r.seed)),2.))*envelope+1.,strength)
			if i%5==0:_arc(_proj(tail,origin),_proj(head,origin),float(r.seed),2.,strength*.84)
		var peak:float=exp(-age*9.5)
		bolt.halo(g,origin,Vector2(210.,152.)*(1. if final else .8),BLUE,peak*1.5)
		bolt.halo(g,origin,Vector2(90.,77.),WHITE,peak*2.1)
	# 同一压力波沿钢梁实际行高传播；近主峰后只剩电离余辉。
	var ground:float=exp(-maxf(0.,age-.10)*3.2)*smoothstep(.0,.11,age)
	if ground>.008:
		for row:int in range(rails.size()):
			var y:float=rails[row].y-8.
			var delay:float=absf(y-floor_y)/900.
			var a:float=age-delay
			if a<0.:continue
			var run:float=1000.*(1.-exp(-a*3.0))
			var end:=Vector2(origin.x-run,y)
			var start:=Vector2(origin.x-maxf(0.,run-270.*exp(-a)),y)
			var gain:float=ground*(.32+.68*exp(-absf(y-floor_y)/300.))
			_stroke(start,end,8.*gain+1.,gain*.6)
			if row%2==0:_arc(start,end,71.+row*13.,1.5,gain*.40)
func _remnants(age:float)->void:
	var tail:float=exp(-age*.36)*(1.-smoothstep(3.3,4.4,age))
	if tail<.01:return
	for i:int in range(fragment_nodes.size()):
		var n:Node2D=fragment_nodes[i].node
		if not n.is_visible_in_tree():continue
		var c:Vector2=n.global_position
		var pulse:float=pow(.5+.5*sin(age*11.+i*4.7),4.)*tail
		bolt.halo(g,c,Vector2(45.,35.),BLUE,pulse*.90)
		bolt.halo(g,c,Vector2(13.,10.),WHITE,pulse*.66)
		if age>.45 and i%2==0:
			var point:Vector2=Vector2(c.x-36.-i*5.,floor_y-2.)
			_arc(c,point,i*33.+9.,1.2,pulse*.92)
			bolt.halo(g,point,Vector2(56.,20.),BLUE,pulse*.35)
		if age<2.6:
			var v:Vector2=(c-origin).normalized()
			_stroke(c-v*minf(100.,c.distance_to(origin)*.45),c,2.5,pulse*.65)
## 终场：过载沿既有钢桥接点向外传播；战斗继续版不切断场地。
func _rail_discharge(age:float)->void:
	if not final or age<.22 or age>3.1:return
	for row:int in range(cells.size()):
		var line:PackedVector2Array=cells[row]
		for i:int in range(line.size()-1):
			var a:float=age-(.25+row*.11+i*.115)
			if a<0. or a>.70:continue
			var level:float=exp(-a*6.)*(1.-smoothstep(.42,.70,a))
			var x:Vector2=line[i];var y:Vector2=line[i+1]
			var head:Vector2=x.lerp(y,smoothstep(0.,.16,a))
			_arc(x,head,71.+row*123.+i*3.,1.45,level*.82)
			bolt.halo(g,head,Vector2(63.,28.),BLUE,level*.62)
			if a>.065:_stroke(x+Vector2(0.,-4.),head,2.+4.*level,level*.55)
func _draw()->void:
	g.clear()
	if pts.is_empty() or t<0.:return
	if t<main:_prelude()
	else:
		_blast(t-main);_rail_discharge(t-main);_remnants(t-main)
	g.flush(self)
