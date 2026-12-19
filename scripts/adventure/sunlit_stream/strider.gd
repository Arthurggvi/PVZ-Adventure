## 贴水观景才会邂逅的一只水黾。前足试探、中足划水、后足转向，支起身体的六处弯月面用真实足尖定位。
extends RefCounted

## 共用叶、鱼的模型工具。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 近处反射与水上机位共享一只水黾。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 跗节下的水波和阴影。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 已有的叶片、来信和睡莲都是需要绕开的障碍。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 按前、中、后三对足给出胸部关节位置，米。
const HIP: Array[Vector3] = [Vector3(.043,.021,.008),Vector3(.012,.023,.009),Vector3(-.006,.021,.008)]
## 每对足的上抬位置，按沿身体方向和径向拆开。
const KNEE: Array[Vector3] = [Vector3(.032,.032,.017),Vector3(.023,.047,.082),Vector3(-.059,.043,.042)]
## 着水端相对于胸节的初始方向，后足更靠近腹部。
const HEEL: Array[Vector3] = [Vector3(.036,.003,.048),Vector3(-.003,.003,.158),Vector3(-.137,.003,.084)]
## 细长的跗节平压水面，分散支撑力。
const TOE: Array[Vector3] = [Vector3(.058,.003,.066),Vector3(-.016,.003,.223),Vector3(-.198,.003,.117)]

## 负责投影尺寸和时钟。
var rig: Optics
## 现有的水波缓存。
var water: Surface
## 当前画面中的实体占据点。
var leaves: Drift
## 躯干、节肢和水痕在第一次经过时才分配。
var body: MultiMesh
## 六足各三节，用同一个细圆台。
var shanks: MultiMesh
## 触水点合批，压入水面的足才写扰动。
var impressions: MultiMesh
## 只在本次经过中累计年龄，负值为下一次出发前的等待秒数。
var age := -8.
## 当前重心的 XZ 投影，米。
var p := Vector2.ZERO
## 对水速度，米每秒。
var velocity := Vector2.ZERO
## 当前身体朝向，弧度。
var yaw := .0
## 向画面另一边前进的平均方向。
var course := Vector2.RIGHT
## 下一次划水前的等待，秒。
var beat := .0
## 本次划水经过的秒数，之后中足离水回收。
var phase := .0
## 靠近飞溅时急速逃离的方向和力度。
var alarm := Vector2.ZERO
## 前半拍中足施力结束时只留下一对尾涡。
var sent := false
## 当前划水周期蓄积的速度增量，跟随中足向后拨动，单位米每秒。
var impulse := .0
## 不与天气或关卡共用随机序列。
var dice := RandomNumberGenerator.new()

## [param optics] 是当前视角，[param current] 提供脚下的波，[param garden] 标记浮叶的位置。
func install(optics: Optics, current: Surface, garden: Drift) -> void:
	rig = optics
	water = current
	leaves = garden
	dice.randomize()
	age = -dice.randf_range(7.1,17.3)
	water.disturbed.connect(_startle)
	water.brushed.connect(_startle)

## 一条脊线把左右两片鞘翅分开，胸侧有一对浅纹。返回一只不含步足的合并模型。
func _shell() -> Mesh:
	var form := Loom.new() # 头、胸和腹节。
	var amber := Color("be9452") # 胸甲的暖边。
	var shell := Color("36271e") # 棕黑背甲。
	form.oval(Transform3D(Basis.IDENTITY,Vector3(-.019,.024,.0)),Vector3(.052,.008,.010),shell,.0,6,10)
	form.oval(Transform3D(Basis.IDENTITY,Vector3(.022,.026,.0)),Vector3(.027,.011,.014),Color("59432b"),.0,6,10)
	form.oval(Transform3D(Basis.IDENTITY,Vector3(.05,.027,.0)),Vector3(.013,.012,.012),Color("292423"),.0,6,10)
	for side: float in [-1.,1.]: # 甲背的纹路、复眼与两根细须。
		var socket := Vector3(.051,.03,.0096*side) # 略微凸出的复眼。
		form.oval(Transform3D(Basis.IDENTITY,socket),Vector3(.0071,.0069,.006),Color("132827"),2.,6,9)
		form.stem(Vector3(.045,.027,.012*side),Vector3(-.043,.026,.0081*side),.0023,.0008,amber,1.)
		form.oval(Transform3D(Basis(Vector3.UP,side*-.04),Vector3(-.022,.03,.0046*side)),Vector3(.048,.005,.005),Color("4b4337"),1.,5,9)
		var elbow := Vector3(.086,.039,.024*side) # 触角折向头部外侧。
		form.stem(Vector3(.058,.024,.006*side),elbow,.0017,.0012,shell,1.,4)
		form.stem(elbow,Vector3(.119,.041,.048*side),.0012,.00068,shell,1.,4)
	return form.mesh()

## 在真正进入近摄的平静水面时建立三个合批实例。
func _open() -> void:
	var coat := rig.material(preload("res://shaders/adventure/sunlit_stream/strider.gdshader")) # 两台相机共用的甲壳和细足。
	var segment := Loom.new() # X 轴长度在步足关节之间拉伸。
	segment.stem(Vector3.ZERO,Vector3.RIGHT,.0029,.00172,Color("37291e"),3.,5)
	body = Loom.batch(rig.view,"Skater",_shell(),coat,1,false,Optics.FLOATERS)
	shanks = Loom.batch(rig.view,"Oars",segment.mesh(),coat,18,false,Optics.FLOATERS)
	impressions = water.make_dimples()

## 本次只从取景边缘之外水面滑入。两岸均可作为起点。
func _arrive() -> void:
	var sign_x := 1. if dice.randf()<.53 else -1. # 两个岸边都可经过。
	p = rig.footprint(Vector2(-136. if sign_x>0. else 1202.,dice.randf_range(221.,368.)))
	if absf(p.x)>6.77 or absf(p.y)>4.84:
		age = -3.
		return
	if body==null:
		_open()
	course = Vector2(sign_x,dice.randf_range(-.17,.17)).normalized()
	yaw = course.angle()
	age = .0
	phase = 1.
	beat = .0
	impulse = .0
	sent = true
	velocity = Vector2.ZERO
	alarm = Vector2.ZERO

## 附近 [param at] 受到 [param strength] 的扰动，只有 [param radius] 周围约两个身位的缓冲带也受影响。
func _startle(at: Vector2, strength: float, radius: float) -> void:
	if age<.0 or p.distance_squared_to(at)>pow(radius+.241,2.):
		return
	alarm = ((p-at).normalized()+.28*course).normalized()*clampf(strength*4.2,.88,2.)
	beat = minf(beat,.051)

## [param delta] 秒内按速度预判是否划到了叶缘，优先从前进侧的切线绕开。
func _clear(delta: float) -> Vector2:
	var steering := Vector2.ZERO # 横向偏转，不驱动整个漂浮物队列。
	var approach := p+velocity*delta # 实际的前探点。
	for anchor: Vector3 in leaves.anchors: # 使用同一帧的承托叶与野生睡莲。
		var away := approach-Vector2(anchor.x,anchor.y) # 指向水面空处。
		var distance := away.length() # 叶心到前探点的直线距离。
		if distance>anchor.z+.57 or distance<.001:
			continue
		var push := away/distance # 最近叶缘的外法线。
		var side := course.orthogonal() # 与行进方向稳定正交，避免原地折返。
		steering += (push+side*(1. if push.dot(side)>.0 else -1.))*(1.-smoothstep(anchor.z+.134,anchor.z+.57,distance))
		if distance<anchor.z+.081:
			p += push*minf(.023,anchor.z+.081-distance)
	return steering.limit_length(1.42)

## 在 [param delta] 秒内完成加速、收足和自由滑行。只有 [param close_up] 足够近且 [param calm] 时才生成。
func advance(delta: float, close_up: float, calm: bool) -> void:
	if age<0.:
		if not calm or close_up<.48 or water.cold>0.:
			return
		age += delta
		if age<.0:
			return
		_arrive()
		if age<.0:
			return
	age += delta
	phase += delta
	beat -= delta
	var escape := not calm or close_up<.21 or water.cold>.0 or age>10. # 降雨和缩回战场时主动离开。
	var turn := _clear(.212) if age<14. else Vector2.ZERO # 最多提前约两成秒转舵。
	var direction := course+turn+alarm+Vector2(.0,.217*sin(age*1.83)) # 沿程只作小幅偏移。
	yaw = rotate_toward(yaw,direction.angle(),delta*(3.4+alarm.length()*7.9))
	var axis := Vector2.from_angle(yaw) # 当前纵轴。
	if beat<=.0 and phase>.236:
		phase = delta
		sent = false
		beat = dice.randf_range(.312,.54) if escape or alarm.length()>.4 else dice.randf_range(.756,1.56)
		impulse = dice.randf_range(.912,1.37)+alarm.length()*.749+(.851 if escape else .0)
	var push := smoothstep(.0,.136,phase)-smoothstep(.0,.136,phase-delta) # 与中足划向身后的进度一一对应。
	velocity += axis*(impulse*push)
	velocity = (velocity+turn*delta*2.3).limit_length(3.82)*exp(-delta*1.99)
	p += delta*(velocity+Vector2(.139,.011))
	alarm *= exp(-delta*3.16)
	var spot := rig.project(p) # 完全游出取景框才关闭三个批次。
	if age>1.3 and (not Rect2(-193.,-134.,1452.,868.).has_point(spot) or absf(p.x)>6.94):
		body.visible_instance_count = 0
		shanks.visible_instance_count = 0
		impressions.visible_instance_count = 0
		age = -dice.randf_range(37.,79.)
		return
	if phase<.184:
		leaves.skim(p,axis,push)
	_pose(axis)

## 用圆台连接 [param a]、[param b] 两关节，[param index] 是在十八节腿中的位置。
func _leg(index: int, a: Vector3, b: Vector3) -> void:
	var axis := b-a # 矩阵的第一列兼作骨节长度。
	var right := axis.cross(Vector3.UP).normalized() # 细足不会竖直离开水面。
	var thickness := .714 if index%3==2 else 1. # 跗节较细。
	var basis := Basis(axis,right*thickness,axis.cross(right).normalized()*thickness) # 两条法向保持单位长度。
	shanks.set_instance_transform(index,Transform3D(basis,a))

## [param axis] 为重心前进方向。中足收回时离开水面，后足向外展开；余波随波峰漂走。
func _pose(axis: Vector2) -> void:
	var stroke := smoothstep(.0,.136,phase)-smoothstep(.171,.336,phase) # 向后划，然后离水前送。
	var lift := smoothstep(.127,.187,phase)-smoothstep(.231,.342,phase) # 中足离水高度权重。
	var pose := Transform3D(Basis(Vector3.UP,-axis.angle()),Vector3(p.x,.0,p.y)) # 关节从体轴变换到水面坐标。
	body.set_instance_transform(0,pose)
	body.visible_instance_count = 1
	water.shade(p,Vector2(.063,.044),.418,.0)
	var feet := 0 # 接触水面的实际足数。
	for i: int in 6: # 左右配对。
		var pair := i/2 # 由头至尾的三对足。
		var side := -1. if i%2==0 else 1. # 横向与转向的符号。
		var lateral := Vector3(1.,1.,side) # 对称到身体两侧。
		var hip: Vector3 = HIP[pair]*lateral # 胸部起点。
		var bend := .085*sin(19.*age+side) if pair==0 else (.541-stroke*1.04 if pair==1 else -.13*stroke+.042*cos(age*4.)) # 分开试探和推进。
		var rotation := Basis(Vector3.UP,bend*side) # 中足绕基部划弧。
		var raised := lift*.036 if pair==1 else .0 # 回程时抬起划水的两足。
		var knee := pose*(hip+rotation*(KNEE[pair]*lateral)+Vector3.UP*(raised*.41)) # 抬升的膝点。
		var heel := pose*(hip+rotation*(HEEL[pair]*lateral)+Vector3.UP*(raised-hip.y)) # 跗节根。
		var toe := pose*(hip+rotation*(TOE[pair]*lateral)+Vector3.UP*(raised-hip.y)) # 跗节尖。
		_leg(i*3,pose*hip,knee)
		_leg(i*3+1,knee,heel)
		_leg(i*3+2,heel,toe)
		var foot := Vector2(heel.x+toe.x,heel.z+toe.z)*.5 # 只有这一小段压住水面。
		if pair==1 and phase>=.133 and not sent:
			water.ripple(foot,.114,.284,.019)
		if raised>.009:
			continue
		var lengthwise := Vector2(toe.x-heel.x,toe.z-heel.z).normalized() # 细长凹坑轴线。
		var crosswise := Vector2(-lengthwise.y,lengthwise.x) # 垂直于跗节。
		var gain := (.471 if pair==0 else .716)+(.238*stroke if pair==1 else .0) # 前足承重少。
		var size := .094+(heel-toe).length() # 包括两头压下去的水面。
		var scale := rig.impact_scale # 米制坐标转到扰动视口。
		impressions.set_instance_transform_2d(feet,Transform2D(lengthwise*size*scale,crosswise*.093*scale,(foot+Surface.ORIGIN)*scale))
		impressions.set_instance_custom_data(feet,Color(lengthwise.x,lengthwise.y,gain,.093/size))
		water.shade(foot,Vector2(.026,.026),gain*.652,1.18)
		feet += 1
	if phase>=.133:
		sent = true
	shanks.visible_instance_count = 18
	impressions.visible_instance_count = feet
