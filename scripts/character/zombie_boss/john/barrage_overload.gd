## 自击雷落到四个真实背炉或肩部锚点，再向躯体与右脚泄流；寿命内主路径固定。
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
## 自击雷可以命中的实体锚点。
const TARGETS:=["ltank","rtank","lshoulder","rshoulder"]
## 受击后在躯体传导的顺序。
const CIRCUIT:=["core","tube","rshoulder_base","lshoulder_base","rwrist","lwrist"]

## 让自击雷落到实体锚点，再沿躯体与右脚泄流，主路径在寿命内固定。
## [param batch] 本帧的加法几何累积器。
## [param t] 过载倾泻动作的物理时间，单位秒。
## [param points] 实际形变后的角色局部坐标锚点。
## [param events] 只读的自击雷事件表及相关时间曲线。
## [param sky_y] 换算到角色局部坐标的画面外起雷高度。
static func draw(batch:RefCounted,t:float,points:Dictionary,events:RefCounted,sky_y:float)->void:
	for row:Array in events.strikes: # row 为一个含出生时刻、目标、强度、偏移、种子和寿命的自击雷事件。
		var age:=t-float(row[0]);var life:=float(row[5]) # age：自当前自击雷出生以来的物理时间，单位秒；life：当前自击雷的独立可见寿命，单位秒。
		if age<0. or age>=life:continue
		var gain:=float(row[2]);var seed_value:=int(row[4]) # gain：事件表中为本次自击雷固定的基础强度；seed_value：当前事件固定的形态种子。
		var end:Vector2=points[TARGETS[int(row[1])]] # end：当前放电目标的角色局部坐标。
		var start:=Vector2(end.x+float(row[3])*K,sky_y) # start：画面外自击雷起点的角色局部坐标。
		var energy:=(1.-exp(-age*150.))*exp(-age*10.)*(1.-Schedule.phase(age,life*.77,life))*gain # energy：当前事件经过寿命包络后的瞬态光强。
		if age<.065:energy+=gain*.55*(1.-Schedule.phase(age,.018,.065))
		# 主通道单独补足批准版的宽电离鞘；共享绘制器仍保留细暗分支。
		var spine:=Bolt.make_path(start,end,seed_value,(42.+18.*gain)*K) # spine：本次自击雷由固定种子构造的角色局部中心折线。
		_ion_sheath(batch,spine,seed_value,energy,(16.+7.*gain)*K)
		Bolt.draw(batch,start,end,seed_value,energy*1.06,(3.8+1.9*gain)*K,(42.+18.*gain)*K,true)
		for j in range(CIRCUIT.size()): # j 为自击后躯体传导目标的顺序编号。
			var delay:=.012+j*.009 # delay：从自击时刻到当前身体传导目标的延迟，单位秒。
			if age<delay:continue
			var k:=energy*exp(-(age-delay)*7.)*(.75-.06*j) # k：当前身体传导支路的衰减光强。
			Bolt.draw(batch,end,points[CIRCUIT[j]],seed_value+271+j*211,k,(1.4+gain*.9)*K,(13.+10.*gain)*K,true)
		batch.glow(end,Vector2(210.,171.)*K,VIOLET,energy*.80)
		batch.glow(end,Vector2(72.,51.)*K,WHITE,energy*.8)
		var foot:Vector2=(Vector2(points["rtoe"])+Vector2(points["rheel"]))* .5 # foot：实际右脚接触中心的角色局部坐标。
		for j in range(3): # j 为右脚向钢板泄流的支路编号。
			var v:=Vector2((-1. if j<2 else 1.)*(40.+j*31.),8.+5.*j)*K # v：从右脚接触点向钢板泄流的角色局部偏移。
			Bolt.draw(batch,foot,foot+v,seed_value+197*j+114,energy*.39,1.5*K,15.*K,true)
	if t>=Schedule.FIRE and t<Schedule.STOP+.1:
		var q:=Schedule.phase(t,Schedule.FIRE,Schedule.STOP) # q：连续射击阶段的归一化时间进度。
		batch.glow(Vector2(points["rtank"])+Vector2(0.,-50.)*K,Vector2(300.,150.)*K,VIOLET,(.08+.1*q)*(.4+.6*pow(sin(t*13.),2.)))

## 沿同一主路径添加渐变电离鞘，保留共享绘制器的细暗分支。
## [param batch] 本帧的加法几何累积器。
## [param path] 原主雷的稳定中心折线，使用角色局部坐标。
## [param seed_value] 当前雷击的固定种子，仅决定本次粗细相位。
## [param gain] 经过真实寿命包络计算的当前电离强度。
## [param width] 主通道光鞘的基准外半径，单位角色局部像素。
static func _ion_sheath(batch:RefCounted,path:PackedVector2Array,seed_value:int,gain:float,width:float)->void:
	if path.size()<2 or gain<.012:return
	var vertices:=PackedVector2Array();var indices:=PackedInt32Array();var colors:=PackedColorArray() # vertices：当前批次的几何顶点缓冲；indices：当前批次的三角形顶点索引；colors：当前批次的逐顶点颜色与透明度。
	var cross:=[-1.,-.70,-.36,-.15,0.,.15,.36,.70,1.] # cross：从电离鞘横截面一侧到另一侧的归一化采样位置。
	var alpha:=[0.,.035,.22,.56,.85,.56,.22,.035,0.] # alpha：各横截面采样对应的透明度权重。
	var phase:=float(posmod(seed_value,997))*.006302 # phase：本次雷击固定的粗细扰动相位。
	for i in range(path.size()): # i 为主雷稳定折线上的节点编号。
		var u:=float(i)/float(path.size()-1) # u：主雷中心折线节点的归一化索引。
		var direction:=path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)] # direction：主雷中心折线相邻节点构成的局部切向差向量。
		var normal:=Vector2(-direction.y,direction.x).normalized() # normal：垂直于当前中心路径的单位法线。
		var radius:=width*(.66+.34*pow(sin(u*8.+phase),2.))*(.72+.28*sin(PI*u)) # radius：主雷当前截面的局部外半径。
		for j in range(cross.size()): # j 为电离鞘横截面的采样编号。
			vertices.append(path[i]+normal*radius*cross[j])
			var hot:=pow(maxf(0.,1.-absf(cross[j])/.55),1.3) # hot：该截面从冷紫包层向白热中心过渡的比例。
			var tint:=Color(.54,.10,1.).lerp(WHITE,hot) # tint：当前顶点的颜色与透明度。
			tint.a=gain*alpha[j];colors.append(tint)
			if i>0 and j>0:
				var b:=i*cross.size()+j;var a:=b-cross.size() # b：当前纵向截面的顶点索引；a：上一纵向截面对应的顶点索引。
				indices.append_array(PackedInt32Array([a-1,b-1,a,a,b-1,b]))
	batch.triangles(vertices,indices,colors)
