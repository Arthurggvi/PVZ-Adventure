## 织布机在玻璃倒面与竖井双轨间的换面。姿态、支点和镜头都由一个正交基导出。
extends RefCounted

## 三种有实体支面的进入路线。
enum Route { RIM, COLUMN, GLASS }
## 透视焦距与取景器的朝向。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 右侧竖直导轨的精确安装轴。
const Rack := preload("res://scripts/adventure/clock_tower/transmission.gd")
## 机台行程。攀柱时连同升降台走过的距离一起换足。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 观察玻璃离透镜的等效物距。脚尖伸到镜头，腹壳位于另一侧。
const GLASS_DEPTH := 21.16
## 以构造时分配的支面为准，复活不再重演。
var route := Route.RIM
## 原三维舞台的装配基。
const Rig := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 倒数两对足收拢、压紧、离壁的时刻。
const GATHER := 1.934
## 第四对足开始给身体推力的时刻。
const PUSH := 2.316
## 末足脱离后的刚体飞行由离壁速度决定。
const LEAVE := 2.537
## 上一帧在塔内的标高。
var level := .0
## 估计导轨相对于机台的线速度，离壁以后不继续驱动躯干。
var speed := .0
## 上次取样的时间。
var last := -1.
## 收足时悬台的海拔。
var brace := -1.
## 起跳时两对后足所踩的真实塔身截面。
var ledge := Transform3D.IDENTITY
## 记录支面离开时的速度。
var launch_speed := .0
## 金丝的实际锚点。
var link := Vector3.ZERO
## 后足蹬离后金丝承重，到达台面才松开。
var pull := .0
## 机芯夹角与腹部丝线释放量。
var recoil := .0
## 真实机芯在当前战斗中的引用。
var drive: Motion
## 攀爬起点对应的塔内标高。
var first := .0
## 同一个运动距离同时驱动身体和八只脚。
var travel := .0
## 离开表面时的换面进程。
var change := .0
## 对镜头的覆盖程度，只在爬过观察玻璃的途中启用。
var close := .0
## 玻璃边上的一小段驻足时间。
var still := .0
## 脚尖在屏幕上的真实投影，供玻璃接触影使用。
var focus := Vector2.ZERO
## 空中身体的上下摆动，与足尖在支面上的位置分开。
var body := Transform3D.IDENTITY
## 当前支面在行进根轴下的局部坐标。
var plane := Transform3D.IDENTITY

## [param kind] 指定出生所在的表面，[param motion] 给出本次攀爬中平台自身的行程。
func _init(kind: Route, motion: Motion) -> void:
	route = kind
	drive = motion
	if motion!=null:
		first = motion.altitude
	level = first

## [param t] 是入场后的秒数，[param root] 为地面轨道。镜前用连续的两轮加速，中段有一次探视停顿。
func _glass(t: float,root: Vector3) -> Transform3D:
	var run := smoothstep(-.082,1.164,t)*.473+.527*smoothstep(1.104,2.369,t) # 先按住左上象限，腹甲与后足随后快速跟上。
	var a := Vector2(-1143.,954.) # 身体未入画，第一根钩爪从左下边缘搭住玻璃。
	var b := Vector2(2561.,-273.) # 全身越过镜头上沿才转面。
	var view := Deck.camera() # 玻璃固定在机台相机前。
	var heading := Vector3(b.x-a.x,a.y-b.y,.0).normalized() # 局部 -X 为攀爬方向。
	var side := (-heading).cross(Vector3.FORWARD) # 局部 Y 朝远离玩家的一侧。
	var pixel := a.lerp(b,run) # 相机平面内的承重点。
	var anchor := view*(Vector3(pixel.x-711.,400.-pixel.y,-Deck.FOCAL)*GLASS_DEPTH/Deck.FOCAL) # 对应镜面坐标的真实三维落点。
	travel = a.distance_to(b)*GLASS_DEPTH/Deck.FOCAL*run
	close = smoothstep(.0,.45,t)*(1.-smoothstep(1.923,2.371,t))
	still = smoothstep(.711,1.077,t)*(1.-smoothstep(1.236,1.563,t))
	focus = pixel
	return Transform3D(view.basis*Basis(-heading,Vector3.FORWARD,side),anchor-root)

## [param t] 为绝对入场秒，[param root] 是实际轨道。两对长足抱在同一对导轨的铸边。
## 身体绕柱运动时保持支面朝向不变。压低身体后连同钢轨一起相对平台下行。
func _column(t: float,root: Vector3) -> Transform3D:
	var height := drive.altitude if drive!=null else first # 悬台的真实行程，停靠段处处为常数。
	if last>=.0 and t>last:
		speed = lerpf(speed,clampf((height-level)/(t-last),.0,9.),1.-exp(-27.*(t-last)))
	last = t
	level = height
	if t>=GATHER and brace<.0:
		brace = height
		launch_speed = speed
	var rise := 4.711*smoothstep(-.129,1.013,t)+3.89*smoothstep(.871,GATHER,t) # 在侧窗中完成第二轮攀升。
	var slip := height-brace if brace>=.0 else .0 # 抱柱期间不打滑。
	var lift := minf(t/GATHER,1.)*.219*(speed if brace<.0 else launch_speed) # 快速掠过工位时提前抓高一级。
	var point := Rack.guide_origin(1)+Vector3(drive.outrigger if drive!=null else .0,-10.413+rise+lift-slip,.367) # 齿条外露的两条边。
	travel = rise+height-first-slip+lift
	still = smoothstep(1.653,GATHER,t)*(1.-smoothstep(PUSH,LEAVE,t))
	var frame := Transform3D(Basis(Vector3.DOWN,Vector3.BACK,Vector3.LEFT),point-root) # 朝上攀升，横向正侧指向左方。
	if t<=LEAVE or ledge==Transform3D.IDENTITY:
		ledge = frame
	link = frame*Vector3(3.746,.188,-.411)
	pull = smoothstep(GATHER,2.181,t)*(1.-smoothstep(3.322,3.685,t))
	return ledge

## [param t] 为入场时间，[param root] 是轨道根轴，[param rest] 为落地姿态，[param end] 是接管时刻，
## [param size] 为恒定的真实身长比例。垂直面上先提起前两对足，第三对作支点，第四对蹬离。
func sample(t: float,root: Vector3,rest: Transform3D,end: float,size: float) -> void:
	var glass := route==Route.GLASS # 贴镜时从画幅外越过护框。
	var source := _glass(t,root) if glass else _column(t,root) # 接触面的法线。
	var lean := smoothstep(GATHER,PUSH,t) # 收拢与蓄力阶段。
	var turn := smoothstep(1.297,LEAVE,t) if not glass else .0 # 向左侧来向转头。
	var beat := travel*TAU/stride() # 抬足的细微横摆在蓄力时停止。
	var curl := .109*sin(beat)*(1.-lean) # 不在蓄力时继续做原地踏步。
	var neck := .086*sin(beat)*(1.-lean)+.091*still # 掠镜与换步中的头胸转动。
	var height := (1.673 if glass else 1.827)-lean*.646+.081*cos(beat*2.)*(1.-lean) # 壳体与支面的间隙。
	var side := .0 if glass else -1.407+2.698*smoothstep(.115,1.547,t) # 胸部从竖杆右方探到左边，足尖留在原位。
	var offset := Vector3(.0,height,side+curl) # 开始加速时的躯干支承点。
	var pitch := -.104-.193*turn+.149*lean # 壳体在支承面上低俯。
	var launch := Basis(Vector3.UP,neck+1.036*turn)*Basis(Vector3.BACK,pitch)*Rig.UP # 起跳前先转向目标区域。
	plane = source
	body = Transform3D(launch.scaled(Vector3.ONE*size),offset)
	if t<=PUSH:
		return
	_flight(t,rest,end,size,source,launch,offset)

## 从 [param source] 上的 [param offset]、[param launch] 推导离壁姿态。[param t] 为时间，
## [param end] 前先接地再压缩到 [param rest]，[param size] 保持骨架尺度。
func _flight(t: float,rest: Transform3D,end: float,size: float,source: Transform3D,launch: Basis,offset: Vector3) -> void:
	var glass := route==Route.GLASS # 贴镜路线已经在画幅外，借垂直落差着台。
	var contact := end-.316 # 前足最先接住身体。
	var flight := contact-LEAVE # 无支点段的持续时间。
	var push := LEAVE-PUSH # 后足伸展时间。
	var dt := clampf(t-PUSH,.0,push) # 推蹬阶段的位移随时间的平方增长。
	var elapsed := clampf(t-LEAVE,.0,flight) # 离壁到首次接地的秒数。
	var u := elapsed/flight # 用来插值体轴和四肢的相对相位。
	var fall := Vector3.DOWN*(17.71 if not glass else 34.1) # 根据上方来向和机台的相对升程取等效重力。
	var support := Vector3.DOWN*launch_speed # 脱离点的速度，柱子仍在下行。
	var from := source*offset # 投影到升降台参考系的最后一个支面。
	var reach := Vector3(.513,1.083,-.257) # 最初压住的前足留出胸部减震的行程。
	var aim := rest.origin+reach # 第一次有重量的位置。
	var impulse := (aim-from-support*flight-.5*fall*flight*flight)/(flight+.5*push) # 从位差反求所需的后足推力。
	var position := from+impulse*(.5*dt*dt/push)+(support+impulse)*elapsed+.5*fall*elapsed*elapsed # 水平匀速，垂向抛物线。
	if t>contact:
		var after := t-contact # 由到达速度直接得到衰减振荡的初始导数。
		var speed_in := support+impulse+fall*flight # 有效着地速度。
		var w := 14.2 # 弯腿支承时的角频率。
		var k := 12.28 # 吸收冲击的阻尼。
		var fade := exp(-k*after)*(1.-smoothstep(.178,.316,after)) # 压实后不遗留第二个动画偏移。
		position = rest.origin+fade*(reach*cos(w*after)+(speed_in+k*reach)*sin(w*after)/w)
	change = smoothstep(LEAVE,end,t)
	var swing := smoothstep(.0,.73 if glass else 1.02,u) # 跨过顶点后由尾丝抑制俯仰。
	var align := smoothstep(.0,.891,u) # 供足节解算的竖直方向连续变化。
	var local := (source.basis*launch).slerp(rest.basis.orthonormalized(),swing) # 从竖直向左扑出，落地时胸板平行于台面。
	recoil = .248*sin(u*PI)-.157*sin(u*TAU) # 离壁后先抬头，再伸爪探地。
	local = local*Basis(Vector3.UP,-recoil)
	plane = Transform3D(source.basis.slerp(Basis.IDENTITY,align),Vector3.ZERO)
	var reference := offset.lerp(rest.origin,align) # 后足蹬离前不能跟重心移动。
	plane.origin = position-plane.basis*reference-impulse*(.5*dt*dt/push)*(1.-smoothstep(.0,.58,u))
	body = Transform3D((plane.basis.inverse()*local).scaled(Vector3.ONE*size),plane.affine_inverse()*position)

## 镜前加大步幅，使玻璃上的支点停留足够久；柱面间距对应齿条的整齿数。
func stride() -> float:
	return 5.51 if route==Route.GLASS else 3.75

## [param i] 指定左右足，[param t] 为入场时钟，[param end] 为落地秒数，
## [param target] 是升降舱最终抓点。跃起时八个爪尖从原支面依次蜷向胸前再张开。
func foot(i: int,t: float,end: float,target: Vector3) -> Vector3:
	var j := i%4 # 四对足以不同的跨度支撑同一块玻璃。
	var side := -1. if i<4 else 1. # 朝向支面的右手方向。
	var glass := route==Route.GLASS # 抱柱时原来的纵深改成了轨道宽度。
	var cycle := fposmod(travel/stride()+.37+.5*(i/4+j)+.041*j,1.) # 交替四足，左右同节错位半个行程。
	var transfer := clampf(cycle/.376,.0,1.) # 抬起、摆动、落下三段。
	var step := stride()*(cycle-.688+1.-smoothstep(.0,1.,transfer)) # 支撑段相对于支面不滑动。
	var lift := sin(PI*transfer) # 摆动余量同时沿足外侧伸出。
	var x: float = [-8.26,-3.035,.971,7.581][j] if glass else [-8.139,-4.347,2.591,8.43][j] # 近侧大幅喷张，立柱纵向收拢。
	var across: float = [4.456,5.763,4.207,4.379][j] if glass else [.825,1.046,.843,.947][j] # 立柱宽度取自铸铁导轨外沿。
	var heel := Vector3(x+step,1.213*lift,side*(across+.674*lift)) # 玻璃面上足尖深度一致。
	# 先让第三、四对足靠近重心。到位后的支点保持到离壁，不跟胸板一起移动。
	var grip := smoothstep(GATHER-.262+.054*j,GATHER+.126+.044*j,t) # 两侧支点交替收拢。
	var seated := Vector3(.526 if j==2 else 3.776,.0,side*.941) # 第三对最靠近支点，第四对承担加速。
	if j>=2:
		heel = heel.lerp(seated,grip)+Vector3.UP*(.467*sin(grip*PI))
	var release: float = [GATHER-.054,GATHER+.044,LEAVE-.079,LEAVE][j] # 前足先抬，支点最后解除。
	var spread := smoothstep(release,release+(.427 if j<2 else .307),t) # 空中先伸前足，再收后足。
	var wing: Vector3 = [Vector3(-8.859,1.661,3.427),Vector3(-4.083,1.436,4.772),
		Vector3(1.691,-.106,3.31),Vector3(6.719,-.476,3.736)][j] # 飞行中相对于头胸的各足探向。
	wing.z *= side
	var ready := body.origin+body.basis.orthonormalized()*Rig.UP.inverse()*wing # 飞掠时足尖跟随头胸的指向。
	var reach := heel.lerp(ready,spread) # 松开后才开始随重心移动。
	var touch := end-.316+.089*j # 前后四足分批接住惯性。
	var landing := smoothstep(touch-.463,touch,t) # 沿当前支面逆变换到真正的着地点。
	return reach.lerp(plane.affine_inverse()*target,landing)
