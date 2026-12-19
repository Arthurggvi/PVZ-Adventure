## 塔冠的十三瓣玫瑰窗。一瓣只加工一次，铅边、倒角和窗心随各块玻璃一起离开拱顶。
extends MultiMeshInstance3D

## 正对承台的机芯镜头。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 每一瓣中嵌一枚尖券、一颗小玫瑰和一圈时刻印记。
const PETALS := 13
## 颜色编号。铅框在截面独立取样。
enum Tint { COBALT, ICE, GOLD, CINNABAR, IVORY, BRASS }
## 玻璃散开时做刚体运动，相邻面保留被铅条包住的厚度。
const GLASS := preload("res://shaders/adventure/clock_tower/rosette.gdshader")
## 玻璃和铜扣随同一个断裂时钟变化。
var fire := ShaderMaterial.new()
## 位于表梁背后，天使升空时经过前景。
const RANGE := 87.4

## [param fan] 是当前一台升降机共用的一瓣。只在这座拱顶存在期间占用绘制槽。
func _init(fan: Mesh) -> void:
	fire.shader = GLASS
	material_override = fire
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = fan
	multimesh.instance_count = PETALS
	multimesh.custom_aabb = AABB(Vector3(-71.,-97.,-72.),Vector3(142.,162.,104.))
	for i: int in range(PETALS): # 将一瓣的中线对准中央锁石下的垂线。
		var angle := PI+TAU*float(i)/PETALS # 与实体窗格使用同一个分度方向。
		multimesh.set_instance_transform(i,Transform3D(Basis(Vector3.BACK,angle),Vector3.ZERO))
		multimesh.set_instance_custom_data(i,Color(float(i)/PETALS,.0,.0,1.))
	hide()

## 用 [param age] 和 [param depth] 跟随后拱的运动及食相，返回破口在屏幕上的实际光心和可见比例。
func break_open(age: float,depth: float) -> Vector4:
	visible = age>-.964 and age<1.708
	if not visible:
		return Vector4.ZERO
	var slip := minf(.0,age) # 到达拱门前的一段，井壁自上方逼近。
	var center := Vector2(721.,151.+319.*age-413.*slip*slip) # 完整窗心始终对准锁石。
	var look := Deck.camera() # 侧转小角度，保持玻璃与铜环之间的视差。
	var ray := Vector3(center.x-711.,400.-center.y,-Deck.FOCAL) # 真实画幅中心射线。
	transform = Transform3D(look.basis*Basis(Vector3.RIGHT,-.187),look*(ray*RANGE/Deck.FOCAL))
	fire.set_shader_parameter("rupture",Vector2(age,depth))
	var sky := smoothstep(-.253,.046,age)*(1.-smoothstep(.372,1.374,age)) # 仅破口张开时让金色天光进入井壁。
	return Vector4(center.x,center.y,age,sky)

## 加工一瓣的铅条和弧窗。每块均是封闭的独立多面体，可单独翻面。返回值只在本局复用。
static func sector() -> ArrayMesh:
	var tool := SurfaceTool.new() # 所有嵌片共用一个几何表面和绘制通道。
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_course(tool,1.981,2.31,3,Tint.BRASS)
	_course(tool,2.31,3.427,2,Tint.GOLD)
	_course(tool,3.427,3.754,3,Tint.BRASS)
	for i: int in range(11): # 尖券的左右半边用镜面铅线收口，中部的幅宽随半径张开。
		var t := float(i)/11. # 弧段的近端。
		var u := float(i+1)/11. # 与下一片严丝合缝的远端。
		var near := 3.754+8.816*t # 从内环实测的半径。
		var far := 3.754+8.816*u # 离锁石更远的铅条半径。
		var x := _lancet(t) # 纹心在本段靠内的宽度。
		var y := _lancet(u) # 纹心在本段靠外的宽度。
		for side: float in [-1.,1.]: # 尖券两侧的钴蓝玻璃、铜肋和过渡底色。
			var tone := Tint.ICE if i in [1,8] else Tint.COBALT # 天光只通过三层浅玻璃。
			_ribbon(tool,near,far,.0,side*x,.0,side*y,tone)
			_ribbon(tool,near,far,side*x,side*(x+.082),side*y,side*(y+.082),Tint.BRASS)
			if i<3 or i>6:
				_ribbon(tool,near,far,side*(x+.082),side,side*(y+.082),side,Tint.GOLD if i==2 or i==7 else Tint.CINNABAR)
			else:
				_ribbon(tool,near,far,side*.922,side,side*.922,side,Tint.BRASS)
	_course(tool,12.57,13.051,5,Tint.BRASS)
	var wheel := Vector2(.0,15.686) # 外窗上每枚小玫瑰窗的刻度中心。
	for i: int in range(12): # 半透花瓣在外圈留下透空的拱肩，能见到后面的太阳。
		var a := Vector2.UP.rotated(TAU*i/12.) # 本瓣在金边处的左侧方向。
		var b := Vector2.UP.rotated(TAU*(i+1)/12.) # 与邻瓣相接。
		var tint := Tint.ICE if i%3==0 else Tint.COBALT # 每第三枚朝正点。
		_tile(tool,wheel+a*.441,wheel+b*.441,wheel+b*.826,wheel+a*.826,Tint.GOLD)
		_tile(tool,wheel+a*.826,wheel+b*.826,wheel+b*2.274,wheel+a*2.274,tint)
		_tile(tool,wheel+a*2.274,wheel+b*2.274,wheel+b*2.657,wheel+a*2.657,Tint.BRASS)
	for side: float in [-1.,1.]: # 两根肋柱从内圈接到外框。
		_ribbon(tool,13.051,18.35,side*.893,side,side*.893,side,Tint.BRASS)
	_course(tool,18.35,18.684,6,Tint.BRASS)
	_course(tool,18.684,19.719,8,Tint.ICE)
	_course(tool,19.719,20.261,6,Tint.BRASS)
	return tool.commit()

## 在 [param t] 为零至一的券长上返回一侧的尖券宽度，末端保留窄边避免退化三角形。
static func _lancet(t: float) -> float:
	return .068+.664*pow(maxf(.0,sin(t*PI)),.767)*(1.104-.331*t)

## 加工 [param tool] 上从 [param a] 到 [param b] 两圈的 [param pieces] 片 [param tint] 色嵌板。
static func _course(tool: SurfaceTool,a: float,b: float,pieces: int,tint: Tint) -> void:
	for i: int in range(pieces): # 小弧段分别翻转。
		var x := 2.*i/pieces-1. # 弧段左角。
		var y := 2.*(i+1)/pieces-1. # 弧段右角。
		_ribbon(tool,a,b,x,y,x,y,tint)

## 将 [param a]、[param b] 两道弧上的无量纲角距 [param x]、[param y]、[param z]、[param w]
## 转为真实的四角坐标，在 [param tool] 中刻入 [param tint] 色的一块窗格。
static func _ribbon(tool: SurfaceTool,a: float,b: float,x: float,y: float,z: float,w: float,tint: Tint) -> void:
	var pitch := PI/PETALS # 一瓣的一半。
	_tile(tool,Vector2.DOWN.rotated(x*pitch)*a,Vector2.DOWN.rotated(y*pitch)*a,
		Vector2.DOWN.rotated(w*pitch)*b,Vector2.DOWN.rotated(z*pitch)*b,tint)

## 将 [param a] 到 [param b]、[param c]、[param d] 的窗片和侧面封入 [param tool]。
## [param tint] 选铜条或玻璃。第二组纹理坐标记录分离以后的独立质心。
static func _tile(tool: SurfaceTool,a: Vector2,b: Vector2,c: Vector2,d: Vector2,tint: Tint) -> void:
	var diagonal := cos(a.x*7.38+b.y*5.143) # 内嵌玻璃沿一条预设弱面劈开，避免规则方片。
	if tint!=Tint.BRASS and absf(diagonal)>.193 and c.length()<13.01:
		if diagonal>.0:
			_cut(tool,PackedVector2Array([a,b,c]),tint)
			_cut(tool,PackedVector2Array([a,c,d]),tint)
		else:
			_cut(tool,PackedVector2Array([a,b,d]),tint)
			_cut(tool,PackedVector2Array([b,c,d]),tint)
	else:
		_cut(tool,PackedVector2Array([a,b,c,d]),tint)

## 把 [param border] 中的三角或四角形写入 [param tool]，按 [param tint] 决定凸出高度和收边。
static func _cut(tool: SurfaceTool,border: PackedVector2Array,tint: Tint) -> void:
	var center := Vector2.ZERO # 正反面共享的质心。
	for corner: Vector2 in border: # 沿轮廓累加位置。
		center += corner
	center /= border.size()
	var height := .337 if tint==Tint.BRASS else .061 # 金属肋高出有色玻璃。
	var h := center.length_squared()*.00183 # 整体略向光源鼓起。
	for i: int in range(border.size()): # 每条铅边都带倒角和独立的厚度。
		var p: Vector2 = border[i] # 当前截面。
		var q: Vector2 = border[(i+1)%border.size()] # 下一截面。
		var u := Vector3(p.x,p.y,h) # 靠外铅条的中缝。
		var v := Vector3(q.x,q.y,h) # 相邻的中缝位置。
		var rim := Vector3(center.x,center.y,h) # 从皱边内收出一条金色折线。
		var face := Vector3.BACK*height # 正面位置。
		var left := u.lerp(rim,.124)+face # 切面的左上端。
		var right := v.lerp(rim,.124)+face # 切面的右上端。
		_facet(tool,center,tint,u,v,right,Vector3(.0,.0,.5))
		_facet(tool,center,tint,u,right,left,Vector3(.0,.5,.5))
		_facet(tool,center,tint,left,right,rim+face,Vector3(.5,.5,1.))
		_facet(tool,center,tint,v,u,rim-face,Vector3(.0,.0,.831))

## 在 [param tool] 提交同一 [param center] 和 [param tint] 的切面。
## [param a]、[param b]、[param c] 给出坐标，[param trim] 对应三角顶点距铅边的分量。
static func _facet(tool: SurfaceTool,center: Vector2,tint: Tint,a: Vector3,b: Vector3,c: Vector3,trim: Vector3) -> void:
	var n := (b-a).cross(c-a).normalized() # 玻璃锐棱两侧不共享法线。
	tool.set_normal(n)
	tool.set_uv2(center)
	tool.set_uv(Vector2(float(tint),trim.x))
	tool.add_vertex(a)
	tool.set_uv(Vector2(float(tint),trim.y))
	tool.add_vertex(b)
	tool.set_uv(Vector2(float(tint),trim.z))
	tool.add_vertex(c)
