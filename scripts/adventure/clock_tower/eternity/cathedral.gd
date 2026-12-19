## 从塔内卷扬进入夜祷室。尖塔在导轨上交错，中央花窗随吊钟同行，失去悬挂后沿竖井向下俯拍。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 远景工艺层，铜轮和运输仍然在花窗背后工作。
const Hall := preload("res://scripts/adventure/clock_tower/foundry.gd")
## 近场板面和悬索的材质。
const Carriage := preload("res://scripts/adventure/clock_tower/carriage.gd")
## 两副留在承台后肩的夹爪。
const Shackle := preload("res://scripts/adventure/clock_tower/eternity/shackle.gd")
## 吊耳展开到交战宽度后装上牙嵌，不增加普通层的绘制。
var lock: Shackle
## 螺旋井的节距，管线在每段末端与下一段相接。
const SECTION := 23.66
## 十三根肋柱，每八节绕到相邻一根。对应 cathedral.py 的 winding。
const PITCH := TAU/104.
## 主、从齿轮取同一缩比，外齿尖在螺旋支架内侧。
const MODULE_SCALE := 1.604
## 交替经过采光室与暗室，两对拱室共用一个授时盘。
const REPEAT := 4
## 截面最小通径 13.52 米。无限远的射线斜率约为 0.094，大于井底时标外缘的 0.090。
const HORIZON := 144.
## 钟廊上最后两级齿盘。踏空后原来的刻度轮沿井壁向上掠过。
const Gate := preload("res://scripts/adventure/clock_tower/eternity/archivolt.gd")
## 主钟上环套的两级从动冠。
var coronet: Gate
## 井下的时标盘、背后的从动轮和滚珠轴座。每层只安装一个共用支点。
var dials: Array[MeshInstance3D] = []
## 每组在同一支架内转动的十三只二十四齿小轮。
var followers: Array[MultiMesh] = []
## 一次掠过越过的钟廊时长，保持天象和摄影机处于同一拍。
var skipped := .0
## 原有五层井壁，切换时原路恢复。
var hall: Hall
## 远景摄影机。
var camera: Camera3D
## 悬挂的花窗、渐开线分度盘和小钟。
var apse: Node3D
## 失压后开放的竖井。
var tunnel: Node3D
## 月相曲面的局部着色器。
var sky := ShaderMaterial.new()
## 真实的十三瓣花窗。
var rose: MeshInstance3D
## 轮内交错的经纬圈和指针。
var clocks: Array[Node3D] = []
## 领主入场时往两侧张开的音管。
var bells: Array[Node3D] = []
## 钟塔错层移动，不跟随玩家镜头。
var spires: Array[Node3D] = []
## 井筒轴线上的封闭折返段。
var rings: Array[Node3D] = []
## 井心与花窗各自的星体。
var eye: MeshInstance3D
## 井底实物时门与架在其上的两根逆行悬针。中央留空，最后一次合针时日面仍可见。
var noon: Node3D
## 读秒从外缘指向日心，长针走六十格，短针反向走十三格。
var solar_hands: Array[MeshInstance3D] = []
## 末端时门用专门的逆光，和前面不断通过镜头的分度尺分开曝光。
var terminus := ShaderMaterial.new()
## 沿井壁螺旋上升的破片与脱落轮。
var stars: Array[Node3D] = []
## 进入噩梦的时刻。
var first := .0
## 领主激活时刻，负数表示尚未降临。
var lord := -1.
## 倒置后的首个战斗时刻，负数表示仍在上行。
var failure := -1.
## 终祷启动后，时间机械用最后两振滑行到停摆。牌和植物仍然走战斗时钟。
var absolution := -1.
## 噩梦、领主、倒置、重力冲击。所有材质读取同一组进度。
var weather := Vector4.ZERO
## 最近一次技能点火的时刻。
var strike_at := -100.
## 同一簇碎石的余震小于穹顶断裂，不再给所有动作同一份远景滚转。
var impact := 1.
## 左、右两列悬钟真正受击的舞台秒。各自的摆程独立衰减。
var chimes := Vector2(-100.,-100.)
## 表针借走的秒数。只改机芯示数，升降台、重力与视觉追踪沿原来的物理时间继续。
var borrowed := .0
## 再次中断时，旧行程走到的位置。
var previous := .0
## 多次回拨累积到最后一齿。短时间重入不跳过还没有显示的齿。
var due := .0
## 最近一次回拨生效的演出秒。
var turning := -100.
## 失重后的井中累计下坠距离。
var metres := .0
## 拱窗相位和透光率。机台的所有受光面共用这组参数。
var window := Vector2.ZERO
## 上一次进给的整齿序号，使用波数去重，避免把材质浮点舍入当作下一次进给。
var last_wave := 0
## 花窗的两个天体从外切走到同心。横分量是已遮面积，纵分量是以直径为单位的圆心间距。
var phase_to := Vector2(0.,1.)
## 上一齿真正走到的位置。重入以当前可见月相为起点。
var phase_from := Vector2(0.,1.)
## 机芯推进一齿的起拍。秒针落锁时，恰好再遮掉全盘六十分之一。
var phase_at := -100.

## [param when] 是演出秒。两个等径圆相隔一个直径时完全错开，相隔零时全食。
func _transit(when: float) -> Vector2:
	return phase_from.lerp(phase_to,smoothstep(.0,1.,when-phase_at))

## [param count] 是噩梦已登场波数，[param total] 是此阶段总波数，[param when] 为演出秒。
## 每次只在新波落齿时反求相交圆心距，持续时间和每波出怪数量均不影响月相。
func advance_shadow(count: int,total: int,when: float) -> void:
	if total<=0 or count<=last_wave or lord>=.0:
		return
	var shade := clampf(float(count)/float(total),.0,1.) # 已经被暗星挡住的正面面积比例。
	last_wave = count
	var low := .0 # 弦越短，两圆越接近外切，露出的亮面越大。
	var high := 1. # 以一个直径作为最大圆心距。
	for i: int in range(18): # 十八次二分后远小于一个成像像素。
		var u := (low+high)*.5 # 以半径为单位的半个圆心距。
		var covered := 2.*(acos(u)-u*sqrt(1.-u*u))/PI # 两个弓形各取扇形减三角形。
		if covered>shade:
			low = u
		else:
			high = u
	phase_from = _transit(when)
	phase_at = when
	phase_to = Vector2(shade,.0 if shade>=1. else (low+high)*.5)

## 从 [param when] 开始把表针向后拨三秒。末齿在录音里 957 毫秒的位置落锁。
func turn_back(when: float) -> void:
	previous = borrowed
	due += 3.
	turning = when

## [param source] 为既有井壁，[param lens] 为同一个远镜，[param when] 为当前实景秒。
func _init(source: Hall,lens: Camera3D,when: float) -> void:
	super(source.pivot)
	hall = source
	camera = lens
	first = when
	sky.shader = preload("res://shaders/adventure/clock_tower/syzygy.gdshader")
	surface.set_shader_parameter("night",1.)
	surface.set_shader_parameter("sanctum",true)
	root.name = "Vespers"
	apse = axis(root,Vector3(.0,.0,-46.))
	coronet = Gate.new(apse,2,false)
	coronet.root.visible = false
	rose = put(apse,"rosette")
	_disc(apse,Vector3(.0,.0,-.779),13.779)
	for i: int in range(2): # 环心外径不相同，快轮的斜轴藏在后面。
		clocks.append(put(apse,"nimbus" if i==0 else "thirteen",Vector3(.0,.0,.711+i*.226)))
	for i: int in range(3): # 三根针都从偏心月球的轴帽出发。
		clocks.append(put(apse,"hourhand",Vector3(.0,.0,1.146+i*.289),Basis.IDENTITY,[2.169,3.311,3.694][i]))
	put(apse,"ratchet",Vector3(.0,.0,2.01),Basis.IDENTITY,2.213)
	for side: int in [-1,1]: # 两座相距不同的承重尖塔凸出花窗前景。
		put(apse,"jamb",Vector3(.0,.0,1.8),Basis.from_scale(Vector3(side,1.,1.)),1.723)
		for j: int in range(3): # 一高一低的小钟，每三次摆过近侧会遇到新的长针。
			var hanger := axis(apse,Vector3(side*(13.45+j*3.262),15.263,5.414-j*2.019)) # 长轴只在吊钩处转动。
			bells.append(hanger)
			var length := 13.45-3.216*(j%2)+.771*side # 不同摆长有不同相位。
			hall.link(hanger,"gold_rod",Vector3.ZERO,Vector3.DOWN*length,.111)
			put(hanger,"vesper",Vector3.DOWN*(length+1.456),UP,.693+.108*j)
		for j: int in range(4): # 在相邻段的柱帽处折返，镜头内不发生跳变。
			var bay := axis(root,Vector3(side*14.418,.0,-27.8),Basis(Vector3.UP,-.169*side)) # 近景的管风琴与远侧尖塔形成两组视差。
			spires.append(bay)
			put(bay,"chantry")
			put(bay,"gothic",Vector3(-side*6.011,.09,-10.8),Basis(Vector3.BACK,PI*float((j+int(side>0))%2)),.757)
			put(bay,"gothic",Vector3(side*8.441,3.77,-16.21),Basis(Vector3.BACK,PI*float(j%2)),1.282)
			put(bay,"vesper",Vector3(-side*3.993,7.18,-.761),UP,.642)
	tunnel = axis(root,Vector3(0.,0.,-27.))
	tunnel.visible = false
	eye = _disc(tunnel,Vector3(0.,-269.,.0),76.)
	eye.basis = UP
	noon = axis(tunnel,Vector3(.0,-252.,.0),UP)
	terminus.shader = coronet.surface.shader
	terminus.set_shader_parameter("outer",true)
	terminus.set_shader_parameter("terminal",true)
	put(noon,"epoch",Vector3.ZERO,Basis.IDENTITY,1.867).material_override = terminus
	for i: int in range(2): # 长针在靠近太阳的那层，短针独立占据上层。
		var hand := put(noon,"extremity",Vector3(.0,.0,1.19+.81*i),Basis.IDENTITY,1.887) # 顶端铆钉沿时标滑动。
		hand.scale.y *= 1.84+.634*i # 逆光下两针相合仍有一圈清晰的氧化铁边。
		hand.material_override = terminus
		solar_hands.append(hand)
	for i: int in range(16): # 留出一节让近端长肋安全通过镜头，最远端距渐近面不足一米半。
		var wall := put(tunnel,"throat",Vector3.ZERO,UP) # 环沿与斜撑在同一局部基底下。
		rings.append(wall)
		if i%2==0:
			put(wall,"ambulatory")
		if i%REPEAT==0:
			var joint := axis(wall,Vector3(.0,.0,-3.812),Basis(Vector3.BACK,-PI*.5+PITCH*3.812/25.).scaled(Vector3.ONE*MODULE_SCALE)) # 上横楣退让出齿轴的厚度。
			put(joint,"bearing")
			var dial := put(joint,"epoch") # 轮轴和刻度直接采用降临时穿越的同一件模具。
			dial.material_override = coronet.surface
			dials.append(dial)
			followers.append(coronet.satellites(joint))
	for i: int in range(57): # 断齿与破石只装配一次，深度回收后不生成新节点。
		if i%13==0:
			stars.append(hall.put(tunnel,"wheel_16",Vector3.ZERO,1.35))
		else:
			stars.append(put(tunnel,"hourstone" if i%3 else "sliver"))

## 把星体放在 [param parent] 的 [param at]。[param diameter] 是实体直径，近景遮挡和透视按三维处理。
func _disc(parent: Node3D,at: Vector3,diameter: float) -> MeshInstance3D:
	var glass := MeshInstance3D.new() # 一片可从花窗背后看到的圆形日晕。
	var plane := QuadMesh.new() # 星体并不参与井壁碰撞。
	plane.size = Vector2.ONE*diameter
	glass.mesh = plane
	glass.position = at
	glass.material_override = sky
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	return glass

## [param seconds] 为演出时间，[param altitude] 是仍由卷扬控制的绝对标高，[param deck] 持有托盘反光，
## [param finish] 只改变成像和战台边缘，不改变布阵空间、攻击框或指针。
func advance(seconds: float,altitude: float,deck: Carriage,finish: ShaderMaterial) -> void:
	var coda := maxf(.0,seconds-absolution) if absolution>=.0 else .0 # 致命一击至今。
	var arrest := maxf(.0,coda-1.082) # 最后一记钟声前先切断飞轮的输入。
	var stop := minf(1.,arrest/.902) # 将速度曲线 1−3x²＋2x³ 积分，停住后不能继续积累里程。
	var coast := .902*(stop-stop*stop*stop*(1.-.5*stop)) # 擒纵器在锁死前还能放过的时间。
	var locked := seconds-arrest+coast # 主轴止转时的局内时间。
	var release := smoothstep(1.793,3.601,coda) # 最后一次闭目，钟背漏入白昼。
	# 每一齿逆拔一秒，短短地落座，再由下一齿接手。只改变可见走针，不重新结算回拨。
	var clicks := clampf((seconds-turning)/.319,.0,3.) # 对准录音中三次倒转的擒纵声。
	var fraction := fposmod(clicks,1.) # 曲线起止速度相同，飞轮保留小部分匀速。
	var sample := floorf(clicks)+lerpf(fraction,smoothstep(.046,.931,fraction),.73) # 已走过整齿与正在转动的一齿。
	borrowed = lerpf(previous,due,sample/3.)
	var t := locked-first # 噩梦阶段的绝对秒数。
	var ruler := locked-lord+skipped if lord>=.0 else -1. # 首领夺取管弦的时刻。
	var fall := seconds-failure if failure>=.0 else -1. # 松开悬索后不再钩住下一层。
	var king := smoothstep(.0,2.46,ruler) # 月食从边缘掠入。
	var plunge := smoothstep(.14,2.76,fall) # 摄影机有一小段失重，随后越过垂直方向。
	var quake := impact*exp(-maxf(.0,seconds-strike_at)*4.684) # 这里只给远井相对位移，整座台面的反冲由主镜头承担。
	quake = maxf(quake,.686*exp(-absf(seconds-turning-.953)*12.))
	quake = maxf(quake,exp(-absf(fall-.257)*6.) if fall>=.0 else .0)
	weather = Vector4(1.,king,plunge,quake)
	for mat: ShaderMaterial in [hall.surface,deck.surface,finish]: # 两个工作空间具有同一个相位。
		mat.set_shader_parameter("vespers",weather)
	surface.set_shader_parameter("seconds",locked)
	surface.set_shader_parameter("plunge",king)
	surface.set_shader_parameter("freefall",plunge)
	surface.set_shader_parameter("pressure",quake*.38)
	sky.set_shader_parameter("seconds",locked-borrowed)
	sky.set_shader_parameter("morning",release)
	finish.set_shader_parameter("benediction",Vector2(release,1.-smoothstep(3.595,4.695,coda)))
	var transit := _transit(locked).lerp(Vector2(1.,.0),king) # 跳过长廊时，也在降临终点准时合相。
	sky.set_shader_parameter("transit",transit)
	deck.surface.set_shader_parameter("transit",transit)
	hall.surface.set_shader_parameter("transit",transit)
	sky.set_shader_parameter("eclipse",king)
	sky.set_shader_parameter("broken",plunge)
	sky.set_shader_parameter("fall",plunge)
	sky.set_shader_parameter("pulse",quake)
	var descent := maxf(.0,locked-failure-1.57) if failure>=.0 else .0 # 镜头转到下坠轴以后，主轴制动才会影响背景流速。
	metres = 2.*SECTION*(descent-1.132*(1.-exp(-descent/1.132)))
	window = Vector2(fposmod(metres/(2.*SECTION),4.)*TAU,plunge*(1.-release))
	deck.surface.set_shader_parameter("oculus",window)
	root.position.y = altitude
	var x := (.87*sin(t*.134)+1.181*king)*(1.-plunge) # 第一阶段镜头稍稍绕到钟轴右方，留出左侧完整的日蚀。
	var tilt := -.183+.017*cos(t*.171)+.0097*quake # 坠井前，天窗保持在承台上方。
	var pan := -.021*sin(t*.137)-.131*king # 月亮在降临时让出钟轴，翼根靠近右边的主轮。
	var dive := -PI*.5-.144+.016*cos((locked-failure)*.68) # 俯视井底，保留一小段远壁作消失点。
	var cant := -.048*king+.059*plunge*sin((locked-failure)*.49)+quake*.0083 # 视线失准时真实甲板仍可瞄准。
	camera.position = Vector3(x,altitude,lerpf(1.1,-27.,plunge))
	camera.rotation = Vector3(lerpf(tilt,dive,plunge),pan,cant)
	for station in deck.input_gear.stations: # 同一帧由机芯先写绝对坐标，避免积算偏移。
		station.root.position.y -= king*51.
		if king>=.965:
			station.root.visible = false
	if lock==null and lord>=.0 and deck.motion.outrigger>.0 and not deck.pivot.is_queued_for_deletion():
		lock = Shackle.new(deck)
	if lock!=null:
		lock.release(deck,fall)
	var tear := maxf(.0,fall-Shackle.SNAP) # 棘爪放开之前链条仍锁在卷筒里。
	var rise := 12.16*tear+26.14*tear*tear # 断口相对平台的上升距离。
	deck.suspension.position.y = minf(58.,rise)
	deck.suspension.rotation.z = .032*sin(tear*7.3)*smoothstep(.0,.28,tear)
	deck.suspension.visible = rise<53.
	for rail: Node3D in [deck.input_gear.guides,deck.input_gear.piers,deck.input_gear.weights]: # 重锤和导轨在同一方向掠过悬台。
		rail.visible = rise<131.
		if rail.visible:
			rail.position.y += rise
	# 机体从旧井滑入同轴重锤管。近场始终保留卷扬台和机械铭牌。
	for node: Node3D in hall.chains: # 链条断裂后向上抽走。
		node.visible = plunge<.619
		if plunge>.0:
			node.position.y += plunge*53.
	for node: Node3D in hall.shells: # 旧墙在喉径之外才卸载。
		node.visible = plunge<.983
	for node: Node3D in hall.floors: # 运输层的横梁不会穿入坠落井。
		node.visible = node.visible and king<.805
		node.position.y -= king*69.
	apse.visible = plunge<.832
	for i: int in range(spires.size()): # 两侧管风琴持续按世界标高移动。
		var part := spires[i] # 向后穿过主体视锥后才隐藏。
		part.visible = plunge<.738
		if part.visible:
			part.position.y = fposmod(float(i%4)*28.-altitude+56.+(9.1 if i<4 else .0),112.)-56.+plunge*61.
			part.position.x = (-1. if i<4 else 1.)*(14.418+king*1.74+plunge*16.)
	if apse.visible:
		_nave(t,ruler,king,plunge,quake)
	tunnel.visible = fall>=.0
	if tunnel.visible:
		_under(t,plunge)
		_meridian(t-borrowed,coda,release)

## [param t] 是滑行后冻结的机芯时间，[param coda] 是击杀起的秒数，[param release] 驱动井底透光。
## 分针先停止，再由两侧余程同时回到 XII。避免选择最短弧时在对径上突然反转。
func _meridian(t: float,coda: float,release: float) -> void:
	var join := smoothstep(2.061,4.287,coda) # 先断开传动系，再合针。
	var tick := floorf(t)+smoothstep(.0,.157,fposmod(t,1.)) # 紧随钟摆的长针。
	var minute := fposmod(-tick*TAU/60.,TAU) # 剩下的顺时针圆弧。
	var short := fposmod(t*TAU/13.,TAU)-TAU # 逆行针沿十三分度盘继续前进。
	solar_hands[0].rotation.z = PI*.5+minute*(1.-join)
	solar_hands[1].rotation.z = PI*.5+short*(1.-join)
	terminus.set_shader_parameter("revelation",Vector3(t,release,weather.w))

## [param t] 井壁时间，[param ruler] 入场秒数，[param king] 月食进度，[param plunge] 俯冲进度，[param quake] 短促钟震。
func _nave(t: float,ruler: float,king: float,plunge: float,quake: float) -> void:
	var elapsed := maxf(ruler,.0) # 远钟和近镜一起停在十二点，第一枚秒齿回弹时重新接管。
	var resumed := maxf(.0,elapsed-6.624)-borrowed # 升降台出现以后前后冠轮保持反向啮合。
	apse.position = Vector3(.0,.231*sin(t*.184)+21.*plunge,-46.+king*4.12+quake*.326)
	apse.rotation = Vector3(.056*king,.071+.056*king,-.032*king)
	coronet.root.visible = king>.023
	if coronet.root.visible:
		coronet.root.position.z = -31.*(1.-king)+.93
		coronet.root.scale = Vector3.ONE*1.104
		coronet.resume(resumed,quake,plunge)
	var noon := smoothstep(.0,3.851,elapsed) # 三根指针各走到距离最近的十二点，转动不超过半周。
	var start := t-elapsed+skipped # 降临前主钟已走过的时间。
	var sec := floorf(start)+smoothstep(.0,.164,fposmod(start,1.)) # 真实跳秒。
	var turn := floorf(resumed)+smoothstep(.0,.126,fposmod(resumed,1.)) # 重新发条时三针开始逆走。
	rose.rotation.z = -start*TAU/156.-resumed*TAU/144.
	clocks[0].basis = (Basis(Vector3.UP,.372+.166*cos(t*.31))*Basis(Vector3.BACK,start*TAU/78.-resumed*TAU/84.)).scaled(Vector3.ONE*4.213)
	clocks[1].basis = (Basis(Vector3.RIGHT,.431*sin(t*.238))*Basis(Vector3.BACK,-start*TAU/56.+resumed*TAU/54.)).scaled(Vector3.ONE*3.133)
	clocks[2].rotation.z = lerp_angle(1.934-start*TAU/43200.,PI*.5,noon)+resumed*TAU/3600.
	clocks[3].rotation.z = lerp_angle(-.356-start*TAU/3600.,PI*.5,noon)+resumed*TAU/60.
	clocks[4].rotation.z = lerp_angle(PI*.5-TAU*sec/60.,PI*.5,noon)+turn*TAU/13.
	for i: int in range(bells.size()): # 每四拍只有一根长摆通过中心，错开悬钟行程。
		var side := 0 if i<3 else 1 # 波从被击的一侧起，经横梁送至对岸。
		var j := i%3 # 沿梁的安装次序，不同摆长有不同固有频率。
		var local := t+first-chimes[side]-.046*j # 同侧悬钟依次接力。
		var through := t+first-chimes[1-side]-.387+.032*j # 对侧先接到靠外壁的反射。
		var swing := _pendulum(local,j)-.351*_pendulum(through,j) # 上一声未停时仍然叠加。
		bells[i].rotation.z = (.141+.093*king)*sin((start+resumed)*PI*.5+PI*i/3.)+signf(i-2.5)*(.077*quake+swing)

## [param age] 从梁上冲击到达开始计秒。[param station] 的中位摆短，回摆略快。振幅以弧度计。
func _pendulum(age: float,station: int) -> float:
	if age<=.0 or age>3.49:
		return .0
	var phase := age*(7.49 if station==1 else 6.31) # 保留摆长造成的迟合。
	return .48*sin(phase)*exp(-1.431*age)*(1.-smoothstep(2.43,3.49,age))

## [param y] 是相对升降台的轴向坐标。近处一节保持米制，从第二节起让井壁趋向同一消失环。
## 端点的一阶和二阶导数连续。下层的顶端和上层的末端总取同一坐标，不会露出断缝。
func _recede(y: float) -> float:
	if y>=-SECTION:
		return y
	var span := HORIZON-SECTION # 保持到时标之间的开口，容纳最后一次两针重合。
	return span*tanh((y+SECTION)/span)-SECTION

## [param t] 为真实秒数，[param plunge] 在零到一之间打开俯视空间。不可逆的累计行程决定井壁，不重复回摆。
func _under(t: float,plunge: float) -> void:
	tunnel.position.y = (plunge-1.)*117.
	for i: int in range(rings.size()): # 先让整根纵梁离开镜头，再将这一组移到井底之外。
		var circuit := floori((metres-SECTION*(i+1)-4.)/(SECTION*rings.size()))+1 # 已越过的完整井段数。
		var sequence := circuit*rings.size()+i # 该段在螺旋井中的绝对层号。
		var layer := rings[i] # 采光窗和十三条肋柱共用同一组首尾衔接的基准。
		var y := metres-float(sequence)*SECTION # 只对视觉深度做映射，实际通行距离和钟摆节拍始终由主轴驱动。
		layer.position.y = _recede(y)
		var extent := layer.position.y-_recede(y-SECTION) # 采用相邻截面的割线尺度，而非中央导数近似。
		layer.basis = UP*Basis(Vector3.BACK,posmod(sequence,104)*PITCH)*Basis.from_scale(Vector3(1.,1.,extent/25.))
		if i%REPEAT==0:
			var gear := i/REPEAT # 一对墙上布满灯窗，另一对墙上的纵梁在背光中通过。
			var spindle := fposmod((t-borrowed)*TAU/111.,TAU) # 以入口的实际秒针为基准，回拨时全部逆行。
			dials[gear].rotation.z = spindle
			coronet.drive_pinions(followers[gear],spindle)
	coronet.surface.set_shader_parameter("revelation",Vector3(t,1.-plunge,weather.w))
	for i: int in range(stars.size()): # 近场断齿速度慢于静止井壁，运动方向仍向上。
		var item := stars[i] # 脱落后的碎块与运动的地板保持真实视差。
		var depth := fposmod(i*4.619-metres*(.48+.29*sin(i*41.94))*.729+41.,239.)-41. # 远处补入，最近场保留安全半径。
		var a := 2.399963*i+.096*t # 继承母轮的切向速度。
		var r := 14.651+6.779*sin(i*13.17) # 螺旋绕过井心的半径。
		item.position = Vector3(cos(a)*r,-depth,sin(a)*r)
		if i%3==0 and i%13!=0:
			item.basis = UP*Basis.from_scale(Vector3(1.,1.,8.+4.*cos(i)))
		else:
			var k := 1.2 if i%13==0 else .727+sin(i*5.)*.44 # 残骸和齿轮有不同惯性。
			item.basis = Basis(Vector3(sin(i),.6,cos(i)).normalized(),t*.619+i).scaled(Vector3.ONE*k)
