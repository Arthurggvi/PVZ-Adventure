## 固定在七行端部的十三齿承座与近景光学。首领离轴飞翔时，受击点仍有转动的实体机芯。
extends ColorRect

## 黄金、玻璃及表针的共享库。
const Rig := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 同一瞳心驱动机体、沿光束与所有命中。
const Flight := preload("res://scripts/adventure/clock_tower/eternity/flight.gd")
## 七行共同的右舷脊柱，只有首领离开时才露出表盘。
var shaft: Rig
## 孔径与束光散射。
var glass := ShaderMaterial.new()
## 同步更新甲板受光。
var deck: ShaderMaterial
## 瞳孔与擒纵针共用一根竖梁。
const Seals := preload("res://scripts/adventure/clock_tower/eternity/seals.gd")
## 七条原生弹道上的实体信物。
var seals := Seals.new()
## 圆锥体积从同一个瞳孔伸向台面。
var shafts := preload("res://scripts/adventure/clock_tower/eternity/shafts.gd").new()
## 读取层叠平台的最高点与当前播放设置。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 与本场同生灭的塔井。
var hall: Tower
## 井口的目轮与战斗中可命中的七枚印记职责分开。
const Ring := preload("res://scripts/adventure/clock_tower/eternity/armillary.gd")
## 失速以后的独立大轮。
var ring: Ring
## 后方带刻度的白金环。
var rim: MeshInstance3D
## 离体后继续跳动的齿圈。
var wheel: MeshInstance3D
## 跟随时间旋转的三枚长针。
var hands: Array[MeshInstance3D] = []
## 径向范围与能量。每道光有自己的接触簿。
var beams := PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
## 战斗锁定点在最上与最下行之间有实体接力。
const CENTER := Seals.CENTER
## 擒纵逆行的那一瞬锁定光源，后续只动表针，保持台面和余光同心。
var escapement := CENTER
## 前景只承接钟面劈开时的浮光，十二秒的分界留在承台上。
var splitting := false

## [param stage] 是台面空间，[param room] 供给受光面和真实的承台高度。
## [param eye] 是首领，[param bullets] 为本地弹道层，[param glaze] 共享眨眼曲面。
func hang(stage: Node3D,room: Tower,eye: ZB000Base,bullets: Node2D,glaze: ShaderMaterial) -> void:
	hall = room
	deck = room.lift.surface
	stage.add_child(shafts)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Flight.Deck.VIEW
	glass.shader = preload("res://shaders/adventure/clock_tower/vesper.gdshader")
	material = glass
	shaft = Rig.new(stage)
	var camera := Flight.Deck.camera() # 与瞳心同投影，机芯紧贴来敌的传送带。
	shaft.root.transform = Transform3D(camera.basis,camera*(Vector3(CENTER.x-711.,400.-CENTER.y,-2150.)*(Seals.RANGE/Flight.Deck.FOCAL)))
	shaft.surface.set_shader_parameter("night",.93)
	wheel = shaft.put(shaft.root,"thirteen",Vector3(.0,.0,-.491))
	rim = shaft.put(shaft.root,"nimbus",Vector3(.0,.0,-.514))
	for j: int in range(3): # 时分秒三针。
		hands.append(shaft.put(shaft.root,"hourhand"))
	seals.mount(shaft,eye,bullets,glaze)
	ring = Ring.new(stage,glaze)

## [param bird] 输入光源和阴影。[param now] 为局内秒，[param recall] 是反向走时的余波。
## [param coda] 是离场强光，[param recess] 是碰撞失效后已经过去的时间。
func expose(bird: Flight,now: float,recall: float,coda := .0,recess := .0) -> void:
	var energy := minf(1.,bird.charge*.718+bird.flash+bird.thrust*.179) # 仅蓄力、受击和技能需要耀斑。
	var center := Flight.Deck.project(bird.caustic) # 与眼球当前视轴相交的角膜位置。
	shafts.illuminate(bird.caustic,beams,hall.lift.motion,deck,now,bird.winter,hall.economical)
	var wake := Vector4(bird.iris.x,bird.iris.y,bird.shadow.z,bird.shadow.w) # 逆光尘与甲板上的翼影共用飞行方向。
	var hinge := (1.-smoothstep(.345,.517,recess))*smoothstep(.0,1.535,now) # 首次入场与死亡时铰链收束。
	var line := Vector4(CENTER.x,CENTER.y,.0,hinge*(.637*bird.away+bird.flash)) # 远舷的受击泛光。
	deck.set_shader_parameter("casing",line)
	deck.set_shader_parameter("spots",beams)
	deck.set_shader_parameter("aircut",bird.shadow)
	if bird.shadow.w>.0:
		deck.set_shader_parameter("plumage_origin",Vector4(center.x,center.y,bird.depth,bird.proximity))
	shaft.surface.set_shader_parameter("seconds",now)
	shaft.surface.set_shader_parameter("plunge",bird.winter)
	shaft.surface.set_shader_parameter("strike",bird.flash)
	shaft.surface.set_shader_parameter("pressure",bird.charge)
	shaft.root.visible = hinge>.003
	var carrier := smoothstep(.031,.428,recess) # 七枚信物保持行距，沿甲板孔位一同下沉。
	var range_m := Seals.RANGE+23.9*carrier # 退进输送带下的真实距离。
	shaft.root.position = Flight.Deck.camera()*(Vector3(CENTER.x-711.,400.-CENTER.y-88.*carrier,-Flight.Deck.FOCAL)*(range_m/Flight.Deck.FOCAL))
	shaft.root.scale = Vector3(range_m/Seals.RANGE,range_m/Seals.RANGE,1.)*maxf(.002,hinge)
	var diameter := .294+.183*bird.away # 离轴时轮盘张开，显露仪表而不突然出现新目标。
	var clock := now-bird.borrowed # 倒转刻盘和端盖，保留承重轴真实运动和命中判定。
	wheel.basis = Basis(Vector3.BACK,bird.spin-clock*.238).scaled(Vector3.ONE*diameter)
	rim.basis = (Basis(Vector3.UP,.752+.227*sin(now*PI))*Basis(Vector3.BACK,-bird.spin+clock*.343)).scaled(Vector3.ONE*diameter)
	for i: int in range(3): # 针尖始终留在表圈附近。
		var a := PI*.5-clock*TAU/pow(12.,i+1)+bird.spin # 秒、分和回拨的叠加。
		hands[i].transform = Transform3D(Basis(Vector3.BACK,a).scaled(Vector3.ONE*diameter),Vector3(.0,.0,-.417+i*.031))
	seals.show_time(now,bird.winter,recall,recess)
	ring.settle(now,bird.winter,bird.charge,bird.death,bird.away,bird.borrowed)
	visible = splitting or energy>.023 or beams[0].w>.0 or recall>.0 or coda>.0 or wake.w>.01
	if visible:
		glass.set_shader_parameter("pupil",Vector4(center.x,center.y,energy,bird.winter))
		glass.set_shader_parameter("beat",now)
		glass.set_shader_parameter("beams",beams)
		glass.set_shader_parameter("direct",hall.economical)
		glass.set_shader_parameter("illumination",bird.consecration)
		glass.set_shader_parameter("recall",Vector4(escapement.x,escapement.y,bird.borrowed,recall))
		glass.set_shader_parameter("flight",wake)
		glass.set_shader_parameter("coda",coda)

## [param bird] 的真实航线控制双翼纵涡。[param pose] 是招式内插值秒，[param now] 是飞羽的连续计时，[param recess] 为失去判定后的秒数。
## 在两趟飞行间的空隙换轨，提前把被扰动的空气放完。精简模式沿用翼影。
func draft(bird: Flight,pose: float,now: float,recess := .0) -> void:
	var leg := (pose-Flight.DEPART)/bird.period # 小数表示当前一趟的进度。
	var i := clampi(floori(leg-.182),0,5) # 下一趟的前约五分之一程里仍采样上一趟留下的雾。
	var elapsed := (leg-i-.5)*bird.period # 翼根经过中心的时刻为零。
	var fade := smoothstep(-.318,-.214,elapsed)*(1.-smoothstep(.527,.682,elapsed)) # 交替边缘柔和过渡。
	fade *= 1.-smoothstep(.0,.284,recess)
	if hall.economical:
		fade = .0
	if not hall.economical and bird.diving and recess<=.0:
		var v := 2.*fposmod(leg,1.)-1. # 对同一条三次航迹求导，羽根脱离不依赖渲染帧率。
		var speed := bird.axes[floori(leg)]*(1.218-.654*v*v)*2.*Flight.REACH/bird.period # 折算为每秒的像素速度。
		bird.plume.shed(now,bird.wings,leg,speed,bird.depth)
	if fade>.0:
		var center := bird.crosses[i] # 和判定共用实际抽取的落点。
		var tangent := bird.axes[i] # 翼面局部纵向。
		hall.output.set_shader_parameter("course",Vector4(center.x,center.y,tangent.x,tangent.y))
	hall.output.set_shader_parameter("sweep_time",Vector4(elapsed,bird.period,float(i),fade))

## 熄灭留在甲板的投影；脱离场景时三维节点也可能已被父视口移除。
func remove() -> void:
	beams.fill(Vector4.ZERO)
	if is_instance_valid(hall):
		hall.output.set_shader_parameter("sweep_time",Vector4.ZERO)
	deck.set_shader_parameter("casing",Vector4.ZERO)
	deck.set_shader_parameter("aircut",Vector4.ZERO)
	deck.set_shader_parameter("pinions",null)
	deck.set_shader_parameter("embers",-.1)
	deck.set_shader_parameter("spots",beams)
	if is_instance_valid(shafts):
		shafts.queue_free()
	if is_instance_valid(ring.root):
		ring.root.queue_free()
	if is_instance_valid(shaft.root):
		shaft.root.queue_free()
	queue_free()

## 扩大滤镜范围到 [param gate]。传给像素着色器的圣光焦点仍为世界坐标。
func reframe(gate: Rect2) -> void:
	deck.set_shader_parameter("frame_rect",Vector4(gate.position.x,gate.position.y,gate.size.x,gate.size.y))
	position = gate.position
	size = gate.size
	glass.set_shader_parameter("film",Vector4(position.x,position.y,size.x,size.y))
