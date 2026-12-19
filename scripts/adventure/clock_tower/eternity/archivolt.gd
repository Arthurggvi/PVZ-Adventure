## 共轴钟廊。每一圈都有自己的二十四齿输出轮、指向中空天窗的秒针和十三根受力纵梁。
extends "res://scripts/adventure/clock_tower/eternity/rig.gd"

## 降临时只有专用镜头能看见这条轴向长廊。
const AISLE := 1<<19
## 两圈主梁中心距，和纵梁的端部搭接量一同加工。
const BAY := 16.
## 每层的刻盘。
var wheels: Array[MeshInstance3D] = []
## 端部向内伸出的长针。
var needles: Array[MeshInstance3D] = []
## 十三个小轮合为一次绘制，轴承位置固定在拱肋上。
var outputs: Array[MultiMesh] = []
## 各节的活动范围。摄像机走过后整圈不再绘制。
var portals: Array[Node3D] = []
## 每个齿轮在环上的轴心及配对齿距的相位偏移。
var stud: Array[Vector3] = []
## 独立演出与远景使用不同的可见层。
var mask := 1

## [param place] 是主钟实际中心，[param steps] 代表钟廊长度。[param isolate] 为真时只向穿行镜头开放。
func _init(place: Node3D,steps: int,isolate: bool) -> void:
	super(place)
	mask = AISLE if isolate else 1
	surface.shader = preload("res://shaders/adventure/clock_tower/bellmetal.gdshader")
	surface.set_shader_parameter("outer",not isolate)
	for i: int in range(13): # 大轮与小轮反向，接触点需要半齿距间隙。
		var phase := PI*.5+i*TAU/13. # 正中拱肋从十二点方向起算。
		stud.append(Vector3(cos(phase)*14.,sin(phase)*14.,7.*phase+PI/24.))
	for j: int in range(steps): # 相邻拱段正反交替，相位每隔十三层重复。
		var joint := axis(root,Vector3(.0,.0,j*BAY-3.23)) # 所有齿廓依此定位。
		portals.append(joint)
		wheels.append(_cast(joint,"epoch"))
		needles.append(_cast(joint,"extremity",.753))
		_cast(joint,"archivolt")
		if j<steps-1:
			_cast(joint,"bay",BAY*.5)
		outputs.append(satellites(joint))

## [param joint] 承接十三根从动轴。沿井壁复制同一座门廊时复用原有的模数和轴距。
func satellites(joint: Node3D) -> MultiMesh:
	var group := MultiMeshInstance3D.new() # 侧面十三只钟轮共用同一件黄铜铸件。
	group.layers = mask
	group.material_override = surface
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.multimesh = MultiMesh.new()
	group.multimesh.mesh = BANK.get_item_mesh(BANK.find_item_by_name("sun_drive"))
	group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	group.multimesh.instance_count = 13
	group.multimesh.custom_aabb = AABB(Vector3(-17.,-17.,-1.),Vector3(34.,34.,2.))
	joint.add_child(group)
	return group.multimesh

## [param base] 承接名为 [param key] 的金属部件，[param z] 为轴向装配深度。
func _cast(base: Node3D,key: String,z := .0) -> MeshInstance3D:
	var part := put(base,key,Vector3(.0,.0,z)) # 其法线与机座位置决定反光。
	part.layers = mask
	return part

## [param t] 为降临后的秒数，[param view] 为摄影机离神座的距离。[param flash] 调整表圈受光。
func procession(t: float,view: float,flash: float) -> void:
	var tick := minf(4.,floorf(t)+smoothstep(.673,.984,fposmod(t,1.))) # 每个整秒走一齿。
	var stop := smoothstep(2.543,3.971,t) # 先降速再锁定，最后一声后不再随钟廊旋转。
	var loose := 1.-stop # 最后一次补偿各层初始角度。
	surface.set_shader_parameter("revelation",Vector3(t,stop,flash))
	for j: int in range(portals.size()): # 离镜头最近的圈在通过后才隐去。
		var portal := portals[j] # 单节的近端纵梁实际长十六米。
		portal.visible = portal.position.z<view+2.16
		if portal.visible:
			var side := -1. if j%2 else 1. # 每层相反。
			var sweep := side*((4.-tick)*TAU/144.+loose*.061) # 主轮一步一齿，残余的游隙只向同侧收紧。
			var steps := 3+(j*5)%12 # 百年、季、昼夜分针同时归到正午，过程不反转。
			_drive(j,sweep,PI*.5+side*(4.-tick)*TAU*steps/60.)

## 降临之后的主钟仍有多层传动。[param t] 为共同时基，[param shock] 为报时重音，[param fall] 为下坠量。
func resume(t: float,shock: float,fall: float) -> void:
	var tick := floorf(t)+smoothstep(.0,.21,fposmod(t,1.)) # 各层机械在同一个秒沿重新卡入。
	surface.set_shader_parameter("revelation",Vector3(t,1.-fall,shock))
	for j: int in range(portals.size()): # 锁定后按各自齿比分开。
		var side := 1. if j%2 else -1. # 同一条轴上套着两组反向传动。
		var delta := side*(tick-t)*TAU/144. # 主表圈的补偿步进量。
		_drive(j,side*t*TAU/(132.+65.*j)+delta,PI*.5-side*tick*TAU/(60.-13.*j))

## [param j] 指定刻盘；主轮转角 [param spindle] 以六比一传给每一只副轮，[param pointer] 独立分度。
func _drive(j: int,spindle: float,pointer: float) -> void:
	wheels[j].rotation.z = spindle
	needles[j].rotation.z = pointer
	drive_pinions(outputs[j],spindle)

## [param gears] 固定在同一根主轴外侧，角速率为 [param spindle] 对应角速率的负六倍。
func drive_pinions(gears: MultiMesh,spindle: float) -> void:
	for i: int in range(13): # 十三处装配的相位各不相同。
		var hub := stud[i] # 前两维是轴心，最后一维是本齿的装配角。
		gears.set_instance_transform(i,Transform3D(Basis(Vector3.BACK,hub.z-6.*spindle),Vector3(hub.x,hub.y,.0)))
