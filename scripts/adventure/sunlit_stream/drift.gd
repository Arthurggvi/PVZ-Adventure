## 水面浮游层。浮萍成簇但不排队，每一簇沾水、偏转、避开障碍和离开画面都是独立状态。
extends RefCounted

## 场景公用投影。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 交互波与接触线。
const Surface := preload("res://scripts/adventure/sunlit_stream/surface_events.gd")
## 浮物模型。
const Botany := preload("res://scripts/adventure/sunlit_stream/botany.gd")
## 随实际叶片运动的凝珠。
const Dew := preload("res://scripts/adventure/sunlit_stream/dew.gd")
## 实例批次工厂。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 最大的可见野生睡莲数，包含观景时手动栽种的实例。
const CAP := 24
## 信件每隔一段河道才有一次入水机会，整趟最多一封。
const LETTER_CHANCE := .012
## 浮物种类，也用作实例批次下标。
enum Kind { SINGLE, PAIR, RAFT, LEAF, PETAL, PAD, BLOOM, NOTE }

## 单件漂浮物的平面动力学，姿态和离水量由连续水面计算。
class Floater:
	## 外形批次。
	var kind: int
	## 在水面上的坐标，米。
	var p: Vector2
	## 小涡流或冲击产生的附加速度，米/秒。
	var kick := Vector2.ZERO
	## 指尖和漂叶擦肩时产生的自旋，弧度每秒。
	var twirl := 0.
	## 水流擦过叶缘时的横摆，信封靠岸时可偏转少许。
	var turn := 0.
	## 近一次擦水的冷却，单位秒，避免贴在一处持续发波。
	var skim := 0.
	## 自旋角，弧度。
	var angle: float
	## 差异化叶龄，也作为随流的相位。
	var seed: float
	## 当前占用半径，米。
	var radius: float
	## 相对模型的缩放。
	var size: float
	## 入水以来的秒数。
	var age: float
	## 漂走后是否应在远侧补入同类。
	var returns: bool
	## 入水后的微小摇晃强度。
	var rock := 0.
	## 未着水的落叶离水高度，米。
	var height := .0
	## 落叶的俯仰角，着水后复位。
	var pitch := .0
	## 落叶绕主脉的滚转角。
	var roll := .0
	## 只给睡莲分配水珠，花苞开放时继续沿用。
	var dew: Dew

## 当前光学系统。
var rig: Optics
## 本场水面。
var water: Surface
## 活跃浮物。
var bodies: Array[Floater] = []
## 所有叶上的凝珠都走同一个批次，独立于纸面水珠。
var pearls: MultiMesh
## 这一帧已经写入的珠子数。
var on_blades := 0
## 微距最多同时为六张叶子各算四颗大露珠的接触面。
var contacts := PackedVector4Array()
## 当前镜头参与投影的叶片数，远景为零。
var wet_count := 0
## 光斑随镜头距离渐隐，远景跳过投影。
var close_focus := .0
## 原生战场登记的阻挡范围在锚点数组中的终点，后面的睡莲另有实际形状。
var field_end := 0
## 共享模型批次，按 [enum Kind] 排列。
var groups: Array[MultiMesh] = []
## 当前可见的实例数量。
var used := PackedInt32Array()
## 本场的水生材质。
var material: ShaderMaterial
## 造景序列，不参与战斗随机数。
var dice := RandomNumberGenerator.new()
## 奇遇概率独立于美术随机布局。
var chance := RandomNumberGenerator.new()
## 下一次信件机会剩余的环境秒数。
var next_letter := 0.
## 已出现在本段溪流中的来信。
var has_letter := false
## 只有一封来信，完全漂出画面就归还手迹视口。
var ink: SubViewport
## 林梢被风吹动直到重新平静的秒数。
var gust := 0.
## 水面下一次收到落叶或树梢滴水的间隔。
var next_wind := 0.
## 离开时相机跟随的最后一枝睡莲；恢复常规画幅就释放。
var farewell: Floater
## 暂时托住落地奖杯的叶片，收取后随水漂走。
var cradle: Floater
## 野生大叶只随两侧溪岸进入战场。
var battle := false
## 持续阻挡浮萍的睡莲和涉水者，位置与半径均为米。
var anchors: Array[Vector3] = []
## 两米见方的格子覆盖整张水面，出画物体钳到最近的格。格子只缩小候选集，实际速度仍按原水线求解。
const COLUMNS := 8
## 与河面投影同向的分区行数，边缘格向画外延伸。
const ROWS := 6
## 每帧按影响半径登记相交区域。各格保持水线登记顺序，等距时沿用第一个命中。
var nearby: Array[Array] = []
## 场内可能遇到的最大叶缘范围，单位米。只增不减，退场不会漏掉后继叶片。
var widest := 0.

## [param optics] 与 [param surface] 为同一场景所有。[param playing] 保证战场中心的实际种植点始终清楚。
func install(optics: Optics, surface: Surface, playing: bool) -> void:
	rig = optics
	water = surface
	battle = playing
	dice.seed = 895
	chance.randomize()
	next_letter = chance.randf_range(24.,53.)
	next_wind = chance.randf_range(8.6,15.4)
	material = rig.material(preload("res://shaders/adventure/sunlit_stream/float.gdshader"))
	material.set_shader_parameter(&"grove",rig.reflection.get_texture())
	for i: int in 3: # 每一簇都可独立飘散。
		groups.append(Loom.batch(rig.view,"Duckweed%d"%i,Botany.duckweed(i),material,25,true))
	groups.append(Loom.batch(rig.view,"Willow",Botany.drift(false),material,14,true,Optics.FLOATERS))
	groups.append(Loom.batch(rig.view,"Petals",Botany.drift(true),material,18,true,Optics.FLOATERS))
	groups.append(Loom.batch(rig.view,"Pads",Botany.lily(false),material,CAP,true,Optics.FLOATERS))
	groups.append(Loom.batch(rig.view,"WhiteLilies",Botany.lily(true),material,CAP,true,Optics.FLOATERS))
	groups.append(Loom.batch(rig.view,"Unsent",Botany.letter(),material,1,true,Optics.FLOATERS))
	pearls = Loom.batch(rig.view,"Dew",Botany.pearl(rig.compact),material,(CAP+6)*Dew.LIMIT,true,Optics.FLOATERS)
	contacts.resize(24)
	used.resize(groups.size())
	# 零散的岛状群落，溪心留出能看清倒影的连续空间。
	for i: int in (9 if rig.compact else 12): # 同一小群中有多种叶龄。
		var center := Vector2(dice.randf_range(-5.8,5.6),dice.randf_range(-4.1,3.27)) # 群落心。
		for j: int in 4: # 外缘疏散。
			_add(j%3,center+Vector2.from_angle(dice.randf()*TAU)*(.13+.137*j),dice.randf_range(.84,1.46),true)
	for i: int in 15: # 稀疏漂落的小叶与白花瓣。
		_add(Kind.PETAL if i%3 else Kind.LEAF,Vector2(dice.randf_range(-6.,5.7),dice.randf_range(-4.5,3.4)),dice.randf_range(.47,1.15),true)
	_add(Kind.RAFT,Vector2(.79,.41),.96,true)
	_add(Kind.PAIR,Vector2(1.,.24),.82,true)
	_add(Kind.PAD,Vector2(-3.93,3.29),1.24,true)
	_add(Kind.BLOOM,Vector2(-4.77,3.1),1.01,true)
	_add(Kind.PAD,Vector2(2.81,-4.08),1.16,true)
	_add(Kind.PAD,Vector2(3.54,-3.95),.74,true)
	if not battle:
		_add(Kind.BLOOM,Vector2(-1.74,-1.24),.94,true)
		_add(Kind.PAD,Vector2(-2.36,-.85),.68,true)
		_add(Kind.BLOOM,Vector2(-6.88,.73),1.03,true)
	water.disturbed.connect(_push)

## 注册 [param kind] 对应的 [param point] 漂浮物，[param size] 为尺寸倍率，[param returns] 表示随岸补入。
func _add(kind: int, point: Vector2, size: float, returns: bool) -> Floater:
	var body := Floater.new() # 初始水流相位和位置独立。
	body.kind = kind
	body.p = point
	body.size = size
	body.radius = [ .079,.115,.166,.108,.07,.36,.36,.254 ][kind]*size
	widest = maxf(widest,body.radius*(1.089 if kind==Kind.NOTE else .88))
	body.angle = dice.randf_range(-PI,PI)
	body.seed = dice.randf()
	if kind in [Kind.PAD,Kind.BLOOM]:
		body.dew = Dew.new(body.seed)
	body.returns = returns
	body.age = 5. if returns else 0.
	bodies.append(body)
	return body

## 观景时在 [param point] 栽浮叶或 [param flower] 白睡莲；不向原生战场添加装饰占用。
func plant(point: Vector2, flower: bool) -> void:
	var count := 0 # 当前手动种下的实例。
	for body: Floater in bodies: # 避免在同一叶心上叠放。
		if body.kind==Kind.NOTE and point.distance_squared_to(body.p)<.122:
			var away := body.p-point # 从指尖偏开的方向。
			body.kick += Vector2(.33,.0)+away*.63
			body.rock = .76
			water.ripple(point,.318,.76,.064)
			return
		if body.kind==Kind.PAD or body.kind==Kind.BLOOM:
			if point.distance_squared_to(body.p)<pow(body.radius+.271,2.):
				water.ripple(point,.41,.71)
				return
			if not body.returns:
				count += 1
	if count>=CAP-5:
		water.ripple(point,.36,.83)
		return
	var pad := _add(Kind.BLOOM if flower else Kind.PAD,point,dice.randf_range(.81,1.09),false) # 按水时下沉并回弹。
	pad.rock = 1.
	water.splash(point,.86,1.173,16,.28)

## 让 [param point] 旁的一朵睡莲从花苞开始开放，留出一个独立实例供离场使用。
func blossom(point: Vector2) -> void:
	disperse()
	if cradle!=null:
		farewell = cradle
		cradle = null
		farewell.kind = Kind.BLOOM
		farewell.age = .0
		farewell.kick = Vector2(.194,.036)
	else:
		farewell = _add(Kind.BLOOM,point,1.39,false)
		farewell.angle = -.347
	farewell.rock = .42

## 观景重新开始或切场失败时收回临时花苞。
func disperse() -> void:
	if farewell!=null:
		bodies.erase(farewell)
		farewell = null

## 在 [param point] 伸出一片承托奖杯的大叶。仅在本场景中生效，战斗棋盘没有额外占用。
func receive(point: Vector2) -> void:
	if cradle!=null:
		return
	cradle = _add(Kind.PAD,point,1.5,false)
	cradle.angle = -.52
	cradle.rock = .77
	cradle.seed = .26

## 奖杯被外部撤走时恢复叶片漂流，主动领取则由开花镜头接管。
func release() -> void:
	if cradle!=null:
		cradle.kick = Vector2(.14,.05)
		cradle.rock = .74
		cradle = null

## 一封信顺流经过 [param point]，不会因退出画面重新补入。
func letter(point: Vector2) -> void:
	if has_letter:
		return
	has_letter = true
	_write()
	var envelope := _add(Kind.NOTE,point,1.08,false) # 封口朝上，刚出现时只有一角沾水。
	envelope.angle = -.32
	water.ripple(point,.26,.44,.12)

## 只有信件真的出现才排字。字迹在背面洇开，通过曲面纸纤维透出，不产生独立字幕或界面。
func _write() -> void:
	ink = SubViewport.new() # 一封信只需一次笔迹光栅化，水痕继续在纸面实时生长。
	ink.name = "Ink"
	ink.size = Vector2i(590,386)
	ink.transparent_bg = true
	ink.disable_3d = true
	ink.gui_disable_input = true
	ink.render_target_update_mode = SubViewport.UPDATE_ONCE
	rig.scene.add_child(ink)
	rig.scene.move_child(ink,rig.view.get_index())
	var lines := ["见字如晤。","你说，睡莲开时就回来。","今天第一朵开了。","我很想你。"] # 主笔迹只有左侧受潮才透出来。
	for i: int in lines.size(): # 落笔有轻微高低差。
		var row := Label.new() # 用项目中文字形形成墨色掩码。
		row.text = lines[i]
		row.position = Vector2(51.+sin(i*2.64)*16.,64.+68.*i)
		row.rotation = -.053+.022*sin(i*2.5)
		row.add_theme_font_override("font",preload("res://assets/fonts/方正少儿_GBK.ttf"))
		row.add_theme_font_size_override("font_size",34 if i==3 else 29)
		ink.add_child(row)
	material.set_shader_parameter(&"ink",ink.get_texture())

## 按距 [param point] 的远近、[param strength] 强度和 [param radius] 范围响应水花，重物比浮萍晚停。
func _push(point: Vector2, strength: float, radius: float) -> void:
	for body: Floater in bodies: # 只有很少的接触事件需要遍历漂浮物。
		var vector := body.p-point # 受力方向。
		var ratio := vector.length()/maxf(.02,radius) # 相对水花范围。
		if ratio>=1. or ratio<.001:
			continue
		var force := strength*(1.-ratio) # 波能衰减。
		body.kick = (body.kick+vector.normalized()*force/(.58+body.radius*5.)).limit_length(2.1)
		body.rock = maxf(body.rock,minf(force,.88))

## [param a] 和 [param b] 之间的整个水痕推开附近浮物。[param energy] 随手速上升，大叶片惯性更大。
func comb(a: Vector2, b: Vector2, energy: float) -> void:
	var path := b-a # 路径长度负责积分，鼠标事件频率不参与力度。
	var length := path.length() # 世界米数。
	if length<.001:
		return
	var dir := path/length # 指尖的前进方向。
	var side := dir.orthogonal() # 垂直于路径的水平轴。
	for body: Floater in bodies: # 这里只动野生植被，战斗中的种植格及其植物仍沿原路线行进。
		if body.height>.012 or body==farewell or body==cradle:
			continue
		var offset := body.p-a # 从轨迹起点到当前物体。
		var projection := clampf(offset.dot(dir),0.,length) # 两端都收住的有限水痕。
		var distance := offset-dir*projection # 到最近路径点的有向偏离。
		var reach := .246+body.radius+.11*energy # 叶缘也能碰到水痕。
		if distance.length_squared()>reach*reach:
			continue
		if body.dew!=null and water.cold<=.0:
			body.dew.brush((a-body.p).rotated(body.angle)/body.size,(b-body.p).rotated(body.angle)/body.size,energy)
		var across := body.p.dot(side)-a.dot(side) # 位于轨迹哪一侧。
		var sign_y := signf(across) if absf(across)>.006 else (1. if body.seed>.5 else -1.) # 正中命中也能自然分向两边。
		var response := energy*(1.-smoothstep(.0,reach,distance.length()))/(1.+body.radius*7.) # 叶面面积和平滑距离衰减。
		var pull := minf(length/(.175+.5*reach),1.)*response # 在穿过的路径上累积有限冲量。
		body.kick = (body.kick+(side*sign_y*1.18+dir*.428)*pull).limit_length(1.41)
		body.rock = maxf(body.rock,.72*response)
		body.twirl = clampf(body.twirl+sign_y*pull*2.21,-2.4,2.4)

## [param point] 是雨滴的预计落点，[param weight] 是相对体积。返回是否由战场或实际漂浮物截住。
func catch_rain(point: Vector2, weight: float) -> bool:
	for i: int in field_end: # 角色与实战睡莲延续现有接触范围。
		var root := anchors[i] # 本帧的位置与半径。
		if Vector2(root.x,root.y).distance_squared_to(point)<root.z*root.z*.847:
			return true
	for body: Floater in bodies: # 只在着水的那一帧做雨滴与叶面的局部碰撞。
		if body.kind<Kind.PAD or point.distance_squared_to(body.p)>body.radius*body.radius*1.47:
			continue
		if body.kind==Kind.NOTE:
			if point.distance_squared_to(body.p)<body.radius*body.radius*.81:
				return true
		elif body.dew!=null and body.dew.catch_rain((point-body.p).rotated(body.angle)/body.size,weight):
			body.rock = maxf(body.rock,.068*weight)
			return true
	return false

## 水黾在 [param point] 朝 [param axis] 划过。按本帧划过的 [param stroke] 比例轻拨浮萍，两侧分别转动。
func skim(point: Vector2, axis: Vector2, stroke: float) -> void:
	var side := axis.orthogonal() # 垂直于前进方向。
	for body: Floater in bodies: # 前足碰不到睡莲或沉重的信封。
		if body.kind>Kind.RAFT:
			continue
		var gap := body.p-point # 跗节周围的小尺度水流。
		if gap.length_squared()>.184:
			continue
		var distance := absf(gap.dot(side)) # 左右侧的波浪分别向外移动。
		var turn := 1. if gap.dot(side)>.0 else -1. # 水黾身后留下方向相反的一对小涡。
		var amount := stroke*(1.-smoothstep(.113,.243+body.radius,distance))*(1.-smoothstep(.088,.327,absf(gap.dot(axis)))) # 同一划水只产生一次冲量。
		body.kick += amount*(side*turn*.285-axis*.091)
		body.twirl += turn*amount*.98

## 每帧从实际演员更新锚点，不保留对战场实体的引用。
func begin() -> void:
	anchors.clear()

## [param p] 为水面脚点，半径 [param radius] 米。靠近这个范围的浮叶和纸面会顺着切向偏移。
func anchor(p: Vector2, radius: float) -> void:
	anchors.append(Vector3(p.x,p.y,radius))

## 一阵风带下的细叶或花瓣，先在空中翻身，首次接水后进入同一套漂流模拟。
## [param point] 是林梢正下方的流域，[param petal] 区分花瓣和黄绿色叶子。
func shed(point: Vector2, petal: bool) -> void:
	var kind := Kind.PETAL if petal else Kind.LEAF # 花瓣更小，终端下降速度更低。
	var count := 0 # 已有的同类浮游物。
	for body: Floater in bodies: # 连续落叶也保留固定的批次上限。
		if body.kind==kind:
			count += 1
	if count>=groups[kind].instance_count:
		return
	var leaf := _add(kind,point,dice.randf_range(.74,1.08),false) # 从取景框上方落下。
	leaf.height = rig.camera.position.distance_to(rig.target)*.326
	leaf.roll = PI*.5
	leaf.rock = .46

## 在 [param delta] 秒内推进互相错开的落叶、露水和信件机会。演出期间不打开新的机会。
func breeze(delta: float) -> void:
	next_wind -= delta
	if next_wind<=0.:
		next_wind = chance.randf_range(14.,34.)
		gust = 3.9
		var pixel := Vector2(chance.randf_range(191.,743.),chance.randf_range(221.,439.)) # 取景中心附近，避免从固定的画外轨道入镜。
		var p := rig.footprint(pixel) # 随当前观察尺度移动的实际落点。
		if chance.randf()<.42:
			water.drip(p,rig.camera.position.distance_to(rig.target)*.31)
		else:
			shed(p,chance.randf()<.48)
			if chance.randf()<.29:
				shed(p+Vector2(.37,-.19),true)
	if not has_letter:
		next_letter -= delta
		if next_letter<=0.:
			next_letter = chance.randf_range(40.,72.)
			if chance.randf()<LETTER_CHANCE:
				letter(Vector2(-6.4,rig.target.z+chance.randf_range(-1.03,.92)))

## [param time] 为总环境秒钟，[param delta] 为本帧步长。模型下沉、尾迹与水面在同一帧提交。
func advance(time: float, delta: float) -> void:
	gust = maxf(.0,gust-delta)
	used.fill(0)
	on_blades = 0
	wet_count = 0
	close_focus = 1.-smoothstep(3.46,8.54,rig.camera.position.distance_to(rig.target))
	field_end = anchors.size()
	material.set_shader_parameter(&"frost",water.frost)
	for body: Floater in bodies: # 实际叶面和野生叶面都能排开小粒浮萍。
		if body.kind>=Kind.PAD:
			anchor(body.p,body.radius)
	_index_waterlines()
	for i: int in range(bodies.size()-1,-1,-1): # 出画的信和手种莲叶直接退场。
		var body := bodies[i] # 当前漂浮物。
		_move(body,time,delta)
		if body.p.x>6.94:
			if not body.returns:
				if body.kind==Kind.NOTE and is_instance_valid(ink):
					material.set_shader_parameter(&"ink",null)
					ink.queue_free()
					ink = null
				bodies.remove_at(i)
				continue
			body.p.x -= 14.3
			if body.dew!=null:
				body.dew = Dew.new(body.seed)
			body.p.y = dice.randf_range(-4.4,3.41) if body.kind<Kind.PAD else (-4.18 if body.seed>.51 else 3.27)
			if not battle and body.kind in [Kind.BLOOM,Kind.PAD] and dice.randf()<.71:
				body.p.y = dice.randf_range(-1.76,1.49)
			body.angle = dice.randf_range(-PI,PI)
		var center := Vector3(body.p.x,body.height,body.p.y) # 画外植株继续漂流，仅跳过顶点、影子和水线。
		var reach := body.radius*1.96+.18 # 花蕊、叶柄和小波动都保留安全带。
		if rig.visible(center,reach):
			_set_pose(body,time,delta)
	pearls.visible_instance_count = on_blades
	if wet_count>0:
		material.set_shader_parameter(&"bead_marks",contacts)
		material.set_shader_parameter(&"contact_gain",close_focus)
	for i: int in groups.size(): # 即使用量减少也不会遗留上一帧的形状。
		groups[i].visible_instance_count = used[i]

## 返回本帧实际提交的可映水物件。浮萍根须和半没入水的小叶不占近物镜面。
func reflects() -> bool:
	for i: int in range(Kind.LEAF,groups.size()): # 薄叶、花瓣、睡莲与信纸共享局部反射。
		if used[i]>0:
			return true
	return false

## 离水 [param leaf] 受阵风和空气阻力，按 [param delta] 秒积分。落水时翘起一侧，之后随波回正。
func _fall(leaf: Floater, delta: float) -> void:
	var angle := leaf.seed*TAU+leaf.age*(4.76+leaf.seed*.93) # 落叶左右扑动的相位。
	var descent := (.613 if leaf.kind==Kind.PETAL else .824)*(.98+.11*cos(angle*2.)) # 近似终端速度。
	var turn := smoothstep(.0,.21,leaf.height) # 贴近水面时逐渐平放。
	leaf.height = maxf(.0,leaf.height-delta*descent*minf(1.,.39+leaf.age*2.7))
	leaf.p += Vector2(.169+.52*cos(angle),.186*sin(angle*.79))*delta
	leaf.pitch = .59*sin(angle+.33)*turn
	leaf.roll = (1.13*cos(angle*.73)+.39)*turn
	leaf.angle += delta*(1.39+.82*sin(angle))
	if leaf.height<=0.:
		leaf.age = .0
		leaf.pitch = .0
		leaf.roll = .0
		leaf.kick = Vector2(.154+.137*cos(angle),.043)
		water.ripple(leaf.p,.234,.582,.034)
		for other: Floater in bodies: # 轻轻推开落点旁的浮萍。
			if other.kind<=Kind.RAFT and other.p.distance_squared_to(leaf.p)<.19:
				other.kick += (other.p-leaf.p)*.51

## 在所有水面接触点入列后建一次索引。半径上界覆盖原距离平方判定的 3.24 倍并向外留浮点余量。
func _index_waterlines() -> void:
	if nearby.is_empty():
		for index: int in COLUMNS*ROWS: # 每格只分配一次，之后逐帧复用。
			var bucket: Array[Vector3] = [] # 格内仍按水线提交次序排列。
			nearby.append(bucket)
	else:
		for bucket: Array in nearby: # 不会改动雨点和昆虫仍在使用的锚点序列。
			bucket.clear()
	for a: Vector3 in anchors: # 影响范围内的任一浮物中心都能直接取到该水线。
		var reach := (a.z+widest)*1.8+.0001 # 含叶缘的保守距离，单位米。
		var left := clampi(floori((a.x-reach)*.5)+(COLUMNS>>1),0,COLUMNS-1) # 最左相交列。
		var right := clampi(floori((a.x+reach)*.5)+(COLUMNS>>1),0,COLUMNS-1) # 最右相交列。
		var top := clampi(floori((a.y-reach)*.5)+(ROWS>>1),0,ROWS-1) # 远侧相交行。
		var bottom := clampi(floori((a.y+reach)*.5)+(ROWS>>1),0,ROWS-1) # 近侧相交行。
		for row: int in range(top,bottom+1): # 向外取整的边界允许多选，后续仍精算距离。
			for col: int in range(left,right+1): # 一格只加入一次。
				nearby[row*COLUMNS+col].append(a)

## 把 [param body] 随 [param flow] 漂流的速度局部改为绕过最近承托物的势流。
## [param delta] 为环境秒数。返回米每秒，只有纸和植物相遇时留下短时摇摆及小水纹。
func _around(body: Floater, flow: Vector2, delta: float) -> Vector2:
	var note := body.kind==Kind.NOTE # 浸湿的纸张更长，横摆的惯性也更大。
	var closest := .0 # 障碍半径与距离比值的平方。
	var separation := Vector2.ZERO # 从障碍中心指向该浮物。
	var radius := .0 # 先按两者的半径查找最近的水线。
	if note:
		body.skim = maxf(.0,body.skim-delta)
	var x := clampi(floori(body.p.x*.5)+(COLUMNS>>1),0,COLUMNS-1) # 浮物中心所在列。
	var y := clampi(floori(body.p.y*.5)+(ROWS>>1),0,ROWS-1) # 浮物中心所在行。
	var candidates: Array[Vector3] = nearby[y*COLUMNS+x] # 空格内直接漂流，只有信纸需要回正。
	if candidates.is_empty() and not note:
		return flow
	var margin := body.radius*(1.089 if note else .88) # 本体与信封折角的接触距离。
	for a: Vector3 in candidates: # 每帧只对最近的一处求解切向，窄缝中的速度不会叠加放大。
		var d := body.p-Vector2(a.x,a.y) # 水平距离。
		var limit := a.z+margin # 翘起的信封角提前接触叶缘。
		var distance2 := d.length_squared() # 自身正位于本帧锚点，不参与求解。
		if distance2<.000001 or distance2>limit*limit*3.24:
			continue
		var ratio := limit*limit/distance2 # 近处改变流向，外缘平滑恢复正常速度。
		if ratio>closest:
			closest = ratio
			separation = d
			radius = limit
	if closest<=.0:
		if note:
			body.turn *= exp(-delta*2.1)
		return flow
	var normal := separation.normalized() # 局部水线法向。
	var approach := flow.dot(normal) # 沿法线的入射速度。
	var weight := minf(.926,closest)*smoothstep(.309,.743,closest) # 截断远处势流，保留约一成真实黏滞滑移。
	var side := 1. if normal.y>.0 else -1. # 正冲停滞点时的绕行方向。
	var around := flow+weight*(flow-2.*normal*approach) # 入射的法向分量减小，沿弧线的切向分量增加。
	if approach<0. and normal.x<-.844:
		around.y += side*weight*.097 # 避免迎面相遇后长期卡住。
	if closest>1.:
		var overlap := radius-separation.length() # 新睡莲在漂浮物下萌发，允许平缓让开。
		body.kick += normal*overlap*delta*16.
		around += normal*minf(.23,overlap*1.54)
	if note and closest>.866 and approach<-.018 and body.skim<=.0:
		body.skim = 2.74
		body.rock = .57
		water.ripple(body.p-normal*body.radius,.178,.465,.026)
	if note:
		body.turn = lerpf(body.turn,clampf(-around.y*1.47,-.41,.41),1.-exp(-delta*3.3))
	return around

## [param body] 按 [param time] 的流场前进 [param delta] 秒；水生植物的相对流速受尺度和所在水道影响。
func _move(body: Floater, time: float, delta: float) -> void:
	body.age += delta
	if body.height>0.:
		_fall(body,delta)
		return
	if body==cradle:
		body.rock *= exp(-delta*2.6)
		body.kick = Vector2.ZERO
		return
	var phase := 6.28*body.seed+time*.47+body.p.y*.59 # 相邻漂浮物也保留各自的节奏。
	var flow := .123+.059*body.seed+.035*cos(phase) # 溪心平均相对流速。
	if body.kind==Kind.NOTE:
		flow = .286+.04*sin(phase)
	elif body.kind>=Kind.PAD:
		flow *= .55
	if water.frost.w>.0 and body.p.distance_squared_to(water.freeze_at)<water.frost.z*water.frost.z:
		flow = lerpf(flow,.052,water.frost.w*.92)
		body.kick *= exp(-delta*4.1*water.frost.w)
	var velocity := Vector2(flow,sin(phase)*.045+sin(body.p.x*1.5+time*.26)*.021) # 横向水流与沿程剪切。
	if body!=farewell:
		velocity = _around(body,velocity,delta)
	body.p += (body.kick+velocity)*delta
	# 无人拨动时冲量严格为零；微小余波不设阈值，直至自然消退。
	if body.kick!=Vector2.ZERO:
		body.kick *= exp(-delta*(2.91-2.*body.radius))
	if body.rock!=.0:
		body.rock *= exp(-delta*2.58)
	if body.twirl!=.0:
		body.twirl *= exp(-delta*2.3)
	body.angle += delta*(body.twirl+.139*sin(phase*.78)+.075*(body.seed-.5)+body.rock*.94)

## 提交 [param body] 在 [param time] 处的姿态。露珠以 [param delta] 秒沿叶滚动，局部浪高由着色器补齐。
func _set_pose(body: Floater, time: float, delta: float) -> void:
	var kind := body.kind # 实例池。
	var sinking := -.084*cos(body.age*11.)*exp(-body.age*3.4) if not body.returns and kind!=Kind.NOTE else 0. # 第一次按入水面的回弹。
	if kind==Kind.LEAF or kind==Kind.PETAL:
		sinking = body.height if body.height>0. else -.006*cos(body.age*18.1)*exp(-body.age*7.)
	var pos := Vector3(body.p.x,sinking,body.p.y) # 支点。
	var angle := body.angle if kind!=Kind.NOTE else -.29+.22*sin(time*.41)+body.turn+.143*body.twirl # 让信封上的火漆常能看清。
	var pose := Basis(Vector3.UP,angle) # 平静水面只需要绕竖轴转动。
	if body.height>0.:
		pose = pose*Basis(Vector3.BACK,body.pitch)*Basis(Vector3.RIGHT,body.roll)
	elif body.rock!=.0:
		pose = pose*Basis(Vector3.RIGHT,body.rock*(.064 if kind==Kind.NOTE else .21)*sin(body.age*9.))
	var id := used[kind] # 同一帧紧密写入可见实例。
	var transform := Transform3D(pose.scaled(Vector3.ONE*body.size),pos) # 叶子、水珠和反射各用同一个刚体变换。
	groups[kind].set_instance_transform(id,transform)
	var detail := minf(1.,body.age/27.) if kind==Kind.NOTE else .0 # 纸面湿度或当前叶子的水珠投影组号。
	if body.dew!=null:
		var tilt := Dew.downhill(body.p,time).rotated(body.angle)+Vector2(.0,-pose.z.y) # 绕自身横轴的摇摆直接影响滚珠。
		var frozen := water.frost.w>.25 and body.p.distance_squared_to(water.freeze_at)<water.frost.z*water.frost.z # 霜圈内暂时凝住。
		on_blades = body.dew.advance(transform,tilt,.0 if frozen else delta,pearls,on_blades,water)
		if close_focus>.0 and wet_count<6 and not body.dew.beads.is_empty():
			body.dew.cast(contacts,wet_count*4)
			wet_count += 1
			detail = float(wet_count)*.125
	var bud := 0. # 0 已开放，1 花苞。离场时让花瓣在推镜结束后才完全舒展。
	if kind==Kind.BLOOM and not body.returns:
		bud = 1.-clampf((body.age-1.27)/2.43,0.,1.) if body==farewell else 1.-clampf(body.age/1.96,0.,1.)
	var shape := 1. if kind==Kind.BLOOM else (.19 if kind==Kind.NOTE else .0) # 对应花的自遮挡与纸面露珠。
	groups[kind].set_instance_custom_data(id,Color(body.seed,detail,bud,shape))
	used[kind] += 1
	var radius := body.radius # 单位米，比叶片略小的接触面。
	var depth := .7 if kind==Kind.NOTE else .95 # 信纸较扁。
	if body.height>0.:
		if body.height<.87:
			water.shade(body.p+Vector2(.24,-.31)*body.height,Vector2.ONE*radius,.37*(1.-body.height/.87),.0)
	elif kind==Kind.PAD or kind==Kind.BLOOM:
		water.shade_pad(body.p,radius,angle)
	else:
		water.shade(body.p,Vector2(radius,radius*depth),.69 if kind==Kind.NOTE else .54)
