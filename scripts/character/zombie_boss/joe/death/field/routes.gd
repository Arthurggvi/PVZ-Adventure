## Directed charge, flashover and rail return currents. All endpoints are
## actual fixtures, body joints, or moving pressure-front samples.
extends Node2D
const Network=preload("discharge_network.gd")
const IonShader=preload("discharge.gdshader")
var network:Network=Network.new()
var fixtures:PackedVector2Array
var cells:Array[PackedVector2Array]=[]
var rear:bool
var q:Dictionary={}
var anchors:Dictionary={}
var centre:Vector2
var origin:Vector2
var candidates:Array[Vector4]=[]
var mat:ShaderMaterial
var events:Array[Dictionary]=[]
var transport_events:Array[Dictionary]=[]
var visible_segments:int=0

func bind(game:MainGameManager,points:PackedVector2Array,back:bool)->void:
	fixtures=points;rear=back
	mat=ShaderMaterial.new();mat.shader=IonShader
	mat.set_shader_parameter("rear",rear)
	mat.set_shader_parameter("platform_tex",game.get_node("CanvasLayerBG/BoardArt").get("platform_texture"))
	material=mat
	for row:int in range(game.board.extent.x):
		var line:=PackedVector2Array()
		for cell:PlantCell in game.board.row_cells(row):line.append(cell.get_spawn_global_position()+Vector2(0.,-10.))
		cells.append(line)

func _v(p:Vector2,z:float=0.)->Vector3:return Vector3(p.x,p.y,z)

func _event(a:Vector3,b:Vector3,age:float,gain:float,seed:int,depth:float)->void:
	if age<0. or age>.54 or gain<.01:return
	events.append({"a":a,"b":b,"age":age,"gain":gain,"seed":seed,"depth":depth})
	# The actual return stroke reaches the endpoint and radiates into the steel.
	var flight:float=clampf(a.distance_to(b)/6800.,.025,.13)
	var t:float=age-flight
	if t<0.:return
	var power:float=gain*exp(-t*12.)
	if power>.055:
		var p:Vector2=network.project(b)
		candidates.append(Vector4(p.x,p.y,58.+power*90.,power*1.15))

func _supply(t:float)->void:
	if not q.final:return
	var load:float=lerpf(.17,1.32,float(q.input))*(1.-float(q.hush))
	load*=1.-smoothstep(float(q.main)-.34,float(q.main)-.12,t)
	for i:int in range(fixtures.size()):
		if (i%2==0)!=rear:continue
		# Nonuniform intervals but phase-continuous. The same graph persists
		# for the whole discharge, with distinct leadership and return timings.
		var period:float=lerpf(.71,.31,float(q.draw)) + float(i%3)*.075
		var phase:float=t+float(i)*.127
		var cycle:int=floori(phase/period)
		var age:float=fposmod(phase,period)
		var seed:int=300+i*29+posmod(cycle,5)*2
		var p:Vector2=fixtures[i]
		var dest:Vector2=centre
		if i%3==0 and t>.72:dest=anchors.right_hand
		elif i%3==1 and t>.72:dest=anchors.left_hand
		var depth:float=115. if rear else -58.
		# The sustained build-up moves distinct pulses from each real fixture.
		var amount:float=(float(q.draw)+.62*float(q.column))*load
		if amount>.03:
			var phase2:float=fposmod(t*(.72+.57*float(q.compression))+i*.171,1.16)
			transport_events.append({"a":_v(p),"b":_v(dest),"phase":phase2,"gain":amount*.84,"seed":seed,"depth":depth})
		_event(_v(p),_v(dest),age,load*(.40+.25*float(q.critical)),seed,depth)
		# A delayed adjacent leader is weak, never a full-width duplicate.
		if load>.52:
			_event(_v(p),_v(centre),age-.105,load*.20,seed+170,depth*.68)

func _body_arcs(t:float)->void:
	if rear or t<.35:return
	var load:float=clampf(float(q.load),0.,1.4)*(1.-float(q.hush))
	var span:float=.41
	for i:int in range(5):
		var key:String=["left_hand","right_hand","left_elbow","right_elbow","neck"][i]
		var age:float=fposmod(t+float(i)*.083,span)
		var cycle:int=floori((t+float(i)*.083)/span)
		var p:Vector2=anchors[key]
		_event(_v(centre),_v(p),age,load*(.21+.18*float(q.critical)),900+i*13+posmod(cycle,3),-14.)
	# Distinct insulation failure rather than continuous strokes fixed to the pose.
	if t>3.:
		var a:float=fposmod(t,.64)
		_event(_v(anchors.neck),_v(anchors.right_elbow),a,load*.36,992,-42.)

func _radial(a:float)->void:
	# A released pressure front ionizes different depths. The leader follows
	# the actual outward-moving front rather than staying pinned as a starburst.
	var reach:float=(75.+660.*(1.-exp(-maxf(a,0.)*4.2)))*(1. if q.final else .58)
	var drift:Vector2=Vector2(-a*115.,-a*9.)*(1. if q.final else .58)
	for i:int in range(12 if q.final else 7):
		if (i%2==0)!=rear:continue
		var born:float=.07+float(i%5)*.067
		var age:float=a-born
		if age<0. or age>.54:continue
		var theta:float=float(i)*2.399963
		var d:Vector2=Vector2(cos(theta),sin(theta)*.66)
		var z:float=(95. if rear else -60.)*(.75+.25*sin(theta))
		var tip:Vector2=origin+drift+d*reach
		var foot:Vector2=origin+drift+d*(reach*(.19+.13*sin(theta*1.7)))
		_event(_v(foot,z*.33),_v(tip,z),age,1.55*exp(-a*.68),1400+i*17,z*.43)

func _grid(a:float)->void:
	if not q.final:return
	for row:int in range(cells.size()):
		if (row%2==0)!=rear:continue
		var line:PackedVector2Array=cells[row]
		for i:int in range(line.size()-1,-1,-1):
			var delay:float=.31+row*.105+(line.size()-1-i)*.138
			var age:float=a-delay
			if age<0. or age>.54:continue
			var target:Vector2=line[i]
			var from:Vector2=line[mini(i+1,line.size()-1)]
			if i==line.size()-1:from+=Vector2(88.,-42.)
			var level:float=lerpf(1.0,.66,float(line.size()-1-i)/line.size())
			_event(_v(from),_v(target),age,level*1.32,1800+row*77+i*3,48. if rear else -24.)
			# Raised conductive nodes break down along a distinct Z path.
			if i%3==0:
				var top:Vector2=target+Vector2(21.,-94.)
				_event(_v(top,72.),_v(target),age-.065,level*.82,2300+row*55+i*5,34.)

func sample(state:Dictionary,pts:Dictionary,main_origin:Vector2)->void:
	q=state;anchors=pts;centre=anchors.chest;origin=main_origin
	mat.set_shader_parameter("clock",q.t)
	candidates.clear();events.clear();transport_events.clear()
	if float(q.t)<0.:queue_redraw();return
	var t:float=q.t;var a:float=q.age
	if a<0.:
		_supply(t);_body_arcs(t)
		var gain:float=float(q.load)*(.50+float(q.input)*1.15)+2.8*float(q.jet)+1.25*float(q.compression)*(1.-smoothstep(-.12,.2,float(q.launch_age)))
		gain*=1.-.65*float(q.hush)
		if rear and q.column>.02:
			# 前景保留胸口光，背面的同一份光量沿喷射方向掠过真实桥面和铆钉。
			var age:float=q.front_age # 最近一次冲击离开胸口的秒数。
			var travel:float=(1.-exp(-maxf(age,0.)*3.1))*(820. if q.final else 535.) # 波头的累计世界距离。
			var light_pos:Vector2=centre+Vector2(-.914,-.407)*travel # 与体积断层同向的实际受光位置。
			var arrival:float=smoothstep(0.,.12,age)*(1.-smoothstep(.53,1.12,age)) # 桥外的能量不持续洗亮背景。
			candidates.append(Vector4(light_pos.x,light_pos.y,125.+72.*arrival,gain*arrival*(1.-float(q.hush))))
		else:
			candidates.append(Vector4(centre.x,centre.y,105.+275.*q.column+140.*float(q.jet),gain))
		if q.column>.06 and not rear:
			var neck:Vector2=anchors.neck
			candidates.append(Vector4(neck.x,neck.y,125.+85.*q.column,gain*.46))
	else:
		_radial(a);_grid(a)
		var gain:float=4.*exp(-a*1.8)
		if gain>.018:candidates.append(Vector4(origin.x,origin.y,200.+840.*(1.-exp(-a*4.)),gain))
	candidates.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if candidates.size()>4:candidates.resize(4)
	queue_redraw()

func _draw()->void:
	network.clear()
	for e:Dictionary in transport_events:network.transport(e.a,e.b,e.phase,e.gain,e.seed,e.depth,q.t)
	for e:Dictionary in events:network.arc(e.a,e.b,e.age,e.gain,e.seed,e.depth,q.t)
	network.flush(self);visible_segments=network.segment_count
