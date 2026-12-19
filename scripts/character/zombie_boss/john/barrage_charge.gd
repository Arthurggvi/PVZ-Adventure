## 过载供能沿真实手臂汇入双掌；独立载流子与电弧采用固定随机参数。
extends RefCounted

## 确定性分形放电绘制器。
const Bolt:=preload("res://scripts/character/zombie_boss/john/procedural_bolt.gd")
## 已批准演出的秒制时间轴。
const Schedule:=preload("res://scripts/character/zombie_boss/john/barrage_schedule.gd")
## 预览像素到550像素角色空间的换算。
const K:=1./.465
## 电浆主色。
const VIOLET:=Color(.73,.14,1.)
## 电浆高温内核颜色。
const WHITE:=Color(1.,.89,1.)
## 少量机械载流子的暖色。
const GOLD:=Color(1.,.55,.15)
## 初始化后复用的载流子与泄压粒子参数。
var _motes:Array[PackedFloat32Array]=[]
## 初始化后复用的独立放电参数。
var _arcs:Array[PackedFloat32Array]=[]

## 初始化左右掌共用的固定载流子和独立电弧参数。
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=9271 # rng：本绘制器初始化时创建的固定种子随机源。
	for i in range(140): # i 为载流子参数行编号。
		var row:=PackedFloat32Array() # row：正在初始化的独立随机参数行。
		for _j in range(8):row.append(rng.randf()) # _j 为载流子八个随机分量的编号。
		_motes.append(row)
	for i in range(37): # i 为独立电弧参数行编号。
		var row:=PackedFloat32Array() # row：正在初始化的独立随机参数行。
		for _j in range(9):row.append(rng.randf()) # _j 为电弧九个随机分量的编号。
		_arcs.append(row)

## 沿真实手臂锚点输送能量，绘制局部受控的掌口光晕与喷流。
## [param batch] 本帧的加法几何累积器。
## [param t] 过载倾泻动作的物理时间，单位秒。
## [param points] 实际形变后的角色局部坐标锚点，以 550 像素体高为基准。
## [param events] 批准时间轴及按真实发射事件计算的掌口脉冲。
func draw(batch:RefCounted,t:float,points:Dictionary,events:RefCounted)->void:
	var q:=Schedule.charge(t)*Schedule.phase(t,Schedule.START,2.)*(1.-Schedule.phase(t,Schedule.STOP,Schedule.STOP+.6)) # q：当前蓄力曲线与释放包络相乘后的负荷。
	if q<.005:return
	var fire:=Schedule.phase(t,Schedule.FIRE-.06,Schedule.FIRE+.12)*(1.-Schedule.phase(t,Schedule.STOP,Schedule.STOP+.25)) # fire：仅连续发射阶段启用的短喷流强度包络。
	for side in range(2): # side 为当前供能的左右手索引。
		var s:="l" if side==0 else "r" # s：当前左右手分组的锚点名前缀。
		var palm:Vector2=points[s+"hand"]+Vector2(-5.,-2.)*K # palm：当前手掌的角色局部发射位置。
		var route:=PackedVector2Array([points[s+"tank"],points[s+"shoulder_base"],points["core"],points[s+"upper"],points[s+"wrist"],palm]) # route：从背炉经真实手臂锚点到手掌的局部坐标路线。
		var q1:=q*(.5+.5*pow(sin(t*2.1+side),2.)) # q1：当前手臂相位不同的供能脉冲强度。
		for i in range(int(14.+q*52.)): # i 为当前供能路线中的载流子编号。
			var r:=_motes[i] # r：当前沿身体供能路线移动的载流子的固定随机参数行。
			var u:=fposmod(r[0]+t*(.27+q*.55)*(.5+r[1]*.8)+side*.21,1.) # u：当前载流子沿供能折线的归一化弧长位置。
			var gain:=q*(.28+.72*u)*(.50+.50*r[2]) # gain：当前图元由时间包络决定的发光强度。
			var a:=_path(route,maxf(0.,u-.05-q*.045));var b:=_path(route,u) # a：当前载流子尾端的实际供能路径采样位置；b：当前载流子头端的实际供能路径采样位置。
			if i%12==0:Bolt.draw(batch,a,b,side*1931+i*131+int(t*4.+r[0])*73,gain*.46,(1.1+q)*K,(7.+q*7.)*K,false)
			else:batch.ribbon(a,b,.25*K,(.5+q*.43)*K,Color(GOLD if i%17==0 else WHITE,gain*.74))
		for j in range(route.size()): # j 为路线中需要局部发光的实体锚点编号。
			batch.glow(route[j],Vector2(33.+q*14.,25.+q*14.)*K,VIOLET,q1*(.18+.06*j)*(1. if j>2 else .72)*.88)
		for i in range(int(3.+q*7.)): # i 为当前掌口独立放电通道编号。
			var r:=_arcs[i];var life:=.095+.14*r[0];var period:=life+.08+.13*r[5] # r：当前独立放电通道初始化后固定的随机参数行；life：当前掌口电弧的独立可见寿命，单位秒；period：掌口电弧的独立重复周期，单位秒。
			var clock:=(t+r[1]+side*.08)/period;var birth:=int(clock);var age:=(clock-birth)*period # clock：当前独立电弧的连续周期编号，整数确定形态、小数确定寿命位置；birth：本条放电当前所属的整数周期编号；age：自当前掌口电弧出生以来的物理时间，单位秒。
			if age>life:continue
			var u:=age/life;var angle:=TAU*(r[2]+birth*.382) # u：当前图元在独立寿命内的归一化进度；angle：当前图元的释放方向，单位弧度。
			var end:=palm+Vector2.from_angle(angle)*(12.+q*(16.+40.*r[3]))*K # end：当前放电目标的角色局部坐标。
			var start:Vector2=palm+(Vector2(points[s+"wrist"])-palm)*r[4]*.5 # start：掌口电弧在手掌与手腕之间的局部起点。
			Bolt.draw(batch,start,end,side*919+birth*731+i*241,q*pow(sin(PI*u),.6)*.48,(1.+q*.95)*K,(8.+q*13.)*K,true)
		var pulse:=minf(1.5,events.palm(t,side)*.8) # pulse：当前手掌的真实齐射事件叠加强度。
		var strength:=q*q*(.38+.18*pow(sin(t*22.+side),2.))+fire*pulse*.52 # strength：掌口局部柔光经过叠加前的强度。
		strength/=1.+.65*maxf(0.,strength-.65) # 局部软拐点限制重叠过曝，不降低连续发射的弹量。
		var muzzle:=palm+Vector2(-9.,-1.)*K # muzzle：向射击方向略前置的局部掌口光晕中心。
		batch.glow(muzzle,Vector2(49.+q*33.,32.+q*19.)*K,VIOLET,strength*.66)
		batch.glow(muzzle,Vector2(18.+q*12.,11.+q*10.)*K,WHITE,strength*.44)
		if fire>0. and pulse>.08:_jet(batch,t,palm,side,pulse)

## 绘制每组齐射留下的短促非对称压力喷流。
## [param batch] 本帧的加法几何累积器。
## [param t] 过载倾泻动作的物理时间，单位秒。
## [param palm] 当前手掌的局部发射位置。
## [param side] 左右手索引：零为左手，一为右手。
## [param pulse] 该手当前真实发射事件叠加后的强度。
func _jet(batch:RefCounted,t:float,palm:Vector2,side:int,pulse:float)->void:
	for j in range(4+int(pulse*3.)): # j 为这一轮掌口压力喷流的编号。
		var r:=_motes[(j+side*13)%_motes.size()] # r：当前掌口短喷流的固定随机参数行。
		var age:=fposmod(t*(9.+r[4]*7.)+r[0],1.);var envelope:=pow(sin(PI*age),.65)*pulse # age：当前短喷流周期内的归一化进度，范围零至一；envelope：当前短喷流归一化周期的亮度起落包络。
		var start:=palm+Vector2(-4.,(r[1]-.5)*14.)*K # start：当前短喷流根部的角色局部坐标。
		var tip:=start+Vector2(-25.-48.*age*r[2],(r[3]-.5)*36.*age)*K # tip：当前短喷流的角色局部尖端位置。
		var normal:=Vector2(0.,2.+6.*r[5])*(1.-age)*K # normal：当前短喷流根部的局部半宽向量，不是单位法线。
		batch.polygon(PackedVector2Array([start+normal,start-normal,tip]),Color(VIOLET,envelope*.64))
		batch.polygon(PackedVector2Array([start+normal*.32,start-normal*.32,tip]),Color(WHITE,envelope*.60))

## 按累计弧长采样供能路线，避免在关节处改变流速。
## [param points] 按供能顺序排列的角色局部坐标折线。
## [param u] 整条供能路径的归一化弧长位置。
func _path(points:PackedVector2Array,u:float)->Vector2:
	var total:=0. # total：供能路线的总弧长，单位角色局部像素。
	for i in range(points.size()-1):total+=points[i].distance_to(points[i+1]) # i 为累计供能路径总长度的路线段编号。
	var distance:=clampf(u,0.,1.)*total # distance：沿当前折线累计的采样距离。
	for i in range(points.size()-1): # i 为寻找归一化采样点的候选路线段编号。
		var span:=points[i].distance_to(points[i+1]) # span：当前供能路线段的局部像素长度。
		if distance<=span:return points[i].lerp(points[i+1],distance/maxf(.001,span))
		distance-=span
	return points[-1]

## 截止后绘制衰减排气和短暂残余泄流。
## [param batch] 本帧的加法几何累积器。
## [param t] 过载倾泻动作的物理时间，单位秒。
## [param points] 实际形变后的角色局部坐标锚点。
func residual(batch:RefCounted,t:float,points:Dictionary)->void:
	var a:=t-Schedule.STOP # a：自连续射击截止以来的时间，单位秒。
	if a<=0. or a>=2.65:return
	for i in range(65): # i 为截止后排气粒子的固定编号。
		var r:=_motes[i];var age:=a-r[0]*.42;var life:=.45+1.75*r[1] # r：当前排气粒子的固定随机参数行；age：自当前排气粒子出生以来的物理时间，单位秒；life：当前排气粒子的独立可见寿命，单位秒。
		if age<0. or age>life:continue
		var u:=age/life;var start:Vector2=points["ltank" if i%2 else "rtank"] # u：当前图元在独立寿命内的归一化进度；start：当前排气起点的背炉局部坐标。
		var p:=start+Vector2((r[2]-.5)*65.*age+30.*age,-age*(27.+50.*r[3]))*K # p：当前排气粒子的角色局部坐标。
		batch.glow(p,Vector2(30.+39.*u,18.+36.*u)*K,Color(.56,.42,.62),.10*sin(PI*u)*exp(-a*.8))
	if a>=.75:return
	for i in range(3): # i 为截止后残余泄流电弧的编号。
		var energy:=exp(-a*5.)*pow(sin(a*19.+i),2.) # energy：射击截止后沿身体泄流的指数衰减光强。
		Bolt.draw(batch,points["core"],points["ltank" if i%2 else "rtank"],443+i*127+int(a*9.)*53,energy*.35,1.6*K,19.*K,true)
