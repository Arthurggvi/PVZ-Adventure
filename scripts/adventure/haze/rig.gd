## 单兵骨架，面向负 X。髋根位置以米计。跑兵、战斗中的敌人与残骸使用同一套关节。
extends Node3D

## 兵种装备，本体包含共同的衣着、脸、下颌和可脱落的钢盔。
const BODY := preload("res://assets/adventure/haze/conscript.glb")
## 由原画轮廓塑形的头盔、面罩和上下颌，分别随骨骼变换。
const PORTRAIT := preload("res://assets/adventure/haze/portrait.glb")
## 步兵和枪手共同持枪，片头军服由子类单独装配。
const GEAR := [
	preload("res://assets/adventure/haze/bayonet.glb"),preload("res://assets/adventure/haze/bayonet.glb"),
	preload("res://assets/adventure/haze/gunner.glb"),preload("res://assets/adventure/haze/raider.glb"),
	preload("res://assets/adventure/haze/lieutenant.glb"),preload("res://assets/adventure/haze/signaller.glb"),
	null,preload("res://assets/adventure/haze/breather.glb")
]
## 双脚步行一个周期走过的距离，踏步相位与迈腿使用同一个尺度。
const WALK_LENGTH := .675
## 关节上传顺序，近侧腿、臂在各自远侧之前。
enum Joint { HIP, CHEST, HEAD, JAW, HAT, COAT, THIGH, CALF, SHOE, FAR_THIGH, FAR_CALF, FAR_SHOE,
	ARM, FOREARM, HAND, FAR_ARM, FAR_FOREARM, FAR_HAND, GUN, ACTION, BAG, WIRE, BELT, COUNT }
## 临时关节矩阵，部件以各自枢轴为原点建模。
var bones: Array[Transform3D] = []
## 连续蒙皮角色的绑定逆矩阵。战斗中的单兵零件已使用关节局部坐标，可留空。
var inverse_bind: Array[Transform3D] = []
## 兼容渲染器的三行仿射矩阵连续缓冲。
var rows := PackedVector4Array()
## 单兵的骨架和淋湿材质。
var skin := ShaderMaterial.new()
## 与普通兵种枚举一致，车组与片头跑兵单独装配。
var duty := 0
## 服装、落步和姿态的固定差异。
var style := .0
## 步幅相位，每双步一周。
var phase := .0
## 局部动作时间，冻结时停住。
var time := .0
## 着地步态占比。
var stride := .0
## 刺刀冲锋压肩权重。
var rush := .0
## 机枪展开和收起过程，先单膝触地，脚架展开后身体才贴下来。
var deploy := .0
## 军哨出声前的最后一次挥手，或通讯兵拧旋钮的动作。
var signal_motion := .0
## 负重跑步的脚尖翻转与摆腿轨道。
const Dashes := preload("res://scripts/adventure/haze/sprint.gd")
## 端枪权重。
var aim := .0
## 号令或报话动作权重。
var call_order := .0
## 弹震抱头权重。
var cower := .0
## 警笛下从仰头、抱头到全身趴伏。普通弹震时保持零值。
var terror := .0
## 抬头追踪声音的幅度，受每个人的反应时差影响。
var glance := .0
## 投掷归一进度，手雷在手掌越过肩部时脱离。
var hurl := .0
## 伞绳承重时抬臂并收腿。
var suspended := .0
## 伏地拖行权重。
var crawl := .0
## 咬合进度，不改变原生攻击计时。
var bite := .0
## 上膛动作。
var bolt := .0
## 击发反冲。
var kick := .0
## 受伤后向后仰起。
var hurt := .0
## 触地时的偏航与横向错步。
var stagger := .0
## 片头低机位按行进速度指定每双步的实际距离。
var distance := 1.66
## 以髋部为准切换图集中绘制的中心，世界坐标始终连续。
var offset := Vector3.ZERO
## 遭炮击前的枪与小腿姿势。拖行中它们留在原地。
var lost: Array[Transform3D] = []
## 向前爬行时离失去装备处的距离。
var travelled := .0
## 在共享正交视口的格号，片头世界中的跑兵取负值。
var slot := -1

## 使用 [param role] 的军械、[param variant] 的装束和 [param grain] 的泥点。[param meshes] 是单场景复用的部件网格。
func equip(role: int,variant: float,grain: Texture2D,meshes: Dictionary) -> void:
	duty = role
	style = variant
	bones.resize(Joint.COUNT)
	rows.resize(Joint.COUNT*3)
	for i: int in bones.size(): # 未用的附加关节保持单位矩阵。
		bones[i] = Transform3D.IDENTITY
	skin.shader = preload("res://scripts/adventure/haze/uniform.gdshader")
	skin.set_shader_parameter(&"grain",grain)
	skin.set_shader_parameter(&"pigment",preload("res://assets/adventure/haze/march.png"))
	skin.set_shader_parameter(&"duty",duty)
	skin.set_shader_parameter(&"dye",style)
	_dress([BODY,GEAR[duty],PORTRAIT],meshes)

## 将 [param outfit] 的网格按场景放入 [param meshes]，同一批演员复用静态顶点数据。
func _dress(outfit: Array,meshes: Dictionary) -> void:
	for packed: PackedScene in outfit: # 同一角色的部件共用一次关节上传。
		if not meshes.has(packed):
			var model := packed.instantiate() # 导入文件可能带有空根节点。
			var part := model as MeshInstance3D if model is MeshInstance3D else model.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D # 单一表面。
			meshes[packed] = part.mesh
			model.free()
		var piece := MeshInstance3D.new() # 关节在顶点阶段变形，给趴伏和翻滚预留空间。
		piece.mesh = meshes[packed]
		piece.material_override = skin
		piece.custom_aabb = AABB(Vector3(-3.,-2.,-3.),Vector3(6.,5.,6.))
		add_child(piece)

## 以 [param p] 为局部原点，绕侧面轴转 [param a] 弧度，俯仰与扭腰再由 [param yaw] 和 [param roll] 叠加。
static func pivot(p: Vector3,a: float,yaw: float=.0,roll: float=.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(roll,yaw,a)),p)

## 返回从 [param a] 到 [param b] 的肢段，以 [param length] 为原长，[param side] 为侧向法线。对肘膝的极限动作保留少许伸缩。
static func link(a: Vector3,b: Vector3,length: float,side: Vector3=Vector3.BACK) -> Transform3D:
	var y := (a-b).normalized() # 上轴朝向近端。
	if y.length_squared()<.1:
		y = Vector3.UP
	var x := y.cross(side).normalized() # 侧向保持骨骼滚转。
	if x.length_squared()<.1:
		x = y.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x,y*clampf(a.distance_to(b)/length,.78,1.28),x.cross(y)),a)

## [param index] 是上段骨号。用 [param reach] 等长两段连起 [param a] 到 [param b]，以 [param bend] 约束肘膝的屈向。
func chain(index: int,a: Vector3,b: Vector3,reach: float,bend: Vector3) -> void:
	var axis := (b-a).normalized() # 关节连线。
	var outward := (bend-axis*bend.dot(axis)).normalized() # 关节向外弯曲方向。
	var height := sqrt(maxf(.0006,reach*reach-.25*a.distance_squared_to(b))) # 三角形展开高度。
	var mid := (a+b)*.5+outward*height # 手掌和脚踝不会随上身漂移。
	bones[index] = link(a,mid,reach)
	bones[index+1] = link(mid,b,reach)

## [param u] 为单脚一步的相位，[param side] 区分左右。支撑期脚底反向位移完全抵消根节点前进。
func foot(u: float,side: float) -> Transform3D:
	var stance := lerpf(.613,.343,rush) # 支撑期，快跑会出现两脚腾空。
	var length := lerpf(WALK_LENGTH,distance,rush) # 完整双步长度。
	var ground := .126 # 脚踝距靴底。
	var end := length*stance*.5 # 离地时的踝部横向坐标。
	var slide := (u-.5*stance)*length # 支撑期匀速后移。
	var swing := clampf((u-stance)/(1.-stance),.0,1.) # 非支撑期的收腿再伸出。
	var heel := smoothstep(stance*.61,stance,u)*(1.-smoothstep(.12,.82,swing)) # 蹬地时足尖最后离地。
	var raise := sin(PI*swing) # 足跟绕膝回勾。
	if u>stance:
		slide = end*(1.-2.*smoothstep(.16,.92,swing))+.29*sin(TAU*swing)*lerpf(.283,.96,rush)
	var angle := heel*(.39+.63*rush)-(.17+.26*rush)*(1.-smoothstep(.0,.139,u)+smoothstep(.67,.99,swing)) # 脚尖相对地面角度。
	var lift := .148*heel+raise*(.083+.19*rush)+maxf(.0,-angle)*.052 # 脚趾绕前掌滚动。
	var x := lerpf(-.136*side,slide,stride) # 停步时前后脚略错开。
	var p := Vector3(x,ground+lift*stride,side*(.131+.04*raise)) # 踝部坐标。
	if rush>.001:
		var frame := u*Dashes.FOOT.size() # 将跑兵足迹按敌兵腿长缩短。
		var k := floori(frame) # 接地曲线键号。
		var heel_key: Vector4 = Dashes.FOOT[k] # 以脚掌的位置而非动画时长驱动。
		var boot := heel_key.lerp(Dashes.FOOT[(k+1)%Dashes.FOOT.size()],frame-k) # 悬空收脚与脚跟落地。
		var run_foot := Vector3(boot.x*distance/2.14,ground+(boot.y-.13)*.91,(boot.z+.044)*side) # 两边闪开装具。
		p = p.lerp(run_foot,rush*stride)
		angle = lerpf(angle,boot.w,rush)
	return pivot(p,angle*stride,.089*side)

## 根据本帧权重重建全身姿态。躯干和四肢不单独换帧，装备跟随手掌或背部的实际位置。
func pose() -> void:
	var left := fposmod(phase/TAU,1.) # 左脚着地为零。
	var swing := cos(phase)*stride # 左右脚交替引发的躯干扭转。
	var breath := sin(time*3.91+style*7.) # 近处可见的呼吸。
	var bob := -cos(phase*2.-.37)*(.031+.026*rush)*stride # 支撑中段低、腾空阶段高。
	var prone := smoothstep(.39,.939,deploy) # 等到架脚触土再把身体降下去。
	var brace := smoothstep(.0,.411,deploy)*(1.-prone) # 下蹲时后腿先撤开。
	var kneel := call_order if duty==5 else brace # 单膝跪下通联。
	var cover := cower*terror # 一部分人蹲在枪上，一部分人把脸埋在泥里。
	var recoil := sin(time*(19.+11.*style)+phase)*cover # 抱头时肩膀绷紧。
	var curl := smoothstep(.17,.81,style)*cover # 跪坐与扑倒的差异。
	var low := maxf(cower,maxf(prone,crawl)) # 伏地与匍匐不叠加压缩。
	var lean := .176+.041*style+.049*swing+.021*breath+.394*rush # 抱枪或冲锋的前倾量。
	lean = lerpf(lean,.256,aim)
	lean = lerpf(lean,.127 if duty==4 else .204,call_order)
	lean = lerpf(lean,.56,brace)
	lean = lerpf(lean,1.146+.039*breath,prone)
	lean = lerpf(lean,1.416+.057*sin(phase),crawl)
	lean = lerpf(lean,.893+style*.24+.043*sin(time*34.),cower)
	lean += .073*recoil-.551*curl-.31*glance+.111*cover*breath
	lean += .33*sin(TAU*(hurl-.5))*sin(PI*hurl)-suspended*.126
	lean += bite*(.48+.128*cos(time*6.8))-hurt*.362-kick*.063
	var y := .855+bob+.01*breath-.049*aim-.355*kneel-.049*rush # 关节高度。
	y = lerpf(y,.227 if cower<.5 else .239,low)+.258*curl+.017*recoil
	var waist := Vector3(stagger+.035*swing+.091*hurt+.076*brace-.081*prone,y,.039*swing+.043*kneel-.056*low) # 步幅改变重心。
	waist.x += .172*glance+.073*cover*sin(10.*time+style*89.)
	var hip := pivot(waist,lean*.37+.71*low,.16*swing,.064*swing) # 骨盆与肩反扭。
	var chest := pivot(waist,lean,-.176*swing+.089*aim+.038*bolt-.14*kneel+cover*(style-.53)*.771,.061*swing+.154*cower+.118*brace) # 肩与背包。
	bones[Joint.HIP] = hip
	bones[Joint.CHEST] = chest
	bones[Joint.COAT] = pivot(waist,.077+.24*rush+.081*sin(phase*2.)*stride+.407*low,.16*swing)
	bones[Joint.BAG] = chest*pivot(Vector3(.012+.011*stride,.011*cos(phase*2.+.54)*stride,.0),.045*swing)
	var chin := -.016+.088*swing+.05*breath+.21*rush+.044*aim+.18*kneel-.094*prone # 独立摆头，卧射时抬眼。
	chin += cower*(.99+.16*sin(time*27.))+bite*.23-.21*crawl-hurt*.47
	var neck := chest*Vector3(-.123,.733,.0) # 头部根节点。
	neck.y += .091*crawl+.062*prone-.065*aim*(1.-prone)
	neck.z += .041*aim-.083*cower
	chin += .087*kick+.103*bolt-1.215*glance-.451*curl-.471*cover*(.417+.5*sin(time*4.89))
	var head := pivot(neck,chin,.072+.057*sin(phase*.63+style)+.163*call_order,-.07*swing) # 向镜头露出一部分远侧眼眶。
	bones[Joint.HEAD] = head
	bones[Joint.HAT] = head*pivot(Vector3(.0,.012-.014*stride*cos(phase*2.),0),.039+.04*swing,.0,.044*breath)
	bones[Joint.JAW] = head*pivot(Vector3(-.06,-.115,.0),-.012+.041*breath+.193*rush+.241*glance+.443*bite*(.5+.5*sin(time*12.47)))
	for i: int in 2: # 分别求解接地、屈膝和卧姿。
		var side := 1. if i==0 else -1. # 近侧朝镜头。
		var root := hip*Vector3(.0,.0,.11*side) # 股骨起点。
		var shoe := foot(fposmod(left+i*.5,1.),side) # 当前支撑点。
		var knee := Vector3(-1.,.0,.136*side) # 站立屈膝方向。
		var back := Vector3(.635+.089*side,.139+.021*side,.251*side) # 架枪后拖腿。
		shoe.origin = shoe.origin.lerp(Vector3(-.352 if i==0 else .521,.126 if i==0 else .168,.187*side),kneel)
		shoe.origin = shoe.origin.lerp(Vector3(-.148+.24*side,.204+.09*side,.16*side),suspended)
		shoe.origin = shoe.origin.lerp(back,smoothstep(.472 if i==0 else .313,.974,deploy))
		shoe.origin = shoe.origin.lerp(Vector3(.25+.08*side,.182,.266*side),cower)
		shoe.origin = shoe.origin.lerp(Vector3(.693,.137,.206*side),crawl)
		shoe.basis = shoe.basis.slerp(Basis(Vector3.BACK,.836),low)
		knee.y -= low*.68+kneel*.091
		var id := Joint.THIGH+i*3 # 大腿、小腿、靴子相连。
		chain(id,root,shoe.origin,.394,knee)
		if low>.001 or kneel>.001:
			var bent := bones[id+1].origin # 俯卧或抱头时膝盖落到泥面，向两侧展开。
			bent.y = maxf(.087,bent.y)
			if i==1:
				bent = bent.lerp(Vector3(.087,.097,-.211),kneel)
			bent = bent.lerp(Vector3(.288,.098,.253*side),prone)
			bent = bent.lerp(waist+Vector3(-.071-.183*curl,-.124-.229*curl,.396*side),cower)
			bones[id] = link(root,bent,.394)
			bones[id+1] = link(bent,shoe.origin,.394)
		bones[id+2] = shoe
	_arms(chest,head,swing,prone)

## [param chest] 给出持枪基准，[param head] 给出哨和话筒的接触点。[param swing] 随步伐变化，[param prone] 控制架枪进度。
func _arms(chest: Transform3D,head: Transform3D,swing: float,prone: float) -> void:
	var mg := duty==2 # 长枪与重机枪的握持距离不同。
	var grip := chest*Vector3(-.268,.288,.136) # 夹在腰间的右手。
	var angle := (.41 if not mg else .158)+swing*.061+.022*sin(phase*2.) # 枪管下垂角度。
	angle = lerpf(angle,.107+.043*swing,rush)
	angle = lerpf(angle,-.012,aim)
	grip = grip.lerp(chest*Vector3(-.304,.427,.132),aim)
	var brace := smoothstep(.01,.45,deploy)*(1.-prone) # 前脚架下落时枪口先往下送。
	grip = grip.lerp(Vector3(-.411,.496,.206),brace)
	angle += brace*.242
	grip = grip.lerp(Vector3(-.68,.263,.193),prone)
	grip.x += (.027 if mg else .071)*kick-.064*rush*(1.-aim)+.017*bolt
	angle -= (.041 if mg else .126)*kick+.056*bolt
	grip = grip.lerp(chest*Vector3(.074,.312,.245),bite)
	angle = lerpf(angle,1.127,bite)
	grip = grip.lerp(Vector3(-.413,.043,.311),maxf(cower,crawl))
	angle = lerpf(angle,.015,maxf(cower,crawl))
	var draw_back := smoothstep(.04,.343,hurl) # 先转身收枪，再由肩肘依次前送。
	var throw := smoothstep(.34,.616,hurl) # 手雷从头侧越过，松手后沿惯性落臂。
	var armed := draw_back*(1.-smoothstep(.706,1.,hurl)) # 右手离枪时间。
	grip = grip.lerp(chest*Vector3(-.033,.185,-.194),maxf(armed,suspended))
	angle = lerpf(angle,.942,maxf(armed,suspended))
	var weapon := pivot(grip,angle,.091-.17*swing*(1.-aim),-.032) # 枪托随重心压低。
	var palm := [weapon*Vector3(-.033,.04,.034),weapon*Vector3(-.343 if not mg else -.383,.071,-.026)] # 双手顺序为近、远。
	if mg:
		palm[0] += Vector3(-.24*bolt,.176*bolt,.129*bolt)
	else:
		palm[0] += Vector3(.132*bolt,.113*sqrt(bolt),.072*bolt)
	if duty==3 or duty==5 or duty==4:
		palm[0] = chest*Vector3(-.147+.27*swing,.233+.133*absf(swing),.31)
		palm[1] = chest*Vector3(-.213-.28*swing,.232+.139*absf(swing),-.251)
		if duty==3:
			palm[0] = palm[0].lerp(chest*Vector3(-.215,.348,.249),1.-rush)
			palm[1] = palm[1].lerp(chest*Vector3(-.211,.378,-.201),1.-rush)
		elif duty==5:
			palm[0] = palm[0].lerp(head*Vector3(.025,-.072+.027*signal_motion,.252),call_order)
			palm[1] = palm[1].lerp(chest*Vector3(-.11-.126*signal_motion,.388-.096*signal_motion,-.195),call_order)
			bones[Joint.ACTION] = pivot(palm[0],.504+.12*swing,.186)
		else:
			palm[1] = palm[1].lerp(head*Vector3(-.193,-.146,.028),call_order)
			palm[0] = palm[0].lerp(chest*Vector3(.306-.789*signal_motion,.927-.381*signal_motion+.038*sin(time*6.),.317),call_order)
			weapon = chest*pivot(Vector3(.197,.042,-.216),-1.086,-.31)
			bones[Joint.ACTION] = pivot(palm[1],2.83)
	bones[Joint.GUN] = weapon
	if duty<3:
		if mg:
			bones[Joint.ACTION] = weapon*pivot(Vector3(-.811,.083,0),1.36*(1.-smoothstep(.151,.482,deploy)))*pivot(Vector3(.811,-.083,0),.0)
		else:
			bones[Joint.ACTION] = weapon*pivot(Vector3(.127*bolt,.0,.0),.0,.0,-.74*bolt)
	bones[Joint.BELT] = weapon*pivot(Vector3(.0,.018*sin(time*26.)*kick,.0),.132*swing-.05*kick)
	for i: int in 2: # 抱头和拖行都是从前一动作的实际掌位过渡。
		var side := 1. if i==0 else -1. # 肩宽。
		var id := Joint.ARM+i*3 # 上臂、前臂、手掌。
		var shoulder := chest*Vector3(-.047,.487,.226*side) # 锁骨末端。
		var dest: Vector3 = palm[i] # 武器或信号动作指定的手掌。
		if i==0:
			var pull := chest*Vector3(.336,.797,.251) # 后引时拉开手臂，避免穿过钢盔。
			var send := chest*Vector3(-.601,.711,.272) # 出手后手掌跟过前肩。
			dest = dest.lerp(pull.lerp(send,throw)+Vector3(.0,.252*sin(PI*throw)-.308*smoothstep(.59,.89,hurl),.0),armed)
		dest = dest.lerp(chest*Vector3(-.093,.971,.303*side),suspended)
		dest = dest.lerp(head*Vector3(.072-.126*terror,.023+.166*terror+.026*sin(time*36.),(.227+.037*terror)*side),cower)
		dest = dest.lerp(Vector3(-.624-.248*side*swing,.074+.183*maxf(.0,sin(phase)*side),.241*side),crawl)
		dest = dest.lerp(head*Vector3(-.227,-.269,.222*side),bite*.74)
		var direction := Vector3(.681,-.931,.376*side) # 站立时向后折臂。
		direction = direction.lerp(Vector3(-.927,.268,.541*side),terror*cower)
		direction = direction.lerp(Vector3(.104,-1.,.196*side),maxf(crawl,prone))
		chain(id,shoulder,dest,.304,direction)
		if prone>.0:
			var elbow := bones[id+1].origin # 卧射时肘关节在泥面承重。
			elbow.y = lerpf(elbow.y,maxf(.083,elbow.y),prone)
			bones[id] = link(shoulder,elbow,.304)
			bones[id+1] = link(elbow,dest,.304)
		var wrist := angle+.23*bolt if duty<3 else .54*swing # 放下枪时随前臂转动。
		if duty==4 and i==0:
			wrist = lerpf(wrist,-.733,call_order)
		bones[id+2] = pivot(dest,wrist)

## 以 [param center] 为渲染原点打包。真实运动中心不被贴图边界截断。
func upload(center:=Vector3.ZERO) -> void:
	offset = center
	for i: int in bones.size(): # 每个关节占三行，兼容移动端统一缓冲。
		var joint := bones[i] # 从部件枢轴到脚点的变换。
		if not inverse_bind.is_empty():
			joint *= inverse_bind[i]
		var b := joint.basis # 当前局部朝向。
		var p := joint.origin-center # 以本次渲染中心表达的位移。
		rows[i*3] = Vector4(b.x.x,b.y.x,b.z.x,p.x)
		rows[i*3+1] = Vector4(b.x.y,b.y.y,b.z.y,p.y)
		rows[i*3+2] = Vector4(b.x.z,b.y.z,b.z.z,p.z)
	skin.set_shader_parameter(&"bones",rows)
	skin.set_shader_parameter(&"wet",time)
	skin.set_shader_parameter(&"fury",rush)
	skin.set_shader_parameter(&"hurt",hurt)
	skin.set_shader_parameter(&"signal_lamp",maxf(rush,call_order))

## 记录负伤时的姿势。只保存一次，不能因下一次受击重新长出肢体。
func cripple() -> void:
	if lost.is_empty():
		lost.assign(bones)

## [param age] 为负伤后的秒数，[param side] 为相对爆心方向。放开双腿和长枪，残段随后逐渐没入泥中。
func injure(age: float,side: float) -> void:
	if lost.is_empty():
		cripple()
	var drift := minf(age,1.14) # 横向飞行到入泥为止。
	var dirt := smoothstep(1.51,2.83,age) # 下陷。
	for i: int in [7,10,18]: # 两条小腿和枪。
		var p := lost[i].origin # 刚刚分离时的位置。
		var dx := (1.16+.26*sin(i*3.91))*(side if i==7 else 1.) # 飞行方向。
		var t := drift*(1.44-.59*drift) # 入泥后减速。
		p.x += dx*t+travelled
		p.y = maxf(.069,p.y+(2.61+.67*cos(i))*age-5.661*age*age)-dirt*.61
		p.z += sin(i*7.24)*t*.306
		var target := (PI*.49 if i==7 else -PI*.48) if i!=18 else 0. # 落地时枪身与泥地平行。
		var twist := pivot(p,target+sin(drift*6.12)*(.71 if i!=18 else .24),.27*cos(i),.11) # 随弹片翻出视线。
		var detached := Transform3D(lost[i].basis.orthonormalized(),lost[i].origin) # 小腿受 IK 缩放，不带到独立翻滚。
		bones[i] = detached.interpolate_with(twist,smoothstep(.0,.56,age))
		bones[i].origin = p
		bones[i+1] = bones[i]*lost[i].affine_inverse()*lost[i+1]
	skin.set_shader_parameter(&"sever",smoothstep(.0,.28,age))
