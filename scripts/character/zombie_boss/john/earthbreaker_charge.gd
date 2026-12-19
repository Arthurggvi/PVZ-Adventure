## 蓄力沿背炉、肩部、躯干、髋膝和胫甲汇入前脚；放电生命周期内路径固定。
extends RefCounted
## 共享分叉闪电批量几何工具。
const Bolt:=preload("res://scripts/character/zombie_boss/john/procedural_bolt.gd")
## 紫色电离光颜色。
const VIOLET:=Color(.69,.15,1.)
## 白热核心颜色。
const WHITE:=Color(1.,.85,1.)
## 金属火星颜色。
const GOLD:=Color(1.,.45,.08)
## 固定种子的能量载流粒子参数。
var _motes:Array[PackedFloat32Array]=[]
## 不同周期和寿命的分叉电弧参数。
var _arcs:Array[PackedFloat32Array]=[]

## 初始化固定载流子和放电参数，避免逐帧改变随机形态。
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=137789 # rng：本绘制器初始化时创建的固定种子随机源。
	for i in range(240):_motes.append(_random_row(rng)) # i 为载流子参数行编号。
	for i in range(60):_arcs.append(_random_row(rng)) # i 为独立足底电弧的参数行编号。

## 生成八个可复用的独立随机分量。
## [param rng] 本绘制器初始化时创建的固定种子随机源。
func _random_row(rng:RandomNumberGenerator)->PackedFloat32Array:
	var result:=PackedFloat32Array() # result：当前函数构造的随机参数行。
	for i in range(8):result.append(rng.randf()) # i 为一行中八个随机分量的编号。
	return result

## 沿实际身体锚点绘制背炉汇流、足底光晕和独立寿命电弧。
## [param batch] 本帧的加法几何累积器。
## [param t] 从震击开始累计的物理时间，单位秒。
## [param pts] 已形变并转换到战场世界坐标的身体锚点字典。
## [param unit] 预览像素换算到当前角色世界像素的比例。
func emit(batch:Object,t:float,pts:Dictionary,unit:float)->void:
	var q:=smoothstep(.25,7.4,t)*(1.-.88*smoothstep(8.18,8.37,t)) # q：当前蓄力曲线与释放包络相乘后的负荷。
	var h:=smoothstep(3.4,7.85,t) # h：蓄力后半段的足底过载增益。
	var foot:Vector2=(pts.ltoe+pts.lheel)*.5-Vector2(0.,10.*unit) # foot：当前实际足底中心的世界坐标。
	var heel:Vector2=pts.lankle;var core:Vector2=pts.core # heel：实际脚踝的世界坐标；core：胸部反应炉的世界坐标。
	var routes:Array=[ # routes：从两个背炉及胸炉到足底的世界坐标供能路线。
		PackedVector2Array([pts.ltank,pts.lshoulder_base,core,pts.hip,pts.lknee,heel,foot]),
		PackedVector2Array([pts.rtank,pts.tube,core,pts.hip,pts.lknee,heel,foot]),
		PackedVector2Array([core,pts.hip,pts.lthigh,pts.lknee,heel,foot])]
	for i in range(int(24.+q*170.)): # i 为沿身体供能路线移动的载流子编号。
		var r:PackedFloat32Array=_motes[i] # r：当前沿身体供能路线移动的载流子的固定随机参数行。
		var clock:=r[0]+t*(.19+q*.66)*(.62+.76*r[1]);var u:=fposmod(clock,1.) # clock：载流子的连续循环进度，其小数部分决定供能路径位置；u：当前载流子沿供能折线的归一化弧长位置。
		var gain:=(.2+.8*pow(u,.9))*q*(.45+.55*r[2])*(1.-.30*smoothstep(.8,1.,u)) # gain：当前图元由时间包络决定的发光强度。
		var a:=_sample(routes[i%3],maxf(0.,u-.045-q*.11));var b:=_sample(routes[i%3],u) # a：当前载流子尾端的实际供能路径采样位置；b：当前载流子头端的实际供能路径采样位置。
		if i%9==0:
			Bolt.draw(batch,a,b,311+i*431+int(clock)*791,gain*.8,(1.3+q)*unit,(4.+q*10.)*unit,false)
		else:
			var color:=GOLD if i%13==0 else WHITE # color：当前载流子的白热或金色颜色。
			batch.ribbon(a,b,0.,(.45+q*.60)*unit,Color(color,gain*.66))
	var anchors:Array[Vector2]=[pts.ltank,pts.rtank,core,pts.lknee,heel,foot] # anchors：需要局部光晕的身体世界坐标锚点集合。
	for i in range(anchors.size()): # i 为当前身体光晕锚点的编号。
		var g:=q*(.3+.7*float(i)/5.)*(.55+.45*pow(sin(t*(16.+i*3.)+i),2.)) # g：当前身体锚点的局部发光强度。
		g*=1.-.62*h if i<3 else 1.
		batch.glow(anchors[i],Vector2(12.+5.*q+3.*i,10.+6.*q)*unit*2.45,VIOLET,g*.8)
	batch.glow(foot,Vector2(36.+33.*h,19.+29.*h)*unit*2.45,VIOLET,q*q*(1.65-.58*h))
	batch.glow(foot,Vector2(12.+12.*h,8.+10.*h)*unit*2.45,WHITE,q*q*(.40-.24*h))
	for i in range(int(4.+22.*h)): # i 为当前独立足底放电通道编号。
		var r:PackedFloat32Array=_arcs[i];var life:=.075+.17*r[0];var cycle:=life+.055+.20*r[5] # r：当前独立放电通道初始化后固定的随机参数行；life：当前足底电弧的独立可见寿命，单位秒；cycle：独立足底放电的完整周期，单位秒。
		var clock:=(t+r[1]*.84)/cycle;var birth:=int(floor(clock));var age:=(clock-birth)*cycle # clock：当前独立电弧的连续周期编号，整数确定形态、小数确定寿命位置；birth：本条放电当前所属的整数周期编号；age：自当前足底电弧出生以来的物理时间，单位秒。
		if age>=life:continue
		var u:=age/life;var angle:=(r[2]+birth*.381966)*TAU+.18*sin(u*2.8+i) # u：当前图元在独立寿命内的归一化进度；angle：当前图元的释放方向，单位弧度。
		var reach:=(15.+79.*r[3]*h)*(.58+.42*pow(sin(birth*2.53+i),2.))*unit # reach：当前分叉电弧的最大世界空间伸展长度。
		var delta:=Vector2(cos(angle),sin(angle)*(.55+.36*r[4]))*reach # delta：足底到电弧目标的世界空间偏移。
		var destination:=foot+delta # destination：当前电弧末端的世界坐标。
		if t>=7.5 and i%5==0:destination=Vector2(foot.x+delta.x*1.3,(pts.rtoe.y+pts.rheel.y)*.5)
		var envelope:=pow(sin(PI*u),.46)*(.56+.44*pow(sin(i+birth*1.7),2.)) # envelope：当前放电寿命内的亮度起落包络。
		var start:=heel*(.20+.70*r[6])+foot*(.80-.70*r[6])+delta*.10 # start：胫甲向足底泄流的电弧世界起点。
		Bolt.draw(batch,start,destination,179+i*367+birth*719,h*envelope*.78,(1.25+h*2.1)*unit,(9.+21.*h)*unit,true)
	for i in range(3): # i 为三条额外胫甲长电弧的编号。
		var clock:=t*(1.3+.23*i)+i*.317;var u:=fposmod(clock,1.) # clock：额外胫甲长电弧的连续周期编号，整数决定本周期固定形态；u：额外胫甲长电弧的归一化周期位置。
		if h<=.20 or u>=.30:continue
		var power:=pow(sin(PI*u/.30),.60)*h # power：当前图元由时间包络决定的光强。
		var start:Vector2=pts.lknee*(.18+.21*i)+heel*(.82-.21*i) # start：胫甲向足底泄流的电弧世界起点。
		var destination:=foot+Vector2((-1. if i==0 else 1.)*(22.+i*13.),(-.5+i*.42)*20.)*unit # destination：当前电弧末端的世界坐标。
		Bolt.draw(batch,start,destination,8710+i*491+int(clock)*211,power*.92,(2.+h*1.8)*unit,22.*unit,true)

## 按累计弧长采样折线，保证载流子跨关节时速度连续。
## [param path] 按流动顺序排列的世界坐标折线。
## [param u] 整条折线的归一化弧长位置，内部限制到零至一。
func _sample(path:PackedVector2Array,u:float)->Vector2:
	var length:=0. # length：整条供能路线的总弧长，单位世界像素。
	for i in range(path.size()-1):length+=path[i].distance_to(path[i+1]) # i 为用于累计总弧长的路线段编号。
	var distance:=clampf(u,0.,1.)*length # distance：沿当前折线累计的采样距离。
	for i in range(path.size()-1): # i 为待采样位置所在的候选路线段编号。
		var d:=path[i].distance_to(path[i+1]) # d：当前两采样点之间的世界空间距离。
		if distance<=d:return path[i].lerp(path[i+1],distance/maxf(.001,d))
		distance-=d
	return path[-1]
