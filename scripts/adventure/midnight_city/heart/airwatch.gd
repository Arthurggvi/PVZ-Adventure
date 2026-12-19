## 新闻机与探照灯共用一条三维环轨，近侧低飞，背面爬升。主桨与尾桨分别绕各自轴旋转。
extends Node3D

## 统一相机，镜头外仍能投出正确方向的光。
const Deck := preload("../city_deck_geometry.gd")
## 机腹稳定云台的屏幕坐标。
var source := Vector2.ZERO
## 声源、叶影与下洗风落点。
var footprint := Vector2.ZERO
## 机身与两副桨叶共用辐射编码。
var _finish := ShaderMaterial.new()
## 顶部四叶旋翼。
var _main: MeshInstance3D
## 尾部抗扭尾桨。
var _tail: MeshInstance3D
## 低饱和夜航涂装。
const GRAPHITE := Color(.032,.048,.078)
## 架身深灰银。
const TITANIUM := Color(.21,.255,.305)
## 新闻涂装。
const PEARL := Color(.65,.71,.77)
## 驾驶舱玻璃。
const GLASS := Color(.015,.058,.096)
## 尾灯红。
const RUBY := Color(.92,.035,.055)


## [param batch] 内按 [param vertices] 给出的轮廓绘制硬表面，光照来自 [param paint] 和法线。
func _face(batch: SurfaceTool,vertices: Array,paint: Color) -> void:
	var normal: Vector3 = (vertices[1]-vertices[0]).cross(vertices[2]-vertices[0]).normalized() # 机身面法线。
	for i: int in [0,1,2,0,2,3]: # 所有面均为凸四边形。
		batch.set_normal(normal)
		batch.set_color(paint)
		batch.add_vertex(vertices[i])


## 以 [param a] 到 [param b] 为轴，在 [param batch] 中生成直径为 [param w] 的 [param paint] 色梁。
func _bar(batch: SurfaceTool,a: Vector3,b: Vector3,w: float,paint: Color) -> void:
	var axis := (b-a).normalized() # 主轴。
	var u := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()*w*.5 # 横向半径。
	for edge: int in 6: # 六棱减小近景开销。
		var x := u.rotated(axis,edge*TAU/6.) # 前角。
		var y := u.rotated(axis,(edge+1)*TAU/6.) # 后角。
		_face(batch,[a+x,a+y,b+y,b+x],paint)


## [param build] 按合并网格提交到城市真实近景，先于 HUD、后于演员。
func _submit(build: SurfaceTool) -> MeshInstance3D:
	var node := MeshInstance3D.new() # 单一批次，共用主相机。
	node.mesh = build.commit()
	node.layers = 8
	node.material_override = _finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## 机身横截面 [param s] 含纵坐标、标高、半宽与半高，[param angle] 从舱顶计。
func _ring(s: Vector4,angle: float) -> Vector3:
	return Vector3(s.x,s.y+s.w*cos(angle),s.z*sin(angle))


## [param radius] 与 [param count] 决定叶尖弦长和桨数。
func _rotor(radius: float,count: int) -> MeshInstance3D:
	var batch := SurfaceTool.new() # 螺旋桨独立旋转。
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in count: # 各桨叶具有后掠角、端部反光条和根部金属销。
		var r := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/count) # 叶片射线。
		var tangent := Vector3.UP.cross(r) # 方位轴。
		_bar(batch,Vector3.ZERO,r*radius*.18,radius*.034,TITANIUM)
		for span: Vector2 in [Vector2(.15,.904),Vector2(.904,.947),Vector2(.947,1.)]: # 黑叶和双段端头。
			var one := (r*span.x+tangent*.052*span.x)*radius # 近端。
			var two := (r*span.y+tangent*.052*span.y)*radius # 远端。
			var chord := tangent*radius*.025 # 叶片半弦。
			_face(batch,[one-chord,one+chord,two+chord,two-chord],PEARL if span.x==.904 else GRAPHITE)
	return _submit(batch)


## 在 [param world] 的现有摄像机中创建机体，不另开视口。
func setup(world: Node) -> void:
	_finish.shader = preload("airframe.gdshader")
	var batch := SurfaceTool.new() # 舱体、尾梁、尾翼、灯架与滑橇合批。
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile: Array[Vector4] = [Vector4(-8.2,.67,.09,.12),Vector4(-6.,.51,.21,.24),Vector4(-3.3,.26,.43,.47),
		Vector4(-1.85,.08,.85,.94),Vector4(-.48,.04,1.02,1.15),Vector4(.91,.06,1.01,1.14),
		Vector4(1.98,.07,.80,.9),Vector4(2.72,-.17,.54,.5),Vector4(3.01,-.29,.12,.13),Vector4(3.04,-.3,0.,0.)] # 机鼻朝局部正 X。
	for station: int in range(1,profile.size()): # 纵向蒙皮。
		for segment: int in 16: # 从上至下剖分座舱玻璃、机腰标识与机腹。
			var u := segment*TAU/16. # 上边界。
			var v := (segment+1)*TAU/16. # 下边界。
			var side := mini(segment,15-segment) # 左右对称。
			var pigment := PEARL if side<5 else GRAPHITE # 基础涂装。
			if station>=5 and side>=1 and side<=4:
				pigment = GLASS
			elif side==5 or (station==2 and side<=4):
				pigment = RUBY
			elif side>=6 or station==1:
				pigment = TITANIUM
			_face(batch,[_ring(profile[station-1],u),_ring(profile[station],u),_ring(profile[station],v),_ring(profile[station-1],v)],pigment)
			if station in [5,6,7] and side<=4:
				_bar(batch,_ring(profile[station],u),_ring(profile[station],v),.071,GRAPHITE)
	for side: float in [-1.,1.]: # 双引擎、支脚和滑橇。
		_bar(batch,Vector3(-2.,.98,side*.41),Vector3(.54,1.08,side*.4),.62,TITANIUM)
		_bar(batch,Vector3(-2.2,.98,side*.41),Vector3(-1.92,.98,side*.41),.46,GRAPHITE)
		for x: float in [-.51,.82,1.82]: # 侧窗支柱。
			var extent := .995 if x<1. else .859 # 座舱前侧向内收窄。
			_bar(batch,Vector3(x,.79,extent*.77*side),Vector3(x,-.33,extent*side),.064,TITANIUM)
		_bar(batch,Vector3(-1.62,-.34,.84*side),Vector3(1.18,-.34,.99*side),.073,PEARL)
		_bar(batch,Vector3(-.56,-.56,.93*side),Vector3(.12,-.56,.93*side),.075,GRAPHITE)
		_bar(batch,Vector3(-1.55,-1.24,side*1.24),Vector3(.28,-1.24,side*1.24),.065,PEARL)
		for rib: int in 9: # 发动机短舱的隔热栅。
			var a := -1.65+rib*.093 # 环绕镜头上沿经过时可见的轴向间距。
			_bar(batch,Vector3(a,.84,.72*side),Vector3(a+.08,1.18,.71*side),.037,GRAPHITE)
		for x: float in [-1.05,1.19]: # 两侧支脚。
			_bar(batch,Vector3(x,-.68,.52*side),Vector3(x,-1.62,1.22*side),.118,TITANIUM)
		_bar(batch,Vector3(-1.99,-1.62,1.22*side),Vector3(2.1,-1.62,1.22*side),.15,GRAPHITE)
		_bar(batch,Vector3(2.1,-1.62,1.22*side),Vector3(2.6,-1.38,1.22*side),.13,TITANIUM)
		_bar(batch,Vector3(-5.88,.51,0.),Vector3(-6.,.42,side*1.42),.22,PEARL)
	_face(batch,[Vector3(-8.,.24,0.),Vector3(-8.9,2.68,0.),Vector3(-8.34,2.69,0.),Vector3(-7.1,.37,0.)],PEARL)
	_bar(batch,Vector3(-8.89,2.67,0.),Vector3(-8.3,2.67,0.),.165,RUBY)
	_bar(batch,Vector3(0,1.,0),Vector3(0,1.96,0),.24,GRAPHITE)
	_bar(batch,Vector3(0,1.68,0),Vector3(0,1.87,0),.47,TITANIUM)
	_bar(batch,Vector3(-2.31,-.25,0),Vector3(-2.62,-1.05,0),.054,GRAPHITE)
	_bar(batch,Vector3(2.27,-.62,0),Vector3(2.27,-.9,0),.34,TITANIUM)
	_bar(batch,Vector3(2.25,-.93,0),Vector3(2.5,-.91,0),.2,GLASS)
	_bar(batch,Vector3(1.94,-.67,0),Vector3(1.94,-1.24,0),.46,GRAPHITE)
	_bar(batch,Vector3(1.94,-1.19,0),Vector3(1.94,-1.25,0),.56,Color(.61,.98,1.))
	_submit(batch)
	_main = _rotor(6.57,4)
	_main.position = Vector3(0,1.96,0)
	_tail = _rotor(1.16,5)
	_tail.position = Vector3(-8.07,1.25,.26)
	_tail.rotation.x = PI*.5
	visible = false
	world.get("_main_scene").add_child(self)


## [param t] 为累计航行秒，[param strength] 控制接近和离场，[param low] 关闭近镜模型，[param shutter] 让飞行员在白幕前拉高。
func fly(t: float,strength: float,low: bool,shutter: float) -> void:
	var angle := t*.503+.33*sin(t*.38)-2.45 # 一圈约十二秒，过镜时加快。
	var range_m := 26.+4.*cos(t*.269)+45.*(1.-strength) # 撤走时螺旋升空。
	var z := 12.6+2.*sin(t*.81) # 切向半径。
	# 最近的一弧掠过镜头上沿，远弧靠白色光锥标示方位。
	var altitude := 22.5+1.34*cos(t*.74)+5.*(1.-strength)+4.5*maxf(shutter,0.)
	position = Vector3(range_m*cos(angle),altitude,-53.8+z*sin(angle))
	rotation = Vector3(.12*sin(t*1.28),atan2(-z*cos(angle),-range_m*sin(angle)),.085*cos(t*1.93))
	_main.rotation.y = t*34.1
	_tail.rotation.y = t*63.1
	_finish.set_shader_parameter(&"seconds",t)
	visible = strength>.42 and not low
	source = Deck.project(transform*Vector3(1.94,-1.25,0.))
	footprint = Deck.project(Vector3(position.x*.62,Deck.HEIGHT,-53.8+(position.z+53.8)*.54))
