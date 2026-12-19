## 局部泄压、主爆轰、压力火星和源点受光。每个事件均由真实关节世界位置发射。
extends Node2D
const ROOT="res://tests/adventure/joe_death_blast_preview/"
const Batch=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
const Bolt=preload("res://scripts/character/zombie_boss/joe/voltage_bolt.gd")
const Cloud=preload(ROOT+"gas_cloud.gd")
var g:Batch=Batch.new()
var bolt:Bolt=Bolt.new()
var near:Cloud
var far:Cloud
var records:Array[Dictionary]=[]
var particles:Array[Dictionary]=[]
var lights:Array[Vector4]=[]
var t:float
var p2:bool
var flash:float=0.
var main_origin:Vector2
var main_at:float=-100.
var feet:Vector2
var charge:float=0.
var charge_origin:Vector2
var leak_next:float=.0
func bind(game:MainGameManager,phase_two:bool,foot:Vector2)->void:
	p2=phase_two;feet=foot
	var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat
	z_index=3961
	far=Cloud.new();game.add_child(far);far.bind(true)
	near=Cloud.new();game.add_child(near);near.bind(false)
func rand(s:float)->float:return fposmod(sin(s*127.1+311.7)*43758.5453,1.)
func emit(event:Dictionary,c:Vector2)->void:
	var kind:String=event.kind;var amp:float=event.amp;var axis:Vector2=event.axis
	var index:int=records.size()
	var at:float=event.at
	records.append({"kind":kind,"at":at,"origin":c,"axis":axis,"amp":amp,"seed":float(index)*193.7})
	if kind=="main":main_origin=c;main_at=at
	far.emit(c,at,kind,axis,amp,p2,index)
	near.emit(c,at,kind,axis,amp,p2,index)
	var count:int=(155 if p2 else 105) if kind=="main" else (39 if kind=="secondary" else 25)
	for i:int in range(count):
		var seed:float=float(i)+float(index)*113.7
		var q:float=rand(seed+9.4)
		var a:float=float(i)*2.399963
		var radial:=Vector2(cos(a),sin(a)*.84)
		var d:Vector2=(radial*(.86 if kind=="main" else .50)+axis*.65).normalized()
		var speed:float=lerpf(380.,1050.,q)*amp if kind=="main" else lerpf(160.,440.,q)*amp
		var z:float=lerpf(-135.,240.,rand(seed+4.9))
		var colour:float=rand(seed+3.2)
		particles.append({"origin":c+radial*7.*amp,"birth":at+rand(seed+17.)*.11,"life":lerpf(.26,1.20,q),
			"v":d*speed,"z":z,"q":q,"colour":colour,"seed":seed,
			"cool":p2 and kind=="main" and i%4==0})
	print("JOE_BLAST_EMIT ",kind," world=",c," at=",at," group=",event.group," sparks=",count)
## 持续泄漏从已损坏的真实部位发出，主爆前压力与火花收束。
func precharge(clock:float,anchors:Dictionary,main:float)->void:
	charge_origin=anchors.chest
	charge=smoothstep(main-.65,main-.18,clock)*(1.-smoothstep(main-.14,main,clock))
	if clock<.58 or clock>=main or clock<leak_next:return
	leak_next=clock+.17
	var kind:String="leak"
	var i:int=roundi(clock*100.)
	var source:Vector2=anchors.chest
	var axis:=Vector2(-1.,-.33)
	if p2 and clock>1.36 and i%3==0:
		source=anchors.neck;axis=Vector2(.60,-1.)
	near.emit(source,clock,kind,axis,.40 if p2 else .31,p2,i)
func sample(clock:float)->void:
	t=clock;far.sample(t);near.sample(t)
	lights.clear();flash=0.
	if charge>.015:lights.append(Vector4(charge_origin.x,charge_origin.y,115.+90.*charge,charge*1.75))
	for rec:Dictionary in records:
		var a:float=t-float(rec.at)
		if a<0. or a>1.4:continue
		var c:Vector2=rec.origin
		var main:bool=rec.kind=="main"
		var amp:float=rec.amp
		var impact:float=exp(-a*(11. if main else 19.))
		var thermal:float=exp(-a*3.6)*.40
		var gain:float=amp*(impact*3.5+thermal)
		var radius:float=(330. if main else 98.)*amp+65.*sqrt(a)
		lights.append(Vector4(c.x,c.y,radius,gain))
		flash=maxf(flash,impact*amp*(1. if main else .28))
		if main:
			# Moving flash on the actual rails follows the pressure front,
			# not a full-screen color rect.
			var wave:Vector2=c+Vector2(rec.axis)*(1.-exp(-a*6.))*360.*amp
			lights.append(Vector4(wave.x,wave.y,210.*amp,amp*exp(-a*4.)*.95))
	for i:int in range(particles.size()-1,-1,-1):
		var r:Dictionary=particles[i]
		if t>float(r.birth)+float(r.life):particles.remove_at(i)
	lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if lights.size()>4:lights.resize(4)
	queue_redraw()
func _spark(rec:Dictionary)->void:
	var a:float=t-float(rec.birth)
	var life:float=rec.life
	if a<0. or a>=life:return
	var u:float=a/life
	var v:Vector2=rec.v
	var depth:float=1./maxf(.55,1.+float(rec.z)/780.)
	var cur:Vector2=Vector2(rec.origin)+(v*((1.-exp(-2.15*a))/2.15)+Vector2(-22.,235.)*a*a)*depth
	var vel:Vector2=(v*exp(-2.15*a)+Vector2(-44.,470.)*a)*depth
	var tail:Vector2=cur-vel*(.028+.058*float(rec.q))*(1.-u*.5)
	var alpha:float=pow(1.-u,1.4)
	var col:=Color(1.,lerpf(.35,.83,float(rec.colour)),.13,alpha*.88)
	if bool(rec.cool):col=Color(.48,.79,1.,alpha*.90)
	var width:float=(.55+float(rec.q)*2.05)*depth
	g.ribbon(tail,cur,.20,width,Color(col,alpha*.88))
	g.ribbon(tail.lerp(cur,.38),cur,.8,width*2.6,Color(col,alpha*.12))
	if float(rec.q)>.72:
		g.ribbon(cur-vel*.011,cur,.24,width*.58,Color(1.,.97,.80,alpha))
func _burst(rec:Dictionary)->void:
	var a:float=t-float(rec.at)
	if a<0. or a>.78:return
	var c:Vector2=rec.origin;var amp:float=rec.amp
	var main:bool=rec.kind=="main";var axis:Vector2=rec.axis
	var hot:=Color(.38,.67,1.) if p2 and main else Color(1.,.47,.095)
	var power:float=exp(-a*(12. if main else 22.))
	var size:float=(95. if main else 31.)*amp
	# The flare leads the fireball by only a few frames; keep the core spatially attached.
	bolt.halo(g,c,Vector2(size*1.45,size*1.05),hot,power*.86)
	bolt.halo(g,c,Vector2(size*.46,size*.43),Color(1.,.94,.80),power*1.2)
	# A brief directional fire sheet is emitted at the source, then stretched
	# through a physical pressure field. Its edge breaks into irregular fingers.
	if main and a<.31:
		var force:float=exp(-a*9.)
		var spread:float=(1.-exp(-a*14.))*amp
		for j:int in range(13):
			var u:float=float(j-6)/6.
			var angle:float=axis.angle()+u*.83
			var dir:Vector2=Vector2.from_angle(angle)
			var length:float=lerpf(80.,250.,1.-absf(u))*spread*(.78+.42*rand(j*13.7+rec.seed))
			var q:Vector2=c+dir*length
			var begin:Vector2=c+dir*length*.18
			var ww:float=(18.+13.*(1.-absf(u)))*amp*force
			g.ribbon(begin,q,ww,1.0,Color(hot,force*.16))
			g.ribbon(begin,q,ww*.22,.40,Color(1.,.92,.72,force*.36))
	# Unequal high-speed gas jets, with tapered luminous wake and a hot leading tip.
	if a<.36:
		for i:int in range(19 if main else 6):
			var seed:float=float(rec.seed)+i*8.7
			var angle:float=i*2.399963
			var radial:=Vector2(cos(angle),sin(angle)*.74)
			var dir:Vector2=(radial*.84+axis*(.58 if main else 1.32)).normalized()
			var travel:float=(1.-exp(-a*12.))*lerpf(70.,230.,rand(seed+2.))*amp
			var tip:Vector2=c+dir*travel
			var root:Vector2=c+dir*travel*.13
			var f:float=exp(-a*8.)*(.4+.6*rand(seed+7.))
			var width:float=(3.+rand(seed+9.)*8.)*amp*f
			g.ribbon(root,tip,width*.82,.25,Color(hot,f*.20))
			g.ribbon(root.lerp(tip,.27),tip,width*.23,.24,Color(1.,.93,.76,f*.56))
	# Short ground-hugging pressure streak, fed by the same impact energy.
	if main and a<.56:
		var front:Vector2=c+axis*(1.-exp(-a*8.))*380.*amp
		var n:Vector2=axis.orthogonal()
		var gain:float=exp(-a*8.)
		for i:int in range(7):
			var k:float=float(i-3)
			var start:Vector2=c+n*k*10.*amp
			var end:Vector2=front+n*k*(17.+a*30.)*amp
			g.ribbon(start,end,(4.+absf(k)*1.4)*amp,0.35,Color(hot,gain*.072))
func _draw()->void:
	g.clear()
	if charge>.01:
		var hot:=Color(.58,.78,1.) if p2 else Color(1.,.42,.10)
		bolt.halo(g,charge_origin,Vector2(49.,55.)*charge,hot,charge*.62)
		bolt.halo(g,charge_origin,Vector2(15.,16.)*charge,Color(1.,.93,.80),charge*.90)
		for j:int in range(6):
			var angle:float=float(j)*2.399963
			var dir:Vector2=Vector2.from_angle(angle)
			var power:float=charge*(.5+.5*sin(t*19.+j))
			var p:Vector2=charge_origin+dir*(9.+power*33.)
			g.ribbon(charge_origin,p,1.4*power,.15,Color(hot,power*.65))
	for r:Dictionary in records:_burst(r)
	for r:Dictionary in particles:_spark(r)
	g.flush(self)
