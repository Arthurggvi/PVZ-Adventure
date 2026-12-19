## 局部关节约束解算。按受击帧取出身体的支点、枪托和钢盔，在重力与泥地摩擦下独立落定。
extends RefCounted

## 与站姿保持同一套骨号。
const Rig := preload("res://scripts/adventure/haze/rig.gd")
## 每个支点的触地厚度。顺序为髋、肩、头、两条腿、两条臂、钢盔、枪托、枪口。
const HEIGHT := [.141,.173,.185,.106,.091,.113,.106,.091,.113,.123,.084,.056,.123,.084,.056,.096,.056,.039]
## 原始骨骼，供冷冻或相对旋转参考。
var original: Array[Transform3D] = []
## 支点位置，单位为米。
var x := PackedVector3Array()
## 沿上一步的轨迹保留抛速。
var v := PackedVector3Array()
## 积分前的位置，用来把约束修正回写到速度。
var last := PackedVector3Array()
## 两个索引、原长和最小比例。比例小于一的连线仅限制过度折叠。
var ties: Array[Vector4] = []
## 身体释放后过去的时间。
var age := .0
## 失衡时绕躯干的初始角速度。
var spin := .0
## 炮火会摘掉钢盔。
var loose := false
## 结冰时整具身体一起翻滚。
var rigid := false
## 冻结时保持的相对姿势，普通死亡时用于头部和挎包。
var relative: Array[Transform3D] = []
## 与当前渲染骨架的关联。
var actor: Rig
## 与地面最重的一次碰撞速度，读出后由表现层清空。
var thud := 0.
## 身体首次撞地后不重复触发音效。
var landed := false

## 以 [param man] 的上一帧为起点。初速度 [param impulse] 取米每秒，[param torque] 绕腰轴施力，[param blast] 震飞钢盔，[param frozen] 保留关节姿态。
func take(man: Rig,impulse: Vector3,torque: float,blast: bool,frozen: bool=false) -> void:
	actor = man
	original.assign(man.bones)
	relative.clear()
	for bone: Transform3D in original: # 以当前躯干为参考系保存装备。
		relative.append(original[1].affine_inverse()*bone)
	spin = torque
	loose = blast
	rigid = frozen
	age = .0
	landed = false
	thud = .0
	x = PackedVector3Array([original[0].origin,original[1]*Vector3(.0,.535,.0),original[2].origin])
	for i: int in range(6,18): # 大腿到双手。
		x.append(original[i].origin)
	x.append(original[4]*Vector3(.0,.166,.0))
	x.append(original[18]*Vector3(.156,.104,.0))
	x.append(original[18]*Vector3(-.944,.104,.0))
	last.resize(x.size())
	v.resize(x.size())
	var twist := Vector3(.56*(man.style-.5),torque*.182,torque) # 保留冲锋身体的转动惯量。
	for i: int in x.size(): # 初速叠加自旋，地面上的鞋尖会拖住扑倒的身体。
		v[i] = impulse+twist.cross(x[i]-x[0])*(.88 if i<15 else .41)
		if blast and i in [4,5,7,8,10,11,13,14]:
			var lever := 1. if i%3==2 else .46 # 手脚离躯干越远，抛起时越快摆开。
			var side := 1. if i in [4,5,10,11] else -1. # 冲击从一侧抵达，远侧肢体先拖后甩。
			var reach := signf(torque)*side*lever # 两侧伸展方向相反。
			v[i] += Vector3(reach*2.08,1.85*lever*side,lever*(side*1.957-.322))
		if not blast and i in [5,8]:
			v[i] *= .21
		if i==15 and blast:
			v[i] = impulse+Vector3(torque*.197,1.78,-.536)
		elif i>=16:
			v[i] = impulse*.79+Vector3(.387,.45 if blast else .051,.335)
			if i==17:
				v[i].y += torque*.41
	ties.clear()
	# 肩带与盆骨保持形状。肘、膝不允许穿过相邻肢段。
	for pair: Vector2i in [Vector2i(0,1),Vector2i(1,2),Vector2i(0,2),Vector2i(0,3),Vector2i(0,6),Vector2i(3,6),
			Vector2i(3,9),Vector2i(6,12),Vector2i(6,9),Vector2i(3,12),Vector2i(9,12),
			Vector2i(1,9),Vector2i(1,12),Vector2i(2,9),Vector2i(2,12),Vector2i(16,17)]: # 支架、颈根及枪械。
		_tie(pair.x,pair.y)
	for i: int in [3,6,9,12]: # 让四肢保留跌倒前的屈伸幅度。
		_tie(i,i+1)
		_tie(i+1,i+2)
		_tie(i,i+2,.57)
	if rigid:
		for i: int in range(3,15): # 冰封状态下同一组点驱动整具刚体。
			_tie(i,0)
			_tie(i,2)

## 连接 [param a]、[param b] 两处支点，保持原长或允许收缩到 [param ratio]。
func _tie(a: int,b: int,ratio: float=1.) -> void:
	ties.append(Vector4(a,b,x[a].distance_to(x[b]),ratio))

## 用 [param delta] 秒推进，小步积分使低帧率和跳过少量演出帧时仍能正确触地。
func advance(delta: float) -> void:
	var pending := minf(delta,2.71) # 已落定后没有补算的必要。
	while pending>.00001 and age<2.71:
		var dt := minf(pending,1./80.) # 在 30 帧下插入两个约束子步。
		_integrate(dt)
		pending -= dt
		age += dt
	_update_pose()

## [param dt] 仅为一个物理子步，距离约束和地面摩擦先后生效。
func _integrate(dt: float) -> void:
	for i: int in x.size(): # 初次接触地面时保留抛速信息。
		last[i] = x[i]
		v[i] -= Vector3.UP*(11.32*dt)
		x[i] += v[i]*dt
	for k: int in 4: # 先拉回肢长，最后处理地面，避免触地后陷进泥中。
		for pair: Vector4 in ties: # 轴向不带额外弹性。
			var a := int(pair.x) # 近端。
			var b := int(pair.y) # 远端。
			var diff := x[b]-x[a] # 瞬时方向。
			var d := diff.length() # 瞬时距离。
			if d<.0001 or (pair.w<1. and d>pair.z*pair.w):
				continue
			var force := diff*(.5*(1.-pair.z*pair.w/d)) # 平分长度误差。
			x[a] += force
			x[b] -= force
		for i: int in x.size(): # 刚性地面与浮泥接触深度分开。
			if x[i].y<HEIGHT[i]:
				x[i] = Vector3(x[i].x,HEIGHT[i],x[i].z)
	for i: int in x.size(): # 回写速度并衰减。
		var velocity := (x[i]-last[i])/dt # 包括邻接关节的牵引。
		if x[i].y<=HEIGHT[i]+.0002:
			if i<=2 and age>.108 and not landed and v[i].y< -1.062:
				landed = true
				thud = absf(v[i].y)
			velocity.x *= .74 if i<15 else .886
			velocity.z *= .74
			if v[i].y< -1.:
				velocity.y = -v[i].y*(.143 if i<15 else .334)
		v[i] = velocity.limit_length(16.)*exp(-dt*(.27+2.13*smoothstep(1.26,2.53,age)))
		if i>=15 and actor.duty!=6:
			x[i] = x[0]+(x[i]-x[0]).limit_length(2.37 if i==15 else 1.961)

## 根据解算后的肩线恢复躯干，关节持续映射回原网格。无定格画稿和死亡替换帧。
func _update_pose() -> void:
	var b := actor.bones # 直接更新受击时的渲染模型。
	var up := x[0].direction_to(x[1]) # 脊柱。
	var right := up.cross(x[9]-x[12]).normalized() # 避免仅按头脚连线旋转造成翻面。
	if right.length_squared()<.1:
		right = original[1].basis.x
	var root := Transform3D(Basis(right,up,right.cross(up)).orthonormalized(),x[0]) # 胸和腰的参考变换。
	for i: int in relative.size(): # 先将整套装备装回躯干，再分别放开四肢。
		b[i] = root*relative[i]
	if rigid:
		return
	var turn := smoothstep(.0,.31,age) # 最初延迟反应，颈部随后松弛。
	b[2].origin = x[2]
	b[2].basis *= Basis(Vector3.BACK,turn*(.18*cos(age*8.17)-.196))
	b[3] = b[2]*original[2].affine_inverse()*original[3]*Rig.pivot(Vector3.ZERO,.221*turn)
	b[4] = b[2]*original[2].affine_inverse()*original[4]
	if loose:
		var duration := minf(age,1.36+.27*actor.style) # 钢盔先弹起再叩在地上。
		var hat := Basis.from_euler(Vector3(duration*4.82,duration*8.53,spin*duration))*original[4].basis # 自由旋转。
		b[4] = Transform3D(hat,x[15]-hat.y*.166)
	for i: int in [3,6,9,12]: # 双臂和双腿独立响应。
		var length := .394 if i<9 else .304 # 原肢段的标称长度。
		var part := i+3 # 关节编号和支点编号相差三个。
		b[part] = Rig.link(x[i],x[i+1],length)
		b[part+1] = Rig.link(x[i+1],x[i+2],length)
		var rest := original[part+1].basis.orthonormalized().inverse()*original[part+2].basis # 手掌或靴子在摔倒前的转角。
		var axis := b[part+1].basis.orthonormalized()*rest # 末端跟随前臂或小腿。
		b[part+2] = Transform3D(axis,x[i+2])
	if actor.duty<3 or actor.duty==6:
		var weapon := x[17].direction_to(x[16]) # 枪口绕枪托翻转。
		var y := Vector3.BACK.cross(weapon).normalized() # 枪身短轴。
		var axis := Basis(weapon,y,weapon.cross(y)).orthonormalized() # 武器下落后靠地平放。
		b[18] = Transform3D(axis,x[16]-axis*Vector3(.156,.104,.0))
		b[19] = b[18]*original[18].affine_inverse()*original[19]
		b[22] = b[18]*original[18].affine_inverse()*original[22]
