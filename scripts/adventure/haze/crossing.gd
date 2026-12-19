## 贴水机位的四名跑兵。靴底接触、溅水、脚音、近爆与被掀翻后的身体保持同一时间轴。
extends Node3D

## 可控制装备与足踝的骨架。
const Rig := preload("res://scripts/adventure/haze/sentry.gd")
## 抛飞后沿用关节位置。
const Collapse := preload("res://scripts/adventure/haze/collapse.gd")
## 机翼掠顶时后排跑兵中弹的秒数。
const STRUCK := 2.148
## 起跑时间、横向起点、远近起点、跑动速度。
const PATH := [Vector4(0.,-4.34,-6.942,2.83),Vector4(0.,-.498,-11.51,2.986),
	Vector4(8.89,4.12,-16.61,2.77),Vector4(8.91,11.47,-18.96,3.03)]
## 每名跑兵衣装与武器。
var actors: Array[Rig] = []
## 前景浸在水里的阵亡者，只在低机位显示。
var sunk := Rig.new()
## 后排中弹、两人被炮火掀起后的逐个关节状态。
var falls: Array[Collapse] = []
## 战场与取景相机。
var field: Node
## 脚步进入和离开泥地时的声音。
var score: Node
## 使用场景坐标的溅水层。
var sheet := ShaderMaterial.new()
## 分离的粒状雨泥。
var spray := ShaderMaterial.new()
## 每次压入积水都抬起一层水冠。
var crowns: MultiMesh
## 分离后随重力回落的水珠。
var beads: MultiMesh
## 本帧有效的水冠数。
var count := 0
## 发往水面的触点、已过时间和能量。
var rings := PackedVector4Array()
## 上次已演算的时刻。跳过演出不回放所有脚步。
var before := -1.
## 每次倒地只发一次落水声。
var plunged := PackedFloat32Array([-1.,-1.,-1.,-1.])

## 在 [param stage] 的真实三维世界中分配跑兵，用 [param audio] 接触发声。
func setup(stage: Node,audio: Node) -> void:
	field = stage
	score = audio
	var noise: Texture2D = field.air.get_shader_parameter(&"grain") # 共享水面噪声。
	for i: int in 4: # 周期偏差与装具。
		var actor := Rig.new() # 不计入游戏刷怪总量。
		add_child(actor)
		actor.visible = false
		actor.equip(6,.16+.216*i,noise,field.cast.geometry)
		actor.stride = 1.
		actor.rush = 1.
		actor.distance = 2.14+i*.052
		actors.append(actor)
		falls.append(Collapse.new())
	add_child(sunk)
	sunk.equip(6,.83,noise,field.cast.geometry)
	sunk.position = Vector3(-11.41,.049,-4.443)
	sunk.submerge()
	sheet.shader = preload("res://scripts/adventure/haze/splash.gdshader")
	spray.shader = sheet.shader
	spray.set_shader_parameter(&"drops",true)
	spray.set_shader_parameter(&"grain",noise)
	sheet.set_shader_parameter(&"grain",noise)
	crowns = field._instances(preload("res://assets/adventure/haze/surge.glb"),16,sheet)
	beads = field._instances(preload("res://assets/adventure/haze/beads.glb"),16,spray)

## 返回第 [param i] 名跑兵的转身角度。
func _yaw(i: int) -> float:
	return [.151,.221,.626,.521][i]

## 沿 [param i] 的路线求 [param t] 秒时的脚点，池中水面低于弹坑边缘。
func _base(i: int,t: float) -> Vector3:
	var path: Vector4 = PATH[i] # 跑动起点。
	var d := (t-path.x)*path.w # 行走距离。
	var p := Vector3(path.y-cos(_yaw(i))*d,.007,path.z+sin(_yaw(i))*d) # 沿本地负 X。
	if i==0:
		p.y -= .064*(1.-smoothstep(.65,1.11,((Vector2(p.x,p.z)-Vector2(-9.8,-5.04))*Vector2(.331,.45)).length()))
	return p

## [param p] 的泥水在 [param age] 秒后展开。[param size] 给出力量，[param seed] 给出溅射相位，[param yaw] 决定脚尖朝向，[param push] 为拔脚向后带水的分量。
func splash(p: Vector3,age: float,size: float,seed: float,yaw: float,push: float) -> void:
	if age<0. or age>1.61:
		return
	if rings.size()<16 and push<=.0:
		rings.append(Vector4(p.x,p.z,age,size))
	if count>=16 or age>.574:
		return
	var data := Color(age,seed,.9,push) # 泥点与主水冠共用初始相位。
	var xf := Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),p) # 根部压在实际地面。
	crowns.set_instance_custom_data(count,data)
	beads.set_instance_custom_data(count,data)
	crowns.set_instance_transform(count,xf)
	beads.set_instance_transform(count,xf)
	count += 1

## [param i] 跑到哪一拍失足。领跑者一直跑出镜头。
func _last_stride(i: int) -> float:
	if i>=2:
		return 12.55+.096*(i-2)
	return STRUCK if i==1 else 30.

## 在 [param t] 更新第 [param i] 人的足印。着地后短时间，靴跟再向后抛起较窄的一股泥水。
func _contact(i: int,t: float) -> void:
	var path: Vector4 = PATH[i] # 同步根节点与靴底。
	var step := actors[i].distance*.5/path.w # 两只脚轮流着地的间隔。
	var tick := floori((t-path.x)/step+.14+.53*i) # 最近的着地拍点。
	var yaw := _yaw(i) # 局部前向。
	for n: int in range(tick-5,tick+1): # 倒影上仍有小波纹的脚印。
		var hit := path.x+(n-.14-.53*i)*step # 该步的落地秒数。
		var age := t-hit # 水冠寿命。
		if hit<path.x or hit>=_last_stride(i):
			continue
		var side := .082 if n%2==0 else -.082 # 近、远侧的靴子。
		var p := _base(i,hit)+Basis(Vector3.UP,yaw)*Vector3(-.31,.014,side) # 前掌支撑处。
		var deep := i==0 and hit>1.12 and hit<2.91 # 只有前一名踏入深水。
		var force := 1.39 if deep else .55 # 撞在干泥上时只弹起少量土沫。
		splash(p,age,force,float(n)+i*.324,yaw,-.474)
		if deep:
			splash(p+Vector3(.077,.0,.0),age-step*.44,1.051,n+.613,yaw,1.053)
		if hit>before and t-before<.16 and age>=0.:
			var screen: Vector2 = field.project(p) # 横移与立体声声像对应。
			if screen.x> -117. and screen.x<1183.:
				_step_sound(screen,deep,i,n)

## [param p] 为脚步声像，[param wet] 指深水，[param i] 指跑兵与镜头的远近，[param n] 指左右交替的脚步编号。
func _step_sound(p: Vector2,wet: bool,i: int,n: int) -> void:
	var sound := &"splash" if n%2==0 else &"drag" # 水坑里的两种不同入水声。
	var pitch := .927+float(i)*.061+.064*sin(n*3.922) # 干处的碎石与拔靴吸水分开计时。
	score.cue(sound if wet else &"step",p,(-3.8 if wet else -9.6)-float(i)*4.1,pitch)

## 沿 [param t] 演算。首次进入爆炸时刻保存最后一步的姿势与速度，随后不再播放跑动。
func advance(t: float) -> void:
	if t==before:
		return
	sunk.visible = t>=.0 and t<3.89
	rings.clear()
	count = 0
	var ricochet := Vector3(-10.298,.021,-4.49) # 紧随跑兵身后的第二发擦过浅水。
	splash(ricochet,t-2.314,1.97,7.14,.28,1.47)
	if before<2.314 and t>=2.314 and t-before<.183:
		var side: Vector2 = field.project(ricochet) # 向镜头左下方甩出眼前的泥点。
		field.kick(side,.73)
		field.impact.soil(side,field.time+.067,.839,true,true)
		score.cue(&"clods",side,-10.5,1.17)
	for i: int in actors.size(): # 帧中的近景演员。
		var actor := actors[i] # 当前身体。
		actor.visible = t>=0. and ((i<2 and t<5.6) or (i>=2 and t>8.94))
		if not actor.visible:
			continue
		var moment := _last_stride(i) # 树干两侧的波前有时间差。
		var p := minf(t,moment) # 抛飞前的动画时间。
		var path: Vector4 = PATH[i] # 从实际位移确定迈腿的周期。
		if t<moment or falls[i].actor==null:
			actor.position = _base(i,p)
			actor.rotation.y = _yaw(i)
			actor.time = p
			actor.phase = ((p-path.x)*path.w/actor.distance+.07+.265*i)*TAU
			actor.pose()
		if t>=moment:
			var body := falls[i] # 同一个活体从最后半步进入抛飞。
			if body.actor==null:
				var velocity := Vector3(-2.69,6.78,4.92) if i==2 else Vector3(3.813,5.51,3.54) # 力从爆心向两侧散开。
				if i==1:
					body.take(actor,Vector3(-2.47,.051,-.458),2.975,false)
					score.cue(&"catch",field.project(actor.position),-16.8,.947)
					score.cue(&"shot",Vector2(946,289),-9.1,1.17)
					actor.skin.set_shader_parameter(&"hit",1.)
				else:
					body.take(actor,actor.basis.inverse()*velocity,4.28 if i==2 else -4.91,true)
			body.advance(maxf(.0,t-moment-body.age))
			if i==1:
				_spray_wound(actor,body,t-moment)
			if body.thud>0. and t<15.2:
				plunged[i] = t
				var strike: Vector2 = field.project(actor.transform*actor.bones[0].origin) # 身体落在镜头哪一侧。
				score.cue(&"thump",strike,-6.8 if i==1 else -3.7,.855+.102*(i-2))
				field.kick(strike,.174 if i==1 else .32)
				body.thud = .0
			if plunged[i]>=0.:
				var water := actor.transform*actor.bones[0].origin # 按重心的实际落点溅起泥水。
				water.y = -.021
				splash(water,t-plunged[i],.94 if i==1 else 1.49,i*.74,.0,-.12)
		actor.upload()
		_contact(i,t)
	before = t
	crowns.visible_instance_count = count
	beads.visible_instance_count = count
	field.clay.set_shader_parameter(&"steps",rings.size())
	if not rings.is_empty():
		field.clay.set_shader_parameter(&"rushes",rings)

## 中弹时从 [param actor] 锁骨处飞出短促的暗红飞沫。[param fall] 保存接触瞬间姿势，[param age] 以秒计。
func _spray_wound(actor: Rig,fall: Collapse,age: float) -> void:
	if age<.0 or age>.56 or count>=16:
		return
	var spot := actor.transform*(fall.original[1]*Vector3(-.077,.49,.057)) # 从最初受击处飞散，身体继续向前扑。
	var axis := Basis(Vector3.UP,.357).scaled(Vector3.ONE*.773) # 飘向左后方。
	beads.set_instance_transform(count,Transform3D(axis,spot))
	beads.set_instance_custom_data(count,Color(age,8.967,-1.,-1.27))
	crowns.set_instance_transform(count,Transform3D(Basis.IDENTITY,Vector3.DOWN*9.))
	count += 1

## 在爆炸点光更新以后，把场景灯统一送给身体与水面。
func light() -> void:
	for i: int in range(-3,actors.size()): # 水珠、水膜和各自的军装。
		if i>=0 and not actors[i].visible:
			continue
		var mat := sunk.skin if i== -3 else (sheet if i== -2 else (spray if i<0 else actors[i].skin)) # 当前表面。
		mat.set_shader_parameter(&"flare",field.clay.get_shader_parameter(&"flare"))
		mat.set_shader_parameter(&"flash_a",field.strike)
		mat.set_shader_parameter(&"flash_b",field.secondary)
		mat.set_shader_parameter(&"raid" if i in [-2,-1] else &"red",field.red)
