## 定向三维压力体：同一破口喷出四个短厚弯曲压力包，宽面0.62秒内退出。
extends RefCounted
## 主喷瓣朝世界左侧并略向镜头，反侧只保留较短泄压。
const AXES: Array[Vector3] = [Vector3(-1.0,-0.16,-0.22), Vector3(-0.92,-0.36,0.38), Vector3(-1.0,0.16,-0.46), Vector3(1.0,-0.10,0.22)]
## 每瓣的x为行程、y为半宽、z为半厚、w为相对增益；均按270世界像素角色校准。
const SHAPES: Array[Vector4] = [Vector4(260.0,98.0,46.0,1.0), Vector4(230.0,76.0,40.0,0.58), Vector4(205.0,61.0,30.0,0.44), Vector4(112.0,44.0,24.0,0.24)]
## 同一主爆内的短深度相位，不生成第二次爆点。
const DELAYS: Array[float] = [0.0,0.016,0.038,0.028]
## 纵向剖面位置、宽度和首尾衰减，共同形成有体积的压力包。
const STEPS: Array[float] = [0.0,0.10,0.23,0.39,0.56,0.72,0.87,1.0]
const PROFILE: Array[float] = [0.09,0.51,0.91,1.0,0.94,0.70,0.36,0.035]
const TAPER: Array[float] = [0.14,0.62,0.93,1.0,0.93,0.70,0.34,0.0]
## 每个截面的采样数；共享顶点后以显式三角形绘制，不依赖投影四边形三角化。
const SIDES: int = 24
## 外层场边、中层电离压力、内部窄芯的独立颜色。
const EDGE: Color = Color(0.43,0.17,0.92)
const BODY: Color = Color(0.055,0.63,0.98)
const CORE: Color = Color(0.82,0.98,1.0)
var _ink: Node2D # 当前正在_draw的前景或后景节点。
var _frame: Dictionary # 唯一导演时钟与冻结事件数据。

## canvas为有效绘图节点，frame为同一事件帧，front选择真实前后层。
func draw_layer(canvas: Node2D, frame: Dictionary, front: bool) -> void:
	_ink=canvas;_frame=frame
	var age: float=float(frame["age"]) # 主爆实际秒数。
	if age<0.0 or age>=1.55:return
	for index: int in range(4): # 两个前景瓣、两个后景瓣。
		if (index==0 or index==2)==front:
			_lobe(index,age-DELAYS[index])
	_filaments(age,front)

## point为冻结破口下的三维点；近根前0.25秒跟胸，远端保惯性，0.5秒完全脱离。
func _project(point: Vector3) -> Vector2:
	var perspective: float=1.0/maxf(0.62,1.0+point.z/680.0) # 有限深度，禁止近片无限放大。
	var size: float=float(_frame["burst_scale"]) # 根段跟随范围以世界角色尺寸换算。
	var follow: float=(1.0-smoothstep(0.25,0.50,float(_frame["age"]))) * (1.0-smoothstep(18.0*size,145.0*size,point.length())) # 时间和沿程共同退去胸口约束。
	var origin: Vector2=Vector2(_frame["burst"]) # 已继承爆点惯性的远端坐标原点。
	origin+=(Vector2(_frame["chest_world"])-origin)*follow
	return _frame["inverse"]*(origin+Vector2(point.x,point.y)*perspective)

## theta为截面角，u为纵向位置；青白只出现在短破裂面，绝不贯穿整条长轴。
func _color(theta: float,u: float,taper: float,power: float,index: int) -> Color:
	var facing: float=clampf(0.5-0.5*sin(theta),0.0,1.0) # 朝镜头的面获得更多青色。
	var edge_softness: float=0.16+0.84*absf(sin(theta)) # 外轮廓柔退，但保留足够的紫色压力面宽度。
	var patch: float=exp(-pow((u-0.31-float(index)*0.025)/0.16,2.0))*pow(facing,5.0) # 只占中前部的一块弯曲青白面。
	var tint: Color=EDGE.lerp(BODY,0.24+facing*0.65) # 紫色背面至青色正面。
	tint=tint.lerp(CORE,patch*(0.64 if index==0 else 0.37))
	tint.a=power*taper*(0.13+0.26*facing)*edge_softness
	return tint

## index选择结构喷口，age为该喷瓣年龄；截面拥有独立深度而不是加粗折线。
func _lobe(index: int,age: float) -> void:
	if age<=0.0 or age>=0.62:return
	var shape: Vector4=SHAPES[index] # 行程、宽度、深度与增益。
	var size: float=float(_frame["burst_scale"]) # 冻结的270像素角色比例。
	var axis: Vector3=AXES[index].normalized() # 真实主喷射方向。
	var wide: Vector3=Vector3(-axis.y,axis.x,0.0).normalized() # 压力体横向轴。
	var deep: Vector3=axis.cross(wide).normalized() # 压力体厚度轴。
	var attack: float=smoothstep(0.0,0.055,age) # 短促升压，0.1秒已完整成形。
	var fade: float=(1.0-smoothstep(0.32,0.61,age))*exp(-maxf(age-0.23,0.0)*1.8) # 0.1至0.45秒保留宽面，0.6秒附近退净。
	var power: float=attack*fade*shape.w*float(_frame["amount"]) # 此瓣最终强度。
	var travel: float=shape.x*(1.0-exp(-age*12.0))*size # 前沿单调向外，主瓣最大260世界像素。
	var tail: float=travel*smoothstep(0.10,0.50,age)*0.32 # 后沿逐渐向外脱离，不留下固定长光束。
	var thin: float=(0.58+0.42*smoothstep(0.0,0.10,age))*(1.0-smoothstep(0.32,0.61,age)*0.84) # 先形成短厚体积，之后收薄露出残体。
	var rings: Array[PackedVector2Array]=[] # 八个弯曲截面投影后的二十四边形。
	var shades: Array[PackedColorArray]=[] # 与每个截面顶点一一对应的表面颜色。
	for section: int in range(STEPS.size()): # 压力包的纵向剖面。
		var u: float=STEPS[section] # 沿压力包的归一化位置。
		var bend: float=sin(u*PI)*sin(float(index)*1.4+u*2.3) # 不同喷瓣拥有不同的弯曲方向。
		var center: Vector3=axis*lerpf(tail,travel,u)+wide*bend*shape.y*0.24*size+deep*sin(u*PI)*shape.z*0.25*cos(u*2.6+float(index))*size # 横向和深度都有弯曲的实际中心线。
		var width: float=shape.y*PROFILE[section]*size*thin # 当前截面的横向半宽。
		var depth: float=shape.z*(0.48+PROFILE[section]*0.52)*size*thin # 独立厚度，产生前后投影差。
		var ring: PackedVector2Array=PackedVector2Array() # 当前截面的表面顶点。
		var colors: PackedColorArray=PackedColorArray() # 当前截面的逐顶点颜色。
		for edge: int in range(SIDES): # 围绕压力体的实际表面顶点。
			var theta: float=TAU*float(edge)/float(SIDES)+float(index)*0.27+sin(u*PI)*0.20 # 各瓣独立扭转，避免整齐楔边。
			var ripple: float=1.0+0.09*sin(theta*3.0+u*7.0+float(index)*1.9)+0.06*sin(theta*5.0-u*4.0) # 固定空间褶皱，不逐帧抖动。
			ring.append(_project(center+wide*cos(theta)*width*ripple+deep*sin(theta)*depth*ripple))
			colors.append(_color(theta,u,TAPER[section],power,index))
		rings.append(ring)
		shades.append(colors)
	_soften_outline(rings,shades,size)
	for section: int in range(STEPS.size()-1): # 连接相邻截面的连续体积表面。
		for edge: int in range(SIDES): # 每个短表面拥有独立明暗与首尾透明度。
			var next: int=(edge+1)%SIDES # 相邻截面角。
			var quad: PackedVector2Array=PackedVector2Array([rings[section][edge],rings[section+1][edge],rings[section+1][next],rings[section][next]]) # 有深度的侧面。
			var colors: PackedColorArray=PackedColorArray([shades[section][edge],shades[section+1][edge],shades[section+1][next],shades[section][next]]) # 明亮面仅来自局部截面，不另画长轴白线。
			_triangle(quad[0],quad[1],quad[2],colors[0],colors[1],colors[2])
			_triangle(quad[0],quad[2],quad[3],colors[0],colors[2],colors[3])

## 只软化实际投影外缘：凸包上的顶点alpha归零，外侧15世界像素平滑过渡，内部亮度不变。
func _soften_outline(rings: Array[PackedVector2Array],shades: Array[PackedColorArray],size: float) -> void:
	var outline: PackedVector2Array=PackedVector2Array() # 当前压力包的全部投影顶点。
	for ring: PackedVector2Array in rings:
		outline.append_array(ring)
	outline=Geometry2D.convex_hull(outline)
	if outline.size()<3:return
	if outline[0]!=outline[outline.size()-1]:outline.append(outline[0])
	var width: float=maxf(0.6,15.0*size*float(_frame["unit"])) # 只限制外侧一圈，不改变压力包几何尺寸。
	for section: int in range(rings.size()): # 保留截面原有颜色和内侧主亮度。
		var colors: PackedColorArray=shades[section] # 当前截面待更新的alpha副本。
		for edge: int in range(rings[section].size()):
			var point: Vector2=rings[section][edge] # 当前实际投影顶点。
			var distance: float=width # 超过柔退带后保持原alpha。
			for side: int in range(outline.size()-1):
				distance=minf(distance,point.distance_to(Geometry2D.get_closest_point_to_segment(point,outline[side],outline[side+1])))
			var tint: Color=colors[edge] # 只改透明度，不改内部青白与紫缘配色。
			tint.a*=0.0 if distance<0.02 else smoothstep(0.0,width,distance)
			colors[edge]=tint
		shades[section]=colors

## a/b/c为投影顶点，ca/cb/cc为各自颜色；显式三角形不依赖凹四边形三角化。
func _triangle(a: Vector2,b: Vector2,c: Vector2,ca: Color,cb: Color,cc: Color) -> void:
	var area: float=absf((b-a).cross(c-a)) # 本地像素单位的双倍面积，过滤边缘视角下的退化面。
	if area<=0.0001:return
	_ink.draw_primitive(PackedVector2Array([a,b,c]),PackedColorArray([ca,cb,cc]),PackedVector2Array())

## seed只决定空间分布，时间不重抽随机；细丝只是宽压力体之后的余电。
func _hash(seed: float) -> float:
	return fposmod(sin(seed*127.1+311.7)*43758.5453,1.0)

## age为主事件秒数，front为深度层；八根短丝迟于压力包出现，不能夺走主峰轮廓。
func _filaments(age: float,front: bool) -> void:
	var size: float=float(_frame["burst_scale"]) # 与体积喷瓣共用世界尺寸。
	var unit: float=float(_frame["unit"]) # 当前节点线宽单位。
	for index: int in range(8): # 少量高速度细丝，不以均匀放射构成主视觉。
		if (index%3!=0)!=front:continue
		var seed: float=float(index)*19.17+7.0 # 固定细丝参数。
		var live: float=age-0.13-_hash(seed)*0.035 # 主体先形成，细丝随后从外缘脱落。
		if live<=0.0 or live>=1.45:continue
		var side: float=1.0 if index==7 else -1.0 # 只留一根反侧泄压丝。
		var axis: Vector3=Vector3(side,-0.16+(_hash(seed+1.0)-0.5)*0.55,-0.18 if front else 0.42).normalized() # 沿主喷流分布的不同深度。
		var reach: float=lerpf(235.0,330.0,_hash(seed+2.0))*(1.0 if side<0.0 else 0.48) # 细丝仍受局部范围约束。
		var head: float=reach*(1.0-exp(-live*12.0)) # 单调向外的细丝尖端。
		var tail: float=maxf(0.0,head-(16.0+_hash(seed+3.0)*25.0)*(1.0-exp(-live*30.0))) # 每根只保留短末梢，不能串成长射束。
		var gain: float=smoothstep(0.0,0.035,live)*exp(-live*4.3)*(1.0-smoothstep(0.48,1.45,live))*float(_frame["amount"])*0.28 # 0.6秒只留低密度余电。
		var bend: Vector3=Vector3(-axis.y,axis.x,0.0)*sin(seed)*4.0 # 短丝中心的稳定横向弯曲。
		var path: PackedVector2Array=PackedVector2Array([_project(axis*tail*size),_project((axis*(tail+head)*0.5+bend)*size),_project(axis*head*size)]) # 三点弯曲末梢，不贯穿压力体。
		_ink.draw_polyline(path,Color(EDGE,gain*0.10),maxf(0.8,4.4*size*unit),true)
		_ink.draw_polyline(path,Color(BODY,gain*0.40),maxf(0.7,1.4*size*unit),true)
		_ink.draw_polyline(path,Color(CORE,gain*0.23),maxf(0.55,0.60*size*unit),true)
