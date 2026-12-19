## 每枚光弹使用冻结的出生锚点和连续历史轨迹；战斗确认的首个接触点改为短暂的电浆火花。
extends RefCounted

## 预览像素到550像素角色空间的换算。
const INV_K:=1./.465
## 电浆主色。
const VIOLET:=Color(.73,.14,1.)
## 电浆高温内核颜色。
const WHITE:=Color(1.,.89,1.)
## 稀疏短叉的冷紫颜色。
const BLUE:=Color(.32,.18,1.)
## 命中火花的可见时长，单位动作秒。
const IMPACT_LIFETIME: float = 0.14
## 本帧实际可见的光弹数量。
var visible_count:=0
## 本帧活跃发射事件的有限索引表。
var _live:=PackedInt32Array()
## 按本动作发射事件索引保存命中；xy 是世界位置，z 是碰撞动作秒，w 是发现它的采样动作秒。
var _impacts: Dictionary[int, Vector4] = {}
## 本帧尚可见的命中火花索引，使用与发射事件相同的索引。
var _live_impacts := PackedInt32Array()
## 当前缓存对应的绝对技能时间。
var _sample_clock:=-INF
## 同帧供环境使用的最多12个反光采样。
var _reflection_points:=PackedVector3Array()

## [param shot_index] 标识战斗扫掠确认的光弹；[param world_position] 为首个接触点。
## [param impact_time] 为线段内碰撞时刻，[param sample_time] 为完成查询的动作时刻，单位均为秒。
## 此记录终止该弹的飞行与反光，直到本动作资源释放。
func record_impact(shot_index: int, impact_time: float, world_position: Vector2, sample_time: float) -> void:
	_impacts[shot_index] = Vector4(world_position.x, world_position.y, impact_time, sample_time)
	_sample_clock = -INF

## 从冻结的出生锚点采样存活弹体与有限反光点，不依赖绘制先后。
## [param events] 按出生时间排序的只读发射事件表。
## [param t] 过载倾泻动作的物理时间，单位秒。
func sample(events:RefCounted,t:float)->PackedVector3Array:
	visible_count=0;_live.clear();_live_impacts.clear();_reflection_points.clear();_sample_clock=t
	for i in range(events.shots.size()): # i 为按出生时间排序的发射事件索引。
		var row:Array=events.shots[i] # row：当前光弹的只读发射事件记录。
		var age:=t-float(row[0]) # age：自当前光弹出生以来的物理时间，单位秒。
		if age<0.:break
		if _impacts.has(i):
			if _impact_age(_impacts[i], t) < IMPACT_LIFETIME:
				_live_impacts.append(i)
			continue
		if age>1.15:continue
		var kind:=int(row[5]);var seed_value:=float(row[6]);var gain:=float(row[7]) # kind：光弹的主弹、细弹或重弹类别编号；seed_value：当前弹体固定的归一化摆动相位；gain：事件表中为本次发射固定的基础强度。
		var d:=Vector2(float(row[2]),float(row[3])).normalized();var n:=Vector2(-d.y,d.x) # d：当前弹道的单位前进方向；n：当前弹道的横向单位法线。
		var origin:=Vector2(float(row[8]),float(row[9]));var speed:=float(row[4]) # origin：本弹出生瞬间冻结的局部发射点；speed：弹体传播速度，单位角色局部像素每秒。
		var p:=_position(origin,d,n,speed,age,seed_value) # p：当前实际弹头的角色局部坐标。
		var length:=(25.+30.*seed_value+16.*float(kind==2))*(.9+.13*gain)*INV_K # length：当前弹体允许的最大尾迹长度，单位角色局部像素。
		var history:=length/speed;var tail:=_position(origin,d,n,speed,maxf(0.,age-history),seed_value) # history：尾迹回看出生后历史的时间跨度，单位秒；tail：沿连续历史轨迹计算的角色局部尾端位置。
		if maxf(p.x,tail.x)<-2600. or minf(p.y,tail.y)>400. or maxf(p.y,tail.y)<-1500.:continue
		visible_count+=1;_live.append(i)
		if _reflection_points.size()<12 and (i%4==0 or kind==2):_reflection_points.append(Vector3(p.x,p.y,gain))
	return _reflection_points

## 为存活事件构造原弹体和连续尾迹，同时在真实接触点绘制短暂火花。
## [param batch] 本帧的加法几何累积器。
## [param events] 含冻结发射锚点、弹道、速度及形态参数的事件表。
## [param t] 过载倾泻动作的物理时间，单位秒。
## [param world_to_local] 将冻结的世界接触点转换到当前绘制坐标，火花不跟随角色移动。
func draw(batch:RefCounted,events:RefCounted,t:float,world_to_local:Transform2D)->PackedVector3Array:
	if not is_equal_approx(_sample_clock,t):sample(events,t)
	for i in _live: # i 为本帧仍然存活并可见的事件索引。
		var row:Array=events.shots[i];var age:=t-float(row[0]) # row：当前光弹的只读发射事件记录；age：自当前光弹出生以来的物理时间，单位秒。
		var kind:=int(row[5]);var seed_value:=float(row[6]);var gain:=float(row[7]) # kind：光弹的主弹、细弹或重弹类别编号；seed_value：当前弹体固定的归一化摆动相位；gain：事件表中为本次发射固定的基础强度。
		var d:=Vector2(float(row[2]),float(row[3])).normalized();var n:=Vector2(-d.y,d.x) # d：当前弹道的单位前进方向；n：当前弹道的横向单位法线。
		var origin:=Vector2(float(row[8]),float(row[9]));var speed:=float(row[4]) # origin：本弹出生瞬间冻结的局部发射点；speed：弹体传播速度，单位角色局部像素每秒。
		var p:=_position(origin,d,n,speed,age,seed_value) # p：当前实际弹头的角色局部坐标。
		var length:=(25.+30.*seed_value+16.*float(kind==2))*(.9+.13*gain)*INV_K # length：当前弹体允许的最大尾迹长度，单位角色局部像素。
		var width:=(3. if kind==0 else 1.9 if kind==1 else 5.1)*gain*INV_K*(1.28 if kind!=1 else 1.16) # width：当前光弹的局部半宽。
		var history:=length/speed;var tail:=_position(origin,d,n,speed,maxf(0.,age-history),seed_value) # history：尾迹回看出生后历史的时间跨度，单位秒；tail：沿连续历史轨迹计算的角色局部尾端位置。
		var energy:=gain*(.85+.15*pow(sin(age*22.+seed_value*8.),2.)) # energy：固定弹体强度叠加轻微时间闪动后的瞬态光强。
		var previous:=tail # previous：上一个历史尾迹采样点。
		for j in range(1,5): # j 为尾迹四个连续历史段的末端编号。
			var u:=float(j)/4.;var v:=float(j-1)/4. # u：当前历史尾迹段末端的归一化位置；v：当前历史尾迹段首端的归一化位置。
			var current:=_position(origin,d,n,speed,maxf(0.,age-history*(1.-u)),seed_value) # current：当前尾迹段末端的连续历史轨迹采样位置，使用角色局部坐标。
			batch.ribbon(previous,current,width*.65*pow(v,.65),width*.65*pow(u,.65),Color(VIOLET,energy*pow(u,1.65)*.8))
			previous=current
		var body_length:=minf(length,maxf(0.,speed*age)) # body_length：按实际出生时间限制后的弹体长度。
		var tip:=p+d*width*1.25;var mid:=p-d*body_length*.21;var end:=p-d*body_length*.68 # tip：弹头前缘尖端的角色局部坐标；mid：弹壳后肩的角色局部坐标；end：弹壳后部渐尖位置的角色局部坐标。
		_ion_shell(batch,p,d,n,body_length,width,energy)
		batch.polygon(PackedVector2Array([tip,p+n*width,mid+n*width*.60,end,mid-n*width*.60,p-n*width]),Color(VIOLET,energy*1.13))
		batch.polygon(PackedVector2Array([tip,p+n*width*.50,p-d*body_length*.35,p-n*width*.50]),Color(WHITE,energy*1.32))
		if kind==2 or (kind==0 and i%7==0):
			var sign_y:=1. if i%2 else -1. # sign_y：当前不对称侧叉沿弹道法线偏移的方向。
			var fork:=p-d*length*.22+n*width*1.8*sign_y;var branch:=p-d*length*.64+n*width*.75*sign_y # fork：弹体侧叉的第一个折点；branch：弹体侧叉的末端渐隐折点。
			batch.ribbon(p,fork,1.2*INV_K,.7*INV_K,Color(BLUE,energy*.85))
			batch.ribbon(fork,branch,.7*INV_K,0.,Color(BLUE,energy*.65))
		batch.glow(p,Vector2(24.+width/INV_K,16.+width*.8/INV_K)*INV_K,VIOLET,energy*.22)
	for i: int in _live_impacts: # 只绘制在本帧可见的命中点。
		var impact: Vector4 = _impacts[i] # 世界接触位置、扫掠得到的动作秒数与登记时刻。
		var row: Array = events.shots[i] # 复用原弹方向和能量决定火花形状。
		var point: Vector2 = world_to_local * Vector2(impact.x, impact.y) # 供本画布提交的接触点坐标。
		var direction: Vector2 = Vector2(float(row[2]), float(row[3])).normalized() # 光弹撞上植物前的单位方向。
		_draw_impact(batch, point, direction, float(row[7]), _impact_age(impact, t) / IMPACT_LIFETIME)
	return _reflection_points

## 清空本动作的命中、事件采样缓存及反光点，不保留上一轮发射状态。
func reset()->void:
	_live.clear();_reflection_points.clear();_sample_clock=-INF;visible_count=0
	_impacts.clear();_live_impacts.clear()

## 用 [param impact] 的命中时刻计算 [param time] 下的火花年龄，单位动作秒。
## 低帧率时保留大部分可见时长，避免在首次绘制前耗尽整个火花。
func _impact_age(impact: Vector4, time: float) -> float:
	return maxf(0.0, time - maxf(impact.z, impact.w - IMPACT_LIFETIME * 0.25))

## 将 [param center] 处的紫色光晕和反向散开的白热火花加入 [param batch]。
## [param direction] 为入射单位方向，[param gain] 为本弹原始强度，[param progress] 为火花的 0～1 进度。
func _draw_impact(batch: RefCounted, center: Vector2, direction: Vector2, gain: float, progress: float) -> void:
	var energy: float = pow(1.0 - progress, 2.0) * gain # 散射范围逐渐扩大，亮度快速衰减。
	var radius: float = lerpf(7.0, 21.0, progress) * INV_K # 复用角色空间换算，保持火花只围绕接触点。
	batch.glow(center, Vector2.ONE * radius, VIOLET, energy * 0.8)
	for spark: int in range(3): # 三条短火花以反向为中心朝碰撞点外散开。
		var ray: Vector2 = -direction.rotated(float(spark - 1) * 0.95) # 向弹道后方扇形散开，不延续原先的飞行方向。
		var inner: Vector2 = center + ray * radius * progress * 0.52 # 火花尾端随传播从中心外移。
		var tip: Vector2 = center + ray * radius * (0.46 + progress * 0.48) # 本段的渐尖外缘。
		batch.ribbon(inner, tip, lerpf(1.9, 0.4, progress) * INV_K, 0.0, Color(WHITE, energy))

## 按真实出生后时间计算连续弹道，历史尾迹使用同一公式。
## [param origin] 出生瞬间冻结的角色局部发射点。
## [param d] 弹道的单位前进方向。
## [param n] 垂直于弹道的单位法线。
## [param speed] 传播速度，单位角色局部像素每秒。
## [param age] 弹体出生以来的物理时间，单位秒。
## [param seed_value] 该弹体固定的归一化摆动相位。
func _position(origin:Vector2,d:Vector2,n:Vector2,speed:float,age:float,seed_value:float)->Vector2:
	return origin+d*speed*age+n*sin(age*10.+seed_value*TAU)*minf(.17,maxf(age,0.))*4.2*INV_K

## 构造有方向的渐变电离壳，尾端透明且不越过出生点。
## [param batch] 本帧的加法几何累积器。
## [param p] 当前弹头的角色局部坐标。
## [param d] 弹道的单位前进方向。
## [param n] 弹道横向单位法线。
## [param length] 已经按出生时间限制的实际弹体长度。
## [param width] 当前弹头的局部半宽。
## [param gain] 该弹体当前的瞬态光强。
func _ion_shell(batch:RefCounted,p:Vector2,d:Vector2,n:Vector2,length:float,width:float,gain:float)->void:
	var vertices:=PackedVector2Array();var indices:=PackedInt32Array();var colors:=PackedColorArray() # vertices：当前批次的几何顶点缓冲；indices：当前批次的三角形顶点索引；colors：当前批次的逐顶点颜色与透明度。
	var stations:=[Vector3(.03,.08,.15),Vector3(-.08,1.,1.),Vector3(-.35,.72,.65),Vector3(-.9,0.,0.)] # stations：电离壳各纵向站点的位置、半宽比例和衰减参数。
	var cross:=[-1.,-.6,-.28,0.,.28,.6,1.];var alpha:=[0.,.055,.22,.42,.22,.055,0.] # cross：从电离鞘横截面一侧到另一侧的归一化采样位置；alpha：各横截面采样对应的透明度权重。
	for i in range(stations.size()): # i 为电离壳沿弹道的纵向截面编号。
		var station:Vector3=stations[i];var center:=p+d*length*station.x # station：当前电离壳纵向站点的三项参数；center：当前电离壳截面的弹道局部坐标。
		for j in range(cross.size()): # j 为当前光壳横截面的透明度采样编号。
			vertices.append(center+n*width*2.8*station.y*cross[j])
			colors.append(Color(VIOLET,gain*station.z*alpha[j]))
			if i>0 and j>0:
				var b:=i*cross.size()+j;var a:=b-cross.size() # b：当前纵向截面的顶点索引；a：上一纵向截面对应的顶点索引。
				indices.append_array(PackedInt32Array([a-1,b-1,a,a,b-1,b]))
	batch.triangles(vertices,indices,colors)
