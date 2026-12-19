## 三路日光从角膜的真实位置落到最上层托盘。光束网格读深度，穿过雾的部分才被相机接收。
## 板面灼痕随托盘的朝向和运动变化，彩釉只是余光，不延长命中。
extends Node3D

## 机座、倾斜板面与真实可见层的查询。
const Crystal := preload("res://scripts/adventure/clock_tower/eternity/prisms.gd")
## 井壁和角膜使用同一个光轴。
const Deck := Crystal.Deck
## 以相机射线穿过光锥的距离计算横断面的光密度。
const SUN := preload("res://shaders/adventure/clock_tower/ray.gdshader")
## 三个独立的空间轴，同一帧内由三处落点驱动。
var cones: Array[MeshInstance3D] = []
## 三条相机射线各自的方向与首个可见面参数。受热和体积光共用这一组交点。
var sight := PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
## 无遮挡时为正无穷，允许两块共面的表镜在缝隙两侧同时受热。
var nearest := Vector3.INF
## 每块表镜在自己局部坐标中接到的上一段入射轨迹，两端各占两个分量。
var etching := PackedVector4Array()
## 逐盘记录受热时刻、余温、色温和上次接触的光束编号。不使用渲染器的全局时间。
var temper := PackedVector4Array()
## 最后一次照射之后收完全部余光即撤销上传。
var cool := -1.
## 上一显示帧的动作时刻，估算法线下方受热的拖尾长度。
var prior := -.1
## 一段表镜余温的最长寿命，以动作秒计。
const EMBER := .783

## 一次装入三个闭合的光锥。锥壁只是体积边界，真正可见的光在内部。
func _init() -> void:
	etching.resize(Deck.COUNT)
	temper.resize(Deck.COUNT)
	var shell := CylinderMesh.new() # 单位立锥，原点在两个截面中间。
	shell.radial_segments = 28
	shell.rings = 1
	shell.top_radius = .108
	shell.bottom_radius = 1.
	shell.height = 1.
	for i: int in range(3): # 前两路是金白色直射，指向玩家的一路偏冷。
		var cone := MeshInstance3D.new() # 自身没有实体阴影。
		var coat := ShaderMaterial.new() # 每路有独立的射向、颜色和流速。
		coat.shader = SUN
		coat.set_shader_parameter("order",float(i))
		cone.material_override = coat
		cone.mesh = shell
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cone)
		cones.append(cone)
	hide()

## [param source] 为瞳孔前的世界坐标，[param ends] 直接读取照射判定，[param motor] 提供倾斜托盘的真实高度。
## [param flooring] 是承台共用材质，[param time] 跟随动作秒，[param phase] 是日蚀后的状态，[param spare] 时保留原有的标记与定向光心。
func illuminate(source: Vector3,ends: PackedVector4Array,motor: Crystal.Motion,flooring: ShaderMaterial,time: float,phase: float,spare: bool) -> void:
	visible = not spare and ends[0].w>.001
	if spare:
		if cool>=.0:
			cool = -1.
			flooring.set_shader_parameter("embers",-.1)
		return
	if visible:
		cool = time+EMBER
	if time<=cool:
		flooring.set_shader_parameter("embers",time)
	elif cool>=.0:
		flooring.set_shader_parameter("embers",-.1)
		cool = -1.
	if not visible:
		return
	var eye := Deck.camera() # 以统一镜头将三处光斑反投影到机芯。
	for i: int in range(3): # 光路只到达本次射线遇到的第一个表面。
		var point := ends[i] # 横纵位置、横向覆盖半径和击发能量。
		var ray := eye.basis*Vector3(point.x-711.,400.-point.y,-Deck.FOCAL) # 从观察者射向地板。
		var contact := Crystal.first_plate(motor,eye.origin,ray) # 交叠时最前方的可见面。
		var depth := contact.d # 参数化射线上的无量纲位置。
		sight[i] = ray
		nearest[i] = depth
		if not is_finite(depth):
			depth = (Deck.FACE-eye.origin.y)/minf(-.01,ray.y)
		var at := eye.origin+ray*depth # 间隙处照向机座中心高度。
		var axis := source-at # 局部正 Y 指向发射处。
		var up := axis.normalized() # 真实传播方向的反向。
		var right := up.cross(eye.basis.x if absf(up.dot(eye.basis.y))>.97 else eye.basis.y).normalized() # 在光轴的正交截面上定位。
		var width := maxf(.177,point.z*depth*1.586) # 以实际光斑半径为尺度，四周留出散射层。
		var cone := cones[i] # 方向和体积进入真实深度比较。
		cone.transform = Transform3D(Basis(right*width,axis,right.cross(up)*width),(source+at)*.5)
		var paint := cone.material_override as ShaderMaterial # 各个锥壁在同一光源下换算视角。
		paint.set_shader_parameter("emitter",source)
		paint.set_shader_parameter("reach",Vector4(-up.x,-up.y,-up.z,axis.length()))
		paint.set_shader_parameter("sunlight",Vector4(time,width,point.w,phase))
	_inscribe(eye,ends,motor,time)
	flooring.set_shader_parameter("temper",temper)
	flooring.set_shader_parameter("etching",etching)

## 使用 [param eye] 将 [param ends] 投到 [param motor] 的各盘顶面，按 [param time] 衰减热痕。
## 同一盘上只留最近一次最强的接触。多束光交错时不会连起互不相干的两条线。
func _inscribe(eye: Transform3D,ends: PackedVector4Array,motor: Crystal.Motion,time: float) -> void:
	var follow := exp(-maxf(.0,time-prior)*4.73) # 拖尾以实际运动秒数跟随接触点。
	prior = time
	for i: int in range(Deck.COUNT): # 盘号始终是机座自身的编号。
		var seat := motor.frames[i] # 当下的托盘刚体。
		var normal := seat.basis.y # 托盘法线。
		var a := seat.origin-eye.origin # 从瞳面到盘心的入射矢量。
		var h := a.dot(normal)+Deck.FACE # 盘面离相机的有符号距离。
		if h>=-.001:
			continue
		var winner := -1 # 本帧最接近这枚盘面的照射源。
		var power := .0 # 着光比例，越过盘边时连续降至零。
		var spot := Vector2.ZERO # 在盘面上的二维记录。
		for j: int in range(ends.size()): # 两路巡行和一路随指针。
			var ray := sight[j] # 与光束使用同一条观察射线。
			var angle := ray.dot(normal) # 向后和与视线平行的板面不上釉。
			if angle>=-.001:
				continue
			var depth := h/angle # 当前表镜与射线相交的位置。
			var behind := (depth-nearest[j])*ray.length() # 中心已被上层挡住时，只有紧邻的接缝能接到散射余光。
			if behind>=.315:
				continue
			var hit := ray*depth-a # 相对局部盘心的交点。
			var tile := Vector2(hit.dot(seat.basis.x)/seat.basis.x.length_squared(),hit.dot(seat.basis.z)/seat.basis.z.length_squared()) # 消去缩放和倾斜。
			var amount := (1.-smoothstep(.86,1.443,maxf(absf(tile.x),absf(tile.y))))*ends[j].w # 一束光可同时擦过相邻的盘沿。
			amount *= 1.-smoothstep(.047,.315,behind)
			if amount>power:
				winner = j
				power = amount
				spot = tile
		if winner<0:
			continue
		var heat := temper[i] # 上次接触所留的热。
		var age := time-heat.x # 超过一次扫掠所需时间就另起一笔。
		var trace := etching[i] # 托盘移动后依然使用原来的局部刻痕。
		var tail := spot # 光源切换或指针跳出承台时从头起笔。
		var old := heat.y*maxf(.0,1.-age/EMBER) # 避免较弱的擦边覆盖正中的照射。
		if heat.w==float(winner) and age<.087 and spot.distance_squared_to(Vector2(trace.z,trace.w))<.512:
			tail = spot.lerp(Vector2(trace.x,trace.y),follow)
			power = maxf(power,old)
		elif power<old:
			continue
		etching[i] = Vector4(tail.x,tail.y,spot.x,spot.y)
		temper[i] = Vector4(time,power,1. if winner==2 else .0,float(winner))
