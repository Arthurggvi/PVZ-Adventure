## 七联钟楼升降台。滑架、轨槽、起重链与井壁的接合口由同一根计步轴驱动。
extends "res://scripts/adventure/clock_tower/assembly.gd"

## 托盘初始布局。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 解析换层时钟。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 横纵承重梁和井口锁栓。
const Core := preload("res://scripts/adventure/clock_tower/escapement.gd")
## 攻防、绘制与托盘拾取共用的运动源。
var motion := Motion.new()
## 承载整座机台的两排轨槽。
var core: Core
## 主传动和承载用同一套扭矩时钟。
var input_gear: Transmission
## 驱动左右链爪的七等分输入齿轮。
const Transmission := preload("res://scripts/adventure/clock_tower/transmission.gd")
## 两种釉色按奇偶分组。
var trays: Array[MultiMeshInstance3D] = []
## 进入换位时沿真实三维轨迹在铜边留下一小段余辉。
var tracker := preload("res://scripts/adventure/clock_tower/filament.gd").new()
## 钢索与曳引链一起上抽。卷轮仍随失重的台座下落。
var suspension: Node3D
## 右舷卷扬组件。信号箱、后吊耳和走轮共用同一根可延伸横梁。
var right_block: Node3D
## 与右侧吊耳等距展开的张紧索；坠落时会随其余曳引链上抛。
var right_chain: Node3D
## 传动链随井壁更新。
var belts: Array[Node3D] = []
## 滑轮和前置时钟。
var pinions: Array[Node3D] = []
## 七条接驳线内侧的驱动辊。
var rollers: Array[Node3D] = []
## 慢、常、快三段传动齿条各自走过的累计米数，换挡不会跳位。
var belts_run := Vector3.ZERO
## 上一帧机座时间。
var last_action := -1.
## 运动梁在高窗入射方向下投出的影子。每轨一条，没有上下交越的轨道置零。
var shadows := PackedVector4Array()
## 每根上桥接触面的斜率。偏心换档时，最中间的轨道也可能有回程架。
var inclines := PackedFloat32Array([.0,.0,.0,.0,.0,.0,.0])
## 左侧擒纵秒轮，战斗中可拨动换相。
var escape: Node3D
## 双臂飞针。
var hand: Node3D
## 校时旋钮。
var counter: Node3D
## 换相针环与秒针同轴，上方叉杆套住 II 或 V 轨的刻字。
var selector: Node3D
## 上一组稳定的机匣参数。场地未变动时只更新光照和工作中的仪表。
var stable := -1

## 创建真实承载面、接驳桥和机芯装饰。[param docked] 决定是否展开实战用的右侧接驳带。
func assemble(docked: bool) -> void:
	var base := Deck.CENTER # 中心轴始终是第 25 格。
	for side: int in [-1,1]: # 滚轮下方的两根横梁给下轨留出净高。
		put(pivot,"gantry",base+Vector3(0.,-1.284,side*3.1),1.,UP)
	var positions: Array[Transform3D] = [] # 同一批变换在首帧全部覆盖。
	positions.resize(Deck.COUNT)
	positions.fill(Transform3D.IDENTITY)
	for n: int in range(2): # 奇偶交错的分色釉。
		trays.append(batch(pivot,"tile_%d"%n,positions.slice(0,(Deck.COUNT+1-n)/2),true))
	pivot.add_child(tracker)
	core = Core.new(self)
	input_gear = Transmission.new(self)
	shadows.resize(7)
	put(pivot,"shuttle",base+Vector3(11.678,0.,0.),1.,UP)
	for lane: int in range(-3,4): # 侧面钢辊从轨面移交到升降桥。
		rollers.append(put(pivot,"roller",base+Vector3(9.702,-.151,lane*Deck.STEP.y)))
	if docked:
		var lanes: Array[Transform3D] = [] # 静止接驳带。
		for lane: int in range(7): # 原生入场点在屏幕外，以接驳带补足纵深。
			lanes.append(Transform3D(UP*Basis.from_scale(Vector3(1.,.861,1.)),base+Vector3(16.889,-.022,(lane-3)*Deck.STEP.y)))
		batch(pivot,"feeder",lanes)
	var control := Motion.REGULATOR # 环形读秒位于壳体左侧。
	put(pivot,"regulator",control,1.,UP)
	escape = put(pivot,"wheel_32",control+Vector3.UP*.562,1.034,UP)
	hand = put(pivot,"second",control+Vector3.UP*.83,1.371,UP)
	counter = put(pivot,"wheel_16",control+Vector3.UP*.812,.45,UP)
	selector = put(pivot,"selector",control,1.,UP)
	for side: float in [-1.,1.]: # 升降台前后有定位灯，朝镜头的侧边保留通行余量。
		for x: float in [-11.82,10.,13.56]: # 两端边灯。
			put(pivot,"lamp",base+Vector3(x,0.,5.76*side),.837,UP)
		link(pivot,"gold_rod",base+Vector3(-11.,-1.87,side*5.547),base+Vector3(12.,-1.87,side*5.547),.118)

	_suspension(base)

## 将 [param base] 周围的链耳、收放轮和四条主索连到真实横梁。
func _suspension(base: Vector3) -> void:
	suspension = axis(pivot,Vector3.ZERO)
	right_block = axis(pivot,Vector3.ZERO)
	right_chain = axis(suspension,Vector3.ZERO)
	var sill := base+Vector3(0.,-1.441,6.08) # 前裙板沿横梁布置。
	put(pivot,"fascia",sill,1.,Basis(Vector3.RIGHT,-.33))
	for offset: float in [-9.35,-3.1,3.1,9.35]: # 前置四枚计步轮。
		pinions.append(put(pivot,"pinion",sill+Vector3(offset,.076,.383),.632))
	for side: float in [-1.,1.]: # 两端支承在不同平面上。
		var x := -12.42 if side<0 else 13.527 # 右侧给敌人留出踏板纵深。
		var pulley := base+Vector3(x,.22,-5.71) # 后缘卷扬鼓。
		var block := pivot if side<0 else right_block # 两侧卷扬机底座。
		var chain := suspension if side<0 else right_chain # 上方轨道和脱开时的钢索。
		put(block,"yoke",pulley,.92)
		pinions.append(put(block,"pinion",pulley+Vector3.BACK*.559,.789))
		var shackle := pulley+Vector3.UP*1.78 # 钢索从上端出井。
		var strand := axis(chain,shackle) # 钢索与传动链的中线。
		var segments: Array[Transform3D] = [] # 细节链条分段插入槽中。
		for j: int in range(12): # 链条沿整段钢索展开。
			segments.append(Transform3D(Basis.IDENTITY,Vector3.UP*(float(j)*4.8-1.92)))
		belts.append(batch(strand,"drive",segments))
		for direction: float in [-1.,1.]: # 链条两端。
			var edge := shackle+Vector3.RIGHT*(direction*.445) # 滑轮侧边绳索。
			link(chain,"gold_rod",edge,edge+Vector3.UP*54.,.063)
			link(chain,"rod",edge+Vector3.BACK*.148,edge+Vector3(0.,54.,.148),.037)
		var axle := base+Vector3(x,-1.44,5.49) # 底盘前缘销轴。
		link(block,"rod",pulley-Vector3.UP*1.71,axle,.34)
		link(pivot,"gold_rod",axle,sill+Vector3(side*7.5,0.,-.49),.228)
		link(chain,"rod",axle,axle+Vector3(side*6.55,53.,5.42),.128)

## 按 [param action] 战斗秒驱动台面，按 [param clock] 音乐秒驱动仪表。
func advance(action: float, clock: float) -> void:
	motion.seek(action)
	core.animate(motion)
	input_gear.drive(motion)
	tracker.follow(motion,surface,action)
	var pose := -1 if motion.sliding else (((motion.turn%8)*7+3+motion.incoming)*7+3+motion.outgoing())*4+2*int(motion.beat>=Deck.CLOSE)+int(motion.inverse) # 停靠期间不重复提交。
	if motion.restoring:
		pose = -1 if motion.sliding else -2
	if pose==-1 or pose!=stable:
		_pallets()
		surface.set_shader_parameter("lunar",Vector2(motion.incoming,motion.outgoing()))
		stable = pose
	var second := floorf(clock)+smoothstep(.0,.135,fposmod(clock,1.)) # 一秒放过一齿。
	escape.basis = UP * Basis(Vector3.BACK,-TAU*second/32.).scaled(Vector3.ONE*1.034)
	counter.basis = UP * Basis(Vector3.BACK,TAU*second/16.).scaled(Vector3.ONE*.45)
	hand.basis = UP * Basis(Vector3.BACK,-TAU*second/60.).scaled(Vector3.ONE*1.371)
	var displacement := (motion.selector-.5)*Deck.STEP.x # 叉杆销的横坐标与前压臂横移量一比一。
	selector.basis = UP*Basis(Vector3.BACK,-asin(displacement/Motion.RADIUS))
	surface.set_shader_parameter("changeover",motion.selector)

	for motor: int in range(pinions.size()): # 从动小轮成对反转。
		var haul := motion.altitude/.789 # 卷扬鼓按主链的线速度放行。
		var output := motion.index_angle*TAU # 前裙板小轮一轮前进一圈。
		pinions[motor].rotation.z = (-1. if motor%2==0 else 1.)*(haul if motor>=4 else output)
	for belt: Node3D in belts: # 滑链速度匹配实际升程。
		belt.position.y = -fposmod(motion.altitude,4.8)
	_sides(action)
	_canopy()
	surface.set_shader_parameter("charge",pow(1.-fposmod(action,1.),3.))
	surface.set_shader_parameter("phase",motion.beat)
	surface.set_shader_parameter("unfold",motion.spread)
	surface.set_shader_parameter("underfeed",motion.underfeed)
	if motion.underfeed and motion.engaged>.0:
		var foundry := input_gear.stations[(motion.turn+1)%2].plant # 接管本次进给的炉台。
		surface.set_shader_parameter("inlets",foundry.inlets)
	surface.set_shader_parameter("instrument",motion.meridian)
	surface.set_shader_parameter("coupled",motion.engaged)
	surface.set_shader_parameter("feed",motion.index_angle)

## 顶面、刻度和照明随同一个托盘运行。红色随指定的源格走，不会提前落到目标格上。
func _pallets() -> void:
	for i: int in range(Deck.COUNT): # 釉色保留原点的行列印记。
		var frame := motion.frames[i] # 底座刚体。
		var batch_mesh := trays[i%2].multimesh # 棋盘深浅交替。
		var q := motion.source[i] # 源位置。
		var exponent := Deck.power(motion.destination(q) if motion.beat>=Deck.CLOSE else q,motion.inverse) # 真实倍率的指数。
		var data := Color(.5+.25*exponent,1. if motion.danger(q) else 0.,float(Deck.index(q))/48.,float(i)/48.) # 红通道表示时速。
		batch_mesh.set_instance_transform(i/2,Transform3D(frame.basis*UP,frame.origin))
		batch_mesh.set_instance_custom_data(i/2,data)

## 以 [param action] 的增量推进接驳线。工位变速轮的倒数通过各自行程接续，边界速度跳变但位置连续。
func _sides(action: float) -> void:
	var delta := action-last_action if last_action>=.0 else action # 可从任意演出拍位直接取景。
	var rates := Vector3(.5,1.,2.) if motion.inverse else Vector3(2.,1.,.5) # 三个接料速度。
	belts_run += delta*.768*rates
	last_action = action
	surface.set_shader_parameter("travelled",belts_run)
	for j: int in range(rollers.size()): # 包铁辊的线速度与履带一致。
		var distance := belts_run[1-Deck.EXPONENT[j]] # 滚轮转动方向从前方看为逆时针。
		rollers[j].rotation.z = distance/.228

## 传入上桥的真实中心、跨度与高度，用来在下桥与槽壁上投出宽度连续的软影。
func _canopy() -> void:
	if not motion.sliding:
		return
	for lane: int in range(-3,4): # 上桥段的轴向位置、半长和沿高窗偏移量。
		var k := motion.teeth(lane,motion.vertical) # 偏心轮可以把回程架拨到中央轨。
		var count := Deck.SIDE-absi(k) if motion.underfeed else absi(k) # 炉层长架在上方。
		var steps := Deck.STEP.y if motion.vertical else Deck.STEP.x # 每格的真实跨度。
		inclines[lane+3] = .0
		if k==0 or (motion.meridian and motion.handover>.0 and motion.handover<1.):
			shadows[lane+3] = Vector4.ZERO
			continue
		var center := Vector3.ZERO # 上桥质心相对机座的米制坐标。
		if motion.meridian:
			var u := signi(k)*(7.-absi(k))*.5 # 同一段回程托盘的行程关于轮心对称。
			center = motion.orbit(lane,u,-u).origin-Deck.CENTER
			inclines[lane+3] = (motion.orbit(lane,u+1.,1.-u).origin.y-center.y)/steps if count>1 else .0
		else:
			center = motion.girder(lane,not motion.underfeed)-Deck.CENTER
		shadows[lane+3] = Vector4(center.x,center.z,float(count)*steps*.5,center.y)
	surface.set_shader_parameter("bridges",shadows)
	surface.set_shader_parameter("inclines",inclines)
	surface.set_shader_parameter("longitudinal",motion.vertical)

## 外廊的右轨与进料器外沿同轴。换轨发生在入场长廊之后，横梁的嵌套管连接旧孔和外侧的新轮座。
func extend() -> void:
	if motion.outrigger>.0:
		return
	motion.outrigger = 6.885
	var register := core.quadrant # 右侧扇板与齿轮外站共用伸出量。
	register.outboard.position.x = motion.outrigger
	var spindle := Vector3(10.27,.0,-.456) # 中央传动杆的原右端，伸缩套从这里接上。
	link(register.wheelhouse,"gold_rod",spindle,spindle+Vector3.RIGHT*motion.outrigger,.206)
	link(register.wheelhouse,"rod",spindle-Vector3.RIGHT*.186,spindle+Vector3.RIGHT*.239,.283)
	right_block.position.x = motion.outrigger
	right_chain.position.x = motion.outrigger
	for attachment: Node3D in input_gear.outer: # 钢索、齿轨和配重不可独立偏转。
		attachment.position.x += motion.outrigger
	for z: float in [-5.71,5.49]: # 两根伸缩撑在传送面以下穿入外侧槽钢。
		var point := Deck.CENTER+Vector3(13.527,-1.44,z) # 主梁内滑套的端点。
		var tip := point+Vector3.RIGHT*motion.outrigger # 外侧竖轨下的联接套。
		link(pivot,"rod",point,tip,.282)
		link(pivot,"gold_rod",point,point.lerp(tip,.465),.339)
