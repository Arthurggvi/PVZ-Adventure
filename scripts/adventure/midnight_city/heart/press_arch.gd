## 车队远侧的折叠直播灯架。导轨、驱动耳轴和灯筒在主街及其倒影中使用同一套三维几何。
extends Node3D

## 甲板与摄影机使用同一个 35 度投影。
const Deck:=preload("../city_deck_geometry.gd")
## 十二台可独立转向的追光机。
const COUNT:=12
## 横梁、边缘电缆的烤漆。
const BLACK:=Color("151b25")
## 切削端面和压条的钢色。
const STEEL:=Color("546176")
## 镜头镀膜的识别色。
const GLASS:=Color("6cdfff")
## 灯光故障时可见的细小机位指示。
const LED:=Color("e61f12")
## 车架收起时藏在后挡板下面。
const REST:=1.37
## 每个机位有独立灯门、支点和转轴。
var _heads:Array[MeshInstance3D]=[]
## 可伸缩的后方龙门。
var _arch:MeshInstance3D
## 车队坐标系内的照明出光口。
var sockets:Array[Vector3]=[]
## 一帧内同一个灯筒只转向一个目标。
var used:Array[int]=[]
## 跨帧记住灯号，不能因为玩家中途铲掉一株而瞬移别的光。
var _book:Dictionary={}
## 上一帧已点亮的机位，先熄灭后复用。
var _lit:Array[int]=[]
## 高度展开度，0 为收拢，1 为升到最高位。
var extension:=0.
## 当前行驶中车体的轻微上下起伏。
var _motion:=0.
## 物理帧间转向滤波。
var _return:=0.
## 当前灯架工作时钟。
var _time:=0.


## 返回 [param progress] 在两端液压臂间的三维轨道位置。弧顶后仰让出新闻大屏下沿。
func _curve(progress:float) -> Vector3:
	var f:=progress*2.-1. # 中线为零，端点为正负一。
	return Vector3(lerpf(-12.39,14.61,progress),11.98-3.98*pow(absf(f),2.59),-58.65+.34*f*f)


## 在 [param build] 上用 [param paint] 描画法线不共用的 [param points] 四边形。
func _face(build:SurfaceTool,points:Array,paint:Color) -> void:
	var n:Vector3=(points[1]-points[0]).cross(points[2]-points[0]).normalized() # 面的硬边法线。
	build.set_normal(n)
	build.set_color(paint)
	for i:int in [0,1,2,0,2,3]: # 两个三角形朝向一致。
		build.add_vertex(points[i])


## 在 [param a] 与 [param b] 间生成半径为 [param radius] 的方管或机加工灯筒。
## [param build] 只在开场组装一次，[param paint] 指定材质，[param sides] 决定切面数。
func _bar(build:SurfaceTool,a:Vector3,b:Vector3,radius:float,paint:Color,sides:=5) -> void:
	var axis:=(b-a).normalized() # 管轴方向。
	var base:=axis.cross(Vector3.RIGHT if absf(axis.y)>.77 else Vector3.UP).normalized()*radius # 第一个顶点的径向偏移。
	for i:int in sides: # 车架截面以低面数保留金属折边。
		var v:=base.rotated(axis,TAU*i/sides) # 当前切面。
		var w:=base.rotated(axis,TAU*(i+1)/sides) # 环接下一个切面。
		_face(build,[a+v,a+w,b+w,b+v],paint)


## 固定的栅架使用一份网格。每段压条沿弧长分布，避开表面闪烁。
func _mount() -> ArrayMesh:
	var geom:=SurfaceTool.new() # 管线、底座与夹具合批。
	geom.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i:int in 36: # 三十六段曲率足以覆盖全景。
		var a:=_curve(i/36.) # 外轨起点。
		var b:=_curve((i+1.)/36.) # 外轨终点。
		var lip:=Vector3(.0,.145,-.084) # 上层有一条轻薄传动索。
		_bar(geom,a,b,.072,BLACK)
		_bar(geom,a+lip,b+lip,.028,STEEL)
		_bar(geom,a+Vector3(.0,-.036,.056),b+Vector3(.0,-.036,.056),.017,STEEL)
		if i%2==0:
			_bar(geom,a,a+lip,.031,BLACK)
	for i:int in COUNT: # 吊点固定，灯筒可独立转动。
		var p:=_curve((i+.5)/COUNT) # 吊车轴心。
		_bar(geom,p+Vector3.UP*.12,p-Vector3.UP*.235,.103,BLACK)
		_bar(geom,p-Vector3(.19,.079,.0),p+Vector3(.19,-.079,.0),.088,STEEL)
		_bar(geom,p-Vector3(.133,.117,-.075),p-Vector3(.041,.117,-.075),.019,LED)
	for side:float in [.0,1.]: # 两只接在车厢后挡泥板上的液压撑杆。
		var top:=_curve(side) # 拱肩。
		var s:=signf(side-.5) # 向外侧张开的方向。
		var base:=Vector3(top.x-s*.73,REST,top.z-.18) # 锚固铰链。
		var cross:=Vector3(.0,.0,.165) # 关节轴沿深度放置。
		_bar(geom,base,top,.079,STEEL,8)
		_bar(geom,base,base.lerp(top,.39),.134,BLACK,8)
		_bar(geom,base.lerp(top,.66),_curve(lerpf(side,1.-side,.11)),.045,BLACK)
		for j:int in [0,1,4,8,10]: # 紧固件和行程止挡。
			var pivot:=base.lerp(top,j*.1) # 沿支撑轴的真实位置。
			_bar(geom,pivot-cross,pivot+cross,.109,BLACK,9)
			_bar(geom,pivot+cross,pivot+cross*1.15,.074,STEEL,9)
	return geom.commit()


## 单个摇头灯在局部负 Z 轴出光。灯口玻璃和散热片连在同一根俯仰轴上。
func _fixture() -> ArrayMesh:
	var geom:=SurfaceTool.new() # 灯具网格由所有实例共享。
	geom.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bar(geom,Vector3.BACK*.19,Vector3.FORWARD*.31,.195,BLACK,14)
	_bar(geom,Vector3.LEFT*.235,Vector3.RIGHT*.235,.109,STEEL,10)
	for mm:int in [-21,-12,-6,12,21,26,32]: # 哑黑散热片与一圈银色的锁紧环。
		_bar(geom,Vector3.FORWARD*mm*.01,Vector3.FORWARD*(mm*.01+.028),.219,STEEL if mm==26 or mm==-12 else BLACK,14)
	for i:int in 16: # 镜头略凸，暗灯时仍能读到路灯反射。
		var a:=Vector3.UP.rotated(Vector3.FORWARD,TAU*i/16.) # 镜缘当前方位。
		var b:=Vector3.UP.rotated(Vector3.FORWARD,TAU*(i+1)/16.) # 相邻玻璃顶点。
		var lip:=Vector3.FORWARD*.338 # 灯门。
		_face(geom,[a*.214+lip,b*.214+lip,b*.165+lip,a*.165+lip],BLACK)
		_face(geom,[a*.165+lip,b*.165+lip,b*.0001+Vector3.FORWARD*.383,a*.0001+Vector3.FORWARD*.383],GLASS)
		_face(geom,[a*.207-lip*.52,b*.207-lip*.52,b*.0001-lip*.52,a*.0001-lip*.52],BLACK)
	return geom.commit()


## 将 [param mesh] 挂上车队的局部物体通道。反射摄影机也能看见同一组灯架。
func _attach(mesh:ArrayMesh) -> MeshInstance3D:
	var item:=MeshInstance3D.new() # 单独一个材质参数块控制灯门。
	var mat:=ShaderMaterial.new() # 仍然经过原城市场景的辐照编码和辉光。
	mat.shader=preload("carriage.gdshader")
	item.material_override=mat
	item.mesh=mesh
	item.layers=1
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item


## 不创建第二个 World3D。由 [param space] 所在场景统一裁切，退出时连同实例释放。
func install(space:Node3D) -> void:
	space.add_child(self)
	name="BroadcastArch"
	_arch=_attach(_mount())
	var barrel:=_fixture() # 十二个实例复用一份网格。
	for i:int in COUNT: # 由左至右编号。
		_heads.append(_attach(barrel))
		sockets.append(_curve((i+.5)/COUNT))
	hide()


## 更新导轨高度 [param open] 和行驶中的轻微振动。时刻为 [param seconds]，步长 [param dt]。
func advance(open:float,seconds:float,dt:float) -> void:
	extension=clampf(open,0.,1.)
	if not is_instance_valid(_arch):
		return
	_time=seconds
	visible=extension>.025
	_motion=.018*cos(seconds*7.14)+.008*sin(seconds*21.15)
	_return=1.-exp(-dt*6.)
	_arch.scale.y=maxf(.01,extension)
	_arch.position.y=REST*(1.-extension)+_motion
	(_arch.material_override as ShaderMaterial).set_shader_parameter(&"road_time",seconds)
	for i:int in COUNT: # 灯身不跟随伸缩杆缩放。
		var pivot:=_curve((i+.5)/COUNT) # 当前悬挂点。
		pivot.y=lerpf(REST,pivot.y,extension)+_motion-.30
		var unit:=_heads[i] # 工作中的转头保留滚转角。
		unit.position=pivot
		var standby:=Vector3(pivot.x*.63+sin(_time*.4+i*1.61)*1.24,Deck.HEIGHT,-53.8) # 暗灯收回到安全角。
		if not _lit.has(i):
			unit.basis=unit.basis.slerp(Basis.looking_at(standby-pivot,Vector3.BACK),_return)
		var material:=unit.material_override as ShaderMaterial # 先熄灭再写入实际发光的灯。
		material.set_shader_parameter(&"road_time",seconds)
		material.set_shader_parameter(&"lamp_power",0.)
		sockets[i]=unit.transform*(Vector3.FORWARD*.38)
	for key:int in _book.keys(): # 在时间推进前释放上帧已经灭灯的机位。
		if not used.has(key):
			_book.erase(key)
	used.clear()
	_lit.clear()


## 从上帧已锁的机位或最接近 [param desired] 的空位选择 [param key] 本帧使用的灯头。返回负数时才使用画外的补灯。
func reserve(key:int,desired:float) -> int:
	if not visible or _heads.is_empty():
		return -1
	used.append(key)
	var fixed:int=_book.get(key,-1) # 同一盏灯在技能持续期间不更换轨道。
	if fixed>=0 and not _lit.has(fixed):
		_lit.append(fixed)
		return fixed
	var best:=-1 # 上个重拍仍占用的灯位只作为最后的选择。
	var dist:=INF # 与期望入射位置的差距，单位逻辑像素。
	for i:int in COUNT: # 槽位很少，不做临时排序。
		if _lit.has(i):
			continue
		var d:=absf(Deck.project(sockets[i]).x-desired) # 预留给持续亮着的灯。
		if _book.values().has(i):
			d+=2500.
		if d<dist:
			best=i
			dist=d
	if best>=0:
		_book[key]=best
		_lit.append(best)
	return best


## 让机位 [param i] 真实指向世界坐标 [param target]，按 [param hue]、[param power] 点亮并返回出光口。
func aim(i:int,target:Vector3,hue:Color,power:float) -> Vector3:
	var unit:=_heads[i] # 俯仰轴上的刚性灯筒。
	var axis:=(target-unit.position).normalized() # 避免接近正下方时发生万向锁。
	unit.basis=Basis.looking_at(axis,Vector3.BACK)
	var mat:=unit.material_override as ShaderMaterial # 颜色由实际灯片和当前乐句同时控制。
	mat.set_shader_parameter(&"lamp_color",hue)
	mat.set_shader_parameter(&"lamp_power",power)
	sockets[i]=unit.transform*(Vector3.FORWARD*.38)
	return sockets[i]
