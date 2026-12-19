## 最后一拍由两端真实的压臂回收定位销。压座与判伤共用同一个坐标和触底时刻。
extends RefCounted

## 共用机床与零件。
const Assembly := preload("res://scripts/adventure/clock_tower/assembly.gd")
## 托盘序列与压点坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 可伸缩的动力臂。
const Drive := preload("res://scripts/adventure/clock_tower/transmission.gd")
## 同一部主时钟。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 压臂在前缘或后缘的符号。
var side: int
## 离合器与双关节压杆。
var ram: Node3D
## 机座外侧的伸缩臂。
var post: Node3D
## 从肘关节压到机台内的短连杆。
var lever: Node3D
## 两杆转接处的钢销。
var pivot: Node3D
## 靠在前后齿条上的滑靴。
var heel: Node3D
## 撞击处的铜屑和星芒。
var splinters := MultiMeshInstance3D.new()
## 各自动作的火花材质。
var spark := ShaderMaterial.new()

## [param bench] 提供构件和机架。[param direction] 只决定止逆齿压向的格子。
func _init(bench: Assembly, direction: int) -> void:
	side = direction
	ram = bench.axis(bench.pivot,Vector3.ZERO)
	bench.put(ram,"vice",Vector3.ZERO,.739,Assembly.UP)
	bench.put(ram,"pinion",Vector3.UP*.986,.676,Assembly.UP)
	bench.put(ram,"bearing",Vector3.UP*1.841,.416,Assembly.UP)
	lever = bench.put(bench.pivot,"arbor",Vector3.ZERO)
	post = bench.put(bench.pivot,"arbor",Vector3.ZERO)
	pivot = bench.put(bench.pivot,"pinion",Vector3.ZERO)
	heel = bench.put(bench.pivot,"clutch",Vector3.ZERO,.767)
	var mount := Deck.CENTER+Vector3(-side*Deck.STEP.x*.5,-1.487,side*6.788) # 滑座中心对着两种输出的中线。
	bench.put(bench.pivot,"vice_rail",mount)
	for signum: int in [-1,1]: # 两侧斜撑把冲击扩散到刚性前梁。
		bench.link(bench.pivot,"rod",mount+Vector3.RIGHT*signum*2.64,mount+Vector3(signum*3.487,-1.57,-side*1.403),.142)
	var metal := MultiMesh.new() # 两枚压齿各自拥有一个局部发射点。
	metal.transform_format = MultiMesh.TRANSFORM_3D
	metal.mesh = QuadMesh.new()
	metal.instance_count = 56
	for i: int in range(metal.instance_count): # 出射顺序由实例号确定。
		metal.set_instance_transform(i,Transform3D.IDENTITY)
	splinters.multimesh = metal
	splinters.custom_aabb = AABB(Vector3(-3.,-.5,-3.),Vector3(6.,4.,6.))
	spark.shader = preload("res://shaders/adventure/clock_tower/impulse.gdshader")
	splinters.material_override = spark
	splinters.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bench.pivot.add_child(splinters)

## [param clock] 依次拉起导柱、前送滑臂、落闩、卸压、沿原路退回。压头从不离开导柱。
func advance(clock: Motion) -> void:
	var t := clock.ram_time() # 终钟松开棘爪后由弹簧沿原轨迹收臂。
	var index := clock.selector # 两边反向装配，共用左侧拨杆传递的水平行程。
	var home := Deck.rest(Deck.anvil(side,false)).lerp(Deck.rest(Deck.anvil(-side,true)),index) # 闩座始终在原来的那一边。
	var bracket := Deck.CENTER+Vector3(home.x-Deck.CENTER.x,-1.468,side*6.951) # 滑靴实际进给。
	var up := Motion.cam((t-12.82)/.745)*(1.-Motion.cam((t-14.812)/.831)) # 卸压后仍由套筒承托，跨拍连续。
	if t<.644 and clock.turn>0:
		up = 1.-Motion.cam((t+.188)/.831)
	var slide := Motion.cam((t-13.506)/.595)*(1.-Motion.cam((t-14.603)/.384)) # 臂下保持两米净高直至落座。
	var fall := clampf((t-14.075)/(Deck.STRIKE-14.075),.0,1.) # 压头受力加速，落到底立即制动。
	var shut := fall*fall*(1.-Motion.cam((t-14.437)/.286)) # 击打时刻与伤害逻辑一致。
	var height := lerpf(-1.759,Deck.FACE+1.86,up)-1.86*shut # 导柱长度随压杆往复。
	var bed := Vector3(home.x,height,(Deck.CENTER.z+side*7.18)) # 压头停在桥面外的口袋里。
	var base := bed.lerp(Vector3(home.x,height,home.z),slide) # 沿后梁导轨送入。
	var cap := base+Vector3.UP*1.704 # 压头上面的销心。
	var elbow := Vector3(bracket.x,cap.y,bracket.z+.752*side) # 臂收起时仍保留短接头。
	heel.position = bracket
	ram.transform = Transform3D(Basis(Vector3.UP,side*slide*PI*.333),base)
	Drive.shaft(lever,elbow,cap,.754,.0)
	Drive.shaft(post,bracket,elbow,.827,.0)
	pivot.transform = Transform3D(Basis(Vector3.RIGHT,-side*up*PI*.5).scaled(Vector3.ONE*.417),elbow)
	splinters.visible = t>=Deck.STRIKE and t<14.982
	if splinters.visible:
		splinters.position = home+Vector3.UP*.156
		spark.set_shader_parameter("age",t-Deck.STRIKE)
