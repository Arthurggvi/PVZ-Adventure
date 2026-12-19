## 钟楼竖井。沿 Y 上行，成对齿轮共用模数与齿通过量，楼层外的装置按段收起。
extends "res://scripts/adventure/clock_tower/assembly.gd"

## 井筒内悬浮的时尘与炉口火星。
const Air := preload("res://scripts/adventure/clock_tower/air.gd")
## 井壁五口铜钟按半音差递增口径，近景两口报时钟由实录驱动。
const INTERVALS := [0,-2,-4,-7,-5]
## 一圈升程的高度与时长对应五层，每段六十米。
const RISE := 300.
## 传动副中单个主轮，正负齿数区分方向。
class Rotor:
	## 由场景持有的轮体。
	var wheel: Node3D
	## 一秒扫过的弧度。
	var speed: float
	## 初始角让齿槽对准相邻齿顶。
	var phase: float
	## 安装朝向及节圆半径。
	var rest: Basis

## 与井筒共用生命周期的悬尘。
var air: Air
## 外墙铸件的连续六十米分段，按高度回卷。
var shells: Array[Node3D] = []
## 互锁主齿轮组。
var gears: Array[Rotor] = []
## 主线悬挂的矿车。
var cars: Array[Node3D] = []
## 车内单独自转的晶体。
var gems: Array[Node3D] = []
## 每层独立的机械根，首尾与邻接层重叠。
var floors: Array[Node3D] = []
## 炉体与熔体。
var kilns: Array[Node3D] = []
## 平行的铸液。
var molten: Array[Node3D] = []
## 四秒摆周期的摆杆。
var pendulums: Array[Node3D] = []
## 主钟透光面，供镜头计算正面光束。
var meridian: Node3D
## 主钟盘的时、分、秒针。
var hands: Array[Node3D] = []
## 表盘背面的星历圈。
var orbit: Node3D
## 黄道仪公转的根部，倾角独立于每圈的运动。
var ellipses: Array[Node3D] = []
## 每颗行星及太阳有独立的表面自转。
var planets: Array[Node3D] = []
## 熔炉与运输线共用的原晶。落至炉口后缩小。
var ore: Array[Node3D] = []
## 铜钟的偏转轴，按从左到右的次序敲击。
var chimes: Array[Node3D] = []
## 主钟星盘用恒星时缓慢旋转。
var stars: Node3D
## 中心擒纵摆的计时光环。
var iris: Node3D
## 左右牵引链的回卷节点。
var chains: Array[Node3D] = []

## 周期场景一次装配；各层可以同时入镜，摄像机不换景。
func assemble() -> void:
	air = Air.new(pivot)
	_frame()
	_chain()
	for i: int in range(5): # 各楼层的原点是其中心高度。
		floors.append(axis(pivot,Vector3.UP * (float(i)*60.+30.)))
	_freight(floors[0])
	_hot(floors[1])
	_planets(floors[2])
	_pendulum(floors[3])
	_meridian(floors[4])

## 沿 [param mount] 以 [param center] 为中心布置 [param n] 齿的轮。
## [param pitch] 为米制模数，[param rate] 是每秒通过的齿数，负数反转。[param phi] 以弧度校正初始接触。
func _wheel(mount: Node3D, center: Vector3, n: int, pitch: float, rate: float, phi: float = 0.) -> Node3D:
	var rotor := Rotor.new() # 共用齿通过速率，角速度自动按齿数换算。
	rotor.wheel = put(mount,"wheel_%d" % n,center,float(n)*pitch*.5)
	rotor.rest = rotor.wheel.basis
	rotor.speed = TAU*rate/float(n)
	rotor.phase = phi
	gears.append(rotor)
	return rotor.wheel

## 三座竖向传动机架。外墙重复按井深排序，不复制整个厂房。
func _frame() -> void:
	for band: int in range(4): # 可见区外才切换高度。
		var shell := axis(pivot,Vector3.UP*(float(band)*60.)) # 单段主轮的根节点。
		shells.append(shell)
		var bays: Array[Transform3D] = [] # 多节窗架合成一次提交。
		for j: int in range(-5,6): # 井心在投影视点前方约四十米。
			var a := float(j)*.2617993878 # 十二边半圆的局部弧长。
			bays.append(Transform3D(Basis(Vector3.UP,a),Vector3(-sin(a)*91.5,0.,-41.-cos(a)*91.5)))
		batch(shell,"apse",bays)
		for side: float in [-1.,1.]: # 两根主塔的前后错位营造视差。
			var z := -58. if side < 0. else -65. # 前后两排不同焦距。
			var x := 33.*side if side < 0. else 39.*side # 在主画面两侧为中井留出纵深。
			var origin := Vector3(x,0. if side<0. else 4.,z) # 主塔安装位。
			var tower := axis(shell,origin) # 两轮间距为节圆半径的和。
			for offset: float in [0.,30.]: # 与上、下节柱端面对齐。
				var pillars: Array[Transform3D] = [] # 每个轮座的三根支柱高度相同，上下轮座仍分别裁剪。
				pillars.append(Transform3D(Basis.IDENTITY, Vector3(0.,offset,-8.2)))
				for sign_dir: float in [-1.,1.]: # 主柱两侧分摊轮座重量。
					pillars.append(Transform3D(Basis(Vector3.UP,.19*sign_dir), Vector3(sign_dir*12.,offset,-19.)))
				batch(tower, "column", pillars)
			_wheel(tower,Vector3.ZERO,72,.5,side*1.25)
			_wheel(tower,Vector3.UP*30.,48,.5,-side*1.25,PI/48.)
			# 外侧小轮与主轮横向接合。
			_wheel(tower,Vector3(16.*-side,30.,0.),16,.5,side*1.25)
			link(tower,"rod",Vector3(16.*-side,30.,-20.),Vector3(16.*-side,30.,0.),.51)
			var braces: Array[Transform3D] = [] # 主轴套管。
			for k: int in range(6): # 每十米夹一节输送管。
				braces.append(Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(-side*6.,float(k)*10.-20.,-13.)))
			batch(tower,"duct",braces)
		# 后支承塔与主塔异面，以窗口间的空隙显露。
		for j: int in range(4): # 径向间距为小齿轮节径。
			var pos := Vector3(11.,float(j)*15.-22.,-105.) # 第三塔穿越星历环。
			put(shell,"column",pos+Vector3.BACK*-6.,.5)
			_wheel(shell,pos,32,.46875,-.75 if j%2==0 else .75,0. if j%2==0 else PI/32.)
		var steps: Array[Transform3D] = [] # 后墙两道固定横梁，按井壁的回收段独立裁剪。
		for i: int in [-2,-1,1,2]: # 检修步道在中央让出透光面。
			steps.append(Transform3D(Basis.IDENTITY, Vector3(float(i)*20.,-10.,-90.)))
			steps.append(Transform3D(Basis.IDENTITY, Vector3(float(i)*20.,-14.,-90.)))
			link(shell,"rod",Vector3(i*20,-14.,-90.),Vector3(i*20,-10.,-90.),.144)
		batch(shell, "rail", steps)

## 环状传送链沿画面左右掠过，速度与井壁不同。
func _chain() -> void:
	for side: float in [-1.,1.]: # 前景两条不同向的重锤链。
		var rail := axis(pivot,Vector3(16.*side,0.,-24.)) # 近端滑轮和重锤。
		chains.append(rail)
		var links: Array[Transform3D] = [] # 单根链条仅提交一次。
		for j: int in range(-5,6): # 上下端各比视野多露一节。
			links.append(Transform3D(Basis.IDENTITY,Vector3.UP*float(j)*6.))
		batch(rail,"chain",links)
		link(rail,"rod",Vector3(.74*side,-32.,0.),Vector3(.74*side,32.,0.),.144)
		link(rail,"gold_rod",Vector3(1.14*side,-32.,0.),Vector3(1.14*side,32.,0.),.21)
		link(rail,"laser",Vector3(1.14*side,-32.,.21),Vector3(1.14*side,32.,.21),.024)

## 原晶运输层。三条不同标高的轨道及悬挂矿车，跨越 [param root] 的中部空间。
func _freight(root: Node3D) -> void:
	for i: int in range(3): # 低、中、高三道悬轨。
		var bridge := axis(root,Vector3(0.,float(i-1)*21.+1.,[-39.,-51.,-35.][i]),Basis(Vector3.UP, -.36 if i%2==0 else .47)) # 分层斜穿中井。
		for x: int in range(-2,3): # 各段按梁长首尾连接。
			put(bridge,"rail",Vector3(x*20,0.,0.))
		for s: float in [-1.,1.]: # 一对三角形牵索。
			link(bridge,"gold_rod",Vector3(s*21.,.48,0.),Vector3(s*26.,13.,0.),.135)
		for j: int in range(6): # 六只吊篮轮转，从取景框外回线。
			var wagon := axis(bridge,Vector3.ZERO) # 吊篮绕上轴作小幅阻尼摆动。
			cars.append(wagon)
			put(wagon,"lift",Vector3.ZERO)
			var gem_size := 1.135 if (j+i)%3 else .827 # 同一车架内按尺寸选矿。
			gems.append(put(wagon,"gem",Vector3(0.,-4.9,0.),gem_size))
			if (j+i)%3==0:
				for side: float in [-1.,1.]: # 两颗边晶略倾向中心。
					put(wagon,"gem",Vector3(.87*side,-5.61,.44),.445,Basis(Vector3.BACK,-side*.31))
			if (j+i)%2:
				put(wagon,"ecliptic",Vector3(0.,-4.9,0.),2.07,Basis(Vector3.RIGHT,1.26))
	for h: float in [-20.,0.,20.]: # 行列均按两个节圆半径布置，互相传动。
		for x: float in [-10.,10.]: # 上下左右的相邻轮都必须反转。
			var direction := signf(x)*(-1. if h==0. else 1.) # 接触点的切向同速。
			_wheel(root,Vector3(x,h,-74.),32,.625,1.31*direction,.0 if direction<0 else PI/32.)
			link(root,"gold_rod",Vector3(x,h,-75.),Vector3(x,h,-91.),1.23)

## [param root] 是熔炼层中心。液流在坩埚内结束，升过口沿能看到完整液面。
func _hot(root: Node3D) -> void:
	for j: int in range(2): # 上下两排炉组前后错列。
		var bank := axis(root,Vector3(0.,-24.+j*31.,-47.-float(j)*9.),Basis(Vector3.UP,-.207 if j==0 else .17)) # 炉口与流道的共用坐标。
		for i: int in range(-1,2): # 左、中、右三个炉口。
			var mouth := Vector3(float(i)*19.,-5.+absf(i)*6.,0.) # 三联炉交错分布。
			var kiln := put(bank,"kiln",mouth,1.,UP) # 轻微倾转露出内壁。
			kilns.append(kiln)
			air.furnace(bank,mouth)
			ore.append(put(bank,"ingot",mouth))
			ore.append(put(bank,"gem",mouth))
			var above := mouth+Vector3.UP*22. # 上部喷嘴。
			put(bank,"kiln",above,.58,Basis(Vector3.RIGHT,PI*.5))
			for side: float in [-1.,1.]: # 炉口和喷嘴由两条支撑杆相连。
				link(bank,"gold_rod",mouth+Vector3.RIGHT*side*7.5,above+Vector3.RIGHT*side*5.61,.47)
				link(bank,"spine",mouth+Vector3.RIGHT*side*7.5,Vector3(float(i)*19.+side*7.5,0.,-22.),.87)
			for k: int in range(-1,2): # 两股侧流向中央收拢。
				var offset := Vector3(1.39*k,0.,.327*absf(k)) # 三股流柱。
				molten.append(link(bank,"stream",mouth+offset*.55,above+offset,.46))
			_wheel(bank,Vector3(mouth.x,8.,-17.),48,19./48.,-1.2 if i==0 else 1.2,.0 if i==0 else PI/48.)
		for i: int in range(-2,3): # 炉前巡检廊跨过中间三台坩埚。
			put(bank,"rail",Vector3(float(i)*20.,-9.,5.))

## [param root] 的差速传动盘。行星架公转，两侧卫星小轮绕自己的中心转。
func _planets(root: Node3D) -> void:
	orbit = axis(root,Vector3(0.,0.,-68.))
	_wheel(orbit,Vector3.ZERO,72,.51,.72)
	for j: int in range(6): # 六只行星轮等角分布。
		var fork := axis(orbit,Vector3.ZERO,Basis(Vector3.BACK,TAU*j/6.)) # 等距接触点。
		_wheel(fork,Vector3(26.52,0.,0.),32,.51,-.72,PI/32.)
		link(fork,"gold_rod",Vector3(1.,0.,-4.),Vector3(26.52,0.,-4.),.558)
		link(fork,"rod",Vector3(26.52,0.,-4.),Vector3(26.52,0.,0.),.78)
	# 星仪由后方的差速轮系带动，轴心光球与机械太阳分开。
	var center := Vector3(.0,-2.7,-43.) # 三条轨道共用一个球心。
	link(root,"gold_rod",center,Vector3(0.,0.,-68.),2.67)
	put(root,"corona",center+Vector3.FORWARD*1.5,5.21)
	planets.append(put(root,"solar",center,5.113))
	for i: int in range(3): # 黄道面、白道面与外层刻度偏转。
		var tilt := Basis(Vector3.BACK,[-.372,.346,-.432][i])*Basis(Vector3.RIGHT,[1.107,.785,.351][i]) # 每条环斜交。
		var size: float = [12.216,18.45,22.383][i] # 公转半径，米。
		var orbit_plane := axis(root,center,tilt) # 保持倾角稳定。
		var spindle := axis(orbit_plane,Vector3.ZERO) # 驱动轨道和行星刚性公转。
		ellipses.append(spindle)
		put(spindle,"ecliptic",Vector3.ZERO,size)
		var seat := Vector3.RIGHT*size # 行星置于黄道的第一颗报时星。
		planets.append(put(spindle,["lapis","moon","aurum"][i],seat,[3.553,1.92,1.41][i]))
		if i==0:
			put(spindle,"ecliptic",seat,5.123,Basis(Vector3.UP,1.311))
		var counter := Vector3.LEFT*size # 对面平衡块。
		put(spindle,"aurum",counter,.812)
	for side: float in [-1.,1.]: # 左右斜向小齿塔拉开轨道纵深。
		var edge := axis(root,Vector3(side*22.,0.,-34.),Basis(Vector3.UP,-side*.614)) # 近端竖直小齿组。
		for j: int in range(-2,3): # 每座小塔串联五枚等径齿轮。
			_wheel(edge,Vector3(0.,j*14.,0.),32,.4375,1.85*side if j%2==0 else -1.85*side,.0 if j%2==0 else PI/32.)

## [param root] 上的擒纵器。错相的锤头每隔两秒穿过最低点，报时钟按次序敲响。
func _pendulum(root: Node3D) -> void:
	for i: int in range(3): # 摆杆避开黄道面。
		var axis_pos := Vector3(float(i-1)*20.,31.,-43.-absf(i-1)*20.) # 中央大摆更靠前。
		var hinge := axis(root,axis_pos) # 正弦摆动的整杆。
		pendulums.append(hinge)
		var bob: Vector3 = Vector3.DOWN*[37.,34.,42.][i] # 锤心。
		for j: int in range(-1,2): # 两条暖色夹杆夹持导光棒。
			var a := Vector3.RIGHT*1.32*j # 沿横向分离。
			link(hinge,"gold_rod" if j!=0 else "laser",a,a+bob,.351 if j!=0 else .151)
		for k: int in range(1,4): # 扁平套箍。
			var span := bob*float(k)*.19 # 沿杆长分布。
			link(hinge,"gold_rod",span+Vector3.LEFT*1.738,span+Vector3.RIGHT*1.738,.388)
		var size := 8.04 if i==1 else 6.181 # 中间一枚为主摆轮。
		put(hinge,"dial",bob,size)
		_wheel(hinge,bob+Vector3.BACK*.53,32,size*.041,.94)
		put(hinge,"lapis",bob+Vector3.BACK*1.4,size*.33)
		if i==1:
			iris = axis(hinge,bob+Vector3.BACK*.622)
			put(iris,"ecliptic",Vector3.ZERO,9.3)
	for i: int in range(5): # 五口铜钟交错排列，避免彼此相切。
		var at := Vector3((i-2)*11.,[27.,18.,22.,14.,25.][i],-60.-(i%2)*9.) # 钟肩吊环。
		var suspension := axis(root,at) # 整钟以钟肩为中心轻摆。
		chimes.append(suspension)
		var size := 3.716/pow(2.,float(INTERVALS[i])/12.) # 较大的钟体承担低音。
		put(suspension,"bell",Vector3.DOWN*size*1.196,size,UP)
		link(root,"gold_rod",at,at+Vector3.UP*14.,.396)

## [param root] 上的钟室。完整的星盘挡住后方桁架，金质内圈和三针位于不同深度。
func _meridian(root: Node3D) -> void:
	var clock := axis(root,Vector3(0.,2.,-53.)) # 整组钟面和金属长针。
	meridian = put(clock,"dial",Vector3.ZERO,22.8)
	stars = put(clock,"firmament",Vector3.ZERO,22.8)
	put(clock,"ecliptic",Vector3.FORWARD*.884,25.11)
	put(clock,"corona",Vector3.BACK*1.169,4.917)
	_wheel(clock,Vector3.BACK*1.335,48,.197,.8)
	for i: int in range(3): # 每针留一个轴套的活动余量。
		hands.append(put(clock,"second" if i==2 else "hand",Vector3.BACK*(2.716+.892*i),[15.08,22.517,24.1][i]))
	put(clock,"lapis",Vector3.BACK*4.94,.883)
	for side: float in [-1.,1.]: # 沿钟框翻起的边角轮架。
		_wheel(root,Vector3(side*23.,-24.,-45.),48,.4,side)
		_wheel(root,Vector3(side*25.,26.,-45.),48,.447,-side)

## [param seconds] 为仪表时间，[param altitude] 为悬链标高，[param travel] 是参与行星差速的战斗秒拍。
func advance(seconds: float, altitude: float, travel: float) -> void:
	air.advance(seconds,altitude)
	for i: int in range(shells.size()): # 将离开井底的墙段收回画面之外。
		shells[i].position.y = altitude + fposmod(60.*i-altitude+150.,240.)-150.
	for i: int in range(chains.size()): # 右侧为对重回程。
		chains[i].position.y = altitude + fposmod(seconds*(6. if i==0 else -5.),6.)
	for i: int in range(floors.size()): # 高度按中线对称回卷。
		var gap := fposmod(60.*i+30.-altitude+RISE*.5,RISE)-RISE*.5 # 相对当前楼层的米数。
		floors[i].position.y = altitude + gap
		floors[i].visible = gap > -115. and gap < 69.
	for motor: Rotor in gears: # 各级运动按初相位重算，无累积误差。
		if motor.wheel.is_visible_in_tree():
			motor.wheel.basis = motor.rest * Basis(Vector3.BACK, motor.phase+motor.speed*seconds)
	if floors[0].visible:
		for i: int in range(cars.size()): # 运输轨按层反向，不在镜头内越界。
			var shift := 2.9 if i<6 or i>=12 else -3.5 # 米每秒。
			cars[i].position.x = fposmod(seconds*shift+float(i)*15.+2.,90.)-45.
			cars[i].rotation.z = sin(i*4.1+seconds*1.9)*.036
			gems[i].rotation.y = i*1.7+seconds*.71
	if floors[1].visible:
		for i: int in range(kilns.size()): # 稳定在倾倒极限以内。
			kilns[i].basis = Basis(Vector3.BACK,sin(i*2.4+seconds*.61)*.143)*UP
		for i: int in range(molten.size()): # 体积脉冲只改变两横向轴。
			var radius := .41+.137*sin(2.1*seconds+i)+.068*sin(6.283185*seconds) # 炉口液柱的粗细。
			molten[i].scale = Vector3(radius,molten[i].scale.y,radius)
		for i: int in range(ore.size()): # 同一条螺旋给料线每隔两秒送下原矿和熟矿。
			var local := fposmod(seconds*.25+i*.5+floori(i*.5)*.143,1.) # 从喷口到金属液面。
			var phase := local*TAU*.75+i # 绕开熔浆。
			var mouth := kilns[i/2].position # 所在炉口。
			ore[i].position = mouth+Vector3(3.3*cos(phase),21.5-20.*local,2.816+sin(phase))
			ore[i].scale = Vector3.ONE*maxf(.002,.72*smoothstep(0.,.19,local)*(1.-smoothstep(.774,1.,local)))
			ore[i].rotation = Vector3(seconds*2.344,phase,.872)
	orbit.rotation.z = -seconds * TAU / 48.
	var ascent := lerpf((altitude-2.)/2.5,travel,.4) # 六成取力于悬链，四成取力于擒纵轮，停靠时天球仍缓慢前行。
	for i: int in range(ellipses.size()): # 半分钟、一分钟、两分钟。
		ellipses[i].rotation.z = (ascent-60.)*TAU/[30.,-60.,120.][i]+[.386,3.34,.123][i]
	for i: int in range(planets.size()): # 球面云带自转。
		planets[i].rotation.y = seconds*(.148+.118*i)
	for i: int in range(chimes.size()): # 钟声依次衰减，锤杆先经过最低处。
		var strike := fposmod(seconds-i,5.) # 距离最近一次起摆。
		chimes[i].rotation.z = sin(strike*PI*1.444)*.443*exp(-strike*1.07)
	iris.rotation.z = seconds*TAU/12.
	stars.rotation.z = seconds*TAU/240.
	for i: int in range(pendulums.size()): # 四拍一次完整往返。
		pendulums[i].rotation.z = sin(seconds*PI*.5+PI*i)*(.256 if i==1 else .152)
	var escapement := floorf(seconds)+smoothstep(0.,.16,fposmod(seconds,1.)) # 机械秒针有短促的拨动。
	hands[0].rotation.z = .98-seconds*TAU/43200.
	hands[1].rotation.z = -.81-seconds*TAU/3600.
	hands[2].rotation.z = -escapement*TAU/60.
