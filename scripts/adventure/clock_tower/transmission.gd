## 塔壁的承重拱与七轴差动机。吊台到站后从井壁取力，两端花键插实才能让桥身开合。
extends RefCounted

## 机芯共用的装配工具。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 所有机械件的实际运动量。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 近景投影。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 导轨网格与攀爬共用的后缩距离。
const RACK_SETBACK := 4.984
## 各层对接的作业装置。
const Works := preload("res://scripts/adventure/clock_tower/workshop.gd")
## 工位深度。后方拱肋避开升降舱的两根悬链。
const DEPTH := -10.136
## 中间七个小轮节圆直径为一格，外侧大轮为两格。半齿错开后共享节线速度。
const HALF := Deck.STEP.x*.5
## 每一站在画面里都是一架完整的机器，前一站向下离开时下一站已在头顶。
class Landing:
	## 塔壁固定点。
	var root: Node3D
	## 七只同步轮及左右两只驱动轮。
	var wheels: Array[Node3D] = []
	## 七根不同比数的输出轴。
	var drums: Array[Node3D] = []
	## 从两端齿轮伸向悬架的花键与锁套。
	var pistons: Array[Node3D] = []
	## 抱住左右吊链座的两块锁舌。
	var clamps: Array[Node3D] = []
	## 七轴卷扬机安装在运输层后梁。
	var drive: Node3D
	## 工位独占的传动装置。
	var plant: Works

## 防摆导轨恰好每站六节，接缝和井壁使用同一绝对标高。
const LENGTH := Motion.STOREY/6.
## 沿导轨向下运行的回程配重和滑动的井壁参考系。
var guides: Node3D
## 两端井柱支承各层挑梁。节距是内侧齿轨的两倍。
var piers: Node3D
## 相对升降舱以两倍速度反向移动的回程配重。
var weights: Node3D
## 进入上层时转移到外侧竖井的右导轨、配重和钢丝。
var outer: Array[Node3D] = []
## 画面前后两站。
var stations: Array[Landing] = []
## 双路传动口的世界坐标与光强，由同一标高投影到镜头里。
var contact: Array[Vector4] = [Vector4.ZERO,Vector4.ZERO]
## 驱动井口照明的光谱。
var tint := Vector3.ZERO

## 用 [param bench] 共享构件，输出端与行车滑轮保持同心。
func _init(bench: Assembly) -> void:
	var center := Deck.CENTER+Vector3(.0,.0,DEPTH-RACK_SETBACK) # 每个三角构架的后端都落在这对轨上。
	guides = bench.axis(bench.pivot,Vector3.ZERO)
	weights = bench.axis(bench.pivot,Vector3.ZERO)
	var pillars: Array[Transform3D] = [] # 广角观景时可看见远端墙垛。
	for side: int in [-1,1]: # 两侧同向。主链在前，回程绳走侧后方。
		var rails: Array[Transform3D] = [] # 在镜头上下多放一段，接缝只在井外回卷。
		var masses: Array[Transform3D] = [] # 只装在当前钢丝绳上的铅饼。
		var axis := guide_origin(side) # 正对端轮节心。
		for index: int in range(-9,12): # 同一叠竖梁上的循环齿条。
			rails.append(Transform3D(Basis.IDENTITY,axis+Vector3.UP*LENGTH*index))
		var wall := center+Vector3(side*35.31,.0,2.923) # 左右挑梁在井柱内收口。
		var column := Basis.from_scale(Vector3(3.291,2.,2.127)) # 与导轨错开一级的铸铁拱脚。
		for index: int in range(-6,8): # 横向大钟机位需要覆盖当前层以上的墙柱。
			pillars.append(Transform3D(column,wall+Vector3.UP*(2.*LENGTH*index)))
		var eye := center+Vector3(side*14.516,.0,2.286) # 避让两侧工位托臂。
		var cable := bench.link(bench.pivot,"rod",eye-Vector3.UP*69.,eye+Vector3.UP*86.,.107) # 配重索的过井段。
		for index: int in range(-1,2): # 穿过站间井壁时，才在两侧看到配重回落。
			masses.append(Transform3D(Basis.IDENTITY,eye+Vector3.UP*Motion.STOREY*(1.+index*2.)))
		var guide := bench.batch(guides,"well_guide",rails) # 单侧的循环齿轨。
		var ballast := bench.batch(weights,"counterweight",masses) # 两倍速铅饼。
		if side>0:
			outer.assign([guide,ballast,cable])
	piers = bench.batch(bench.pivot,"well_guide",pillars)
	for i: int in range(2): # 两座机架反复交替使用，避免相邻工位凭空消失。
		var station := Landing.new() # 第一次在井底可同时看见两座站台。
		stations.append(station)
		var base := bench.axis(bench.pivot,Vector3.ZERO) # 整个工位随升降舱的高度作相对运动。
		station.root = base
		bench.put(base,"pier",Vector3.ZERO)
		station.drive = bench.axis(base,Vector3.ZERO)
		station.plant = Works.new(bench,base)
		bench.put(station.drive,"transfer",Vector3.ZERO)
		for lane: int in range(-3,4): # 七个传动轮在同一啮合面。
			var pos := Vector3(lane*Deck.STEP.x,1.337,.0) # 以轴心距固定模数。
			station.wheels.append(bench.put(station.drive,"wheel_24",pos,HALF))
			station.drums.append(bench.put(station.drive,"drum",pos))
			if lane:
				var number: int = Deck.HOURS[lane+3 if lane<0 else lane+2] # 两端互为相反数。
				bench.put(station.drums[-1],"setting",Vector3.ZERO)
				bench.put(station.drive,"seal_%d"%number,Vector3(pos.x,-.942,-.288),.393)
			else:
				bench.put(station.drive,"bearing",pos+Vector3.BACK*.394,.363)
		for side: int in [-1,1]: # 吊链侧轮用两倍齿数。
			var axle := Vector3(side*9.*HALF,1.337,.0) # 48 齿轴端。
			station.wheels.append(bench.put(base,"wheel_48",axle,HALF*2.))
			bench.put(base,"bearing",axle+Vector3.BACK*.621,.825)
			station.clamps.append(bench.put(base,"clutch",Vector3.ZERO))
			station.pistons.append(bench.put(base,"arbor",Vector3.ZERO))

## 两点 [param start] 和 [param end] 之间是 [param piece] 的实际伸长量。轴径按 [param gauge] 计。
## [param phase] 只影响花键自转，不改变端面的接触位置。
static func shaft(piece: Node3D, start: Vector3, end: Vector3, gauge: float, phase: float) -> void:
	var span := end-start # 局部 Z 正轴。
	var length := span.length() # 伸缩节未开时折叠收起。
	piece.visible = length>.008 and gauge>.002
	if not piece.visible:
		return
	var face := Basis(Quaternion(Vector3.BACK,span/length))*Basis(Vector3.BACK,phase) # 最短转角对准销轴。
	piece.transform = Transform3D(face*Basis.from_scale(Vector3(gauge,gauge,length)),start)

## [param motor] 驱动上行段和停驻段。左右两端各有七个齿角，进给的两次半程在十字滑床中换向。
func drive(motor: Motion) -> void:
	guides.position.y = -fposmod(motor.altitude,LENGTH)
	piers.position.y = -fposmod(motor.altitude,LENGTH*2.)
	weights.position.y = -2.*fposmod(motor.altitude,Motion.STOREY)
	var kind := _type(motor.turn) # 当前工序的照明。
	tint = [Vector3(.177,.741,1.22),Vector3(1.368,.482,.065),Vector3(.488,.64,1.28),Vector3(.978,.422,.171),Vector3(1.216,.764,.336)][kind]
	for offset: int in range(2): # 上一站的离合器保持断开，只有正对的一组才能开闸。
		var n := motor.turn+offset # 世界坐标里从井底向上的工位号。
		var station := stations[n%2] # 交替回收。
		var dy := float(n)*Motion.STOREY-motor.altitude # 零高差是升降舱的机械止点。
		station.root.position = Deck.CENTER+Vector3(0.,dy,DEPTH)
		station.root.visible = dy<29. and dy> -31.
		if not station.root.visible:
			continue
		_dock(station,motor,offset==1,_type(n-1))
	for i: int in range(2): # 关闸位置和冲压位置各自只在实际碰撞时接收瞬态高光。
		var pos := Deck.CENTER+Vector3(-12.42 if i==0 else 13.527+motor.outrigger,.37,-5.58) # 锁销端。
		var strength := motor.engaged*(.183+.396*exp(-absf(motor.beat-7.78)*9.64)) # 花键压到头。
		if motor.beat>=Deck.STRIKE and not motor.restoring:
			pos = Deck.rest(Deck.anvil(1 if i==1 else -1,motor.inverse))+Vector3.UP*.187
			strength = .911*exp(-11.47*(motor.beat-Deck.STRIKE))
			tint = Vector3(1.461,.528,.129)
		contact[i] = Vector4(pos.x,pos.y,pos.z,strength)

## 从 [param turn] 对应的实际标高选择工序。第一圈的五个停靠段和远景的五层相同。
static func _type(turn: int) -> int:
	return [0,1,1,2,2,3,4,4][posmod(turn,8)]

## [param station] 与机座对接。[param motor] 的两个行程通过反向惰轮分别卷入七根差速鼓。
## [param live] 为假时是上一站。[param kind] 选择两侧挂具。
func _dock(station: Landing, motor: Motion, live: bool, kind: int) -> void:
	station.drive.visible = kind==0
	station.plant.engage(motor,kind,live)
	var path := motor.index_angle if live else 1. # 两次行程合计进给一周。
	var pitch := path*TAU # 中轮一圈，边轮半圈。
	for i: int in range(7): # 奇数轮反向，与偶数轮错开半齿。
		var k := absi(i-3) # 差动比，零是静止的中心轴。
		station.wheels[i].rotation.z = pitch if k%2==0 else PI/24.-pitch
		station.drums[i].rotation.z = Works.arbor_angle(motor,i-3,live)
	for i: int in range(2): # 两头的伸缩锁只沿自己的轴线推进。
		var wheel := station.wheels[7+i] # 左右大齿轮和两枚夹爪。
		wheel.rotation.z = pitch*.5
		var hook := Vector3(-12.42 if i==0 else 13.527,.22,-5.71-DEPTH) # 与卷扬滚轮同轴。
		var start := wheel.position+Vector3.BACK*.742 # 花键座。
		var mouth := start.lerp(hook,.451+(motor.engaged if live else .0)*.417) # 按键槽直线推抵悬链座。
		station.clamps[i].position = mouth
		shaft(station.pistons[i],start,mouth,.96,pitch*.5)


## [param side] 为左右井柱方向。返回齿条在升降舱坐标系中的横截面中心。
static func guide_origin(side: int) -> Vector3:
	return Deck.CENTER+Vector3(side*9.*HALF,.0,DEPTH-RACK_SETBACK)
