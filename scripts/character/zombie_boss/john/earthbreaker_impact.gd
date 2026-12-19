## 预览中的非对称地面撕裂舌、落雷和弹道碎片，按真实秒数推进。
extends RefCounted
## 共享分叉闪电批量几何工具。
const Bolt:=preload("res://scripts/character/zombie_boss/john/procedural_bolt.gd")
## 紫色电离光颜色。
const VIOLET:=Color(.69,.15,1.)
## 白热核心颜色。
const WHITE:=Color(1.,.85,1.)
## 金属火星颜色。
const GOLD:=Color(1.,.45,.08)
## 1152 像素预览到 1500 世界像素的换算比。
const U:=1.3020833333
## 固定种子的压力片随机参数。
var _tears:Array[PackedFloat32Array]=[]
## 固定种子的弹道碎片随机参数。
var _debris:Array[PackedFloat32Array]=[]

## 初始化压力片和碎片的固定随机参数。
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=137789+991 # rng：本绘制器初始化时创建的固定种子随机源。
	for i in range(34):_tears.append(_row(rng,12)) # i 为压力片的固定参数编号。
	for i in range(270):_debris.append(_row(rng,10)) # i 为弹道碎片的固定参数编号。

## 生成指定长度的可复用随机参数行。
## [param rng] 本绘制器初始化时创建的固定种子随机源。
## [param n] 该参数行需要的独立随机分量数量。
func _row(rng:RandomNumberGenerator,n:int)->PackedFloat32Array:
	var result:=PackedFloat32Array() # result：当前函数构造的随机参数行。
	for i in range(n):result.append(rng.randf()) # i 为当前参数行中的随机分量编号。
	return result

## 绘制落脚下劈雷、非对称地面撕裂片和有限寿命弹道碎片。
## [param batch] 本帧的加法几何累积器。
## [param t] 完整震击动作的物理时间，单位秒。
## [param foot] 落脚瞬间锁定的足底世界接触点。
func emit(batch:Object,t:float,foot:Vector2)->void:
	var a:=t-8.4 # a：相对落脚时刻的物理时间，单位秒。
	if a<0. or a>5.5:return
	if a<.40:
		var path:=PackedVector2Array([Vector2(92.,-510.),Vector2(28.,-365.),Vector2(48.,-270.),Vector2(-34.,-188.),Vector2(20.,-105.),Vector2(-19.,-45.),Vector2.ZERO]) # path：相对足底的下劈主雷折线，单位预览像素。
		for j in range(path.size()-1): # j 为下劈雷主折线的线段编号。
			Bolt.draw(batch,foot+path[j]*U,foot+path[j+1]*U,782+j*217,exp(-a*8.2)*(1.4 if j==5 else 1.),(6.3*exp(-a*5.)+2.)*U,30.*U,true)
	for j in range(_tears.size()): # j 为当前非对称压力片编号。
		var r:PackedFloat32Array=_tears[j];var age:=a-r[0]*.14;var life:=.25+.30*r[1] # r：当前压力片的固定随机参数行；age：自当前压力片出生以来的物理时间，单位秒；life：当前压力片的独立可见寿命，单位秒。
		if age<0. or age>life:continue
		var side:=-1. if j%3!=0 else 1.;var tip:=60.+age*(1700.+2400.*r[2]) # side：当前压力片朝左或朝右释放的方向符号；tip：能量片前缘沿主释放方向的位置，单位预览像素。
		var tail:=maxf(0.,tip-(180.+520.*r[3])*(1.+age));var width:=16.+80.*pow(r[4],1.6) # tail：压力片尾端距足底的主方向距离，单位预览像素；width：当前压力片的基准上侧半宽，单位预览像素。
		var slope:=-.08-r[5]*.52;var fade:=exp(-age*5.8)*(.9+.1*r[10]) # slope：压力片相对地面的斜率；fade：当前光片的独立时间衰减。
		var spine:=PackedVector2Array();var up:=PackedVector2Array();var down:=PackedVector2Array() # spine：当前压力片的世界坐标中心线采样；up：当前光片的上侧世界边界采样；down：当前光片的下侧世界边界采样。
		for i in range(18): # i 为当前压力片中心线的采样点编号。
			var u:=float(i)/17.;var x:=lerpf(tail,tip,u) # u：当前光片从尾端到前缘的归一化采样位置；x：当前光片沿主释放方向的位置。
			var p:=foot+Vector2(side*x,slope*x+(r[6]-.5)*23.*sin(u*PI))*U # p：当前几何采样点的世界坐标。
			var jitter:=sin(u*(14.+r[7]*20.)+r[8]*7.)*.27+sin(u*37.+r[9]*10.)*.16 # jitter：沿压力片长度叠加的多频率宽度扰动。
			var w:=width*pow(sin(PI*clampf(.045+.94*u,0.,1.)),.58)*(1.+jitter)*U # w：当前压力片采样点的上侧半宽，单位世界像素。
			if i==17:w=0.
			spine.append(p);up.append(p-Vector2(0.,w));down.append(p+Vector2(0.,w*.55))
		for i in range(17): # i 为当前压力片相邻采样点的连接段编号。
			_quad(batch,up[i],down[i],up[i+1],down[i+1],Color(VIOLET,fade*.96))
			_quad(batch,spine[i].lerp(up[i],.42),spine[i].lerp(down[i],.42),spine[i+1].lerp(up[i+1],.42),spine[i+1].lerp(down[i+1],.42),Color(WHITE,fade*.88))
	for i in range(_debris.size()): # i 为当前弹道碎片编号。
		var r:PackedFloat32Array=_debris[i];var age:=a-.18*r[0];var life:=.45+2.2*r[1] # r：当前弹道碎片的固定随机参数行；age：自当前弹道碎片出生以来的物理时间，单位秒；life：当前弹道碎片的独立可见寿命，单位秒。
		if age<0. or age>life:continue
		var vx:=(r[2]-.5)*(480.+730.*r[3]);var vy:=-(120.+550.*r[4]);var z:=vy*age+245.*age*age # vx：碎片水平初速度，单位预览像素每秒；vy：碎片竖直初速度，单位预览像素每秒，向下为正；z：相对脚底的碎片竖直位移，单位预览像素，向下为正。
		if z>12.:continue
		var p:=foot+Vector2(vx*age,z+(r[5]-.5)*40.*age)*U # p：当前几何采样点的世界坐标。
		var power:=pow(1.-age/life,1.5)*(.42+.58*r[6]);var velocity:=Vector2(vx,vy+490.*age) # power：当前图元由时间包络决定的光强；velocity：碎片当前瞬时速度，单位预览像素每秒。
		var tail:=p-velocity*(.012+.025*r[7])*U # tail：碎片上一瞬间尾端的世界坐标。
		batch.ribbon(tail,p,0.,(.5+r[8])*U,Color(GOLD if i%7==0 else WHITE,power))

## 为一段压力片构造连续透明度横截面，避免硬切边。
## [param batch] 接收该段三角形的当前帧几何累积器。
## [param a] 本段首截面的上侧世界坐标。
## [param b] 本段首截面的下侧世界坐标。
## [param c] 本段末截面的上侧世界坐标。
## [param d] 本段末截面的下侧世界坐标。
## [param color] 该层压力光片的颜色与基础透明度。
func _quad(batch:Object,a:Vector2,b:Vector2,c:Vector2,d:Vector2,color:Color)->void:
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
	batch.triangles(vertices,indices,colors)
