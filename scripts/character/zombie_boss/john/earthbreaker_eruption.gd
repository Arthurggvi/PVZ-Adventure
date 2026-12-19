## 黑洞延迟喷发；所有能量片在真实钢板和中心阴影之后合成。
extends Node2D
## 共享三角形提交缓冲。
const Batch:=preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 共享分叉闪电批量几何工具。
const Bolt:=preload("res://scripts/character/zombie_boss/john/procedural_bolt.gd")
## 钢板和中心阴影遮挡材质。
const MASK:=preload("res://shaders/character/john/earthbreaker_mask.gdshader")
## 紫色电离光颜色。
const VIOLET:=Color(.69,.15,1.)
## 白热核心颜色。
const WHITE:=Color(1.,.85,1.)
## 原生透镜中心的世界坐标。
const CENTER:=Vector2(670.,322.5)
## 1152 像素预览到 1500 世界像素的换算比。
const U:=1.3020833333
## 当前帧可清空的三角形缓冲。
var _batch:=Batch.new()
## 固定种子的透镜喷发片随机参数。
var _tears:Array[PackedFloat32Array]=[]
## 当前动作的物理时间，单位秒。
var _time:=-20.

## 绑定真实钢板与黑洞阴影遮挡，并初始化喷发片参数。
## [param platform] 复用的钢板遮罩；为空时使用普通加法材质。
func setup(platform:Texture2D)->void:
	if platform!=null:
		var mat:=ShaderMaterial.new();mat.shader=MASK # mat：本绘制节点独占的新建材质。
		mat.set_shader_parameter("platform",platform);material=mat
	else:
		var mat:=CanvasItemMaterial.new();mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=mat # mat：本绘制节点独占的新建材质。
	var rng:=RandomNumberGenerator.new();rng.seed=138780 # rng：本绘制器初始化时创建的固定种子随机源。
	for i in range(23): # i 为固定喷发片参数行编号。
		var row:=PackedFloat32Array() # row：正在初始化的独立随机参数行。
		for j in range(12):row.append(rng.randf()) # j 为当前喷发片的随机分量编号。
		_tears.append(row)

## 更新喷发时钟与可见区间，等待本帧合并绘制。
## [param t] 完整震击动作的物理时间，单位秒。
func advance(t:float)->void:
	_time=t;visible=t>=8.72 and t<14.;queue_redraw()

## 绘制栈桥注入、延迟喷发片和扩散光环，并提交一个几何批次。
func _draw()->void:
	_batch.reset();var a:=_time-8.4 # a：相对落脚时刻的物理时间，单位秒。
	if a<.32 or a>5.6:return
	if a<1.05:
		var power:=smoothstep(.32,.53,a)*(1.-smoothstep(.86,1.05,a)) # power：当前图元由时间包络决定的光强。
		var walkways:Array[Vector2]=[Vector2(155.,438.),Vector2(1000.,439.),Vector2(991.,247.),Vector2(164.,251.)] # walkways：四个实际栈桥的预览坐标注入位置。
		for j in range(walkways.size()): # j 为向透镜注入能量的实际栈桥编号。
			var start:=walkways[j]*U-Vector2(200.,0.) # start：当前栈桥注入透镜的世界起点。
			var target:=CENTER+Vector2((-1. if j%2 else 1.)*(38.+30.*j),20.*(j-2))*U # target：当前栈桥注入透镜的世界坐标。
			Bolt.draw(_batch,start,target,1831+j*133+int(a*13.)*19,power*.78,2.8*U,45.*U,true)
	var z:=a-1.02 # z：相对黑洞主爆发时刻的物理时间，单位秒。
	if z>=-.08:
		var power:=exp(-maxf(z,0.)*1.65) # power：当前图元由时间包络决定的光强。
		_batch.glow(CENTER,Vector2(235.+z*135.,140.+z*80.)*U*2.45,VIOLET,power*.55)
		_sheets(z)
		if z>=0.:
			var radius:=(51.+z*290.)*U;var width:=(8.+z*35.)*U # radius：当前扩散光环的世界半径；width：扩散光环的基准半宽，单位世界像素。
			for ring in range(3): # ring 为扩散光环的宽、中、窄三层编号。
				var gain:float=power*.45*[.15,.25,.50][ring] # gain：当前图元由时间包络决定的发光强度。
				var thickness:float=width*[2.6,1.5,.55][ring] # thickness：当前光环层的线段半宽，单位世界像素。
				for j in range(96): # j 为光环圆周的线段编号。
					var angle:=float(j)/96.*TAU;var next:=float(j+1)/96.*TAU # angle：当前光环采样点的角度，单位弧度；next：下一光环采样点的角度，单位弧度。
					_batch.ribbon(CENTER+Vector2.from_angle(angle)*radius,CENTER+Vector2.from_angle(next)*radius,thickness,thickness,Color(VIOLET,gain))
	_batch.draw(self)

## 沿吸积盘倾斜平面展开非对称喷发片。
## [param z] 相对黑洞主爆发时刻的时间，单位秒。
func _sheets(z:float)->void:
	for j in range(_tears.size()): # j 为当前喷发片的固定编号。
		var r:PackedFloat32Array=_tears[j];var age:=z-r[0]*.23 # r：当前喷发片的固定随机参数行；age：自当前喷发片出生以来的物理时间，单位秒。
		if age<0. or age>.93:continue
		var angle:=(-.47 if j%2 else PI-.47)+(r[2]-.5)*.75 # angle：当前图元的释放方向，单位弧度。
		var direction:=Vector2.from_angle(angle);var normal:=direction.orthogonal() # direction：当前喷发片沿吸积盘倾斜平面的单位前进方向；normal：垂直于当前中心路径的单位法线。
		var start:=CENTER+direction*(48.+60.*r[3])*U # start：当前喷发片靠近透镜的世界起点。
		var tip:=70.+age*(900.+1100.*r[4]);var length:=130.+330.*r[5] # tip：能量片前缘沿主释放方向的位置，单位预览像素；length：当前能量片沿主释放方向的长度，单位预览像素。
		var spine:=PackedVector2Array();var up:=PackedVector2Array();var down:=PackedVector2Array() # spine：当前喷发片的世界坐标中心线采样；up：当前光片的上侧世界边界采样；down：当前光片的下侧世界边界采样。
		for i in range(18): # i 为喷发片中心线的采样点编号。
			var u:=float(i)/17.;var x:=maxf(0.,tip-length)+minf(length,tip)*u # u：当前光片从尾端到前缘的归一化采样位置；x：当前光片沿主释放方向的位置。
			var p:=start+(direction*x+normal*sin(u*4.+r[6]*6.)*(12.+35.*r[7]))*U # p：当前几何采样点的世界坐标。
			var width:=(14.+42.*r[8])*pow(maxf(0.,sin(PI*u)),.65)*U # width：当前喷发片采样点的上侧半宽，单位世界像素。
			spine.append(p);up.append(p+normal*width);down.append(p-normal*width*.48)
		var fade:=exp(-age*3.9) # fade：当前光片的独立时间衰减。
		for i in range(17): # i 为相邻采样点构成的条带段编号。
			_quad(up[i],down[i],up[i+1],down[i+1],Color(VIOLET,fade*.94))
			_quad(spine[i].lerp(up[i],.38),spine[i].lerp(down[i],.38),spine[i+1].lerp(up[i+1],.38),spine[i+1].lerp(down[i+1],.38),Color(WHITE,fade*.90))

## 用连续透明度横截面绘制一段喷发片的柔和边缘。
## [param a] 本段首截面的上侧世界坐标。
## [param b] 本段首截面的下侧世界坐标。
## [param c] 本段末截面的上侧世界坐标。
## [param d] 本段末截面的下侧世界坐标。
## [param color] 该层电离光的颜色与基础透明度。
func _quad(a:Vector2,b:Vector2,c:Vector2,d:Vector2,color:Color)->void:
	# 用连续的横截面透明度重现预览的光学柔边，避免撕裂片呈现硬纸片或晶体边。
	var middle0:=(a+b)*.5;var middle1:=(c+d)*.5 # middle0：光片首截面的世界坐标中心；middle1：光片末截面的世界坐标中心。
	a=middle0+(a-middle0)*1.13;b=middle0+(b-middle0)*1.13
	c=middle1+(c-middle1)*1.13;d=middle1+(d-middle1)*1.13
	var vertices:=PackedVector2Array();var colors:=PackedColorArray();var indices:=PackedInt32Array() # vertices：当前批次的几何顶点缓冲；colors：当前批次的逐顶点颜色与透明度；indices：当前批次的三角形顶点索引。
	var cross:=[0.,.16,.5,.84,1.];var alpha:=[0.,.78,1.12,.78,0.] # cross：从光片一侧到另一侧的横截面采样位置；alpha：各横截面采样对应的透明度权重。
	for j in range(cross.size()): # j 为当前横截面的透明度采样编号。
		vertices.append(a.lerp(b,cross[j]));vertices.append(c.lerp(d,cross[j]))
		var tint:=Color(color,color.a*alpha[j]) # tint：当前顶点的颜色与透明度。
		colors.append(tint);colors.append(tint)
		if j>0:
			var k:=j*2 # k：当前光片横截面的首顶点索引。
			indices.append_array(PackedInt32Array([k-2,k-1,k,k,k-1,k+1]))
	_batch.triangles(vertices,indices,colors)
