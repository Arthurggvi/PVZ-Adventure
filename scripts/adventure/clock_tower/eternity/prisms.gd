## 附在分界两侧的切面。把画面上的直线反投影为一个经过相机的平面，再与每块正在转动的托盘求交。
## 离开托盘的玻璃与金属指针有独立的深度和角速度，飞到后方时可以被下一层挡住。
extends MultiMeshInstance3D

## 甲板的实际矩阵、针孔焦距与高度。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 用于在真正离板时读取每一层的朝向。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 分界斜过七行时两口钟的短暂重叠上限。
const SIZE := 248
## 矿物晶棱和表芯金箔使用同一套切面。
const GEM := preload("res://shaders/adventure/clock_tower/prism.gdshader")
## 一道刻线中将被挑起的金属薄片或石英断片。
class Shard:
	## 沿着板面与切线相交的实际位置。
	var origin: Vector3
	## 飞出时的速度，单位为米每秒。
	var v: Vector3
	## 每片的翻滚轴。
	var axis: Vector3
	## 保留片与片之间的长宽差异。
	var shape: Vector3
	## 每片上的折射率差异与顺逆。
	var phase: float
	## 冷的一侧反射月光，热的一侧露出金色断面。
	var ice: float
	## 第一次离开断面的动作秒。
	var start: float
	## 碰到下一面之前的可见时长。
	var span: float
	## 初始的自旋角速度，单位弧度每秒。
	var spin: float

## 只保存仍在空气中的部分。
var dust: Array[Shard] = []
## 随机性不消耗首领的出招或反击抽选。
var die := RandomNumberGenerator.new()
## 还在传播中的声波在投影面上的采样位置与抵达时刻。
var splits := PackedVector3Array()
## 与每个发射点配对的机芯横向速度方向。
var normals := PackedVector2Array()

## 在承台的相机下只提交一批，合批数与相交的盘数无关。
func _init() -> void:
	die.seed = 717235
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gem := ShaderMaterial.new() # 通过沿轮廓的反射控制微小碎片的高光。
	gem.shader = GEM
	material_override = gem
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = crystal()
	multimesh.instance_count = SIZE
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-37.,-16.,-39.),Vector3(74.,62.,72.))

## 表镜边缘崩出的不对称薄晶体。由朝向不同的内外斜面形成两道独立反光。
static func crystal() -> ArrayMesh:
	var tool := SurfaceTool.new() # 平面法线在棱边分开。
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	# 每个断口采用不对称的缺角。
	var rim := PackedVector3Array([Vector3(-.512,.057,-.347),Vector3(.211,-.029,-.487),
		Vector3(.624,.044,.143),Vector3(.081,-.031,.632),Vector3(-.427,.056,.115)])
	for side: float in [1.,-1.]: # 两面棱顶错开，翻转时明暗反相。
		for i: int in range(5): # 沿截面的五条边分别凿出晶面。
			tool.set_uv(Vector2(.0,1.))
			tool.add_vertex(rim[i])
			tool.set_uv(Vector2(1.,1.))
			tool.add_vertex(rim[(i+1)%5])
			tool.set_uv(Vector2(.43,.0))
			tool.add_vertex(Vector3(-.124*side,.242*side,.078))
	tool.generate_normals()
	return tool.commit()

## [param n] 是分界法线，[param origin] 为两线的交点。[param mouth] 是刚刚撞击的钟舌，[param now] 为动作秒。
## 把刻线分成短段，取样位置在时间上锁定。到达前承板可以继续转动。
func part(n: Vector2,origin: Vector2,mouth: Vector2,now: float) -> void:
	var tangent := n.orthogonal() # 沿刀口方向，正负两向都采样。
	for j: int in range(-87,88): # 视锥有效部分的平均间距为九个逻辑像素。
		var p := origin+tangent*(9.157*j+die.randf_range(-3.93,3.93)) # 半个齿距内的加工差异。
		if not Rect2(184.,219.,1003.,516.).has_point(p):
			continue
		splits.append(Vector3(p.x,p.y,now+p.distance_to(mouth)/4770.+die.randf_range(.007,.068)))
		normals.append(n)

## 用 [param origin] 和方向 [param ray] 拾取 [param motor] 当前最前面的一层。
## 返回法线和射线参数，正无穷表示射线从缝中穿过。分界切晶与圣光接触共用这一结果。
static func first_plate(motor: Motion,origin: Vector3,ray: Vector3) -> Plane:
	var near := INF # 交叠区只留离视点最近的实际表面。
	var lift := Vector3.UP # 从接触面向外抬起。
	for seat: Transform3D in motor.frames: # 也允许命中尚未落下的高处承台。
		var normal := seat.basis.y # 每格的朝上方向。
		var cosine := normal.dot(ray) # 从背面擦过的不切开表镜。
		if cosine>-.001:
			continue
		var t := (normal.dot(seat.origin-origin)+Deck.FACE)/cosine # 射线到板面的行程。
		if t<=.0 or t>=near:
			continue
		var point := origin+t*ray-seat.origin # 在倾斜平面内验证边缘。
		if absf(point.dot(seat.basis.x))>.968*seat.basis.x.length_squared() \
				or absf(point.dot(seat.basis.z))>.964*seat.basis.z.length_squared():
			continue
		near = t
		lift = normal
	return Plane(lift,near)

## 在 [param motor] 的当前层中找出 [param hit] 射线遇到的第一块板，沿 [param n] 偏出的方向推出切屑。
func _chip(motor: Motion,hit: Vector3,n: Vector2) -> void:
	var eye := Deck.camera() # 与玩家共用的针孔。
	var ray := eye.basis*Vector3(hit.x-711.,400.-hit.y,-Deck.FOCAL) # 变到机台坐标。
	var surface := first_plate(motor,eye.origin,ray) # 最上层玻璃的斜面。
	var near := surface.d # 镜头到托盘的射线参数。
	var lift := surface.normal # 击飞时的主要方向。
	if not is_finite(near):
		return
	var side := -1. if die.randf()<.5 else 1. # 两侧获相反的横向速度。
	var along := Vector3(n.y,.0,-n.x) # 沿切面略有漂移。
	var sample := Shard.new() # 多面体只在真实承板命中时产生。
	sample.origin = eye.origin+near*ray+lift*.034
	sample.phase = die.randf()
	sample.ice = .0 if side>.0 else 1.
	sample.start = hit.z
	sample.span = die.randf_range(.493,.891)
	sample.spin = side*die.randf_range(6.167,18.88)
	sample.axis = (along+Vector3(die.randf_range(-.5,.5),die.randf_range(-.87,.68),.181)).normalized()
	sample.v = Vector3(n.x,.0,n.y)*side*die.randf_range(1.121,5.781)+along*die.randf_range(-1.444,1.444)+lift*die.randf_range(3.554,9.861)
	var width := .052+.283*pow(sample.phase,2.683) # 少量大切面与大量小高光。
	sample.shape = Vector3(width,.111+width*.153,width*die.randf_range(1.236,3.074))
	dust.append(sample)

## 以 [param moment] 的动作秒和 [param motor] 的当前层接收刻线。关闭光效 [param spare] 时停发并回收在场切屑。
func expose(moment: float,motor: Motion,spare: bool) -> void:
	if spare:
		if not dust.is_empty() or not splits.is_empty():
			dust.clear()
			cancel()
			multimesh.visible_instance_count = 0
		return
	for i: int in range(splits.size()-1,-1,-1): # 每个位置仅取一次命中。
		if moment>=splits[i].z:
			if dust.size()<SIZE:
				_chip(motor,splits[i],normals[i])
			splits.remove_at(i)
			normals.remove_at(i)
	if dust.is_empty():
		return
	var write := 0 # 按照可见数量连续写入。
	for i: int in range(dust.size()-1,-1,-1): # 固体片受风阻与重力影响，闯到下方时由甲板遮住。
		var piece := dust[i] # 已离板的薄晶。
		var t := moment-piece.start # 出射后经过的动作秒。
		var u := t/piece.span # 归一化寿命。
		if u>=1.:
			dust.remove_at(i)
			continue
		var flight := (1.-exp(-1.914*t))/1.914 # 解析积分线性阻力。
		var pos := piece.origin+flight*piece.v+Vector3.DOWN*(12.14*(t-flight)) # 竖向加速度约 23 米每平方秒。
		var attitude := Basis(piece.axis,piece.phase*TAU+piece.spin*(flight+.266*t)) # 翻转随落下逐渐放慢。
		var fade := maxf(.002,smoothstep(.0,.027,t)*(1.-smoothstep(.524,.972,u))) # 收在未发光的断面内。
		multimesh.set_instance_transform(write,Transform3D(attitude.scaled_local(piece.shape*fade),pos))
		multimesh.set_instance_custom_data(write,Color(piece.phase,piece.ice,exp(-5.16*t),u))
		write+=1
	multimesh.visible_instance_count = write

## 停止还没抵达的前缘，保留已经离板的碎片。
func cancel() -> void:
	splits.clear()
	normals.clear()
