## 七联往复升降桥和两座九十度分度台。实战、观景及两套支承共用解析行程。
extends RefCounted

## 计步轮和种植盘的公共规格。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 承台的实际半宽、竖向尺度和半深。
const PLATE := Vector3(1.34,1.,.912)
## 托盘模型内的种植脚点。折叠中的画布、可交互四边形与梭刀用同一个三维坐标。
const FOOT := Vector3(0., Deck.FACE, .51)
## 接驳轨穿过托盘落座时的种植脚点，单位为米。
const BERTH := FOOT * PLATE
## 上下两组承台种植面之间的基础高差，单位米。每份配重行程正好 0.48 米。
const CLEARANCE := 3.36
## 一次升程沿塔壁爬行的距离，两分钟经过五层。
const STOREY := 37.5
## 每个工位停靠时刻对应的塔内标高相位。第一个停靠口位于十秒刻度处。
const LANDING := 10.
## 两轴在第十一拍换手。平移桥回到零位，星仪则在悬空的中转孔交接。
const CROSS := 11.
## 换相轮轴心。弧尺、拨杆和鼠标拾取共用一套米制尺寸。
const REGULATOR := Deck.CENTER+Vector3(-10.961,.0,.0)
## 拨杆中心到活动读数环的距离。弧尺与加工图中的 SELECT_RADIUS 一致。
const RADIUS := 1.482
## 读数环套住两枚定位销之一所需的完整行程时间，单位为战斗秒。
const THROW := .617
## 七条梁上的实际位姿，原始托盘编号在整个关卡内保持不变。
var frames: Array[Transform3D] = []
## 当前十五拍始发位置。
var source: Array[Vector2i] = []
## 锁止前指针选中的托盘。配合真实的两枚铆钉显示本轮行迹。
var tracked := -1
## 行齿轮和两枚井壁锁栓的共同拨杆。
var inverse := false
## 领主夺走换相拨杆。已经闭锁的托盘会走完原来的一拍。
var unbound := false
## 终钟已卸载。关闭下一次压齿，已出轨的承台沿当前齿序靠岸。
var restoring := false
## 刹车时刻所在的十五秒回转段。
var stopped_at := .0
## 离合器松开后实际走过的秒数。
var coast_time := .0
## 穿过报时层后，右侧四轮转向外侧承重齿轨。单位米，蜘蛛的接触平面也读这一行程。
var outrigger := .0
## 当前停靠段由领主指定偏齿，必须由七层分度轮接送。
var disrupted := false
## 在七个绝对齿位中抽取一处，整个换位周期只采样一次。
var deviation := 0
## 天井转入坠落的状态。与夺取控制分开，避免重排途中改向。
var plunge := false
## 轴上滑块的行程比例。允许在中途换向，两枚压靴始终对称。
var linkage := .0
## 插销从 II 轨到 V 轨的水平行程，零到一正好是一列。
var selector := .0
## 同一战斗时刻可能重复用于渲染和物理更新，累计行程只取时间差。
var sample_time := -1.
## 同秒的画面与碰撞读取同一解。压齿换向或乱流改写齿位时必须重算。
var _sampled_inverse := false
## 每次重新抽取齿位使旧运动解失效，保留同拍转段与观景倒放。
var _sampled := false
## 到达工位次数，首次采样时建立零号排列。
var turn := -1
## 开始传动前后的整数座序。
var docked := 0
## 从起升起算的本地秒拍。
var beat := .0
## 第一程沿竖列，第二程沿横行。两程依次进给。
var vertical := true
## 两程动作中保留屏幕投影与原生作战。
var sliding := false
## 当前轴凸轮离开零位的时间，单位秒。
var stroke := .0
## 由内到外的三对差速轮分别带动一、二、三格的进给量，元素零对应固定轴。
var traverse := PackedFloat32Array([.0,.0,.0,.0])
## 三对平衡梁各自张开量，0 为合轨，1 为上下层分开。
var lift := PackedFloat32Array([.0,.0,.0,.0])
## 机座处于交接高度，井壁上的固定蜗轮接管本层传动。
var engaged := .0
## 平移桥的承重副插入量。星仪的两副支承由各自的夹爪和接力行程控制。
var grip := .0
## 两道行程对应七孔棘轮上的两段分度。
var index_angle := .0
## 悬链真实升高的米数。非匀速，啮合时完全停住。
var altitude := .0
## 当前校时口。运输、炉前、炉后、两次星仪、钟室与两次主钟共八次进给。
var stop := 0
## 熔炉从底面收料，回送的短梁下潜。其余工位在上方接收短梁。
var underfeed := false
## 星仪层用相互垂直的两排分度轮接替平移桥。
var meridian := false
## 上一次进位后已经落在台上的月轮偏齿。第五站再拨逆相也不会抹掉已入齿的偏移。
var incoming := 0
## 第四站压入记忆棘轮的偏齿，用于过站时还原同一批地址。
var latched := 0
## 当前一组分度轮从零位起转的角度，按桥号从 -3 到 3 排列，单位弧度。
var arcs := PackedFloat32Array([.0,.0,.0,.0,.0,.0,.0])
## 分度轮在两个止点处的竖向孔距，单位米。两段交越时套筒会再伸长。
const PITCH := .684
## 两排导销在同一个交叉口交接的进度。零、满程分别锁在纵轴与横轴。
var handover := .0
## 每排销给出真实坡度。半轮结束先展平，再让直角侧叉咬住。
var folds := PackedFloat32Array([.0,.0,.0,.0,.0,.0,.0])
## 当前分度台抬到工作高度的比例。只有两次转动都已结束才会降平。
var depth := .0
## 井床下沉给回程架或子午轨道让出的深度。
var well := .0
## 当前开合最宽的桥跨，光照和运动音量据此取样。
var spread := .0
## 静止时的七阶盘面编号，八种置换各有七个横移位置。负数表示升降中，不能复用。
var resting_pose := -1

## 预留固定数量的承台和整数轴号。
func _init() -> void:
	frames.resize(Deck.COUNT)
	source.resize(Deck.COUNT)
	seek(.0)

## 将 [param point] 接到水平承座。刚性地基的尺寸不会因运动而变化。
static func flat(point: Vector2i) -> Transform3D:
	return Transform3D(Basis.from_scale(PLATE),Deck.rest(point))

## 五次凸轮曲线。两个端点的位置、速度和加速度均连续。[param t] 是起程比例。
static func cam(t: float) -> float:
	var u := clampf(t,.0,1.) # 超出有效区间时机构保持在止点。
	return u*u*u*(10.+u*(6.*u-15.))

## 吊具与齿条沿一段直线进给。起步与刹停各占 [param ramp]，中段匀速。
## [param t] 是名义时间比。积分后的速度曲线具有平缓的加速度边界。
static func haul(t: float, ramp: float) -> float:
	var d := clampf(minf(t,1.-t),.0,.5) # 用行程的镜像对称精确处理另一端。
	var u := d/ramp # 斜坡内的局部进度。
	var travel := ramp*u*u*u*(1.-.5*u) if d<ramp else d-ramp*.5 # 对三次平滑速度积分。
	var p := travel/(1.-ramp) # 保证有效行程为整数格。
	return 1.-p if t>.5 else p

## 用 [param time] 算悬链提升高度，前一站卸闩后驱动，接近下一站时制动。换轨时井壁与升降台相对静止。
static func climb(time: float) -> float:
	var run := time+.16 # 第 14.84 拍后承担下一次上行力。
	var base := floorf(run/Deck.PERIOD) # 已经走完的整段吊链。
	var path := haul(fposmod(run,Deck.PERIOD)/7.72,.216) # 第一段从运输层底座出发。
	if base==.0:
		return lerpf(STOREY-LANDING*2.5,STOREY,path)
	return (base+path)*STOREY

## 报时打断换档。距起动不足四拍时保留已向玩家预报的原路线。
func seize() -> void:
	if unbound:
		return
	restoring = false
	unbound = true
	if beat<Deck.OPEN-4.:
		_scatter()

## 致命一击让动力轴断开。用已经提交过的机位作为起点，不能从尚未到达的下一帧开始。
func disengage() -> void:
	restoring = true
	stopped_at = beat
	coast_time = .0
	tracked = -1

## [param delta] 为实际经过的秒数。托盘尚未出轨时收回插销，已离座时按原排列走完当前一轮。
## 返回同一回转段上的绝对机芯读数。值域距下轮仍有间隙，不会跨拍重抽编号。
func coast(delta: float) -> float:
	coast_time += delta
	var dock := maxf(stopped_at,Deck.PERIOD-.002) if stopped_at>=Deck.OPEN else minf(stopped_at+.451,6.121) # 机台水平时的机械止挡。
	var travel := dock-stopped_at # 预备下降途中断开传动时沿原凸轮退回。
	var duration := clampf(absf(travel)*1.314,.418,3.914) # 必须在闭眼和远钟重合之前停稳。
	var t := minf(coast_time/duration,1.) # 从终击开始计时。
	var slope := minf(1.49,duration/travel) if travel>.001 else .0 # 进给中保留初速度，逆向退销从静止启动。
	var mix := t*t*(3.-2.*t)+slope*t*(1.-t)*(1.-t) # 终点位置、速度同时连续。
	return turn*Deck.PERIOD+lerpf(stopped_at,dock,mix)

## 独立棘爪在抬臂途中断开，逆序收臂。已经击下的压头仍要走完卸压行程。
func ram_time() -> float:
	if not restoring:
		return beat
	if stopped_at>=Deck.STRIKE:
		return minf(15.651,stopped_at+coast_time)
	if stopped_at<.644:
		return minf(.68,stopped_at+coast_time)
	return maxf(.68,stopped_at-coast_time)

## 先取左右压臂，后取横轮的偏心齿。两者共同决定被压的进料格。
func _scatter() -> void:
	_sampled = false
	disrupted = true
	deviation = randi_range(-3,3)
	inverse = randf()<.5

## 从物理秒拍 [param time] 求出运动学状态。观景、慢放和实战用同一解析解。
func seek(time: float) -> void:
	if _sampled and sample_time == time and _sampled_inverse == inverse:
		return
	var elapsed := time-sample_time # 切换观景工位时直接就座，原地重绘不重复进给。
	if elapsed<.0 or elapsed>THROW:
		linkage = float(inverse)
	else:
		linkage = move_toward(linkage,float(inverse),elapsed/THROW)
	selector = cam(linkage)
	sample_time = time
	var now := floori(time/Deck.PERIOD) # 轴序只在本段起点改变。
	if now!=turn:
		if unbound:
			incoming = outgoing()
			if restoring:
				unbound = false
				disrupted = false
				plunge = false
				restoring = false
			else:
				_scatter()
		else:
			incoming = (latched if turn+1==now else int(inverse)) if posmod(now,8)==4 else 0
		turn = now
		tracked = -1
		for i: int in range(Deck.COUNT): # 座号直接由整数矩阵计算，无累计误差。
			source[i] = Deck.shift(Deck.at(i,turn),incoming)
	# 跨段的乱流可能刚刚重新选择压齿，记录实际用到的方向。
	_sampled_inverse = inverse
	_sampled = true
	beat = fposmod(time,Deck.PERIOD)
	stop = posmod(turn,8)
	meridian = disrupted or incoming!=0 or stop==3 or stop==4
	underfeed = not meridian and (stop==1 or stop==2)
	if stop==3:
		latched = int(inverse)
	var descent := 1.531 if underfeed else (2.167 if meridian else .0) # 七层承座都能伸到井床上方。
	well = descent*cam((beat-6.147)/1.517)*(1.-cam((beat-14.012)/.881))
	altitude = climb(time)
	docked = turn+int(beat>=Deck.CLOSE)
	vertical = beat<CROSS
	sliding = beat>=Deck.OPEN and beat<Deck.CLOSE
	stroke = beat-(Deck.OPEN if vertical else CROSS)
	engaged = cam((beat-7.12)/.68)*(1.-cam((beat-14.39)/.44))
	grip = cam((stroke+.821)/.712)*(1.-cam((stroke-2.784)/.211)) if vertical else cam(stroke/.183)*(1.-cam((stroke-2.913)/.339))
	spread = .0
	if meridian:
		_quadrants()
		return
	for k: int in range(1,4): # 三个槽口依次咬住。行程长的回程架先起，最迟交还。
		var lag := .102*((3-k) if underfeed else (k-1)) # 送料从外缘起，对时从近轴起。
		var start := (.018 if vertical else .19)+lag # 升起前桥脚先受力。换轴时留足锁榫接入的空行程。
		var end := (2.276 if vertical else 2.401)-lag # 落座后保留约半秒泄压。
		var open := cam((stroke-start)/.49) # 先清出下桥净空。
		var close := cam((stroke-end)/.488) # 梁端落回锁床。
		lift[k] = open*(1.-close)
		traverse[k] = haul((stroke-start-.504)/(end-start-.519),.268)
		spread = maxf(spread,lift[k])
	index_angle = ((.0 if vertical else 1.)+(traverse[1]+traverse[2]+traverse[3])/3.)*.5
	if _on_bearings():
		return
	for i: int in range(Deck.COUNT): # 长架进给，短架返程。
		var q := source[i] # 物理起座。
		var pivot := Deck.first(q) # 两架落地后换到新行。
		frames[i] = _ride(q,pivot) if vertical else _ride(pivot,Deck.next(q))


## 返回是否已落座。按本轮置换和实际偏齿识别相同盘面，仅复用刚体位置，手轮、计时和危险格照常取样。
func _on_bearings() -> bool:
	if sliding:
		resting_pose = -1
		return false
	var key := posmod(docked, 8) * Deck.SIDE + notch() + 3 # 八轮恢复原位，偏齿覆盖 -3 至 3。
	if resting_pose != key:
		resting_pose = key
		for i: int in Deck.COUNT: # 落点沿用换轨的真实终点，也支持观景镜头直接跳至闭锁时刻。
			var q := source[i] # 起座已包括上一轮偏齿。
			frames[i] = flat(destination(q) if beat >= Deck.CLOSE else q)
	return true

## 返回本轮落座的齿偏。日轨第四站对径，月轨多走一格；过日食后，下一站用同一个偏齿进料。
func outgoing() -> int:
	return deviation if disrupted else int(stop==3 and inverse)

## 当前占格使用的齿位。只有两次分度都落锁后攻击倍率和邻接才一同切换。
func notch() -> int:
	return outgoing() if beat>=Deck.CLOSE else incoming

## 纵向翻架把 [param q] 的进料高度转成新的行号。
func first(q: Vector2i) -> Vector2i:
	return Vector2i(q.x,Deck.residue(q.x+q.y-incoming))

## 取 [param q] 在当前换相方案下的最终位置，与两根分度轴上的刻度一致。
func destination(q: Vector2i) -> Vector2i:
	return Deck.shift(Deck.next(Deck.shift(q,-incoming)),outgoing())

## 求出实际进入 [param side] 侧压齿的进料地址。先退偏心齿再逆解两次错切。
func victim(side: int) -> Vector2i:
	var world := Deck.shift(Deck.anvil(side,inverse),-outgoing()) # 闩靴在绝对坐标中的落点。
	var x := Deck.residue(world.x-world.y) # A 的逆矩阵第一行。
	return Deck.shift(Vector2i(x,Deck.residue(world.y-x)),incoming)

## 判断 [param q] 在本次进给后是否恰好遇上两根止动闩。
func danger(q: Vector2i) -> bool:
	return not restoring and (q==victim(-1) or q==victim(1))

## 为 [param q] 求出保持当前档位时的下一圈停靠位置，含真实起点及随后八步，途中唯一的偏心站只在入座后生效。
func forecast(q: Vector2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = [q] # 先记住实际位置，允许第五站补偿尚未解除就再次切换档位。
	if unbound:
		points.append(destination(q))
		return points
	var base := Deck.shift(q,-incoming) # 去掉已经入齿的月轮相位。
	for n: int in range(1,9): # 逐个求整步，跨越主钟时直接接回运输层。
		base = Deck.next(base)
		points.append(Deck.shift(base,int((stop+n)%8==4 and inverse)))
	return points

## 第 [param lane] 根分度轮在 [param along_depth] 指定的轴上进给几齿。取模决定回程的一侧。
func teeth(lane: int, along_depth: bool) -> int:
	return Deck.residue(lane-incoming+(0 if along_depth else outgoing()))

## [param lane] 号轮由哪一端送过短架。[param along_depth] 区分纵轮与横轮。中央轮照样翻过七个高度。
func winding(lane: int, along_depth: bool) -> float:
	return -1. if teeth(lane,along_depth)>0 else 1.

## 第 [param lane] 根分度轮在 [param t] 秒处的转角绝对值。由中间轮依次把扭矩送向两端。
static func sweep(lane: int, t: float) -> float:
	var lag := absi(lane)*.069 # 三对止动销按固定节拍放行，最远端也在交接前停止。
	return haul((t-.514-lag)/(1.982-lag),.239)*PI*.5

## 两套正交分度轴。第一组把前后距离翻成高度，双齿条在静止的接点上交接，第二组再把高度翻成左右距离。
func _quadrants() -> void:
	grip = .0
	handover = cam((beat-10.489)/1.012)
	depth = cam((beat-8.)/.511)*(1.-cam((beat-13.502)/.498))
	spread = depth
	var ease := (1.-cam((beat-10.039)/.45)) if vertical else cam((beat-11.501)/.451) # 交叉架只在平面上接手。
	var pitch := Deck.STEP.y if vertical else Deck.STEP.x # 纵横测尺的实际节距。
	var mean := .0 # 所有分度轮累计到裙板公用的计步器。
	for lane: int in range(-3,4): # 七根分度轴各有自己的止点。
		arcs[lane+3] = sweep(lane,stroke)
		var c := cos(arcs[lane+3]) # 旋转后导销排的横向分量。
		var s := sin(arcs[lane+3]) # 对应的高度分量。
		var slope := winding(lane,vertical)*_spacing(c,s)*(c-s)/(pitch*(c+s)) # 分度盘上同一条斜线的两枚邻销之差。
		slope += .127*depth if vertical else .0
		folds[lane+3] = atan(slope)*ease*(.681 if vertical else 1.)
		mean += arcs[lane+3]
		if lane>0:
			traverse[lane] = arcs[lane+3]/(PI*.5)
			lift[lane] = depth
	index_angle = (.0 if vertical else .5)+mean/(7.*PI)
	if _on_bearings():
		return
	for i: int in range(Deck.COUNT): # 原来的石座全程保留，所以无需在交接时更换植株或攻击对象。
		var q := source[i] # 绝对起点，包括月轨上轮偏置。
		var elbow := first(q) # 两轴唯一共用的水平位置。
		var end := destination(q) # 月轨将这次偏齿落实到第二圈孔位。
		if beat>10.489 and beat<11.501:
			var a := -winding(q.x,true)*q.y # 纵轮转完后竖立的原始行号。
			var b := winding(elbow.y,false)*end.x # 下一轮所需的七级入孔高度。
			frames[i] = flat(elbow)
			frames[i].origin.y = PITCH*lerpf(a,b,handover)+sill(elbow.y*Deck.STEP.y)
		else:
			frames[i] = orbit(q.x,q.y,elbow.y) if vertical else orbit(elbow.y,elbow.x,end.x)

## [param c] 与 [param s] 为分度角的余弦和正弦。交越时撑开滑尺，正中上下排的高度差为 7×1.01/2 米。
func _spacing(c: float, s: float) -> float:
	return (PITCH+(1.01-PITCH)*2.*s*c)*depth

## 整个翻架压在朝后微倾的差动滑床上。[param z] 是相对台心的纵距，近侧提高到裙板以上。
func sill(z: float) -> float:
	return (.91+.127*z)*depth

## 计算 [param lane] 分度轮上一根销从 [param u] 到 [param v] 的真实坐标，也可传入两座之间的半格求共用梁心。
## 钟面在 (u, ±v) 放销，转过四分之一圈后变成 (v, ∓u)。剪式导尺按旋转后外框宽度收放，台边不会伸入另一架。
func orbit(lane: int, u: float, v: float) -> Transform3D:
	var angle := arcs[lane+3] # 轮上游标与这片托盘使用同一相角。
	var c := cos(angle) # 两根滑尺在横向的投影。
	var s := sin(angle) # 纵向尺在横向的投影。
	var reach := 1./(c+s) # 旋转正方形的包围盒宽度增加到原来的 cos θ + sin θ 倍。
	var distance := (u*c+v*s)*reach # 导销水平坐标。
	var level := winding(lane,vertical)*(v*c-u*s)*reach # 调平轴绕销转动，行程来自销位。
	var tilt := Basis(Vector3.LEFT if vertical else Vector3.BACK,folds[lane+3]) # 半程将齿轮角度传给托盘。
	var at := Vector2(lane,distance) if vertical else Vector2(distance,lane) # 两套驱动只差一个正交基。
	var position := Deck.CENTER+Vector3(at.x*Deck.STEP.x,level*_spacing(c,s)+sill(at.y*Deck.STEP.y),at.y*Deck.STEP.y) # 取真实机台标高。
	return Transform3D(tilt*Basis.from_scale(PLATE),position)

## 第 [param id] 座属于哪一组，由这根轴两端的整数孔位决定，离地前即可顶起支承。
func on_upper(id: int) -> bool:
	var q := source[id] # 该座的初始机位。
	var middle := first(q) # 第二组上桥从中间格接手。
	var step := (middle.y-q.y) if vertical else (destination(q).x-middle.x) # 行程超过三格的是回程梁。
	return step!=0 and (absi(step)>3)!=underfeed

## 第 [param id] 座的中心柱在换手期间平滑转交给第二副承夹，避免两次进给的回程侧相异时柱塞瞬跳。
func release(id: int) -> float:
	if not meridian or handover==.0 or handover==1.:
		return float(on_upper(id))
	var q := source[id] # 入料时的孔位。
	var joint := first(q) # 纵向翻架松开的位置。
	var before := absi(joint.y-q.y)>3 # 纵轮返程段。
	var after := absi(destination(q).x-joint.x)>3 # 横轮返程段。
	return lerpf(float(before),float(after),handover)

## 取 [param size] 格一组的梁高。[param returning] 指明回程架。两组座的竖向分量与水平分量均互为配重。
func height(size: int, returning: bool) -> float:
	var direction := -1. if underfeed else 1. # 炉前回程下潜，长梁在上面通过。
	return direction*float(Deck.SIDE-size if returning else -size)*CLEARANCE/float(Deck.SIDE)*lift[size]

## 一段 [param lane] 上 [param returning] 指定的刚性组合梁中心，装置和过桥用同一个整数行程。
func girder(lane: int, returning: bool) -> Vector3:
	var k := absi(lane) # 轴心不动。
	var weight := k-Deck.SIDE if returning else k # 长架与短架的水平位移相反。
	var distance := signi(lane)*weight*(traverse[k]-.5) # 零点取在行程中点。
	var coords := Vector2(lane,distance) if vertical else Vector2(distance,lane) # 横轴或纵轴中心。
	return Deck.CENTER+Vector3(coords.x*Deck.STEP.x,height(k,returning),coords.y*Deck.STEP.y)

## 上下两组刚性滑架从 [param origin] 交换至 [param target]。竖向完全错开之后才允许水平交越。
func _ride(origin: Vector2i, target: Vector2i) -> Transform3D:
	var size := absi(origin.x if vertical else origin.y) # 沿导轨进给的格数。
	if size==0:
		return flat(origin)
	var returning := (target-origin).length_squared()>9 # 超过半幅的长行程由短梁负责。
	var frame := flat(origin) # 轨道全程与种植面的局部坐标对齐。
	frame.origin = frame.origin.lerp(Deck.rest(target),traverse[size])
	frame.origin.y = height(size,returning)
	return frame

## 将连续的链长 [param metres] 换成每六十米一层的等距刻度，第一站位于运输层中间。
static func station_time(metres: float) -> float:
	return (metres-STOREY)/2.5+LANDING
