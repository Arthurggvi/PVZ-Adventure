## One region definition drives source deletion and solid ejecta. Source ash is emitted
## from the actual deformed surface at each region's erosion time.
extends Node2D
const ROOT="res://scripts/character/zombie_boss/joe/death/"
const Part=preload("solid_part.gd")
const Prepared=preload("../prepared_assets.gd")
const Network=preload("../field/discharge_network.gd")
const Ion=preload("../field/discharge.gdshader")
const TriangleCache=preload("../field/triangle_pool.gd")
var rig:RefCounted
var catalog:Array=[]
var parts:Array[Part]=[]
var ash_catalog:Array[Dictionary]=[]
var ash:Array[Dictionary]=[]
var released:Dictionary={}
var t:float=-1.
var main_at:float
var network:Network=Network.new()
var ash_pool:RefCounted=TriangleCache.new()
var ion:ShaderMaterial
var fx:Node2D
var ash_index:int=0
## 身体支撑面在斜视镜头下的临时绘制变换，碎片的物理坐标仍用于落地与照明。
var draw_plane:=Transform2D.IDENTITY

## 将 [param plane] 应用到刚剥落的护甲与灰片，和原身体在同一帧共享投影。
func project_surface(plane:Transform2D)->void:
	if draw_plane.is_equal_approx(plane):return
	draw_plane=plane
	RenderingServer.canvas_item_set_transform(get_canvas_item(),draw_plane*transform)

func bind(actor:RefCounted,m:float,world:Node2D,prepared:Prepared=null)->void:
	rig=actor;main_at=m
	catalog=prepared.catalog if prepared!=null and not prepared.catalog.is_empty() else Prepared.read_catalog()
	fx=Node2D.new();world.add_child(fx);fx.z_index=70
	ion=ShaderMaterial.new();ion.shader=Ion
	fx.material=ion
	fx.draw.connect(_draw_emission)
## 离线从实际原画采样并冻结，避免死亡帧解压纹理及GPU回读。
func prepare_ash(prepared:Prepared=null)->void:
	var source:Array[Dictionary]=prepared.ash if prepared!=null and not prepared.ash.is_empty() else Prepared.read_ash()
	var stride:int=2 if rig.low else 1
	for i:int in range(0,source.size(),stride):ash_catalog.append(source[i])
	print("JOE_D3_SOURCE_ASH count=",ash_catalog.size()," baked=true")
func release(group:int,amp:float)->void:
	var count:int=0
	for i:int in range(catalog.size()):
		var r:Dictionary=catalog[i]
		if released.has(i) or (group!=-1 and int(r.group)!=group):continue
		var part:=Part.new();add_child(part)
		if not part.setup(r,rig,rig.anchors.chest,amp,float(i)+17.):part.queue_free();continue
		parts.append(part);released[i]=true;count+=1
	if group==-1:
		for i:int in range(1,5):rig.cut(i)
	else:rig.cut(group)
	print("D2_PLATE_RELEASE group=",group," count=",count," actual_surface=true")
func sample(clock:float,dt:float)->void:
	t=clock;var age:float=t-main_at
	while ash_index<ash_catalog.size() and age>=float(ash_catalog[ash_index].born):
		var r:Dictionary=ash_catalog[ash_index];ash_index+=1
		var p:Vector2=rig.map_point(r.layer,r.uv)
		var q:float=r.seed;var radial:Vector2=(p-Vector2(rig.anchors.chest)).normalized()
		var v:Vector2=radial*lerpf(80.,490.,pow(q,1.5))+Vector2(-130.,-33.)+rig.velocity*.14
		ash.append({"origin":p,"v":v,"at":t,"seed":q,"rgb":r.rgb,"life":2.1+q*2.3})
	var steps:int=clampi(ceili(dt*30.),1,12)
	for part:Part in parts:
		if is_instance_valid(part):
			for i:int in range(steps):part.advance(dt/steps)
	ion.set_shader_parameter("clock",t)
	if not parts.is_empty() or not ash.is_empty():queue_redraw();fx.queue_redraw()
func lights()->Array[Vector4]:
	var result:Array[Vector4]=[]
	for p:Part in parts:
		if p.heat>.025:
			var c:Vector2=p.global_position
			result.append(Vector4(c.x,c.y,55.+p.heat*74.,p.heat*.84))
	result.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	return result.slice(0,2)
## 取源片 [param r] 在离体 [param a] 秒时的位置。先沿爆风飞出，再卷入经过舰桥的气流。
func _position(r:Dictionary,a:float)->Vector2:
	var origin:Vector2=r.origin # 剥落时由原画实际蒙皮反算的世界坐标。
	var v:Vector2=r.v # 爆心传给源片的初速度。
	var q:float=r.seed # 较重的碎片更早下落，较轻的灰随风停留。
	var phase:float=origin.y*.024+q*3.7+a*(2.1+q*1.4) # 同一处衣料剥落的细灰共享涡流相位。
	var curl:float=(1.-exp(-a*2.2))*(12.-7.*q) # 从零抬升，出发点始终与原画重合。
	return origin+v*(1.-exp(-a*2.8))/2.8+Vector2(-78.,-33.)*a+Vector2(0.,12.+16.*q)*a*a+Vector2(sin(phase),.68*cos(phase))*curl

## 每片仅用两枚共棱三角形。沿速度拉出薄锋，侧面随翻转明灭，所有灰烬仍共用一次提交。
func _draw()->void:
	var vertices:=PackedVector2Array() # 尾尖、两个侧角与迎风尖端。
	var colors:=PackedColorArray() # 在迎风面留下高光，透明侧角使冷灰自然消散。
	var indices:=PackedInt32Array() # 按原有每片两个三角形的预算批量提交。
	for r:Dictionary in ash: # 仅绘制已从实际身体表面释放的源片。
		var a:float=t-float(r.at) # 离体秒数。
		var life:float=r.life # 原粒子寿命。
		if a<0. or a>life:continue
		var u:float=a/life # 标准化寿命。
		var q:float=r.seed # 决定厚度、余温和自转速度的固定源片种子。
		var p:Vector2=_position(r,a) # 碎片随气流平移的中心。
		var roll:float=sin(q*41.+a*(5.+5.*q)) # 翻滚时的可见宽度和亮面朝向。
		var air:Vector2=Vector2(r.v)*exp(-a*2.8)+Vector2(-78.,-33.+(24.+32.*q)*a) # 当前的主要飞行方向。
		var axis:Vector2=Vector2.from_angle(air.angle()+roll*smoothstep(0.,.8,a)*.42) # 高速时对齐爆风，减速后可摆动。
		var heat:float=smoothstep(.77,.94,q)*exp(-a*1.65) # 仅少数金属薄片保持炽亮。
		var length_px:float=(1.6+q*2.+heat*3.2)*(1.-u*.46) # 前期受热金属留出较长的窄锋。
		var side:Vector2=axis.orthogonal()*(.48+q*.69)*(.34+.66*absf(roll))*(1.-u*.38) # 翻到侧面时仅剩一条细线。
		var shade:Color=Color(r.rgb).lerp(Color(.28,.25,.32),smoothstep(.05,.72,a)*.86) # 冷却后保留炉灰的紫灰色与少量源色。
		var glaze:Color=Color(.98,.64,.32).lerp(Color(.67,.90,1.),smoothstep(.90,1.,q)) # 烫铜及少数白热导管碎片。
		var facet:Color=shade.lerp(glaze,heat*(.65+.35*absf(roll))) # 主切面的残余热光。
		facet.a=(.54+.32*q)*(1.-smoothstep(.44,1.,u))
		var tip:Color=facet.lerp(Color(.98,.92,.78,facet.a),heat*.78) # 朝向速度的短促亮点。
		var tail:Color=facet # 尾尖透出背景，避免静止方点。
		tail.a*=.14
		var fold:Color=facet.darkened(.35+.20*roll) # 背光切面比迎风尖端轻薄。
		fold.a*=.58
		var k:int=vertices.size() # 两个窄三角共用长脊。
		vertices.append_array(PackedVector2Array([p-axis*length_px,p+side,p+axis*length_px*.75,p-side*.7-axis*length_px*.28]))
		colors.append_array(PackedColorArray([tail,facet,tip,fold]))
		indices.append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3]))
	if not indices.is_empty():ash_pool.submit(self,indices,vertices,colors)
## Hot moving matter remains distinct from electrical discharges.
func _draw_emission()->void:
	network.clear()
	for r:Dictionary in ash:
		var a:float=t-float(r.at);var q:float=r.seed
		if a<0. or a>float(r.life) or q<.79:continue
		var p:Vector2=_position(r,a)
		var tail:Vector2=_position(r,maxf(0.,a-.012-q*.028))
		var gain:float=exp(-a*2.35)*(1.-smoothstep(.63,1.,a/float(r.life)))
		network.streak(draw_plane*tail,draw_plane*p,gain*.47,.9+q*1.4,q*100.)
	for i:int in range(parts.size()):
		var p:Part=parts[i]
		var period:float=.43+float(i%4)*.071
		var age:float=fposmod(p.elapsed+float(i)*.091,period)
		var strength:float=p.heat*.65*(1.-smoothstep(3.0,4.0,p.elapsed))
		if strength<.015:continue
		var from:=Vector3(p.global_position.x,p.global_position.y,p.drift.z*.11)
		var to:Vector3=from+Vector3(-17.-i*2.,13.,9.)
		if p.touched:
			to=Vector3(p.global_position.x-12.-i*3.,p.floor_y-3.,0.)
		network.arc(from,to,age,strength,3100+i*17,-9.,t)
	network.flush(fx)
