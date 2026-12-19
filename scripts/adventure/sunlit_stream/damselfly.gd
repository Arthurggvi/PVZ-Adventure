## 溪面访客。蓝尾豆娘沿河低飞、点水，能在移动睡莲上停栖，遇到近处的冲击会提前飞离。
extends RefCounted

## 镜头与投影坐标。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 局部波包。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 可停栖的叶子。
const Drift := preload("res://scripts/adventure/sunlit_stream/drift.gd")
## 构造分节躯干与翅膀。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 只有蓝尾豆娘在这一层，近摄时也可进入实景倒影。
const FLIGHT_LAYER := 4
## 跟拍一只访客的正交取景宽度，米。
const FIELD := .79
## 战斗用的原生睡莲查询，在观景模式留空。
var find_pad := Callable()
## 只有飞向玩家的空睡莲时才会靠近原生卡牌层。
var on_pad := false
## 承载近处访客的战斗层。只借用本局的画布。
var battlefield: Node2D
## 按需创建的跟拍镜头，和主机位共用几何体和运动。
var detail: SubViewport
## 对准胸部，仅露出振翅范围。
var eyelet: Camera3D
## 在原生叶面上方显示的实时纹理，从不参与点击。
var above: Sprite2D
## 接近、点水和停留，共用一次连续飞行。
enum Flight { AWAY, APPROACH, DEPART }
## 局部造景时钟，不使用战斗随机序列。
var dice := RandomNumberGenerator.new()
## 取景随玩家镜头变化。
var rig: Optics
## 接触波只向近处传播。
var water: Surface
## 观景或战场里实际漂动的叶片。
var garden: Drift
## 下次飞临的环境秒数。
var wait := 0.
## 当前飞行阶段。
var phase := Flight.AWAY
## 本次飞行或飞离的秒数。
var age := 0.
## 有无发出本次点水波。
var touched := false
## 没有合适叶片时只掠水一次。
var host: Drift.Floater
## 翅膀收拢后停栖的秒数。
var rest := 0.
## 停歇时沿叶脉的相对角度。
var stem := 0.
## 入镜的水平方向。
var direction := 1.
## 飞行目标，随睡莲前进。
var aim := Vector2.ZERO
## 接近或飞离的起点。
var start := Vector2.ZERO
## 飞行中的水平位置。
var p := Vector2.ZERO
## 离水面的高度，米。
var height := .0
## 启飞前的高度。
var launch := .0
## 朝向与旋转惯性。
var yaw := .0
## 从飞行张开到休息合拢的连续姿态。
var fold := .0
## 当前振翅的累积相位。
var beat := .0
## 一次提交的不透明躯干模型。
var body: MultiMesh
## 独立运动的一对前翅与一对后翅。
var wings: MultiMesh

## 只为 [param optics] 注册一个身体和四枚翅膜，跟随 [param surface] 的水波与 [param drift] 的漂叶。
func install(optics: Optics, surface: Surface, drift: Drift) -> void:
	rig = optics
	water = surface
	garden = drift
	dice.randomize()
	wait = dice.randf_range(15.,31.)
	var jewel := rig.material(preload("res://shaders/adventure/sunlit_stream/jewel.gdshader")) # 甲壳和足。
	body = Loom.batch(rig.view,"Azure",_insect(),jewel,1,true,FLIGHT_LAYER)
	var gauze := rig.material(preload("res://shaders/adventure/sunlit_stream/silk.gdshader")) # 狭长的翅膜。
	gauze.set_shader_parameter(&"grove",rig.reflection.get_texture())
	gauze.render_priority = 3
	var foil := Loom.new() # 每片翅膀共享同一曲面。
	foil.blade(Transform3D.IDENTITY,.191,.046,.008,.003,Color.WHITE,.0,false,18)
	wings = Loom.batch(rig.view,"Gauze",foil.mesh(),gauze,4,true,FLIGHT_LAYER)
	body.visible_instance_count = 0
	wings.visible_instance_count = 0
	rig.close_lens.cull_mask |= FLIGHT_LAYER
	water.disturbed.connect(_startle)
	water.brushed.connect(_startle)

## [param layer] 是本场真实战斗画布，[param query] 查询手种叶面上的目标点，无可停留的叶子时返回无穷坐标。
func watch(layer: Node2D, query: Callable) -> void:
	battlefield = layer
	find_pad = query

## 只有靠近玩家的睡莲才需要越过二维植物。共用同一组几何和材质，静止时关闭这个局部取景框。
func _frame_leaf() -> void:
	if detail==null:
		detail = SubViewport.new()
		detail.name = "OnTheLeaf"
		detail.transparent_bg = true
		detail.gui_disable_input = true
		detail.size = Vector2i.ONE*(96 if rig.compact else 160)
		detail.world_3d = rig.view.find_world_3d()
		battlefield.add_child(detail)
		eyelet = Camera3D.new()
		eyelet.set_orthogonal(FIELD,.03,3.)
		eyelet.cull_mask = FLIGHT_LAYER
		eyelet.environment = Environment.new()
		eyelet.environment.background_mode = Environment.BG_COLOR
		eyelet.environment.background_color = Color(.0,.0,.0,.0) # 预乘合成使用透明黑。
		detail.add_child(eyelet)
		eyelet.current = true
		above = Sprite2D.new()
		above.texture = detail.get_texture()
		above.z_as_relative = false
		above.z_index = 3101
		above.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var feather := ShaderMaterial.new() # 保留细足，并在真正停落时给叶上留一点影子。
		feather.shader = preload("res://shaders/adventure/sunlit_stream/perch.gdshader")
		above.material = feather
		battlefield.add_child(above)
	detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
	above.hide()

## 回到水边时收回前景小镜头。飞离的豆娘仍能被收场的主机位拍到。
func _lower() -> void:
	if above!=null and above.visible:
		above.hide()
		detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
		rig.camera.cull_mask |= FLIGHT_LAYER

## 用同一机位的视轴和当前米制位置 [param center] 恢复屏幕上的透视缩放。
func _track(center: Vector3) -> void:
	var camera := rig.camera # 与水面同一组透视参数。
	var pin := camera.unproject_position(center)/Vector2(rig.view.size)*Optics.FRAME # 胸部投影中心。
	if not Rect2(-53.,-53.,1172.,706.).has_point(pin):
		_lower()
		return
	var depth := (camera.position-center).dot(camera.basis.z) # 沿主光轴的有效距离。
	var pixels := Optics.FRAME.y*FIELD/(2.*depth*tan(deg_to_rad(camera.fov*.5))) # 局部米制画幅对应的逻辑像素。
	var pose := Transform2D(.0,Vector2.ONE*pixels/float(detail.size.x),.0,pin) # 跟随水战相机偏移。
	above.global_transform = battlefield.get_canvas_transform().affine_inverse()*pose
	(above.material as ShaderMaterial).set_shader_parameter(&"contact",1.-smoothstep(.073,.162,height))
	eyelet.transform = Transform3D(camera.basis,center+camera.basis.z)
	rig.camera.cull_mask &= ~FLIGHT_LAYER
	above.show()
	detail.render_target_update_mode = SubViewport.UPDATE_ONCE

## 身体头部朝局部正 X 轴，十节腹部沿负 X 轴伸展。返回眼、胸、腹和六足合并的曲面。
func _insect() -> ArrayMesh:
	var shape := Loom.new() # 复眼与甲壳的表面材质不同。
	var dark := Color("092534") # 关节颜色。
	var cyan := Color("12dfeb") # 腹部的蓝绿环。
	shape.oval(Transform3D.IDENTITY,Vector3(.029,.0168,.015),Color("0a6e8d"),.0,9,14)
	shape.oval(Transform3D(Basis.IDENTITY,Vector3(.031,.007,0.)),Vector3(.014,.012,.021),dark,.0,7,11)
	for side: float in [-1.,1.]: # 两枚相离的复眼，顶部有金色伪瞳反光。
		var eye := Vector3(.035,.008,.016*side) # 头部外缘。
		shape.oval(Transform3D(Basis.IDENTITY,eye),Vector3(.011,.012,.01),Color("26b2ac"),1.,8,12)
		shape.oval(Transform3D(Basis.IDENTITY,eye+Vector3(.006,.004,.006*side)),Vector3(.004,.005,.004),Color("041627"),1.,5,8)
		shape.oval(Transform3D(Basis.IDENTITY,eye+Vector3(.004,.009,.006*side)),Vector3.ONE*.0022,Color("fffaac"),1.,3,6)
		shape.stem(Vector3(.018,.012,.007*side),Vector3(-.018,.012,.008*side),.002,.003,cyan,.0,5)
		for i: int in 3: # 从胸部向下伸出三对细足。
			var hip := Vector3(.014-i*.013,-.005,.006*side) # 足根。
			var knee := hip+Vector3(.011-.011*i,-.006,.017*side) # 膝向两侧弯曲。
			var foot := hip+Vector3(.023-.023*i,-.028,.013*side) # 足尖压住叶片。
			shape.stem(hip,knee,.0019,.0013,dark,2.,4)
			shape.stem(knee,foot,.0013,.00089,dark,2.,4)
			shape.stem(foot,foot+Vector3(.006,.0,.003*side),.00093,.00031,dark,2.,4)
	var joint := Vector3(-.023,-.001,.0) # 近胸端。
	for i: int in 10: # 两节亮蓝尾，黑色的末端。
		var tip := joint+Vector3(-.0183,-.001+.0013*sin(.59*i),.0) # 腹部自然微曲。
		var radius := .0044+.0031*exp(-i*.72)+(.0012 if i>=7 else .0) # 向末端再略微变宽。
		var color := cyan if i in [0,1,7,8] else dark # 尾斑。
		shape.stem(joint,tip,radius,radius*.91,color,.0,8)
		shape.stem(joint,joint.lerp(tip,.135),radius*1.12,radius*1.14,dark if color==cyan else Color("4eb7cb"),.0,8)
		joint = tip
	return shape.mesh()

## 选择靠近当前取景中心的叶缘。没有近叶时，保留一次短暂的低飞和点水。
func visit() -> void:
	if phase!=Flight.AWAY:
		return
	phase = Flight.APPROACH
	direction = -1. if dice.randf()<.41 else 1.
	host = null
	var center := Vector2(rig.target.x,rig.target.z) # 取景中心。
	var closest := 2.8 # 只从有限焦域中寻找落点。
	for leaf: Drift.Floater in garden.bodies: # 花瓣、浮萍和信纸都不充当栖木。
		if leaf.kind not in [Drift.Kind.PAD,Drift.Kind.BLOOM] or leaf==garden.farewell or leaf==garden.cradle:
			continue
		var distance := center.distance_squared_to(leaf.p) # 对当前视角的优先级。
		if distance<closest:
			closest = distance
			host = leaf
	stem = 1.03 if direction>.0 else 2.12
	var card := Vector2.INF # 上方有真实战斗层时优先落在这一回合的空睡莲上。
	if find_pad.is_valid():
		card = find_pad.call(true,direction)
	on_pad = card.is_finite()
	if on_pad:
		host = null
		aim = card
		_frame_leaf()
	elif host!=null:
		aim = _perch()
	else:
		aim = center+Vector2(dice.randf_range(-.73,.74),dice.randf_range(-.51,.54))
	start = rig.footprint(Vector2(-139. if direction>0. else 1205.,364.))
	yaw = .0 if direction>0. else PI
	p = start
	age = 0.
	rest = dice.randf_range(2.37,4.25) if on_pad or host!=null else .0
	touched = false
	fold = .0
	body.visible_instance_count = 1
	wings.visible_instance_count = 4

## 当叶片绕转时，足跟着叶面上同一点运动。
func _perch() -> Vector2:
	return host.p+Vector2.from_angle(stem-host.angle)*.71*host.radius

## 来自 [param point]、强度为 [param strength] 的 [param radius] 米范围内的水花会惊飞它。
func _startle(point: Vector2, strength: float, radius: float) -> void:
	if phase==Flight.APPROACH and (strength>.39 or (strength>.27 and p.distance_squared_to(point)<.31)) and p.distance_to(point)<.34+radius:
		flee()

## 从原地起飞，合拢的翅膀先展开，原处留一圈轻微的波澜。
func flee() -> void:
	if phase!=Flight.APPROACH:
		return
	phase = Flight.DEPART
	launch = height
	start = p
	age = .0
	if fold>.51:
		water.ripple(p,.095,.296)

## [param delta] 是环境步长，[param live] 为假时只允许飞离，不会在片头、离场画面或暂停时开始新的访客。
func advance(delta: float, live: bool) -> void:
	if phase==Flight.AWAY:
		if live:
			wait -= delta
			if wait<=0.:
				visit()
		return
	if not live:
		_lower()
		flee()
	age += delta
	var before := p # 瞬时切线的起点。
	var dip := .0 # 腹端压水时抬头。
	if phase==Flight.APPROACH:
		if on_pad:
			var deck: Vector2 = find_pad.call(false,direction) if find_pad.is_valid() else Vector2.INF # 移走或新种时飞离，绝不碰触棋盘占用。
			if not deck.is_finite() or aim.distance_squared_to(deck)>1.1:
				flee()
				return
			aim = deck
		elif host!=null:
			if not garden.bodies.has(host) or aim.distance_squared_to(_perch())>1.1:
				flee()
				return
			aim = _perch()
		var off := Vector2(-.427*direction,.21) # 先在叶外悬停一下。
		var close := 1.-pow(1.-minf(1.,age/2.3),1.83) # 接近叶片逐渐减速。
		var settle := smoothstep(3.03,4.61,age) # 轻轻落稳。
		var land := smoothstep(3.72,4.81,age) if on_pad or host!=null else .0 # 水面上只点水。
		var hover := Vector2(.051*sin(age*4.4),.063*sin(age*3.32)) # 悬停时小幅修正。
		p = start.lerp(aim+off,close)+hover*(1.-settle)-off*settle
		p.y -= .512*sin(close*PI)
		dip = exp(-pow((age-2.753)/.139,2.))
		height = lerpf(.231+.043*sin(5.2*age)+.29*(1.-close),.049 if on_pad else .068,land)
		height = lerpf(height,.063,dip)
		if age>=2.753 and not touched:
			touched = true
			var tail := p-Vector2.from_angle(-yaw)*.193 # 腹端轻点水面。
			water.ripple(tail,.141,.376)
		fold = smoothstep(4.48,5.02,age) if on_pad or host!=null else .0
		fold *= 1.-.147*exp(-pow((age-6.17)/.091,2.))
		if age>4.82+rest:
			flee()
	else:
		var lift := smoothstep(.0,.37,age) # 先向上跃起，之后顺水加速。
		height = lerpf(launch,.392,lift)+age*.175
		p = start+Vector2(direction*age*(.43+1.82*age),-.357*age+.086*sin(6.5*age))
		fold *= exp(-delta*23.)
		if age>2.73:
			_lower()
			on_pad = false
			host = null
			phase = Flight.AWAY
			wait = dice.randf_range(32.,79.)
			body.visible_instance_count = 0
			wings.visible_instance_count = 0
			return
	var travel := (p-before)/maxf(delta,.0001) # 用实际曲线决定朝向。
	if travel.length_squared()>.049 and dip<.1 and fold<.16:
		yaw = lerp_angle(yaw,-travel.angle(),1.-exp(-delta*7.9))
	if on_pad and fold>.0:
		yaw = lerp_angle(yaw,.14 if direction>.0 else PI-.14,fold*(1.-exp(-delta*4.3)))
	var bank := clampf(travel.y*.173,-.219,.219)*(1.-fold) # 转弯时胸部倾斜。
	var frame := Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,.241*dip+.029*sin(4.*age))*Basis(Vector3.RIGHT,bank) # 本体朝向。
	var pos := Vector3(p.x,height,p.y) # 相对于静水面。
	var pose := Transform3D(frame,pos) # 翼根固定在胸部。
	var weight := 1.-smoothstep(.086,.269,height) # 接触时追随水波。
	if on_pad:
		pose.basis = pose.basis.scaled(Vector3.ONE*1.29)
		weight *= 1.-fold
		if live:
			_track(pos)
	var mark := Color(p.x,p.y,weight,1.-fold) # 所有部件共用相同的高度。
	body.set_instance_transform(0,pose)
	body.set_instance_custom_data(0,mark)
	water.shade(p+Vector2(.12,.16)*height,Vector2(.102,.049),.33*(1.-smoothstep(.19,.68,height)),0.)
	beat = fmod(beat+delta*(53.2+3.8*sin(age*3.6)),TAU)
	for i: int in 4: # 前后翅相位错开，分别沿胸部铰链收拢。
		_wing(i,pose,mark)

## [param index] 选择侧面与前后翼，[param pose] 为胸部姿态，[param mark] 为共同的接水高度和动态量。
func _wing(index: int, pose: Transform3D, mark: Color) -> void:
	var front := index<2 # 前翅更靠近头部。
	var side := 1. if index%2==0 else -1. # 左右对称。
	var time := beat+(.0 if front else 2.27) # 前后翅的相差。
	var sweep := lerpf((-.17 if front else .286)+.16*cos(time),1.47 if front else 1.352,fold) # 休息时将翅膀沿腹部向后合拢。
	var angle := lerpf(.21+.73*sin(time),.333 if front else .236,fold) # 翅根拍动。
	var axis := Vector3(-sin(sweep)*cos(angle),sin(angle),side*cos(sweep)*cos(angle)).normalized() # 翼展方向。
	var normal := axis.cross(Vector3.UP).normalized().cross(axis) # 与翼展垂直的法线。
	var twist := side*lerpf(.32*cos(time),1.174,fold) # 翅尖前后翻转。
	var frame := Basis(axis,normal,axis.cross(normal))*Basis(Vector3.RIGHT,twist) # 翼面局部坐标。
	var joint := Vector3(.012 if front else -.006,.012,side*.009) # 围绕相应胸节旋转。
	wings.set_instance_transform(index,pose*Transform3D(frame,joint))
	wings.set_instance_custom_data(index,mark)
