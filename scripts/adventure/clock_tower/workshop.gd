## 塔壁五层工位。这里保存受力构件的轴心与行程，近景和战斗共用同一台升降机。
extends RefCounted

## 共用的机加工台。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 与纵桥和横桥同轴的凸轮时钟。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 从列距推导上料口和炉口的位置。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 运输层挂住夹具的钢索滑座。
var baskets: Array[Node3D] = []
## 夹持两侧的半爪从耳轴张开，脱手后空载回升。
var fingers: Array[Node3D] = []
## 晶石先随横担下降，在座孔前沿深度送入，随后绕差动轴转动。
var cargo: Array[Node3D] = []
## 三组转炉及其熔流。
var kettles: Array[Node3D] = []
## 每股抛物线由十六段热金属衔接。
const LENGTH := 16
## 落进浇口的三束金属。
var casting: MultiMesh
## 三处受料口在机台中的真实坐标和首股熔流落槽后的秒数；负值表示尚未进料。
var inlets := PackedVector4Array()
## 热屑的发射位置固定在接料斗内。
var plumes: Array[MultiMeshInstance3D] = []
## 黄道和极轴的两个独立支点。
var gimbals: Array[Node3D] = []
## 沿环架行进的指星针与对重。
var transit: Node3D
## 钟肩吊轴。两口钟的直径影响悬挂高度和振动周期。
var chimes: Array[Node3D] = []
## 敲击钟腰的重锤，当地时刻第 7.74 和 10.74 拍触钟。
var hammers: Array[Node3D] = []
## 主钟发条芯和月份逆跳针。
var winders: Array[Node3D] = []
## 每座塔壁一层独立结构，换面前已在取景范围外。
var rigs: Array[Node3D] = []
## 避免重置同一工位的子树。
var selected := -1

## 将五组工作面接到 [param bench] 的 [param wall]。一座塔壁只会显示当前标高对应的工作面。
func _init(bench: Assembly, wall: Node3D) -> void:
	for i: int in range(5): # 吊架位置都相对于驱动轮的节圆中心。
		rigs.append(bench.axis(wall,Vector3.ZERO))
		rigs[i].hide()
	_transit(bench,rigs[0])
	_foundry(bench,rigs[1])
	_sky(bench,rigs[2])
	_bells(bench,rigs[3])
	_crown(bench,rigs[4])

## [param bench] 将两根对称绳轨装到 [param root]。夹持器在齿轮背后卸载，回程从货井里空载升起。
func _transit(bench: Assembly, root: Node3D) -> void:
	for lane: int in [-3,-2,-1,1,2,3]: # 中间一根轴为固定校时原点，不穿过货箱。
		var x := float(lane)*Deck.STEP.x # 与梁上的六个非零轴号对齐。
		var carriage := bench.axis(root,Vector3(x,.0,1.355)) # 横担走过轮系前方，余数刻在下缘。
		bench.put(carriage,"basket",Vector3.ZERO)
		baskets.append(carriage)
		for side: int in [-1,1]: # 耳轴受力面相对，夹住六棱石的斜棱。
			var joint := bench.axis(carriage,Vector3(side*.559,.817,.0)) # 耳轴只负责张合。
			bench.put(joint,"jaw",Vector3.ZERO,1.,Basis.from_scale(Vector3(side,1.,1.)))
			fingers.append(joint)
		cargo.append(bench.put(root,"gem",Vector3(x,.0,1.355),.278))

## 以 [param bench] 将 [param root] 上的转炉、落槽和火花定位在同一根抛物线上。
func _foundry(bench: Assembly, root: Node3D) -> void:
	bench.put(root,"mantle",Vector3.ZERO)
	var columns: Array[Transform3D] = [] # 三束连续热流只占一次绘制。
	inlets.resize(3)
	columns.resize(3*LENGTH)
	columns.fill(Transform3D.IDENTITY)
	casting = bench.batch(root,"stream",columns).multimesh
	for j: int in range(-1,2): # 浇注顺序沿着同一根主轴分三个相位。
		var x := float(j)*Deck.STEP.x*2. # 炉口对应七轴中的第二、第四和第六列。
		var well := Vector3(x+1.695,.097,2.531) # 圆形接料口中心，底部与十字床管线接通。
		var pan := bench.axis(root,Vector3(x-.979,2.159,.164)) # 水平耳轴。
		kettles.append(pan)
		bench.put(pan,"ladle",Vector3.ZERO,1.,Assembly.UP)
		bench.put(root,"hopper",well,1.,Assembly.UP)
		bench.link(root,"gold_rod",well+Vector3.DOWN*1.838,Vector3(x+1.695,-1.734,4.31),.276)
		plumes.append(_plume(bench,root,well))

## 每个 [param well] 在 [param root] 内有独立的撞击水花。[param bench] 承担公共几何。
func _plume(bench: Assembly, root: Node3D, well: Vector3) -> MultiMeshInstance3D:
	var nozzle := bench.axis(root,well) # 火星起点。
	var steam := MultiMeshInstance3D.new() # 多数实例是落槽金屑，少量为凝结水汽。
	var points := MultiMesh.new() # 轨迹与余晖在顶点阶段计算。
	points.transform_format = MultiMesh.TRANSFORM_3D
	points.mesh = QuadMesh.new()
	points.instance_count = 107
	for j: int in range(points.instance_count): # 左右溅射以孔位为原点。
		points.set_instance_transform(j,Transform3D.IDENTITY)
	steam.multimesh = points
	steam.custom_aabb = AABB(Vector3(-2.7,-1.6,-2.7),Vector3(5.4,6.9,5.4))
	var gas := ShaderMaterial.new() # 每个出料口有不同的热惯性。
	gas.shader = preload("res://shaders/adventure/clock_tower/furnace.gdshader")
	gas.set_shader_parameter("seed_value",well.x)
	steam.material_override = gas
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nozzle.add_child(steam)
	return steam

## [param root] 中的量角架跨在 [param bench] 的两个同轴轴承间，中央透光孔无背板。
func _sky(bench: Assembly, root: Node3D) -> void:
	bench.put(root,"sight",Vector3.ZERO)
	var axis := Vector3(0.,1.337,-3.267) # 两座轴承的中点。
	var rim := bench.axis(root,axis) # 第一重赤道仪。
	gimbals.append(rim)
	bench.put(rim,"astrolabe",Vector3.ZERO,8.113)
	var cradle := bench.axis(rim,Vector3.ZERO) # 第二重黄道架随外框一起俯仰。
	gimbals.append(cradle)
	bench.put(cradle,"zodiac",Vector3.ZERO,6.184)
	transit = bench.axis(cradle,Vector3.ZERO)
	for side: int in [-1,1]: # 内环的短叉固定在两条相对的极轴上。
		var journal := axis+Vector3.RIGHT*side*8.136 # 伸到镜环后平面，留出黄道架朝前转的净空。
		bench.link(root,"rod",journal,journal+Vector3.BACK*3.41,.37)
		bench.link(cradle,"gold_rod",Vector3(.0,side*5.932,.0),Vector3(.0,side*8.132,.0),.127)
		bench.put(cradle,"bearing",Vector3(.0,side*7.75,.0),.481)
		var planet := Vector3(6.01*side,.0,.25) # 一边是行星取样镜，另一边是月球对重。
		bench.put(transit,"lapis" if side>0 else "moon",planet,.922 if side>0 else .651)
		bench.put(transit,"ecliptic",planet,1.269,Basis(Vector3.UP,.824*side))

## [param bench] 将两口钟的钟肩悬在 [param root] 上方，重锤支点设在外侧，杆长由触钟点反推。
func _bells(bench: Assembly, root: Node3D) -> void:
	bench.put(root,"belfry",Vector3.ZERO)
	for i: int in range(2): # 低音钟的大口径需要较长的摆杆。
		var side := i*2-1 # 相对机台中线。
		var scale := 1.544 if i==0 else 1.983 # 两枚重锤压力不同。
		var center := Vector3(side*4.47,4.112,.0) # 钟肩。
		var handle := bench.axis(root,center) # 铜钟在这个横销上摆动。
		chimes.append(handle)
		bench.put(handle,"bell",Vector3.DOWN*1.309*scale,scale,Assembly.UP)
		var pivot := Vector3(side*8.581,2.571,.249) # 从外侧击打，夹角取自开口下沿。
		var hammer := bench.axis(root,pivot) # 敲钟的双臂。
		hammers.append(hammer)
		bench.put(root,"pinion",pivot+Vector3.FORWARD*.537,.989)
		bench.put(hammer,"bearing",Vector3.BACK*.262,.58)
		var hit := center+Vector3(side*(scale*.961+.37),-2.098*scale,.248)-pivot # 锤头中心的接触位置。
		bench.link(hammer,"rod",Vector3.ZERO,hit,.149)
		bench.link(hammer,"gold_rod",hit*.404,hit*.897,.188)
		bench.put(hammer,"aurum",hit,.491)
		bench.link(hammer,"rod",Vector3.ZERO,-hit*.411,.121)
		bench.put(hammer,"pinion",-hit*.411,.438)

## 主钟的两组发条以 [param bench] 的外轮轴端为动力，在 [param root] 上按相反方向上弦。
func _crown(bench: Assembly, root: Node3D) -> void:
	bench.put(root,"sight",Vector3.ZERO)
	for side: int in [-1,1]: # 月相和时差各用一根弹簧。
		var axle := Vector3(7.531*side,1.337,.427) # 对齐塔壁机座。
		bench.put(root,"astrolabe",axle,2.787)
		bench.put(root,"meter",axle+Vector3.FORWARD*.773,2.378)
		var barrel := bench.axis(root,axle) # 卷入主钟的金丝发条。
		winders.append(barrel)
		bench.put(barrel,"spring",Vector3.ZERO,2.201)
		bench.put(barrel,"hand",Vector3.BACK*.467,2.341)
		bench.put(barrel,"bearing",Vector3.BACK*.478,.541)

## 读取 [param machine] 的传动比和相位。[param kind] 为当前工作面，[param live] 区分抵达和已经离开的工位。
func engage(machine: Motion, kind: int, live: bool) -> void:
	if kind!=selected:
		if selected>=0:
			rigs[selected].hide()
		rigs[kind].show()
		selected = kind
	var beat := machine.beat if live else Deck.PERIOD # 离开后保持刚完成的进给量。
	var phase := machine.index_angle if live else 1. # 左右取同一转角。
	match kind:
		0:
			for j: int in range(baskets.size()): # 货架沿差动轴依次落下，从中间一对开始。
				var lane := j-3 if j<3 else j-2 # 校时座顺序，跳过固定中轴。
				var local := beat-.102*(absi(lane)-1) # 夹具从近轴到外侧分三次制动。
				var y := lerpf(9.3,1.337,Motion.haul((local-5.021)/2.85,.24)) # 先准确降到轴心高度。
				var seat := Motion.cam((local-7.884)/.319) # 到底后沿轮轴推进。
				var release := Motion.cam((local-8.129)/.381) # 尖端进入镶座后两爪才放开。
				baskets[j].position.y = y+7.963*Motion.haul((local-8.487)/2.176,.282)
				fingers[2*j].rotation.z = -.461*release
				fingers[2*j+1].rotation.z = .461*release
				cargo[j].position.y = y
				cargo[j].position.z = lerpf(1.355,.721,seat)
				cargo[j].rotation.z = arbor_angle(machine,lane,live)
		1:
			_pour(beat,machine.stop==2)
		2:
			var latch := Motion.cam((beat-6.718)/1.457) # 侧轴到位才驱动观测环偏转，两层用不同的刻度。
			var opening := machine.stop==4 if live else machine.stop==5 # 上一站保留自己的刻度。
			var line := latch*(.359-.66*phase) # 两只互相垂直的转动副在中间短暂停歇。
			gimbals[0].rotation.x = (.388 if opening else .619)-latch*(.582 if opening else .447)+line*.783
			gimbals[1].rotation.y = (.993 if opening else -.993)*(.727-phase*1.454)
			transit.rotation.z = PI*(.117-.368*phase) if opening else PI*(.109+.427*phase)
		3:
			for j: int in range(2): # 抬锤、落锤、震动、消音依次发生。
				var dt := beat-7.74-j*3. # 以锤头接钟为零。
				var side := j*2-1 # 两口钟向内敲。
				var strike := .713*Motion.cam((dt+.813)/.813) if dt<.0 else .713*exp(-4.619*dt) # 锤头在零位回弹。
				hammers[j].rotation.z = side*(.713-strike)
				chimes[j].rotation.z = -.297*side*sin(dt*(3.473 if j==0 else 3.11))*exp(-dt*.717) if dt>.0 else .0
		4:
			for j: int in range(2): # 从两侧齿条各收进两段等距丝带。
				winders[j].rotation.z = (j*2-1)*(PI*.126+phase*TAU*.72)

## [param t] 以秒计。[param second] 指示炉前配料还是铸锭出炉。喷流的起点由转炉真实口沿给出。
func _pour(t: float, second: bool) -> void:
	var slots := 0 # 熔流前端和尾端都沿同一条抛物线运动。
	for j: int in range(3): # 出料凸轮向邻座传递。
		var local := t-(10.198 if second else 7.315)-.289*(2-j if second else j) # 依次翻转，回程从另一侧起。
		var lean := Motion.cam(local/.917)*(1.-Motion.cam((local-2.07)/1.098)) # 左右耳轴共用倾角。
		var pot := kettles[j] # 刚性浇口，内壁热度与偏角同步。
		pot.rotation.z = -.763*lean
		var lip := pot.transform*Vector3(1.775,.797,.0) # 用真实姿态变换，浇道不会和炉口分离。
		var target := Vector3(pot.position.x+2.674,.034,2.531) # 料斗中心。
		var head := clampf((local-.513)/.421,.0,1.) # 重力作用下先填满弯曲的第一段。
		var end := clampf((local-2.494)/.43,.0,1.) # 停流后抛出的液滴继续运行。
		var hit := smoothstep(.84,1.072,local)*(1.-smoothstep(2.81,3.317,local)) # 只在真正落槽后飞溅。
		var at := plumes[j].global_position # 同一落点发出火星与反光，首滴下落需要 0.421 秒。
		inlets[j] = Vector4(at.x,at.y,at.z,local-.934)
		plumes[j].visible = hit>.001
		if plumes[j].visible:
			var gas := plumes[j].material_override as ShaderMaterial # 本孔专有的冷凝雾。
			gas.set_shader_parameter("seconds",local)
			gas.set_shader_parameter("pour",hit)
		if head-end<.001:
			continue
		var radius := .212*minf(1.,(head-end)*2.639) # 上游较粗，流尾自然收窄。
		for part: int in range(LENGTH): # 除了重力项，所有点都在浇口与落槽连线上。
			var u := lerpf(end,head,float(part)/LENGTH) # 无量纲飞行时间。
			var v := lerpf(end,head,float(part+1)/LENGTH) # 下一处采样。
			var a := _flight(pot.position,local,u,target) if u>.0 else lip # 取液滴离开浇包时的真实位置。
			var b := _flight(pot.position,local,v,target) # 约 0.42 秒的飞行。
			var direction := b-a # 一节的切向。
			var width := radius*(1.-.29*u+.051*sin(t*23.3+u*3.61)) # 受重力牵引时截面逐渐收窄。
			var frame := Basis(Quaternion(Vector3.UP,direction.normalized()))*Basis.from_scale(Vector3(width,direction.length()*1.124,width)) # 沿 Y 的液柱。
			casting.set_instance_transform(slots,Transform3D(frame,(a+b)*.5))
			slots += 1
	casting.visible_instance_count = slots

## 取液滴在 [param elapsed] 秒沿 [param fraction] 飞行进度的位置。[param pivot] 为倾倒轴，[param target] 为受料中心。
## 炉口收回时，已经射出的那部分熔流仍从发射时的炉沿向下走。
func _flight(pivot: Vector3, elapsed: float, fraction: float, target: Vector3) -> Vector3:
	var t := elapsed-.421*fraction # 当前液滴离开炉唇的时刻。
	var angle := -.763*Motion.cam(t/.917)*(1.-Motion.cam((t-2.07)/1.098)) # 该时刻浇包角度。
	var origin := pivot+Basis(Vector3.BACK,angle)*Vector3(1.775,.797,.0) # 浇包出口。
	return origin.lerp(target,fraction)+Vector3.UP*(.869*fraction*(1.-fraction))


## [param machine] 按 [param lane] 将七孔轮进给至这一段的确切角度。退站后 [param live] 为假，保留末位。
## 插入后晶石与轴一同转动；同一公式驱动钢轮和晶石。
static func arbor_angle(machine: Motion, lane: int, live: bool) -> float:
	var progress := (.0 if machine.vertical else 1.)+machine.traverse[absi(lane)] # 两次错切各走一次。
	return TAU*lane*(progress if live else 2.)/Deck.SIDE
