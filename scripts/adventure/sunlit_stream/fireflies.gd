## 夜里贴着水面的萤群。发光随爬升出现，偶尔有一只隔两秒从浮叶上短暂应答。
extends RefCounted

## 程序化甲壳、翅片与发光器。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 同一水面投影。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 浮叶以实际落点提供停歇位置。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 任一时刻至多一只有叶片上的应答。
const LIMIT := 19
## 罐中只保留六只萤火，同时离罐的最多三群。共用同一批虫体、光晕和水上倒影。
const GROUPS := 3
## 每群飞行的最长秒数。
const FREED := 3.6
## 罐口在水面上的投影、离罐时间和螺旋方向，不持有任何角色。
var released: Array[Vector4] = []

## 一只小虫的局部飞路。
class Flier:
	## 飞行中心，跟随岸边向上游退去。
	var bank: Vector2
	## 个体弧线的偏移相位。
	var bias: float
	## 两轮爬升的间隔，秒。
	var cycle: float
	## 下一次发光之前的等待，秒。
	var delay: float
	## 暖黄或浅绿。
	var tint: float
	## 飞越水面的实际位置。
	var p := Vector3.ZERO
	## 由附近拍水引起的短时避让，单位米。
	var dodge := Vector3.ZERO

## 本场取景组。
var rig: Optics
## 可回复信号的真实浮叶池。
var drift: Drift
## 独立于战斗的林中偶遇。
var dice := RandomNumberGenerator.new()
## 同一批次中所有虫体。
var insects: MultiMesh
## 朝相机的微光。
var lamps: MultiMesh
## 局部水面上的真实波纹反光。
var gleams: MultiMesh
## 当前绕岸飞行的小虫。
var fliers: Array[Flier] = []
## 等待应答的浮叶。如果已被回收则取消。
var perch: Drift.Floater
## 首次应答相对上一次信号的秒数。
var answering := -1.
## 一阵呼应结束后的间隔。
var silence := 0.
## 本轮已经提交的虫体数量。
var count := 0
## 本轮实际亮起的水面数量。
var glints := 0
## 自夜色到来后的秒数。
var elapsed := 0.

## 为本次 [param optics] 绑定 [param leaves]。夜色到来才分配实际实例。
func install(optics: Optics, leaves: Drift) -> void:
	rig = optics
	drift = leaves
	dice.randomize()

## 甲壳朝局部 X 正向，腹部亮点与所有倒影的原点重合。
func _beetle() -> ArrayMesh:
	var body := Loom.new() # 壳体很小，只有微距时能看到细节。
	body.oval(Transform3D(Basis.IDENTITY,Vector3(.011,.002,.0)),Vector3(.011,.004,.005),Color("251f27"),.0,4,6)
	body.oval(Transform3D(Basis.IDENTITY,Vector3(.018,.003,.0)),Vector3(.004,.0046,.005),Color("af642b"),.0,4,6)
	body.oval(Transform3D.IDENTITY,Vector3(.006,.0044,.0048),Color("a98336"),1.,4,6)
	for side: float in [-1.,1.]: # 两翅在顶点阶段沿各自叶展拍动。
		var wing := Basis(Vector3.UP,PI+.95*side) # 斜向后方伸展。
		body.blade(Transform3D(wing,Vector3(.013,.004,.0)),.019,.006,.002,.001,Color("47483e"),2.,false,4)
	return body.mesh()

## 只在第一缕暮色出现时准备各个批次。光晕和水面只提交实际点亮的实例。
func _prepare() -> void:
	var n := 11 if rig.compact else LIMIT-1 # 在较小画幅保持点光疏密。
	insects = Loom.batch(rig.view,"Fireflies",_beetle(),rig.material(preload("res://shaders/adventure/sunlit_stream/firefly.gdshader")),n+1+6*GROUPS,true)
	var halo := rig.material(preload("res://shaders/adventure/sunlit_stream/lantern.gdshader")) # 逆光晕在水面之后合成。
	halo.render_priority = 3
	lamps = Loom.batch(rig.view,"TinyLights",QuadMesh.new(),halo,n+1+6*GROUPS,true)
	var mirror := rig.material(preload("res://shaders/adventure/sunlit_stream/lantern_glint.gdshader")) # 水面近似镜像的高光。
	mirror.render_priority = 2
	var patch := PlaneMesh.new() # 按米缩放的局部水网格。
	patch.size = Vector2.ONE
	patch.subdivide_width = 8
	patch.subdivide_depth = 10
	gleams = Loom.batch(rig.view,"FireflyGlints",patch,mirror,n+1+6*GROUPS,true)
	for i: int in n: # 相邻个体反相飞动。
		var insect := Flier.new() # 沿岸均布并带随机偏心。
		insect.bank = Vector2((i+.5)*12./n-6.,dice.randf_range(-2.74,2.36))
		insect.bias = dice.randf_range(.0,TAU)
		insect.cycle = dice.randf_range(4.77,7.98)
		insect.delay = dice.randf_range(.0,insect.cycle)
		insect.tint = dice.randf_range(.04,.84)
		fliers.append(insect)

## [param point] 的冲击按 [param energy] 与 [param radius] 让近处亮点先抬高再散开；叶片被推走时停止应答。
func avoid(point: Vector2, energy: float, radius: float) -> void:
	if elapsed<=0.:
		return
	if perch!=null and perch.p.distance_to(point)<radius+.24:
		perch = null
	for insect: Flier in fliers: # 只惊动靠近水面的个体。
		var away := insect.p-Vector3(point.x,-.08,point.y) # 受力向上，避免钻入水下。
		if away.length()<radius+.49:
			insect.dodge = (insect.dodge+away.normalized()*energy*.41).limit_length(.63)

## 在 [param p] 周围找一片能看见的叶子。目标被捞起或漂出时不追赶。
func _answer(p: Vector3) -> void:
	if silence>0. or dice.randf()>.35:
		return
	var nearest := 1.39 # 可应答的局部距离。
	for leaf: Drift.Floater in drift.bodies: # 仅选择已在水面的浮叶。
		if leaf.height>0. or leaf.kind not in [Drift.Kind.PAD,Drift.Kind.RAFT,Drift.Kind.BLOOM]:
			continue
		var distance := leaf.p.distance_to(Vector2(p.x,p.z)) # 闪光与停歇点相隔的距离。
		if distance>.229 and distance<nearest and Rect2(125.,106.,839.,405.).has_point(rig.project(leaf.p)):
			perch = leaf
			nearest = distance
	if perch!=null:
		answering = .0
		silence = dice.randf_range(7.,18.)

## 对 [param age] 秒的闪光保留柔和的拖尾；[param span] 表示整个亮起过程的秒数，返回 0 到 1。
func _pulse(age: float, span: float) -> float:
	return smoothstep(.0,.26*span,age)*(1.-smoothstep(.426*span,span,age))

## 打碎罐子后从 [param center] 开始散开，仍在水面上留下逐只移动的镜像。
func escape(center: Vector2) -> void:
	if released.size()>=GROUPS:
		released.pop_front()
	released.append(Vector4(center.x,center.y,.0,dice.randf_range(.0,TAU)))

## 返回 [param point] 附近虫群造成的短暂透光量。只影响水下可见度，不改变潜水、索敌或伤害。
func reveal(point: Vector2) -> float:
	var light := .0 # 多个罐子同处取最亮的一个。
	for cloud: Vector4 in released: # 扩散半径增长，光线缓慢衰减。
		var d := point.distance_to(Vector2(cloud.x,cloud.y)) # 水面米。
		var range_m := .92+1.87*smoothstep(.0,1.31,cloud.z) # 最大约三格。
		light = maxf(light,(1.-smoothstep(range_m*.69,range_m,d))*smoothstep(.0,.27,cloud.z)*(1.-smoothstep(2.1,FREED,cloud.z)))
	return light

## [param delta] 为真实秒数。以相机到罐口的射线求初始高度，避免萤火破罐时在屏幕上跳动。
func _escape_flight(delta: float) -> void:
	for index: int in range(released.size()-1,-1,-1): # 三组投影上限固定。
		var cloud := released[index] # 第三个分量为年龄。
		cloud.z += delta
		if cloud.z>=FREED:
			released.remove_at(index)
			continue
		released[index] = cloud
		var eye := rig.camera.position # 镜头已沉入水下时无需生成反光。
		if eye.y<.41:
			continue
		var origin := Vector3(cloud.x,.0,cloud.y).lerp(eye,.18/eye.y) # 罐口约在水上十八厘米。
		for i: int in 6: # 大角度错开各只的盘旋方向。
			var t := cloud.z # 不因槽位轮换改变年龄。
			var theta := float(i)*2.39996+cloud.w # 初始方向。
			var spread := 1.-exp(-1.42*t) # 先散开，再沿各自的飞路盘旋。
			var bearing := theta+.19*t+.27*sin(t*2.8+theta) # 微调翅向。
			var reach := (.68+.165*i)*spread+.043 # 近处一只落在水上。
			var height := (.073 if i==0 else .23+.059*i)+.061*cos(t*5.7+theta) # 每只升起的高度不同。
			var p := origin+Vector3(cos(bearing)*reach,(height-.18)*spread,sin(bearing)*reach) # 三维投影原点。
			var level := (.79+.21*cos(t*6.12+theta))*(1.-smoothstep(1.98+i*.16,FREED,t)) # 错峰熄灭。
			_show(p,level,.17+i*.096,bearing)

## [param delta] 按真实帧时长更新各条飞路，[param rain] 变大时萤光退入林下，暮色未至或相机沉水时关闭光晕和反光。
func advance(delta: float, rain: float) -> void:
	var dusk := smoothstep(.34,.94,rig.sky.y)*smoothstep(.12,1.23,rig.camera.position.y)*(1.-.96*smoothstep(.1,.71,rain)) # 昼夜与机位的可见性。
	if dusk<.002 and released.is_empty():
		if count>0:
			insects.visible_instance_count = 0
			lamps.visible_instance_count = 0
			gleams.visible_instance_count = 0
			count = 0
		elapsed = 0.
		perch = null
		return
	if insects==null:
		_prepare()
	elapsed += delta
	count = 0
	glints = 0
	_escape_flight(delta)
	silence -= delta
	for insect: Flier in fliers: # 飞行轨迹有近似 J 形的一次爬升。
		insect.bank.x = fposmod(insect.bank.x+6.-delta*Optics.BANK_SPEED,12.)-6.
		var age := fposmod(elapsed+insect.delay,insect.cycle) # 本轮亮起后的秒数。
		var beat := elapsed*.91+insect.bias # 回旋。
		var climb := smoothstep(.11,1.19,age)*(1.-smoothstep(1.37,3.47,age)) # 亮起后立即拔高。
		var height := .154+.09*cos(beat*1.39)+.25*climb # 在溪面上方觅偶。
		var center := Vector3(insect.bank.x+.43*cos(beat)+climb*.136,height,insect.bank.y+.29*sin(beat*.87)) # 飞路中心。
		insect.p = center+insect.dodge
		insect.dodge *= exp(-delta*2.84)
		var glow := _pulse(age,1.29)*dusk # 单次闪光。
		if glow<.006 or not rig.visible(insect.p,.19):
			continue
		if age-delta<.39 and age>=.39:
			_answer(insect.p)
		_show(insect.p,glow,insect.tint,beat)
	if perch!=null:
		answering += delta
		if not drift.bodies.has(perch) or answering>2.74:
			perch = null
		else:
			var place := perch.p+Vector2.from_angle(-perch.angle+.46)*perch.radius*.648 # 避开花心。
			_show(Vector3(place.x,.081,place.y),.94*_pulse(answering-2.,.73)*dusk,.587,perch.angle)
	insects.visible_instance_count = count
	lamps.visible_instance_count = count
	gleams.visible_instance_count = glints

## 在 [param p] 提交亮度 [param glow]、色相 [param tint] 与转向 [param angle] 的虫体。镜像从实际相机射线求水面交点。
func _show(p: Vector3, glow: float, tint: float, angle: float) -> void:
	if glow<.007:
		return
	var data := Color(glow,tint,sin(elapsed*89.+angle),.87+.26*tint) # 同一个亮点的几何与光晕。
	var pose := Transform3D(Basis(Vector3.UP,angle),p) # 腹部亮点对齐原点。
	insects.set_instance_transform(count,pose)
	insects.set_instance_custom_data(count,data)
	lamps.set_instance_transform(count,pose)
	lamps.set_instance_custom_data(count,data)
	count += 1
	var eye := rig.camera.position # 主摄影机的世界中心。
	var hit := (p*eye.y+eye*p.y)/(p.y+eye.y) # 镜像射线落点，忽略其高度分量。
	var size := .274+p.y*.936 # 灯越高，反光越宽。
	var reach := lerpf(2.19,1.33,smoothstep(2.,9.,eye.y)) # 掠射时倒光沿视线拉长。
	gleams.set_instance_transform(glints,Transform3D(Basis.from_scale(Vector3(size,1.,size*reach)),Vector3(hit.x,.0,hit.z)))
	gleams.set_instance_custom_data(glints,Color(p.x,p.y,p.z,glow))
	glints += 1
