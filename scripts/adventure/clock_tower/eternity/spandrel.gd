## 上之在你。塔拱先裂，石块成簇砸下；取样的是落地点那一刻到达的托盘。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 托盘、行高和摄像机标定。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 读取传动轴给出的倾角与水平位移。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 托盘与实际玩家角色共用一组战场对象。
const Crew := preload("res://scripts/adventure/clock_tower/workforce/crew.gd")
## 十三瓣的后窗与太阳门同向，铅肋和嵌片在拱心石落下时散开。
const Rose := preload("res://scripts/adventure/clock_tower/eternity/rosette.gd")
## 单瓣多面体仅在首领战期间保留。
var fan: Mesh
## 每次起飞生成一座新窗，只在完整效果下运行。
var window: Rose
## 远井接收后拱散开时的天光，退出时同步收回。
var sky: ShaderMaterial
## 前拱真实触地后才产生的短促焰流和石灰。
const Spall := preload("res://scripts/adventure/clock_tower/eternity/spall.gd")
## 按单次坠落的数量统一分配，不单独为每块碎片创建粒子系统。
var soot: Spall
## 折叠期间的真实机台姿态，判定不等靠站后的格号更新。
var mechanism: Motion
## 最近一次向下投射撞上的接触点，只有返回有效托盘编号时可读。
var surface_point := Vector3.ZERO
## 来自同一主钟的楔石、断轴轮、罗马分度圈和坠钟。角势起伏不同，表面共用一组夕照。
const RUBBLE := ["keystone","fractured_epoch","loose_pinion","keystone","vesper","fractured_epoch","loose_pinion"]
## 一次碰撞的可见碎片上限。整组由一批几何绘制。
const FLAKES := 6
## 石屑在冲击处继承切向速度，离开可见范围后回收。
var gravel: MultiMesh
## 集中存放碎石阴影使用的共用平面。局部宽度由板面标定换算。
var plane := QuadMesh.new()
## 坠石可用的最长前兆时间。
const WARN := 1.027
## 预先选中的物理坐标和落下的时刻。
var stones: Array[Dictionary] = []
## 受击时才查询棋盘上的人，不持有植物引用。
var people: Crew
## 不让同簇的碰撞连续震动井壁。
var quake := .0
## 同一簇的首块砸中时通知井壁，传入实际的甲板投影点。
signal struck(point: Vector2)
## 穹顶断裂发生在离轴上升之后。对位声、后拱散架和落块先兆共用同一时刻。
const SHEAR := 1.383
## 由十三节组成的后拱，始终在机台背后。只有前拱落石进入碰撞结算。
var voussoirs: Array[Node3D] = []
## 摆钟和断齿轮各自绕铜扣转动，不能跟楔石焊成一团。
var fittings: Array[Node3D] = []
## 后拱背光单独衰减，以免远处的石块被误认为坠落预告。
var high := ShaderMaterial.new()
## 停表时只留下已经在空中的构件，坐标锁在最后一个有效的判定帧。
var remnants: Dictionary[MeshInstance3D,Transform3D] = {}
## 锁住最后一刻的额外动量，随后切回常速也不会跳回上一段路程。
var inertia := .0

## [param company] 从本战局获取真正的甲板空间。
func _init(company: Crew) -> void:
	super(company.platform)
	people = company
	mechanism = company.battle.get("tower").lift.motion
	sky = company.battle.get("tower").output
	plane.size = Vector2(1.9*Motion.PLATE.x,2.208*Motion.PLATE.z)
	surface.set_shader_parameter("night",.94)
	high.shader = surface.shader
	high.set_shader_parameter("night",.76)
	high.set_shader_parameter("distant",.113)

## [param fallen] 时后半拱也会崩落。每组以三道斜肋向外扩散，同一格不会在同一刻重复受击。
func break_vault(fallen: bool) -> void:
	clear()
	surface.set_shader_parameter("falling_debris",not people.battle.get("tower").economical)
	if not people.battle.get("tower").economical:
		_span()
	var starts := [Vector2i(randi_range(-3,-1),randi_range(-3,0)),Vector2i(randi_range(-3,1),randi_range(1,3)),Vector2i(randi_range(1,3),randi_range(-3,3))] # 三个断点。
	var sites := {} # 避免相邻板重复。
	var target := 19 if fallen else 13 # 每轮分三簇，大多数格仍可作为避让区。
	if not people.battle.get("tower").economical:
		soot = Spall.new(target)
		root.add_child(soot)
	var chips := MultiMeshInstance3D.new() # 所有碎片通过一批实例提交。
	gravel = MultiMesh.new()
	gravel.transform_format = MultiMesh.TRANSFORM_3D
	gravel.mesh = BANK.get_item_mesh(BANK.find_item_by_name("hourstone"))
	gravel.instance_count = target*FLAKES
	gravel.visible_instance_count = 0
	chips.multimesh = gravel
	chips.material_override = surface
	chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(chips)
	for reach: int in range(7): # 从三处裂口向外拆肋。
		for k: int in range(3): # 第二轮错开三条梁的到达时间。
			var base: Vector2i = starts[k] # 按曼哈顿半径枚举周围金属与石材。
			var ring: Array[Vector2i] = [] # 只有未预约的格子能被砸中。
			for x: int in range(-3,4): # 从左至右找当前裂隙的延长线。
				for y: int in range(-3,4): # 覆盖整个七行台面。
					var p := Vector2i(x,y) # 中心点的整数坐标。
					if not sites.has(p) and absi(x-base.x)+absi(y-base.y)==reach:
						ring.append(p)
			ring.shuffle()
			for i: int in range(mini(1+reach,ring.size())): # 同一圈连续落下时保留安全缺口。
				var loc := ring[i] # 标的是空间，托盘换位不带走塔顶落石。
				sites[loc] = true
				var arrival := 2.393+.789*k+.281*reach+.117*i+randf_range(.0,.113) # 构件脱落的先后。
				_drop(loc,arrival)
				if sites.size()>=target:
					return

## 在钟廊独占画面期间加工首枚窗瓣。若跳过入场或中途恢复特效，首次落石仍可同步取得原网格。
func prepare_window() -> void:
	if fan == null and not people.battle.get("tower").economical:
		fan = Rose.sector()

## 被撞落的后拱。两组吊点跨过天窗，榫头露在连续的石肋上，先整座下沉再从拱心破开。
func _span() -> void:
	prepare_window()
	window = Rose.new(fan)
	root.add_child(window)
	for i: int in range(-6,7): # 左右六楔和一枚带刻度的拱心石。
		var joint := axis(root,Vector3.ZERO) # 每块楔石和背后的拉结先一起下沉。
		voussoirs.append(joint)
		joint.visible = false
		put(joint,"rib_vault").material_override = high
		var hinge := axis(joint,Vector3(.0,.0,.773)) # 重力会拖着钟唇向下，齿轮则保持角动量。
		fittings.append(hinge)
		match absi(i):
			5:
				put(hinge,"bell_stock").material_override = high
				put(hinge,"vesper",Vector3.DOWN*4.584,UP,1.036).material_override = high
			0:
				put(joint,"thirteenth_key").material_override = high
			2,6:
				put(hinge,"loose_pinion",Vector3.ZERO,Basis.IDENTITY,1.286 if absi(i)==2 else 1.743).material_override = high

## [param age] 在断口出现前为负；[param depth] 取当前食相。后拱沿真实竖直方向沉入深井，
## 前景的移动托盘可以遮住它。断裂前后轨迹相接，先失去中心，隔一段时间才松开两端。
func _shear(age: float,depth: float) -> void:
	sky.set_shader_parameter("rosette",window.break_open(age,depth))
	if age<=-1.209 or age>2.319:
		if age>2.319:
			for part: Node3D in voussoirs: # 最后一节离开视锥后不再更新铜件。
				part.hide()
			voussoirs.clear()
			fittings.clear()
		return
	var camera := Deck.camera() # 以承台光轴标定背面拱顶，保证与发力点来自同一方位。
	var flare := smoothstep(-.049,.037,age)*(1.-smoothstep(.098,.643,age)) # 裂口切断天光之前的最后一道高光。
	high.set_shader_parameter("seconds",age+SHEAR)
	high.set_shader_parameter("plunge",depth)
	high.set_shader_parameter("strike",flare*.384)
	high.set_shader_parameter("pressure",.371*flare)
	high.set_shader_parameter("shear",Vector2(age,1.))
	for i: int in range(voussoirs.size()): # 十三分度在视锥内只占一段圆弧。
		var k := i-6 # 拱心石为零。
		var theta := .0692*k # 每段约四度，楔石沿切线摆放。
		var q := Vector2(721.,139.)+Vector2(sin(theta),1.-cos(theta))*1844. # 拱顶在破裂那一刻的投影。
		var at := camera*(Vector3(q.x-711.,400.-q.y,-Deck.FOCAL)*(62.2/Deck.FOCAL)) # 井内的断裂位置。
		var slip := maxf(.0,age-.039*absi(k)) # 波从拱心传到外支撑。
		var side := signf(k) # 两边支点向各自外壁甩开。
		var turn := sin(1.39+7.143*i) # 每个榫头的断面角度。
		var direction := Vector3(turn,.49-cos(i*2.139),.329+.17*side).normalized() # 失去支撑后的自转轴。
		var v := Vector3(side*(3.186+2.574*turn),-4.238+3.14*turn-7.21*float(k==0),-3.581+2.48*turn) # 两侧被拔出的水平分量。
		var drop := 8.907*age+age*age*(14.491 if age>.0 else -6.236) # 重拱从上方下沉，失去约束后加速坠落。
		var opening := .417*slip+.583*slip*smoothstep(.0,.206,slip) # 楔石逐步脱离铜夹。
		var facing := Basis(direction,opening*(1.3+1.791*absf(turn)))*camera.basis*Basis(Vector3.BACK,-theta) # 随几何翻滚。
		voussoirs[i].visible = true
		voussoirs[i].transform = Transform3D(facing,at+Vector3.DOWN*drop+v*opening)
		if absi(k)==5:
			fittings[i].rotation.z = theta+side*(.156*sin(age*3.71)+1.41*opening) # 吊杆仍牵住钟肩。
		elif k!=0:
			fittings[i].rotation.z = (1. if i%2==0 else -1.)*(age*1.72+opening*turn*7.76)

## [param cell] 所在导轨在 [param when] 秒后承受一块完整的石梁和两片擦过的铜屑。
func _drop(cell: Vector2i,when: float) -> void:
	var speed := Vector3(randf_range(-2.7,2.7),.0,randf_range(-1.16,1.16)) # 断口留下的水平初速。
	var axis := Vector3(randf_range(-.57,.57),randf_range(.17,.78),randf_range(-1.,1.)).normalized() # 守恒旋转轴。
	var key: String = RUBBLE[stones.size()%RUBBLE.size()] # 选中的真实建筑构件。
	var chip := put(root,key) # 破口和挂点装在同一根转轴上。
	var dial := MeshInstance3D.new() # 阴影落在承接石块的板上。
	dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dial.material_override = ShaderMaterial.new()
	(dial.material_override as ShaderMaterial).shader = preload("res://shaders/adventure/clock_tower/falling_shadow.gdshader")
	(dial.material_override as ShaderMaterial).set_shader_parameter("cut_seed",float(stones.size()))
	dial.mesh = plane
	root.add_child(dial)
	var spark := put(root,"hourstone") # 一起剥落的细碎铁夹。
	chip.hide()
	dial.hide()
	spark.hide()
	stones.append({"slot":stones.size(),"target":Deck.rest(cell)+Motion.BERTH,"t":when,
		"velocity":speed,"axis":axis,"size":randf_range(.814,1.197)*(.487 if key=="vesper" else 1.),"chip":chip,"dial":dial,
		"spark":spark,"roll":randf_range(1.44,4.18)*(-1. if randf()<.5 else 1.),"struck":INF,"previous":-WARN,"floor":-1})

## [param t] 是自起飞起算的时间，[param depth] 取自天使的失重阶段。
func advance(t: float,depth: float) -> void:
	surface.set_shader_parameter("seconds",t)
	surface.set_shader_parameter("plunge",depth)
	surface.set_shader_parameter("pressure",.472)
	if not voussoirs.is_empty():
		_shear(t-SHEAR,depth)
	var draw := 0 # 本帧已写入的断面碎片。
	for stone: Dictionary in stones: # 绝对时间控制运动，越过冲击时刻也只结算一次。
		var age := t-float(stone.t) # 小于零时尚未落下。
		if age< -WARN:
			continue
		var block: MeshInstance3D = stone.chip # 实际撞击的石块。
		var dial: MeshInstance3D = stone.dial # 接触软影和余热。
		var splinter: MeshInstance3D = stone.spark # 伴随的金属片。
		var at: Vector3 = stone.target # 静止甲板上的固定落点。
		var velocity: Vector3 = stone.velocity # 水平位置始终连续。
		var axis: Vector3 = stone.axis # 碎片自转。
		var elapsed := age-float(stone.struck) # 撞到移动面后改用真实接触时刻，未撞时为负无穷。
		if elapsed>.677 or (stone.floor<0 and age>.284):
			if is_instance_valid(soot) and block.visible:
				soot.streak(stone.slot,at,Vector3.DOWN,.0)
			block.hide()
			dial.hide()
			splinter.hide()
			continue
		var r := float(stone.size)*.368 # 折算碎块下缘，避免沉进板面一半才反弹。
		var underside := at+velocity*age-Vector3.UP*age*(41.+age*19.) # 恒重力弧线下缘。
		var lane: int = stone.floor # 撞击后余辉随被击中的那块板走。
		if lane<0:
			var before := float(stone.previous) # 上次取样，可跨过高速运动中的整层甲板。
			stone.previous = age
			var ceiling := at.y-before*(41.+before*19.)+.085 # 飞到石块上方的面不应拦截下面的石块。
			var aim := at+velocity*clampf(age,-.107,.104) # 擦近板面才需要横向修正。
			lane = _project(aim,ceiling)
			if lane>=0 and underside.y<=surface_point.y:
				stone.floor = lane
				stone.hit = surface_point
				stone.pin = mechanism.frames[lane].affine_inverse()*surface_point
				stone.struck = age
				elapsed = .0
				_impact(lane,surface_point,t)
				if is_instance_valid(soot):
					soot.burst(t,surface_point,mechanism.frames[lane].basis,.787+.273*float(stone.size))
		var impact := maxf(.0,elapsed) # 断面撞击后的时间。
		var radius := smoothstep(-WARN,-.79,age)*(1.-smoothstep(.219,.671,impact)) # 首先有指向性倒影，随后散开。
		dial.visible = lane>=0 and radius>.01
		if dial.visible:
			var deck := mechanism.frames[lane] # 导轨和镜头统一读取的三维平面。
			var anchor: Vector3 = deck*stone.pin if stone.floor>=0 else surface_point # 没撞上时只预告最上层。
			var pin: Vector3 = deck.affine_inverse()*anchor # 点亮冲击的位置，裁去越过托盘边缘的部分。
			var ink := dial.material_override as ShaderMaterial # 各自的高度和接触时刻。
			ink.set_shader_parameter("anchor",Vector2(pin.x,pin.z))
			ink.set_shader_parameter("collision",Vector4(radius,clampf((underside.y-anchor.y)/17.,.0,1.),impact if stone.floor>=0 else -1.,clampf(1.+age/WARN,.0,1.)))
			dial.transform = Transform3D(deck.basis.orthonormalized()*UP,anchor+deck.basis.y*.042)
		var pos := underside+Vector3.UP*r # 偏离板面的石块能继续穿过空缺。
		if stone.floor>=0:
			pos = stone.hit+velocity*(impact*1.482)+Vector3.UP*(r+impact*(5.83-impact*16.1))
		if is_instance_valid(soot):
			var power := smoothstep(-.745,-.309,age)*(1.-smoothstep(.0,.117,age)) if stone.floor<0 else .0 # 刚接触便熄灭，落空时滑出视野。
			soot.streak(stone.slot,pos,velocity+Vector3.DOWN*(41.+age*38.),power)
		var width := float(stone.size)*(1.-smoothstep(.189,.649,impact)) # 从撞击处开始剥离。
		var turn := Basis(axis,float(stone.roll)*(age+.428+impact)) # 单轴角动量在撞击时改变。
		block.visible = width>.003
		block.transform = Transform3D(turn.scaled(Vector3.ONE*maxf(.001,width)),pos)
		splinter.visible = age>-.559
		var shard := pos-velocity*age*1.693+Vector3.UP*(.5-(pos.y-at.y)*.356+impact*4.82) # 轻薄零件滞后。
		splinter.transform = Transform3D((turn*turn).scaled(Vector3.ONE*maxf(.01,width*.243)),shard)
		if impact>.0 and impact<.557:
			draw = _shatter(draw,stone,impact)
	gravel.visible_instance_count = draw
	if is_instance_valid(soot):
		soot.advance(t)

## [param draw] 起连续写入 [param stone] 破断后的小块。按 [param age] 秒计算各自滞空时长，返回下一个空位。
func _shatter(draw: int,stone: Dictionary,age: float) -> int:
	for i: int in range(FLAKES): # 六块的切线方向错开，撞入斜坡和下层后自然被遮住。
		var a := TAU*i/FLAKES+float(stone.roll) # 局部切向。
		var f := .5+.5*cos(43.41*a) # 每片的质量差。
		var tangent := Vector3(cos(a),.0,sin(a)) # 从破口向外的水平分量。
		var v := (stone.velocity as Vector3)*.41+tangent*(2.54+4.82*f) # 顺着撞击方向。
		var p: Vector3 = stone.hit+tangent*.131+v*age+Vector3.UP*(.164+age*(5.227+f*3.741-age*20.5)) # 抛物线。
		var size := (.084+.157*f)*(1.-smoothstep(.27,.557,age)) # 临近离场的最后几帧化为微尘。
		var pose := Basis(tangent,a+age*(10.617+7.*f)) # 细片滚转较快。
		gravel.set_instance_transform(draw,Transform3D(pose.scaled(Vector3.ONE*maxf(.002,size)),p))
		draw += 1
	return draw

## 从 [param at] 的水平坐标竖直向下投射，返回低于 [param ceiling] 的最高托盘序号，无面返回 -1。
## 与可种植区域共用局部边界。两层恰好交错时只允许上层承接，板缝可以避开落石。
func _project(at: Vector3,ceiling: float) -> int:
	var best := -INF # 当前射线遇到的最高点。
	var selected := -1 # 格号以实体托盘为准。
	for i: int in range(mechanism.frames.size()): # 四十九块板的姿态是同一物理步上的。
		var pose := mechanism.frames[i] # 保留板面倾角和局部缩放。
		var normal := pose.basis.y # 组合齿轮的升程没有改变法线长度。
		var offset := at-pose.origin # 待求落点相对盘心的向量。
		var shift := (Deck.FACE-normal.dot(offset))/normal.y # 世界竖轴与当地倾斜面的交点差。
		var height := at.y+shift # 只留下石块下方第一块板。
		if height<=best or height>ceiling:
			continue
		offset.y += shift
		if absf(offset.dot(pose.basis.x))>.965*pose.basis.x.length_squared() \
				or absf(offset.dot(pose.basis.z))>.97*pose.basis.z.length_squared():
			continue
		best = height
		selected = i
		surface_point = pose.origin+offset
	return selected

## 打到 [param index] 的托盘。用 [param pin] 定位火花，按 [param t] 限制冲击声与远景振幅。
func _impact(index: int,pin: Vector3,t: float) -> void:
	var point := Deck.project(pin) # 与石块擦过甲板的投影一致。
	var tray := people.deck.cells[index] # 只有现在才取得站在这里的植物。
	for p: Plant000Base in tray.living_plants(): # 保留原生叠种、防具与免死链。
		if people.memory.living(p):
			p.hp_component.Hp_loss(800,BulletRegistry.AttackMode.Norm,false,false)
	people.sound.emit(&"rubble",point)
	if t>quake:
		quake = t+.528
		struck.emit(point)

## 断开落点。入场过的实体留在实际位置，后续只算可见轨迹，不再查询植物和触发声音。
func suspend() -> void:
	inertia = maxf(.0,Engine.time_scale-1.)
	for stone: Dictionary in stones: # 落点一律熄灭，尚未掉落的石块永远不会创建危险。
		stone.dial.hide()
		for piece: MeshInstance3D in [stone.chip,stone.spark]: # 铜箍与拱石按各自最后的姿态停住。
			if piece.visible:
				remnants[piece] = piece.transform

## 停表后 [param elapsed] 秒，返回断拱与镜筒共用的惯性行程，单位为秒。二倍速的额外速度在停表后衰减。
func coast_time(elapsed: float) -> float:
	return elapsed+inertia*.16*(1.-exp(-elapsed/.16))

## [param stopped] 是塌方的最后一次物理采样，[param elapsed] 是停表之后的真实秒。
## 已断的拱券继续下沉，未断的整体退回。[param depth] 保持食相，前部石块沿 [param sun] 飞入光井。
func withdraw(stopped: float,elapsed: float,depth: float,sun: Vector2) -> void:
	if gravel==null:
		return
	var coast := coast_time(elapsed) # 分离后碎屑、余烟与井筒仍有共同的运动参照。
	if not voussoirs.is_empty():
		var age := stopped-SHEAR # 断开以前的承重梁保持为一体。
		if age<.0:
			age -= coast*coast*1.9
			if age<=-1.209:
				for rib: Node3D in voussoirs: # 退回井壁上方后再关闭可见性。
					rib.hide()
				voussoirs.clear()
				fittings.clear()
		else:
			age += coast
		_shear(age,depth)
	var draw := 0 # 原地抛起的铜屑继续走完各自的短抛物线。
	for stone: Dictionary in stones: # 不计算新的接触点。
		var age := stopped+coast-float(stone.t)-float(stone.struck) # 未碰到台面时为负无穷。
		if age>=.0 and age<.557:
			draw = _shatter(draw,stone,age)
	gravel.visible_instance_count = draw
	if is_instance_valid(soot):
		soot.advance(stopped+coast,true)
	if elapsed>=1.972:
		clear()
		return
	var camera := Deck.camera() # 沿此帧天井在机台空间的视线飞往远处。
	var ray := (sun-Deck.VIEW*.5)/Deck.FOCAL # 从光轴到出口的夹角正切。
	var exit := camera*(Vector3(ray.x,-ray.y,-1.)*149.) # 深于主眼与翼梢。
	for piece: MeshInstance3D in remnants: # 保留每一件的初始朝向和向心距离。
		var home := remnants[piece] # 被时间截住的真实位置。
		var lag := minf(.26,home.origin.length()*.008) # 外环较晚脱开。
		var u := smoothstep(.175+lag,1.703+lag,elapsed) # 铜片先近乎静止，再向上抽走。
		var bend := 4.*u*(1.-u) # 抛物线抬离甲板，随后落到后拱内侧。
		var pivot := (exit-home.origin).cross(camera.basis.y).normalized() # 碎块围绕提升方向翻滚。
		var pose := Basis(pivot,u*3.63)*home.basis # 角速度在启停处为零。
		var origin := home.origin.lerp(exit,u)+camera.basis.y*(13.72*bend) # 经过真实景深参与遮挡。
		piece.transform = Transform3D(pose.scaled(Vector3.ONE*maxf(.001,1.-u*u)),origin)
		piece.visible = u<.992

## 攻击结束或死亡时归还本轮临时几何。
func clear() -> void:
	if is_instance_valid(root):
		for child: Node in root.get_children(): # 清掉剩余落点与伴随铜屑。
			child.queue_free()
	gravel = null
	window = null
	soot = null
	sky.set_shader_parameter("rosette",Vector4.ZERO)
	voussoirs.clear()
	fittings.clear()
	stones.clear()
	remnants.clear()
	quake = .0
