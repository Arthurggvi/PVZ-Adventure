## 织布机的铰链、投梭和跌落。用移动过的米数定步距，八个脚尖独立着地，死亡时整机脱离碰撞体。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 七行真实透视。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 接驳轨与托盘共用一个脚点。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 第十七层给临镜的主体透印。原来的一层仍受机台深度缓冲遮挡。
const FORE := 1<<16
## 观察玻璃与台面前景分层，避免同时攀柱的同伴被带到镜前。
const GLASS := 1<<17
## 切换观察窗、井轨和平台的局部坐标系。
const Passage := preload("res://scripts/adventure/clock_tower/eternity/passage.gd")
## 实际支承面，铰链、额甲和腹节始终在同一坐标系内。
var carriage: Node3D
## 镜前换面与攀柱的抓握点。
var entry: Passage
## 竖轨上留下的定位丝。尾节离柱后由腹柄带动，前足压实前收回。
var silk: Array[MeshInstance3D] = []
## 镜头前每一次换足对应一枚短促触响。
var clutch_step := -1
## 从头至尾四对足在头胸甲上的关节。局部 X 沿身轴，Y 为成对分布的左右方向。
const COXAE := [Vector2(-.462,.41),Vector2(-.177,.536),Vector2(.137,.532),Vector2(.42,.414)]
## 参考雌性 Latrodectus elegans 的足节量测比。按腿、膝、胫、后跗、跗顺序，第一与第四对最长。
const BONES := [
	[6.55,1.89,4.89,6.20,1.94],
	[4.50,1.56,3.05,3.91,1.50],
	[3.39,1.42,2.06,3.35,1.17],
	[6.19,1.90,4.31,5.08,1.70],
]
## 躯干与测量值到场景米数的转换单位。
const SCALE := 1.586
## 按身长匹配机械足节的绝对长度。
const UNIT := .594
## 沿身轴与横向分别铺开，第三对短足紧贴胸侧。外侧另按平台钢梁厚度寻点。
const STANCE := [Vector2(-9.928,2.64),Vector2(-4.926,4.083),Vector2(.659,4.403),Vector2(8.113,3.538)]
## 八个足尖沿台面横轴的交错距离，消除前后脚在相机方向上的重合。
const SPLAY := [.879,.778,.571,1.145]
## 非同步着地。两根前足先探梁，末足接替旧抓点。
const TOUCH := [1.326,1.843,2.621,3.186]
## 抬足与前摆占整个步距的比例。
const SWING := .32
## 两次同足支撑之间的行走距离，米。
const PITCH := 2.46
## 前后两行的落针时刻错开。先从横梁后扑下，再从画面下沿翻上。
const JUMP := 3.771
## [param cue] 由肩、腕与落地撞击发出，[param where] 为关节的实际落点投影。
signal impact(cue: StringName, where: Vector2)
## 从外侧井壁攀爬的方向。正值是近侧的栏杆。
var flank := 1.
## 腹甲的质心、切向和空间朝向独立于落脚点。
var approach := .0
## 分列在黑瓷额甲下的两枚螯肢。
var pincers: Array[MeshInstance3D] = []
## 腹甲悬在头胸甲后端的细柄上，摆动比前身滞后。
var egg: MeshInstance3D
## 梭腹侧面的两枚摆轮与腹柄同时转向。
var springs: Array[MeshInstance3D] = []
## 背甲上嵌入的小型擒纵轮。
var shuttle: MeshInstance3D
## 胸壳内的擒纵大轮。
var ticker: MeshInstance3D
## 表盘内的三根时间轴。
var movement: Array[MeshInstance3D] = []
## 入场时刻对应的机台整秒。摆针和棘轮始终读相同的战斗拍。
var epoch := .0
## 着台产生的压缩。压缩继承身体真实下行速度。
var spring := .0
## 抱紧栏杆时交替改变髋部张角。
var lean := .0
## 上一物理帧里足尖在步态周期中的位置，用来锁定真实的下踏时刻。
var last_stride := .0
## 吊梁上的分次落脚，确保每个扣梁声音只出现一次。
var anchors := 0
## 机体翻过托盘前，只有悬挂运动而没有碾压。
var landed := false
## 机体在每一只脚离地后的世界脚点。
var feet: Array[Vector3] = []
## 机体在断裂时保存的姿态。
var dying_pose := Transform3D.IDENTITY
## 每一支脚在断裂的瞬间不再保持接触。
var wreck: Array[Vector3] = []
## 原生战斗单位，离场后不再读取。
var unit: Zombie000Base
## 步足与腹柄的共同承力部位。
var coat: Node3D
## 随观察者偏转的头部。
var mask: MeshInstance3D
## 六目镜，手册展示同样沿此轴运动。
const Gaze := preload("res://scripts/adventure/clock_tower/eternity/ocelli.gd")
## 每台机体的测距镜状态。
var gaze: Gaze
## 每种重复构件一次提交八条腿。前五段对应 [constant BONES]，其后为基节、棘轮和小齿轮。
const LEG_PARTS := ["femur", "patella", "tibia", "metatarsus", "harpoon", "coxa", "ratchet", "pin"]
## 各台织布机的姿态缓冲相互独立，不改动图鉴和另一台机器的网格资源。
var limbs: Array[MultiMesh] = []
## 大齿轮需要在擦过台沿时脱离机体，继续保留独立节点。
var wheels: Array[MeshInstance3D] = []
## 阴影读真实膝点，无需从实例缓冲回读。
var knees := PackedVector3Array()
## 脚下与甲板重合的接触暗部。
var shadow: MeshInstance3D
## 八足接触点和斜投影末端，沿平台表面投射到真实工位。
var silhouettes := PackedVector4Array()
## 同一具机体只为地面申请一张阴影接收材质。
var shade := ShaderMaterial.new()
## 机体自身的走时秒数，卡齿后停在当前齿位。
var time := .0
## 卡齿的受力和散出的游丝由战斗时钟驱动，独立于停下来的齿轮。
var daze := preload("res://scripts/adventure/clock_tower/eternity/daze.gd").new()
## 沿移动方向积累的米数，升降、镜头运动和回溯瞬移不在此内。
var distance := .0
## 刚体反冲的阻尼。
var recoil := .0
## 围绕甲板外侧梁的刚体轨迹。
const Runout := preload("res://scripts/adventure/clock_tower/eternity/runout.gd")
## 脱离后从抓点、失压程度和铰轴共同决定姿态。
var spill: Runout
## 还抓紧的爪尖使用这一个逆变换。
var return_to_body := Transform3D.IDENTITY
## 当前是否已经脱离实体。
var falling := false
## 脱离后的秒数。
var age := .0

## 在 [param parent] 所在三维图层给 [param actor] 安装一台独立机体。
## [param route] 指定攀爬路线，[param motion] 只在实战入场时需要。
func _init(parent: Node3D,actor: Zombie000Base = null,route := Passage.Route.RIM,motion: Passage.Motion = null) -> void:
	super(parent)
	unit = actor
	root.name = "Loom"
	surface.shader = preload("res://shaders/adventure/clock_tower/carapace.gdshader")
	carriage = axis(root,Vector3.ZERO)
	entry = Passage.new(route,motion)
	coat = axis(carriage,Vector3.UP*1.44,UP)
	put(coat,"arachne")
	shuttle = put(coat,"escapement",Vector3(.04,.0,.49))
	egg = put(coat,"egg")
	var chest := put(coat,"sternum",Vector3(-.031,.0,-.493),Basis(Vector3.RIGHT,PI)) # 腹面中线的发条座。
	ticker = put(chest,"kneel",Vector3(.0,.0,.126),Basis.IDENTITY,1.608)
	put(chest,"escapement",Vector3(.0,.0,.208),Basis.IDENTITY,.704)
	var port := put(egg,"chronometer",Vector3(.026,.0,-1.063),Basis(Vector3.RIGHT,PI),.956) # 玻璃下护桥。
	movement.append(put(port,"kneel",Vector3(-.181,.0,.108),Basis.IDENTITY,1.741))
	movement.append(put(port,"pin",Vector3(.318,.0,.108),Basis.IDENTITY,1.741))
	movement.append(put(port,"lancet",Vector3(.0,.0,.236)))
	for side: int in [-1,1]: # 金色护桥固定在两侧陶瓷壳上，只有内部齿盘运动。
		var hatch := put(egg,"rose_case",Vector3(-.05,side*.961,.466),face(Vector3(-.14,side*.912,.418),Vector3.BACK),1.017) # 侧面切线参考系。
		springs.append(put(hatch,"rose_train"))
	mask = put(coat,"fascia",Vector3(-.724,.0,.048))
	for side: int in [-1,1]: # 螯肢随额甲追踪，左右独立收拢。
		pincers.append(put(mask,"chelicera",Vector3(.172*side,-.252,.288)))
	gaze = Gaze.new(self,mask)
	for key: String in LEG_PARTS: # 网格、材质、阴影与近景层均沿用机体配置。
		var group := MultiMeshInstance3D.new() # 挂在原来足段所在的局部坐标系。
		var batch := MultiMesh.new() # 脚位仍按原来的左右八腿编号写入。
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = BANK.get_item_mesh(BANK.find_item_by_name(key))
		batch.instance_count = 8
		group.multimesh = batch
		group.material_override = surface
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		carriage.add_child(group)
		limbs.append(batch)
	knees.resize(8)
	for i: int in 8: # 可脱离的膝部齿轮与脚点一一对应。
		wheels.append(put(carriage, "kneel"))
		feet.append(Vector3.ZERO)
	if unit!=null:
		if entry.route==Passage.Route.COLUMN:
			for section: int in range(7): # 短线段按丝的实际松紧偏离弦，投影宽度在一像素上下。
				var strand := put(root,"dragline") # 真实几何，穿过井柱背面时被遮挡。
				strand.hide()
				silk.append(strand)
		shadow = MeshInstance3D.new()
		var patch := PlaneMesh.new() # 软阴影只在实际踏板高度出现。
		patch.size = Vector2(25.8,16.5)
		shadow.mesh = patch
		shadow.position.y = Deck.FACE+.033
		silhouettes.resize(8)
		shade.shader = preload("res://shaders/adventure/clock_tower/footprint.gdshader")
		shadow.material_override = shade
		root.add_child(shadow)
		flank = 1. if unit.lane>0 else -1.
		if not unit.has_meta(&"tower_lineage"):
			time = -.233 if flank>.0 and route!=Passage.Route.GLASS else .0
			unit.global_position.x = minf(unit.global_position.x,1147.)
			unit.move_component.update_previous_ground_global_x()
			unit.move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
			unit.hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
			unit.set_meta(&"tower_climbing",true)
		root.position = rail(unit)
		if unit.has_meta(&"tower_lineage"):
			time = JUMP+2.
			landed = true
		unit.signal_character_death.connect(_detach,CONNECT_ONE_SHOT)
	else:
		time = 4.23
		landed = true
	_pose(.0)
	if unit!=null:
		for item: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false): # 底面阴影始终留在承重板上。
			if item!=shadow:
				item.layers |= FORE
				if entry.route==Passage.Route.GLASS:
					item.layers |= GLASS
				item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		gaze.mount()

## 从 [param actor] 所在两排反求真实导轨中心。机身与梭刀都使用主行横坐标的逆投影。
static func rail(actor: Zombie000Base) -> Vector3:
	var lane := actor.lane-3 # 顶或底两排的中心。
	var h := Deck.rest(Vector2i(0,lane))+Motion.BERTH # 原生索敌脚点。
	var step := Deck.project(h+Vector3.RIGHT).x-Deck.project(h).x # 此通道一米占用的像素。
	h.x += (actor.global_position.x-Deck.project(h).x)/step
	h.z -= signi(lane)*Deck.STEP.y*.5
	h.y = .0
	return h

## 吊索脱扣后实体立刻失去碰撞。保留当时抓握点，身体翻过实际外栏再坠落。
func _detach() -> void:
	falling = true
	# 把离场时的攀爬坐标合到根轴，开场时因结算消失也不跳回平台。
	root.transform = root.transform*carriage.transform
	carriage.transform = Transform3D.IDENTITY
	spill = Runout.new(root.transform,coat.position,flank,landed)
	dying_pose = coat.transform
	wreck = feet.duplicate()
	shadow.hide()
	if daze.crown!=null:
		daze.crown.hide()
	surface.set_shader_parameter("stall",Vector3(daze.shutter,.0,.0)) # 失压不再复明，终止仍在足节上推进的波面。
	for thread: MeshInstance3D in silk: # 失压后松开残留的牵引索。
		thread.hide()
	impact.emit(&"unhook",Deck.project(coat.global_position))

## [param delta] 是有效战斗秒。返回假表示已经消失在井壁之后，可释放全部零件。
func advance(delta: float) -> bool:
	var old := time # 触发接触拍，低帧率不漏音。
	if falling:
		var since := age # 使用跨帧判断，低帧率下也只会发出一次撞击。
		age += delta
		root.transform = spill.topple(age,dying_pose.origin)
		return_to_body = root.transform.affine_inverse()
		surface.set_shader_parameter("dying",smoothstep(.461,1.994,age))
		_pose(smoothstep(.0,.871,age))
		if since<Runout.CONTACT and age>=Runout.CONTACT:
			spill.scrape(root,wheels[3 if flank<.0 else 7])
			if landed:
				impact.emit(&"abrasion",Deck.project(spill.joint))
		if since<Runout.BREAKAWAY and age>=Runout.BREAKAWAY:
			impact.emit(&"runout",Deck.project(coat.global_position))
		if since<Runout.ECHO and age>=Runout.ECHO:
			impact.emit(&"well",Deck.project(spill.joint)+Vector2(.0,424.))
		spill.fragments(age)
		if age>3.33:
			root.queue_free()
			return false
		return true
	last_stride = distance
	if is_instance_valid(unit) and unit.is_inside_tree():
		var stopped := landed and unit.is_stunned() # 机芯、螯肢和步态同时停在咬合点，计时器仍按战斗秒前进。
		if not stopped:
			time += delta
		if stopped or daze.left>.0:
			var timer: Timer = unit.all_timer[Character000Base.E_TimerType.Stun] # 直接读取当前期限，续期或回拨不另起动画计时器。
			var remaining := timer.time_left if stopped else .0 # 脱离控制时立即撤销余光。
			if daze.advance(root,delta,remaining):
				impact.emit(&"seize",Deck.project(shuttle.global_position))
			elif not stopped:
				impact.emit(&"engage",Deck.project(shuttle.global_position))
			surface.set_shader_parameter("stall",Vector3(daze.shutter,daze.since,remaining))
		var here := rail(unit) # 倒带不触发数十次假踏步。
		var drift := root.position.x-here.x # 通过真实位移取样，零速时不在原地打滑。
		if absf(drift)<.4 and landed and not stopped:
			distance += drift
		root.position = here
		recoil = float(unit.get("recoil"))
	else:
		root.queue_free()
		return false
	if not landed and entry.route!=Passage.Route.RIM:
		var grip := floori(2.*entry.travel/entry.stride()) # 每次换足只发出一次触响。
		if time>.046 and time<2.274 and grip!=clutch_step:
			clutch_step = grip
			impact.emit(&"pane" if entry.route==Passage.Route.GLASS else &"talon",Deck.project(carriage.to_global(feet[grip%8])))
	while not landed and entry.route==Passage.Route.RIM and anchors<4 and time>=TOUCH[anchors]:
		impact.emit(&"grapple" if anchors==0 else &"talon",Deck.project(root.position+feet[anchors+(4 if flank<.0 else 0)]))
		anchors += 1
	if old<2.316 and time>=2.316:
		impact.emit(&"heave",Deck.project(coat.global_position))
	if not landed and time>=JUMP:
		landed = true
		unit.set_meta(&"tower_climbing",false)
		unit.move_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
		unit.hurt_box_component.enable_component(ComponentNormBase.E_IsEnableFactor.Character)
		impact.emit(&"land",Deck.project(root.position))
	_pose(.0)
	return true

## 上方由吊索垂下，近侧由井壁翻上。前足扣住梁后胸部越过边缘，腹部最后离壁。
func _vault() -> void:
	if entry.route!=Passage.Route.RIM:
		entry.sample(time,root.position,_walk_pose(),JUMP,SCALE)
		carriage.transform = entry.plane
		coat.transform = entry.body
		approach = 1.-entry.change
		shadow.visible = time>JUMP-.35
		return
	var near := flank>.0 # 近侧先露出钩爪，远侧先在工作窗前露出卵形剪影。
	var close := smoothstep(.046,2.257,time) # 顺壁接近。
	var up := smoothstep(1.14,2.695,time) # 两组长足先挂上，身体借势提起。
	var settle := smoothstep(2.434,JUMP,time) # 俯冲后的缓冲。
	var start := Vector3(3.714,-6.718,4.83) if near else Vector3(3.53,14.584,-6.491) # 井壁外的两处停栖点。
	var ledge := Vector3(.39,-.498,3.392) if near else Vector3(.54,4.274,-3.669) # 栏杆的外侧。
	var crest := Vector3(-1.312,5.521,2.496) if near else Vector3(-1.573,5.64,-1.767) # 一次短促腾越的重心极点。
	var rest := _walk_pose() # 最后一帧与地面的初始相位连续。
	var center := start.lerp(ledge,close).lerp(crest,up).lerp(rest.origin,settle) # 不响应跳跃中的镜头偏移。
	var facing := lerpf(.452 if near else .837,.431,up) # 头胸甲先向机台偏转。
	var pitch := lerpf(-.876 if near else .913,-.037,up) # 沿壁上爬时头高，垂降时头低。
	var cant := (-.97 if near else .593)*(1.-up) # 把大部分足尖向内翻过梁缘。
	var start_frame := Basis(Vector3.RIGHT,cant)*Basis(Vector3.UP,facing)*Basis(Vector3.BACK,pitch)*UP # 腹足先卷后舒张。
	coat.transform = Transform3D(start_frame.slerp(rest.basis.orthonormalized(),settle).scaled(Vector3.ONE*SCALE),center)
	approach = 1.-settle
	shadow.visible = up>.63
	shadow.scale = Vector3.ONE*(.69+.31*settle)

## 足尖支撑时前身贴梁，后腹在两侧交替借力时有少量迟滞。身体始终在行进的真实轨道旁。
func _walk_pose() -> Transform3D:
	var phase := TAU*distance/PITCH # 运动相位只由当前路程决定。
	lean = smoothstep(JUMP,JUMP+1.576,time)*(.5+.5*sin(distance*.816-.72))
	var outside := (-.718+.367*lean) if flank>.0 else (.427+.197*lean) # 承重侧逐渐探出侧梁。
	var y := (2.443 if flank>.0 else 1.736)+.077*cos(phase*2.)-.151*recoil+.041*sin(time*2.017)-.428*spring # 胸板离地高度。
	var origin := Vector3(-.572+.126*recoil,y,flank*outside+.076*sin(phase)) # 保持咬合点邻接角色坐标。
	var tilt := -.119-.026*flank+.086*flank*lean+.047*sin(phase) # 腹部压向外侧，重心转移。
	var yaw := (.183 if flank>.0 else .491)+.042*cos(phase)+.052*sin(distance*.5) # 顶部与侧面的两只分别向玩家和前方略偏。
	var pitch := .028-.027*sin(2.*phase)-.088*spring # 前足制动时头胸先栽向承台。
	origin += Vector3(.31*daze.recoil,-(.54 if flank>.0 else .34)*daze.crouch-.196*daze.recoil,.0)
	tilt += flank*(.093*daze.crouch+.139*daze.recoil)
	pitch += .142*daze.crouch+.114*daze.recoil
	var frame := Basis(Vector3.RIGHT,tilt)*Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,pitch)*UP # 胸腹对准梁的方向。
	return Transform3D(frame.scaled(Vector3.ONE*SCALE),origin)

## [param i] 指定足号，[param hinge] 为基节关节。返回相对行进轨的抓握点。
func _foot(i: int,hinge: Vector3) -> Vector3:
	var j := i%4 # 前探、拉拽、支承、后蹬。
	var side := -1. if i<4 else 1. # 正侧朝向镜头。
	var outer := flank==side # 这一侧抓裙梁，其余四脚踩台面。
	if falling:
		return spill.release(i,wreck[i],hinge,return_to_body,age)
	var cycle := (i/4+j)*.5+.044*j+.392 # 相位偏移使两侧交替落脚。
	var q := fposmod(distance/PITCH+cycle,1.) # 邻脚分在对角两组，后足相对前足滞后。
	var progress := q-.5+.5*SWING # 落地时 dx/d路程=1，与向左行驶的机身速度抵消。
	var lift := .0 # 踏板零点以上的提足高度。
	if q<SWING:
		progress += 1.-smoothstep(.0,SWING,q)
		lift = (.82+.207*cos(j*2.))*pow(sin(PI*q/SWING),1.49)*(1.-daze.crouch) # 卡齿时仅放低悬空足，支撑足不横滑。
	var stance: Vector2 = STANCE[j] # 同一对腿的共同姿态。
	var x := stance.x+side*float(SPLAY[j])+PITCH*progress # 左右交错，侧视时保留八个爪尖。
	var z := side*(stance.y if not outer else 1.974+.207*sin(j*2.17)) # 接触时支点不会随胸腔晃动。
	var foot := Vector3(x,Deck.FACE+lift if not outer else -.663+lift,z+side*lift*.296) # 抓住平台外缘下的横桁。
	if landed and distance>last_stride and floori(distance/PITCH+cycle-SWING)>floori(last_stride/PITCH+cycle-SWING):
		impact.emit(&"stomp",Deck.project(carriage.to_global(foot)))
	if time<JUMP:
		if entry.route!=Passage.Route.RIM:
			return entry.foot(i,time,JUMP,foot)
		var touch := float(TOUCH[j])+(.159 if outer else .0) # 前后依次扣住出井的梁。
		var grip := smoothstep(touch-.964,touch,time) # 爪尖先伸到落点上方再扣紧。
		var rest := coat.transform*Vector3(stance.x*.457,-side*(.741+.487*j),-.617-.093*j) # 靠在外墙的短跨距姿态。
		var arch := sin(PI*grip) # 先避开横杆，末端落下。
		foot = rest.lerp(foot,grip)+Vector3(-.473,1.17,.617*side)*arch
	return foot

## [param delta] 为图鉴的观察时间。八足保持站立，背板调速器、红光和上弦把杆继续运动。
func exhibit(delta: float) -> void:
	if unit!=null:
		return
	time += delta
	distance = PITCH*5./9.
	last_stride = distance
	surface.set_shader_parameter("clock",time)
	_pose(.0)

## [param fold] 是失压回收进度。螯肢收紧、腹柄摆动和八足承重在同一个三维坐标系解算。
func _pose(fold: float) -> void:
	var phase := TAU*distance/PITCH # 跨步相位。
	var press := recoil*recoil # 受击的短冲量。
	var bounce := maxf(.0,time-JUMP) # 离首次踏地的有效秒数。
	spring = sin(bounce*11.871)*exp(-bounce*4.) if entry.route==Passage.Route.RIM else .0
	if falling:
		coat.transform = dying_pose
	elif not landed:
		_vault()
	else:
		approach = .0
		entry.close = .0
		carriage.transform = Transform3D.IDENTITY
		coat.transform = _walk_pose()
		if is_instance_valid(shadow):
			shadow.visible = true
			shadow.scale = Vector3.ONE
	if daze.left>.0 and not falling:
		daze.crown.position = root.to_local(shuttle.global_position)
	var clock := maxf(.0,epoch+time) # 表针与机芯一同停走，恢复时从原齿位续转。
	var index := floorf(clock)+smoothstep(.012,.128,fposmod(clock,1.)) # 先脱开棘爪，再锁回槽底。
	var tooth := (index-.57*daze.recoil)*TAU/18. # 卡住瞬间反弹半齿，两枚啮合轮同步反向。
	ticker.rotation.z = -tooth
	movement[0].rotation.z = tooth
	movement[1].rotation.z = PI/12.-1.5*tooth
	movement[2].rotation.z = PI*.5-TAU*index/60.+.074*sin(PI*fposmod(clock,1.))*exp(-fposmod(clock,1.)*8.)
	var nod := -.239+.052*cos(phase-.72)+.031*sin(2.718*time)-.112*spring # 腹甲独立转动，腹柄保持连续。
	nod += .137*daze.crouch-.212*daze.recoil # 前胸顿住后梭腹仍绕腰轴摆动。
	var hinge := Vector3(.663,.0,.014) # 对侧弯曲时腰部不能张开。
	var lower := Basis(Vector3.BACK,.058*sin(phase-.832)+.053*approach)*Basis(Vector3.UP,nod) # 先落胸，后落腹。
	egg.transform = Transform3D(lower,hinge+lower*Vector3(1.22,.0,.014))
	if not silk.is_empty() and not falling:
		_drawline()
	shuttle.rotation.z = time*.971+phase*.524-.88*daze.recoil
	for spring_wheel: MeshInstance3D in springs: # 擒纵轮随步足发力，一秒止动一次。
		spring_wheel.rotation.z = .42*sin(time*TAU)+floorf(time)*TAU/29.+phase*.15+.71*daze.recoil
	var look := Vector3(-1.,-.491+.061*sin(phase),.354-.14*press) # 两组测距眼能够绕额甲作小幅追踪。
	look.z -= .51*daze.crouch
	var eye := coat.global_basis.inverse()*(Deck.camera().origin-coat.global_position) # 翻入时迎向镜头，随后转向前进轨道。
	mask.basis = face(look.normalized().slerp(eye.normalized(),.126+.273*approach+.17*entry.still),Vector3.BACK)
	gaze.animate(maxf(.0,time-(.037 if entry.route!=Passage.Route.RIM else 1.012)),phase,approach,flank,fold,entry.close,entry.still,daze.shutter)
	surface.set_shader_parameter("iris_light",gaze.strength)
	surface.set_shader_parameter("mandible",mask.global_transform*Vector3(.0,-.082,.463))
	for i: int in range(2): # 紧贴口器的两枚小螯，只有在实际翻台时才张开。
		var s := -1. if i==0 else 1. # 右侧镜像。
		var aperture := .112+.117*cos(time*5.06+phase*.73)+.208*approach # 夹持行程。
		aperture = lerpf(aperture,.029,daze.crouch)
		pincers[i].basis = Basis(Vector3.UP,s*aperture)*Basis(Vector3.RIGHT,.74+.109*sin(time*3.59))*Basis.from_scale(Vector3(s,1.,1.))
	for i: int in range(8): # 安装在头胸甲而非卵腹，腹部摆动不拉长足根。
		var j := i%4 # 胸节序号。
		var side := -1 if i<4 else 1 # 有向侧别。
		var root_xy: Vector2 = COXAE[j] # 基节刚性安装点。
		var start := coat.transform*Vector3(root_xy.x,-side*root_xy.y,-.082) # 胸板下的足窝。
		_limb(i,j,side,start,_foot(i,start),fold)
	surface.set_shader_parameter("seconds",time)
	surface.set_shader_parameter("pressure",press*.616+.27*approach)
	surface.set_shader_parameter("strike",smoothstep(.933,1.,recoil)*.372*(1.-fold))

## 前两对足落地后腹部卷线。金丝由真实吐丝器沿着铸边延伸，在失张时稍向下弯。
func _drawline() -> void:
	var tension := entry.pull if not falling and not landed else .0 # 仅在攀柱、扑跃和着台之间可见。
	var outlet := root.to_local(egg.to_global(Vector3(1.421,.0,.0))) # 丝从最后一枚腹节伸出。
	var point := outlet # 第一小段的固定端。
	for i: int in range(silk.size()): # 所有曲段共用弦长与各自的弧垂。
		var line := silk[i] # 遮挡和机台保持同一深度。
		line.visible = tension>.039
		if line.visible:
			var step := (i+1.)/silk.size() # 从尾端到墙上铸边的线参数。
			var to := outlet.lerp(entry.link,step*tension) # 松手时回收到腹甲。
			to.y -= (.149+.387*(1.-tension)+.102*cos(time*11.))*sin(PI*step)
			line.transform = shaft_frame(point,to,Vector3.UP,tension*.831)
			point = to

## [param i] 是完整腿号，[param j] 是头至尾序号，[param side] 为台面左右侧。
## 从 [param start] 到 [param end]，将五节的固定长度合成两条弦，按余弦定理解出折角。
## [param fold] 使失压时足尖向内收。不可达的抓点只让爪尖暂离表面，绝不伸缩骨长。
func _limb(i: int,j: int,side: int,start: Vector3,end: Vector3,fold: float) -> void:
	var lengths: Array = BONES[j] # 本足的固定比例。
	var direction := coat.basis.orthonormalized()*Vector3(-.241 if j==0 else (j-1.5)*.53,-side*.669,.647 if j<2 else .217).normalized() # 髋部先向外伸，再抬膝。
	var hip := start+direction*(.58 if j!=2 else .391) # 腿节支点。
	var reach := end-hip # 目标向量。
	var span := maxf(.001,reach.length()) # 目标距离。
	var forward := reach/span # 目标水平轴。
	var lateral := Vector3((j-1.41)*.145,.0,side*float([-.221 if side>0 else .299,.437,.843,.508][j])) # 前后两侧的膝盖向外分开。
	var wish := Vector3.UP+lateral*(.73+.52*fold) # 同一平面上的多个关节始终沿足的外侧折起。
	var up := wish-forward*forward.dot(wish) # 锁定膝盖朝向，避免越过脚尖上方时翻转。
	if up.length_squared()<.0001:
		up = Vector3.RIGHT.cross(forward)
	up = up.normalized()
	var close := clampf(1.-span/(float(lengths[0])*UNIT*3.21),.0,1.) # 距离较近时同时收紧第二和第三道弯。
	var alpha := (.846 if j==0 else .591)+close*.666 # 膝节与腿节的夹角。
	var beta := .559+close*.612 # 后跗节向下收。
	var gamma := beta+.21+.33*close # 爪尖维持向下的挂扣角。
	var a := Vector2.RIGHT*float(lengths[0])+Vector2.from_angle(-alpha)*float(lengths[1]) # 腿节和短膝节的弦。
	var b := Vector2.RIGHT*float(lengths[2])+Vector2.from_angle(-beta)*float(lengths[3])+Vector2.from_angle(-gamma)*float(lengths[4]) # 胫节之后向内弯曲的弦。
	var u := a.length()*UNIT # 近端有效半径。
	var v := b.length()*UNIT # 远端有效半径。
	var d := clampf(span,absf(u-v)+.002,u+v-.002) # 超出可达范围时退回圆环边缘。
	var theta := acos(clampf((d*d+u*u-v*v)/(2.*d*u),-1.,1.))-a.angle() # 沿局部竖轴抬起。
	var phi := -acos(clampf((d*d+v*v-u*u)/(2.*d*v),-1.,1.))-b.angle() # 落向同一平面上的目标。
	var gauge := 1.173-.079*j+.178*float(j==3) # 前后长足承重，支撑足稍细。
	var joint := hip # 各节逐次从上一节的终点装配。
	limbs[5].set_instance_transform(i,shaft_frame(start,hip,Vector3.UP,1.12*gauge))
	var angles := [theta,theta-alpha,phi,phi-beta,phi-gamma] # 一条腿只计算一次五个绝对角。
	for n: int in range(5): # 各节保持真实的短弯与长度。
		var angle: float = angles[n] # 当前绝对方向。
		var next := joint+(cos(angle)*forward+sin(angle)*up)*(float(lengths[n])*UNIT) # 固定长度的下一处关节。
		limbs[n].set_instance_transform(i,shaft_frame(joint,next,up,gauge))
		if n==0:
			knees[i] = next
			var axis := forward.cross(up).normalized() # 由腿节抬起的实际平面决定轴向。
			var link := cos(theta-alpha)*forward+sin(theta-alpha)*up # 膝节载架的有向节线。
			var support := face(axis,link) # 传动轮在同一平面上相切。
			limbs[6].set_instance_transform(i, Transform3D(support.scaled(Vector3.ONE*gauge),next))
			var outside := -1. if j<2 else 1. # 同一对的齿轮固定在膝节一侧，越过镜头也不会跳面。
			var bearing_face := next+axis*(outside*.161*gauge) # 预留足壳外侧的法向间隙。
			var spin := theta-phi # 屈伸角直接驱动大齿轮，十二齿小轮反向转动一倍半。
			if not wheels[i].top_level:
				wheels[i].transform = Transform3D((support*Basis(Vector3.BACK,spin)).scaled(Vector3.ONE*gauge),bearing_face)
			limbs[7].set_instance_transform(i, Transform3D((support*Basis(Vector3.BACK,-1.5*spin)).scaled(Vector3.ONE*gauge),bearing_face+link*(gauge*.172*5./3.)))
		joint = next
	feet[i] = joint

## [param light] 给出井顶的光源方位，[param hue] 给出楼层色，[param energy] 给出实际曝光量。
## 下肢接触影从每只脚尖延伸到膝点的斜投影。托盘翻转时没有连续的接影平面，收回投影。
func cast_shade(light: Vector3,hue: Vector3,energy: float) -> void:
	if falling or not is_instance_valid(shadow) or not shadow.visible:
		return
	var slope := -Vector2(light.x,light.z)/maxf(.567,light.y) # 掠射光的投影在栏杆外截断。
	for i: int in range(8): # 只提交真实在台面的落脚点。
		var foot := feet[i] # 低于机台的针尖投影在侧裙板外。
		var knee: Vector3 = knees[i] # 膝部在主轴局部空间。
		var end := Vector2(knee.x,knee.z)+slope*(knee.y-Deck.FACE)*.59 # 膝关节在甲板上的斜投影。
		var start := Vector2(foot.x,foot.z)+slope*maxf(.0,foot.y-Deck.FACE) # 脚尖落下前离地的缝隙。
		silhouettes[i] = Vector4(start.x,start.y,end.x,end.y)
	var belly := coat.transform*Vector3(.941,.0,.0) # 下腹的椭圆投影略收窄。
	var cast := Vector2(belly.x,belly.z)+slope*maxf(.0,belly.y-Deck.FACE)*.533 # 底部较宽的机械阴影。
	shade.set_shader_parameter("legs",silhouettes)
	shade.set_shader_parameter("origin",Vector2(root.position.x,root.position.z))
	shade.set_shader_parameter("focus",cast)
	shade.set_shader_parameter("lamp",hue)
	shade.set_shader_parameter("flux",energy)
