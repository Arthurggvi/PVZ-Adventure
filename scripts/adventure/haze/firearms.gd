## 来火。敌兵身上的枪口与抛壳口给出起点，每一条飞行轨迹都从同一发射时间推算。
extends RefCounted

## 同一时刻最后一批，看不清的落地空壳率先回收。
const LIMIT := 44
## 三维相机与投影。
var field: Node
## 三维烟火实例池。
var salvo: Node
## 运行动画的二维投影。
var canvas: Node2D
## 短暂保存枪口与目标的相对位置。
var shots: Array[Dictionary] = []
## 弹壳静止后仍保留在原来的行。
var spent: Array[Dictionary] = []
## 运动中的黄铜实例。
var brass: MultiMesh

## 从 [param host] 取光晕、噪声、机位和在战斗前景中移动的烟尘。
func setup(host: Node2D) -> void:
	canvas = host
	field = host.get("field")
	salvo = host.get("salvo")
	brass = field._instances(preload("res://assets/adventure/haze/brass.glb"),LIMIT,field.iron,salvo.rack)

## 记录 [param a] 到 [param b] 的接触，[param auto] 区分机枪，[param tint]、[param size] 控制火星。
func trace(a: Vector2,b: Vector2,auto: bool,tint: Color,size: float) -> void:
	shots.append({"from":a,"to":b,"start":field.time,"mg":auto,"tint":tint,"size":size})

## 由 [param man] 的枪膛抛出，若 [param automatic] 则射速较高、离地较近。
func eject(man: Node,automatic: bool) -> void:
	var foot: Vector2 = man.host.global_position # 弹壳接地行。
	var slot: Vector2 = foot+man.pin(18,Vector3(-.073,.126,.066)) # 实际抛壳口。
	var seed := fposmod(slot.x*.975+field.time*.327+slot.y*.223,1.) # 固定散射与角速度。
	var velocity := Vector3(34.+seed*68.,74.+26.*sin(seed*7.),27.+19.*cos(seed*8.3)) # 初速度为投影像素每秒。
	if not automatic:
		velocity *= 1.14
		canvas.get("war").score.cue(&"bolt",slot,-13.4,1.36)
	spent.append({"start":field.time,"origin":slot,"height":maxf(2.,foot.y-slot.y),"v":velocity,"seed":seed})
	if spent.size()>LIMIT:
		spent.pop_front()

## 在 [param camera] 的画面中求解 [param shell] 的落点，用 [param index] 写入弹壳批次。
func _case(camera: Transform2D,shell: Dictionary,index: int) -> void:
	var t: float = field.time-shell.start # 离开枪膛经过的秒数。
	var seed: float = shell.seed # 滚动方向。
	var v: Vector3 = shell.v # 平面位移、初始高度速度和向镜头散射的速度。
	var h: float = shell.height # 初始高度。
	var acc := 523. # 屏幕像素的重力加速度。
	var strike := sqrt(v.y*v.y+2.*h*acc) # 撞地竖向速度。
	var first := (v.y+strike)/acc # 首次着地。
	var hang := strike*.54/acc # 第一次小跳持续时间。
	var bounce := clampf(t-first,.0,hang) # 只保留一次有分辨率的弹起。
	var ground := camera*Vector2(shell.origin.x,shell.origin.y+h) # 机位改变时随真实棋盘移动。
	var yaw := minf(first,t)+bounce*.42 # 触地以后的侧移速度因摩擦衰减。
	var amount: float = salvo.scale_at(field.ground(ground),1.) # 世界尺度。
	var at: Vector3 = field.ground(ground)+Vector3(v.x,.0,v.z)*yaw*amount # 横向漂移。
	var height := maxf(.0,h+t*(v.y-.5*acc*t))+.5*acc*bounce*(hang-bounce) # 触地时不穿过泥面。
	at.y = (height+1.18)*amount
	var turn := minf(t,first+hang) # 躺平后不继续旋转。
	var roll := (1.-smoothstep(first,first+hang,t))*(turn*28.+seed) # 撞地后沿壳体滚动。
	var axis := Basis.from_euler(Vector3(turn*31.,turn*14.+seed*4.,roll)).scaled(Vector3.ONE*amount*5.61) # 火光扫过铜边。
	brass.set_instance_transform(index,Transform3D(axis,at))

## 逐帧投射，[param camera] 将真实战场坐标变换到画面。烟团位于开火者近前。
func advance(camera: Transform2D) -> void:
	while not shots.is_empty() and field.time-shots[0].start>.618:
		shots.pop_front()
	while not spent.is_empty() and field.time-spent[0].start>6.47:
		spent.pop_front()
	for i: int in spent.size(): # 一次提交全部抛壳。
		_case(camera,spent[i],i)
	brass.visible_instance_count = spent.size()
	salvo.casings = spent.size()
	for shot: Dictionary in shots: # 枪口反光、烟和击中时飞溅的碎屑。
		var age: float = field.time-shot.start # 发射后的秒数。
		if shot.from==shot.to:
			continue
		var high := 21. if shot.mg else 65. # 机枪贴地。
		var gun: Vector2 = camera*shot.from # 屏幕中的枪口。
		var p: Vector3 = field.ground(gun+Vector2(0,high)) # 稳定地面锚点。
		var unit: float = salvo.scale_at(p,1.) # 缩放到枪口深度。
		var depth: float = field.camera.rotation.x # 校正俯角。
		p.y = high*unit/maxf(.74,cos(depth))
		if age<.118:
			field.light(p,1.27*exp(-age*25.))
		var seed: float = fposmod(shot.start*4.67+gun.x,1.) # 硝烟翻滚的相位。
		var drift := Vector3(-14.*(1.-exp(-age*21.))+16.*age,age*41.,seed*8.) # 先向枪口前喷，再抬升。
		var radius := (4.+22.*sqrt(maxf(.0,age)))*unit # 烟团随温度扩张。
		salvo.cloud(p+drift*unit,radius,age,seed,5.,.659*(1.-smoothstep(.101,.604,age)))

## [param shot] 从 [param a] 打向 [param b]，[param age] 为离膛秒数。曳光先穿过雾，余焰很快冷却。
func _flight(shot: Dictionary,a: Vector2,b: Vector2,age: float) -> void:
	var direction := a.direction_to(b) # 实际枪线。
	var side := direction.orthogonal() # 枪口喷出的火星沿枪缝分散。
	var duration := clampf(.041+a.distance_to(b)/6136.,.05,.16) # 曳光残留可读时长。
	var lead := clampf((age+.031)/duration,.0,1.) # 弹头。
	var tail := clampf((age-.026)/duration,.0,1.) # 弹尾。
	var hot := exp(-age*21.31) # 火光比硝烟更早消失。
	var glow := Color(1.,.445,.081) # 透雾颜色。
	var heat := 1.-smoothstep(.0,.092,age) # 枪口焰锥。
	var flash := (.785 if shot.mg else 1.)*heat # 机枪每发短一些。
	canvas._glow(a+direction*10.,143.,Color(glow,hot*.847))
	if flash>.071:
		for j: int in 5: # 火团的尖端离开枪管后扩散。
			var varied := sin(shot.start*565.+j*6.893) # 避免相同的星形。
			var end := a+direction*(22.+12.*varied)*flash+side*(j-2)*7.6*flash # 喷口尖端。
			canvas.draw_line(a+direction*3.,end,Color(1.,.477,.091,flash*.73),3.71*flash,true)
		canvas.draw_line(a,a+direction*19.*flash,Color(1.,.96,.732,heat),3.87*heat,true)
	if lead>tail:
		var start := a.lerp(b,tail) # 衰减区。
		var target := a.lerp(b,lead) # 当前最亮点。
		var bright := 1.-smoothstep(.78,1.25,age/duration) # 击中时尾光渐灭。
		canvas.draw_line(a.lerp(b,tail*.69),target,Color(.968,.236,.057,bright*.267),2.47,true)
		canvas.draw_line(start,target,Color(1.,.701,.303,bright*.8),1.18,true)
		canvas.draw_line(start.lerp(target,.684),target,Color(1.,.975,.72,bright),1.35,true)
		canvas._glow(target,28.,Color(glow,bright*.62))

## 在 [param camera] 的投影中，击中后不再把整条枪线留在画面上。
func draw(camera: Transform2D) -> void:
	for shot: Dictionary in shots: # 瞬时火花也沿用碎片路径。
		var age: float = maxf(.0,field.time-shot.start) # 负时间不回推。
		if age>.41:
			continue
		var a: Vector2 = camera*shot.from # 枪口。
		var b: Vector2 = camera*shot.to # 撞击点。
		var firing := a!=b # 近身冲撞只需终点。
		if firing and age<.191:
			_flight(shot,a,b,age)
		var life := age-(clampf(.012+a.distance_to(b)/6136.,.026,.127) if firing else .0) # 从命中起计算。
		if life<.0 or life>.284:
			continue
		var end := 1.-smoothstep(.02,.26,life) # 冷却。
		var size: float = shot.size # 冲撞时的相对尺度。
		canvas._glow(b,78.*size,Color(shot.tint,.824*exp(-life*16.)))
		for j: int in 8: # 外壳碎屑顺势前冲，再由重力带落。
			var seed: float = shot.start*574.+j*2.47 # 固定方向。
			var speed := Vector2(-41.+sin(seed)*93.,-52.+cos(seed*7.35)*77.)*size # 横向冲击与抛物线。
			var p := b+speed*life+Vector2.DOWN*345.*life*life # 当前积分。
			var back := p-(speed+Vector2.DOWN*690.*life)*.026 # 尾部。
			var color := Color(1.,.63,.206,end) if j%3==0 else Color(.251,.187,.089,end) # 高温针点和碎粒。
			canvas.draw_line(back,p,color,1.46,true)
