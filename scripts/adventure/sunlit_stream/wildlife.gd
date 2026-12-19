## 溪底世界。成组的水草从河床长出，鱼从较深的水里接近焦平面，受到冲击会加速下潜。
extends RefCounted

## 实时投影和着色。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 同一片水的惊扰源。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 参数几何。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 固定上限的沉水草丛与砾石群。
const PATCHES := 25

## 单尾鱼的转向与摆尾相位，独立于渲染帧率。
class Minnow:
	## 实际水平位置，米。
	var p: Vector2
	## 水面以下深度，米。
	var depth: float
	## 原始前行方向。
	var route: Vector2
	## 当前速度。
	var velocity: Vector2
	## 同伴带来的有限修正速度，统一在移动之前求解，单位米每秒。
	var social := Vector2.ZERO
	## 头部指向，单位弧度，掉头时限制角速度。
	var heading := .0
	## 实际体长倍率。
	var size: float
	## 初始轨迹相位。
	var seed: float
	## 沿躯干前进的行波相位。
	var stroke: float
	## 被惊后的逃逸冲量，逐渐回复到原速。
	var alarm := Vector2.ZERO
	## 在水下的生活时间。
	var age := 0.
	## 个体的体色。
	var gold: float
	## 下次轻触水面的剩余时间。
	var breath: float

## 所属场景。
var rig: Optics
## 共用的水波和水线。
var water: Surface
## 地形碎石与缎带草模型。
var meadows: Array[MultiMesh] = []
## 通过主机位裁切的水草数量，三个物种分开提交。
var used := PackedInt32Array([0,0,0])
## 至多三尾鱼共享一次绘制。
var fins: MultiMesh
## 本次从岸边游出的个体。
var fish: Array[Minnow] = []
## 与植物掉落无关的随机源。
var dice := RandomNumberGenerator.new()
## 收场经过的局部水草与卵石，常规漂流时不提交。
var shallows: MultiMesh
## 冲积层中较小的独立河砾，只在下潜时进入近摄。
var scree: MultiMesh
## 每簇水草相对浅滩中心的平面位置和宽度，左右交替的沙嘴把视线引向远景。
const GROVES := [
	Vector3(-.786,.432,.95),Vector3(.924,.246,1.21),Vector3(.432,-.816,.77),Vector3(-.971,-.513,1.32),
	Vector3(-.327,-1.181,.62),Vector3(.197,-2.02,1.157),Vector3(.846,-1.636,.96),Vector3(-.664,-2.7,1.18),
]
## 逆浮的气泡与细小悬浮物。
var air: MultiMesh
## 气泡的局部时间。
var air_glass: ShaderMaterial
## 只在水下取景时出现的近处游鱼。
var guide: Minnow
## 要经过的浅滩距当前相机的水平距离。
var sandy_bank := 0.
## 进入近水段后的环境秒数。
var dive_age := -1.
## 水下收场时，一尾鱼从镜头侧面游过。
var goodbye := -1.
## 下潜取景的中心。
var pool := Vector2.ZERO
## 首次遇到小鱼后保留较长的静水间隔。
var next_visit := 7.8

## 在 [param optics] 的不透明水下通道布置砾石、水草、鱼，并接收 [param surface] 的实际碰水位置。
func install(optics: Optics, surface: Surface) -> void:
	rig = optics
	water = surface
	dice.seed = 34282
	var flora := rig.material(preload("res://shaders/adventure/sunlit_stream/submerged.gdshader")) # 共用受光材质。
	flora.set_shader_parameter(&"grain",preload("res://assets/adventure/sunlit_stream/gravel.webp"))
	for i: int in 3: # 三种不同的河床群落。
		meadows.append(Loom.batch(rig.view,"Garden%d"%i,_reeds(i),flora,ceili(float(PATCHES-i)/3.)))
	var silver := rig.material(preload("res://shaders/adventure/sunlit_stream/minnow.gdshader")) # 鳞光和尾部形变。
	fins = Loom.batch(rig.view,"Minnows",_fish_mesh(),silver,3,true)
	fins.visible_instance_count = 0
	shallows = Loom.batch(rig.view,"Shallows",_pondweed(),flora,GROVES.size())
	shallows.visible_instance_count = 0
	scree = Loom.batch(rig.view,"Scree",_pebbles(),flora,1)
	scree.visible_instance_count = 0
	var bead := Loom.new() # 轻小的气泡仍保留体积法线。
	bead.oval(Transform3D.IDENTITY,Vector3.ONE,Color.WHITE,0.,10,16)
	air_glass = rig.material(preload("res://shaders/adventure/sunlit_stream/air.gdshader"))
	air_glass.set_shader_parameter(&"grove",rig.reflection.get_texture())
	air_glass.render_priority = 3
	air = Loom.batch(rig.view,"Bubbles",bead.mesh(),air_glass,61 if rig.compact else 117,true)
	air.visible_instance_count = 0
	dice.randomize()
	water.disturbed.connect(_startle)
	water.brushed.connect(_startle)

## 建模 [param variant] 号沉水群落。下游草叶有真实的扭转截面和不同叶龄。
func _reeds(variant: int) -> ArrayMesh:
	var form := Loom.new() # 卵石与水草在同一份静态模型中。
	for i: int in 5: # 岸石。
		var center := Vector3(dice.randf_range(-.46,.32),.02,dice.randf_range(-.44,.3)) # 卵石中心。
		var size := dice.randf_range(.07,.25) # 岩石尺度。
		var color := Color("1f382f").lerp(Color("6e755e"),dice.randf()) # 表面苔藓色。
		form.oval(Transform3D(Basis(Vector3.UP,i),center),Vector3(1.34,.71,.91)*size,color,0.,5,8)
	for i: int in 11+variant*3: # 水草叶从同一片石缝中长出。
		var base := Vector3(dice.randf_range(-.31,.12),-.06,dice.randf_range(-.25,.22)) # 固着的根。
		var theta := dice.randf_range(-.54,.55) # 随水方向。
		var length := dice.randf_range(.41,1.38) # 叶长。
		var wide := dice.randf_range(.018,.054) # 叶宽。
		var color := Color("266f3a").lerp(Color("a2b94d"),dice.randf()) # 深浅不同的新旧叶色。
		for j: int in 12: # 一条从石缝伸出的弧形缎带。
			var s := j/11. # 生长参数。
			var tip := Vector3(s*length,.36*sin(1.88*s)+.099*sin(s*7.+i)*s,s*.08*cos(5.4*s+i)) # 叶尖指向下游。
			var edge := Vector3(0.,sin(s*6.+i),cos(s*6.+i))*wide*(1.-s*.92) # 叶片扭转。
			for side: int in 2: # 两侧轮廓。
				var v := 2.*side-1. # 材质侧向坐标。
				form.add(base+Basis(Vector3.UP,theta)*(tip+edge*v),Vector2(s,v),color,1.,s)
		form.stitch(11,1)
	return form.mesh()

## 小鱼用逐段变化的椭圆横截面收腰到尾柄。两叶尾鳍、背鳍、成对胸鳍和鱼眼共享同一脊柱参数。
func _fish_mesh() -> ArrayMesh:
	var form := Loom.new() # 银鳞鱼原型。
	for i: int in 27: # 鱼吻到尾柄。
		var u := i/26. # 躯干归一长度。
		var x := -.303+.485*u # 米制位置。
		var shape := .054*pow(maxf(.0001,sin(PI*pow(u,.86))),.83)*(1.09-.54*u)+.008 # 流线截面半径。
		if i==0:
			shape = .0017 # 收成吻端，保留一圈细唇。
		for j: int in 19: # 环向着色，颅顶深，体侧亮。
			var v := j/18. # 环向比例。
			var theta := TAU*v # 环向角度。
			var p := Vector3(x,1.24*shape*sin(theta),shape*cos(theta)) # 截面。
			var color := Color("eee5c2").lerp(Color("395b5e"),smoothstep(-.22,.94,sin(theta))) # 背部的银青色。
			if absf(sin(theta)-.43)<.08:
				color = Color("e0c364")
			if i==6:
				color = color.darkened(.32)
			form.add(p,Vector2(u,v),color,0.,u*.78)
	form.stitch(26,18)
	for side: float in [-1.,1.]: # 两侧鳍根与眼睛。
		var center := Vector3(-.216,.015,.039*side) # 鱼眼坐标。
		form.oval(Transform3D(Basis.IDENTITY,center),Vector3(.018,.017,.009),Color("1e2013"),2.,6,11)
		form.oval(Transform3D(Basis.IDENTITY,center+Vector3(0.,0.,side*.004)),Vector3(.015,.014,.008),Color("cb9333"),2.,6,11)
		form.oval(Transform3D(Basis.IDENTITY,center+Vector3(-.001,.001,side*.009)),Vector3(.011,.011,.0067),Color("0c1412"),2.,5,9)
		form.oval(Transform3D(Basis.IDENTITY,center+Vector3(-.005,.005,side*.0152)),Vector3.ONE*.00375,Color("ffefcf"),2.,4,7)
		for pair: int in 2: # 先胸鳍后腹鳍，鳍根与鱼身共用相同的脊线权重。
			var root := Vector3(-.154,-.009,side*.046) if pair==0 else Vector3(-.016,-.047,side*.018) # 鳍条的生长点。
			var scale := 1. if pair==0 else .658 # 腹鳍伸展稍短。
			for i: int in 7: # 各圈从鳍基到薄膜边缘。
				var t := i/6. # 鳍的展开比例。
				for j: int in 6: # 不同长度的扇形鳍条。
					var v := j/5. # 前缘到后缘。
					var end := Vector3(.037+.087*v,-.02-.018*sin(v*PI),side*(.072-.049*v*v)) # 鳍末弧线。
					var p := root+end*scale*t+Vector3(.01*v,-.012*sin(t*PI),.0) # 水下阻力带来的弧度。
					form.add(p,Vector2(v,t),Color("deb478") if pair==0 else Color("bc874d"),4.,(p.x+.303)/.622)
			form.stitch(6,5)
	for i: int in 7: # 鱼背上的短鳍。
		var t := i/6. # 相对鳍长。
		form.add(Vector3(-.088+.142*t,.031,0.),Vector2(t,0.),Color("765b36"),1.,.36+.2*t)
		form.add(Vector3(-.052+.127*t,.051+.033*sin((1.-t)*2.4),0.),Vector2(t,1.),Color("b09350"),1.,.4+.2*t)
	form.stitch(6,1)
	for i: int in 7: # 尾柄前的臀鳍为转向提供支撑。
		var t := i/6. # 鳍根附近沿体侧逐渐收尖。
		form.add(Vector3(.038+.074*t,-.026+.011*t,.0),Vector2(t,0.),Color("b88946"),1.,.54+.119*t)
		form.add(Vector3(.064+.059*t,-.027-.038*sin(2.75*t+.32),.0),Vector2(t,1.),Color("d8b776"),1.,.59+.1*t)
	form.stitch(6,1)
	for i: int in 8: # 尾梢为真实凹口，游动时两叶同时传力。
		var s := i/7. # 尾柄至尾梢。
		for j: int in 9: # 尾鳍射线。
			var v := j*.25-1. # 上下两叶。
			var x := .159+s*(.089+.063*absf(v)+.014*sin(PI*absf(v))) # 叉开长度。
			form.add(Vector3(x,v*(.009+.079*s),v*v*.018*s),Vector2(s,v),Color("c9ae6b"),3.,.76+.24*s)
	form.stitch(7,8)
	# 眼睛为椭球，权重固定在头部，避免眼球随纬圈扭动。
	for i: int in form.traits.size(): # 所有眼部顶点共享颅骨姿态。
		if form.traits[i].x==2.:
			form.traits[i].y = .12
	return form.mesh()

## 从 [param point] 邻近惊走游鱼。[param strength] 与 [param radius] 来自实景波包，隔岸的小响动不触发。
func _startle(point: Vector2, strength: float, radius: float) -> void:
	for animal: Minnow in fish: # 受惊后先摆尾转向再潜入。
		var away := animal.p-point # 避开最近冲击。
		if away.length()<radius+.73:
			animal.alarm = (away.normalized()+animal.route*.31).normalized()*minf(2.54,strength*2.1)

## [param point] 为镜头下沉时经过的水域，在将要靠近时才出现游鱼。
func farewell(point: Vector2) -> void:
	pool = point
	goodbye = 2.26
	dive_age = 0.
	sandy_bank = point.x+rig.distance+Optics.BANK_SPEED*3.83
	air_glass.set_shader_parameter(&"start",rig.distance/Optics.BANK_SPEED)
	for i: int in air.instance_count: # 一部分贴近草叶，另一部分均匀散布。
		var bubble := i%5==0 # 大部分为逆光微粒。
		var origin := Vector3(point.x+dice.randf_range(-1.29,.91),-.814,point.y+dice.randf_range(-1.48,.78)) # 上浮起点。
		if bubble:
			origin.x = point.x+(-.55 if i%3>0 else .37)+dice.randf_range(-.136,.14)
		var size := dice.randf_range(.006,.022) if bubble else dice.randf_range(.001,.004) # 真实世界直径的一半。
		air.set_instance_transform(i,Transform3D(Basis.IDENTITY,origin))
		air.set_instance_custom_data(i,Color(dice.randf(),dice.randf_range(.166,.489) if bubble else .046,size,1. if bubble else .23))

## 从下潜镜头的焦平面外游入，已有三只时仍遵守每次最多三尾的上限。
func _crossing() -> void:
	if fish.size()>=3:
		return
	var visitor := Minnow.new() # 这一尾鱼仍会响应落水冲量。
	visitor.size = .68
	guide = visitor
	visitor.route = Vector2(1.,-.06).normalized()
	visitor.velocity = Vector2(.84,-.068)
	visitor.heading = visitor.velocity.angle()
	visitor.seed = 6.12
	visitor.p = pool+Vector2(-1.36,.072)
	visitor.depth = .48
	visitor.gold = .43
	visitor.breath = 9.
	fish.append(visitor)

## 生成一次短暂的鱼群经过，不同时出现第二群。
func visit() -> void:
	if not fish.is_empty():
		return
	var count := 1 if dice.randf()<.64 else dice.randi_range(2,3) # 更多时候只是一条小鱼。
	var side := 1. if dice.randf()<.59 else -1. # 相对岸边的前行方向。
	var z := dice.randf_range(-2.27,1.63) # 水道位置。
	var route := Vector2(side,dice.randf_range(-.17,.17)).normalized() # 同一群前向一致。
	for i: int in count: # 跟随的小鱼稍稍落后。
		var animal := Minnow.new() # 本次游过的单尾。
		animal.size = dice.randf_range(.87,1.23)-i*.119
		animal.route = route
		animal.velocity = route*.99
		animal.heading = route.angle()
		animal.seed = dice.randf_range(0.,TAU)
		animal.stroke = animal.seed
		animal.p = Vector2(-side*(6.62+i*.56),z+.46*i)
		animal.depth = .42
		animal.gold = .82 if dice.randf()<.37 else .06
		animal.breath = dice.randf_range(4.,8.)
		fish.append(animal)

## [param time] 为场景时钟，[param delta] 是时间步长，石缝与河底花纹保持同速。
func advance(time: float, delta: float) -> void:
	used.fill(0)
	for i: int in PATCHES: # 确保换位时已离开主相机。
		var x := fposmod(i*5.07-rig.distance+9.5,19.)-9.5 # 沿溪里程。
		var z := cos(i*2.316+.64)*4.68 # 自然聚集在两岸。
		var y := -.955+.17*sin((x+rig.distance)*1.54+z*.85)+.14*cos(z*1.79-(x+rig.distance)*.43) # 贴合河床高程。
		if rig.visible(Vector3(x+.31,y+.15,z),1.82):
			meadows[i%3].set_instance_transform(used[i%3],Transform3D(Basis.IDENTITY,Vector3(x,y,z)))
			used[i%3] += 1
	for i: int in meadows.size(): # 完全出镜的批次不产生绘制。
		meadows[i].visible_instance_count = used[i]
	if dive_age>=0.:
		_shoal(delta)
	if goodbye>0.:
		goodbye -= delta
		if goodbye<=0.:
			_crossing()
	next_visit -= delta
	if fish.is_empty() and next_visit<=0.:
		visit()
		next_visit = dice.randf_range(31.,67.)
	for animal: Minnow in fish: # 按上一帧的位置和速度同步修正，不让前一尾影响后一尾的计算顺序。
		animal.social = _neighbors(animal) if fish.size()>1 and animal!=guide else Vector2.ZERO
	for i: int in range(fish.size()-1,-1,-1): # 进入水下深处或出画的鱼离场。
		var animal := fish[i] # 当前活动个体。
		_swim(animal,delta)
		if absf(animal.p.x)>8.7 or animal.age>26.:
			fish.remove_at(i)
	for i: int in fish.size(): # 写入一组实例的变换与连续尾相。
		var animal := fish[i] # 在镜头中的鱼。
		var yaw := PI-animal.heading # 模型头朝局部负 X。
		var pitch := sin(time*2.27+animal.seed)*.096 # 胸鳍调节深度。
		var frame := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,.26*sin(time*2.8+animal.seed))*Basis(Vector3.BACK,pitch) # 银鳞在转向时闪光。
		var pos := Vector3(animal.p.x,-animal.depth,animal.p.y) # 深度相对于水面。
		fins.set_instance_transform(i,Transform3D(frame.scaled(Vector3.ONE*animal.size),pos))
		fins.set_instance_custom_data(i,Color(animal.stroke,.62+.39*animal.velocity.length(),animal.gold,1.))
	fins.visible_instance_count = fish.size()

## 对 [param animal] 取同行鱼的分离、同向和聚集速度。受惊时暂时各自游开，恢复后才缓慢合拢。
func _neighbors(animal: Minnow) -> Vector2:
	var separate := Vector2.ZERO # 鱼身相遇前分开。
	var follow := Vector2.ZERO # 沿近邻的前向游动。
	var center := Vector2.ZERO # 向同一浅滩聚拢。
	var count := 0 # 最多只有两尾同伴。
	for other: Minnow in fish: # 下潜镜头中的向导单独行动。
		if other==animal or other==guide:
			continue
		var gap := other.p-animal.p # 到同行鱼的平面距离。
		var distance := gap.length() # 归一化前的米制距离。
		if distance>2.91:
			continue
		var reach := .259*(animal.size+other.size) # 鱼身越长，侧游时留出的空间越大。
		separate -= gap/maxf(.01,distance)*(1.-smoothstep(.0,reach,distance))
		follow += other.velocity
		center += gap
		count += 1
	if count==0:
		return Vector2.ZERO
	var join := (follow/count-animal.velocity)*.254+center/count*.181 # 结群时仍然维持原始横渡方向。
	return (separate*1.32+join).limit_length(.469)*(1.-smoothstep(.067,.57,animal.alarm.length()))

## [param animal] 在 [param delta] 秒内侧游和短促滑行；受到惊扰时增大尾频但不瞬移。
func _swim(animal: Minnow, delta: float) -> void:
	animal.age += delta
	var phase := animal.age*1.6+animal.seed # 不同个体略错开滑行节奏。
	var pace := .76+.47*smoothstep(-.61,.89,sin(phase*.8)) # 基础速度。
	var glide := animal.route.rotated(.31*sin(phase*.64)+.18*cos(phase*1.14))*pace # 轻微绕行。
	animal.velocity = animal.velocity.lerp(glide+animal.alarm+animal.social,1.-exp(-delta*5.8))
	if animal.velocity.length_squared()>.008:
		animal.heading = rotate_toward(animal.heading,animal.velocity.angle(),delta*(4.61+animal.alarm.length()*2.87))
	animal.p += animal.velocity*delta
	animal.stroke = fmod(animal.stroke+delta*(6.5+animal.velocity.length()*8.2),TAU)
	animal.alarm *= exp(-2.15*delta)
	animal.breath -= delta
	var target := .248+.115*cos(phase*.5)+animal.alarm.length()*.36 # 惊动后压入深处。
	if animal==guide:
		target = .529+.046*cos(phase)
	if animal.breath<.62 and animal.alarm.length()<.1:
		target = .111
	animal.depth = lerpf(animal.depth,target,1.-exp(-delta*5.8))
	if animal.breath<0.:
		if animal.depth<.13:
			var mouth := animal.p+animal.velocity.normalized()*.126 # 鼻尖先破水。
			water.ripple(mouth,.184,.49,.043)
			water.exhale(mouth,3,.671)
		animal.breath = 14.

## 在冲积层露出细小砾石。按相同地形公式逐顶点贴地，避免成排重复或石块悬空。
func _pebbles() -> ArrayMesh:
	var form := Loom.new() # 一整片浅滩合并为一个批次。
	for i: int in (74 if rig.compact else 138): # 体积由大到小混生，中央留出细沙。
		var point := Vector3(dice.randf_range(-1.68,1.69),.0,dice.randf_range(-1.91,1.12)) # 相对河床的中心。
		var weight := .62+.251*sin(point.z*4.2+point.x*3.)+.13*cos(point.z*2.74-point.x*5.) # 冲积的疏密。
		var size := .012+.084*dice.randf()**2*weight # 大颗粒比例较小。
		var shape := Vector3(1.3+weight,.44+dice.randf()*.57,1.04)*size # 较粗的岩屑磨得更扁。
		var angle := dice.randf_range(-PI,PI) # 不平行于水流。
		var color := Color("575b3e").lerp(Color("e3c9a4"),dice.randf()) # 潮湿的暖褐与石英。
		var large := size>.038 and point.z>-.76 # 入水后的近景只在较大的石头上加密轮廓。
		var rings := (6 if rig.compact else 8) if large else 4 # 细沙保留稀疏轮廓。
		var sections := (12 if rig.compact else 16) if large else 8 # 大石在横向掠过时保持圆润。
		var start := form.points.size() # 局部打磨不得形变已完成的石头。
		form.oval(Transform3D(Basis(Vector3.UP,angle),point),shape,color,2.,rings,sections)
		if large:
			for j: int in range(start,form.points.size()): # 轻微的非对称水蚀，首尾接缝取相同位移。
				var v := form.points[j]-point # 从石心向外的米制坐标。
				var wear := .086*sin(v.z*36.+angle)+.092*cos(v.x*32.+v.y*46.) # 以石块朝向区分长时间磨蚀的表面。
				form.points[j] = point+v*(1.+wear)
	return form.mesh()

## 在水下焦平面生成一簇卷曲的苦草和散落的卵石，近水机位使用。
func _pondweed() -> ArrayMesh:
	var form := Loom.new() # 草尖按高度摆动，根部平贴河床。
	for i: int in 11: # 砾石刻意错落。
		var size := dice.randf_range(.039,.142) # 石子的米制半径。
		var center := Vector3(dice.randf_range(-.38,.38),.0,dice.randf_range(-.287,.28)) # 相对簇心。
		var pigment := Color("4e5638").lerp(Color("949a79"),dice.randf()) # 浅滩岩色。
		var start := form.points.size() # 最后一颗卵石的曲面。
		form.oval(Transform3D(Basis(Vector3.UP,i),center),Vector3(1.68,.88,1.07)*size,pigment,0.,9,16)
		for j: int in range(start,form.points.size()): # 用空间扰动磨出不规则的卵石轮廓。
			var p := form.points[j] # 对同一位置使用相同位移，保留两端的焊接。
			var uneven := .114*cos(p.x*39.+p.y*15.)+.056*sin(p.z*62.+p.x*21.) # 局部岩节。
			form.points[j] = center+(p-center)*(1.+uneven)
	for i: int in 19: # 从根部先向上生长，接近水面才顺流弯垂。
		var center := Vector3(dice.randf_range(-.29,.21),-.05,dice.randf_range(-.214,.13)) # 根部。
		var length := dice.randf_range(.318,.78) # 叶片实际长度。
		var width := dice.randf_range(.011,.038) # 叶缘宽度。
		var offset := dice.randf_range(-.39,.38) # 侧流的方向偏移。
		var pigment := Color("2e722e").lerp(Color("bacf53"),dice.randf()) # 草尖微黄。
		for j: int in 19: # 沿带状叶身采样。
			var t := j/18. # 弧长进度。
			var p := center+Vector3((.435*t*t+.123*sin(6.*t+i)*t)*length,length*.87*sin(t*1.87),t*offset) # 水草主脉。
			var dir := Vector3(cos(t*6.+i),.19*t,sin(t*6.+i)) # 水流旋转叶片。
			for side: float in [-1.,0.,1.]: # 折痕和背面。
				var v := p+dir*width*side*pow(1.-t,.48) # 叶尖变细。
				v.y += .005*(1.-absf(side))
				form.add(v,Vector2(t,side),pigment,1.,t)
		form.stitch(18,2)
	return form.mesh()

## [param delta] 是随影片推进的时间；浅滩与周围河床的速度和高度一致，出镜后不再提交实例。
func _shoal(delta: float) -> void:
	dive_age += delta
	if dive_age>5.13:
		dive_age = -1.
		shallows.visible_instance_count = 0
		scree.visible_instance_count = 0
		air.visible_instance_count = 0
		guide = null
		return
	var center := Vector2(sandy_bank-rig.distance,pool.y) # 相对观察者的位移。
	scree.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(center.x,-.96,center.y)))
	scree.visible_instance_count = 1
	for i: int in GROVES.size(): # 大小不同的簇绕开中央的近处游鱼。
		var local: Vector3 = GROVES[i] # 相对水平位置和尺度。
		var p := center+Vector2(local.x,local.y) # 当前水平坐标。
		var x := p.x+rig.distance # 与河底材料同步。
		var y := -.96+.17*sin(1.54*x+.85*p.y)+.14*cos(1.79*p.y-.43*x) # 正下方的地形高度。
		y += .063*sin(3.2*x+2.6*p.y)*cos(3.3*x-1.45*p.y)
		var height := clampf((-y-.128)/.66,.46,1.12) # 浅滩上的叶尖不会穿出水面。
		var pose := Basis(Vector3.UP,1.45*cos(3.46*i)).scaled(Vector3(local.z,height*minf(1.,local.z),.97*local.z)) # 一簇水草的方向。
		shallows.set_instance_transform(i,Transform3D(pose,Vector3(p.x,y,p.y)))
	shallows.visible_instance_count = GROVES.size()
	air.visible_instance_count = air.instance_count if rig.camera.position.y<.025 else 0
