## 局部扰动、物体接水与二次落水。每次冲击只写入有限范围，波场会被鱼、漂叶和照明共同读取。
extends RefCounted

## 冲击中心 [param point]、无量纲强度 [param strength] 和水平影响半径 [param radius]，供同一场景中的生物与漂浮物使用。
signal disturbed(point: Vector2, strength: float, radius: float)
## 真正破水时传递 [param point] 的世界坐标、[param force] 的强度及 [param bead] 是否来自小水滴。
signal splashed(point: Vector2, force: float, bead: bool)
## 划水掠过 [param point] 时，按 [param strength] 和 [param radius] 通知小鱼与豆娘，漂浮物另按整段轨迹受力。
signal brushed(point: Vector2, strength: float, radius: float)

## 共享的参数模型工厂。
const Loom := preload("res://scripts/adventure/sunlit_stream/loom.gd")
## 渲染和投影的统一坐标。
const Optics := preload("res://scripts/adventure/sunlit_stream/optics.gd")
## 原生辣椒主火的水上几何。
const Fire := preload("res://scripts/adventure/sunlit_stream/flame.gd")
## 局部视口以左上角作为纹理原点。
const ORIGIN := Vector2(7.5,6.5)
## 额外的接水对象可以共用的投影数量。
const SHADOWS := 176
## 重力加速度，米每平方秒。
const GRAVITY := 9.81

## 一道有有限传播速度的水波。
class Ring:
	## 当前波心，随流移动。
	var p: Vector2
	## 经过秒数。
	var age: float
	## 初始振幅。
	var force: float
	## 影响半径，米。
	var size: float
	## 初始接触物半径。
	var start: float
	## 到消散的时间，秒。
	var life: float

## 一个从接触处展开的水冠。
class Crown:
	## 触水点，单位米。
	var p: Vector2
	## 触水瞬间排开水的半径。
	var origin: float
	## 此处压力对应的水膜高度倍率。
	var force: float
	## 液指绕水冠的独立相位。
	var phase: float
	## 实际已经过的秒数。
	var age := 0.
	## 受到重力作用的总时长，单位秒。
	var life: float

## 飞行水珠，无刚体和单粒计时器。
class Drop:
	## 空间位置，米。
	var p: Vector3
	## 速度，米/秒。
	var v: Vector3
	## 半径，米。
	var radius: float
	## 树梢滴落的大滴第一次着水时要分出几颗细珠。
	var dew := false

## 一团受热上升的水汽。首个波峰之后才开始散开，错开原生爆炸动画。
class Vapour:
	## 入水位置，单位米。
	var p: Vector2
	## 经过秒数，负值表示水还没有烧开。
	var age: float
	## 散尽时间，秒。
	var life: float
	## 上升的初始尺度。
	var power: float
	## 卷吸相位，弧度。
	var phase: float
	## 这一小团沸腾后是否留下一次回波。
	var bubbles: bool

## 自深处陆续浮出的气泡。越小的气泡，到达水面越迟。
class Bubble:
	## 上浮时也随水流动的水平位置，单位米。
	var p: Vector2
	## 气泡当前年龄，负值表示还未出水，单位秒。
	var age: float
	## 薄膜破裂前停留在水面的时间，单位秒。
	var life: float
	## 气泡半径，单位米。
	var radius: float
	## 上浮时的独立摆动相位。
	var phase: float

## 当前相机与坐标标尺。
var rig: Optics
## 限制在可见区域内的活跃波。
var rings: Array[Ring] = []
## 尚未落水的水珠。
var beads: Array[Drop] = []
## 未破裂的气泡，数量由小水泡批次限定。
var air: Array[Bubble] = []
## 水线上漂移的气泡使用同一批次。
var froth: MultiMesh
## 相同材质下一次画出的所有波包。
var waves: MultiMesh
## 写入扰动视口的全部批次，包括鱼尾、雨点、指尖和水黾，任一活动时都需刷新。
var impulses: Array[MultiMesh] = []
## 初帧也需要清空一次，不能把上次水波留在静水上。
var disturbed_last_frame := true
## 浮叶与演员的轨迹接触。
var shades: MultiMesh
## 尚未回落的薄水膜。
var crests: Array[Crown] = []
## 所有水冠共用一份环面。
var sheets: MultiMesh
## 水珠绘制批次。
var droplets: MultiMesh
## 此帧已有的投影数。
var used := 0
## 当帧最明显的一次暖色反照，XY 是位置，Z 是能量，W 为半径。
var flare := Vector4.ZERO
## 辣椒行的水面热照度。
var ribbon := Vector2.ZERO
## 主火与余烬共用同一个实例池。
var heat: MultiMesh
## 本帧实际燃烧的地块数，未进入战场或暂停观景时为零。
var hot := 0
## 冰菇余霜的剩余时间，秒。
var cold := 0.
## 错时升起的水汽。
var steam: Array[Vapour] = []
## 一次提交的低密度薄雾。
var clouds: MultiMesh
## 阳光和水涡共用的照明批次。
var marks: MultiMesh
## 本帧收集的局部照明实例数。
var lamps := 0
## 上帧局部照明有无有效内容。
var lit := false
## 本地扰动时钟，供旋流和光影统一取样。
var time := 0.
## 上一次冰菇爆开的水面坐标。
var freeze_at := Vector2.ZERO
## 水和浮叶共用的霜层边沿与融冰量。
var frost := Vector4.ZERO
## 局部爆炸影响余霜后的消融速度。
var melt := 1.
## 只属于水花的随机序列。
var dice := RandomNumberGenerator.new()

## [param optics] 提供三个互不重入的视口，所有缓冲只创建一次。
func install(optics: Optics) -> void:
	rig = optics
	dice.seed = 42985
	waves = _pool(rig.impacts,preload("res://shaders/adventure/sunlit_stream/impulse.gdshader"),40 if rig.compact else 68)
	shades = _pool(rig.contacts,preload("res://shaders/adventure/sunlit_stream/contact.gdshader"),SHADOWS)
	var material := rig.material(preload("res://shaders/adventure/sunlit_stream/dew.gdshader")) # 头顶树林在水珠中也有倒影。
	material.set_shader_parameter(&"grove",rig.reflection.get_texture())
	var form := Loom.new() # 可变形的小水珠。
	form.oval(Transform3D.IDENTITY,Vector3.ONE,Color.WHITE,0.,5,7)
	droplets = Loom.batch(rig.view,"Drops",form.mesh(),material,70 if rig.compact else 126)
	droplets.visible_instance_count = 0
	var membrane := rig.material(preload("res://shaders/adventure/sunlit_stream/foam.gdshader")) # 薄膜在主水面之后混合。
	membrane.set_shader_parameter(&"grove",rig.reflection.get_texture())
	membrane.render_priority = 1
	var bead := Loom.new() # 贴近镜头时略微增加轮廓细分。
	bead.oval(Transform3D.IDENTITY,Vector3.ONE,Color.WHITE,0.,7,10)
	froth = Loom.batch(rig.view,"Breath",bead.mesh(),membrane,26 if rig.compact else 44,true)
	froth.visible_instance_count = 0
	var film := rig.material(preload("res://shaders/adventure/sunlit_stream/crown.gdshader")) # 透明水膜画在主水面上。
	film.set_shader_parameter(&"grove",rig.reflection.get_texture())
	film.render_priority = 2
	sheets = Loom.batch(rig.view,"Spray",_crown(),film,11 if rig.compact else 18,true)
	sheets.visible_instance_count = 0
	marks = _pool(rig.traces,preload("res://shaders/adventure/sunlit_stream/trace.gdshader"),80)
	var gas := rig.material(preload("res://shaders/adventure/sunlit_stream/steam.gdshader")) # 水汽在水花之后混合。
	gas.render_priority = 4
	clouds = Loom.batch(rig.view,"Vapour",QuadMesh.new(),gas,39 if rig.compact else 66,true)
	clouds.visible_instance_count = 0
	heat = Fire.batch(rig)

## 在顶点着色器里沿原始圆柱的径向做动态位移。保留足够的周向采样表现液指。
func _crown() -> ArrayMesh:
	var sheet := Loom.new() # 一张水膜。
	var count := 104 if rig.compact else 156 # 十三根液指都从截线上长出，避免顶端细珠悬空。
	for i: int in count+1: # 环向角度。
		var u := float(i)/count # 首尾同一条边。
		var edge := Vector2.from_angle(TAU*u) # 当前截线的方位。
		for j: int in 7: # 截线上的顶点。
			sheet.add(Vector3(edge.x,j/6.,edge.y),Vector2(u,j/6.),Color.WHITE,0.)
	sheet.stitch(count,6)
	for i: int in 25: # 小范围中心的水柱只需少量环向顶点。
		var u := i/24. # 中心轴方位。
		var edge := Vector2.from_angle(TAU*u) # 柱面径向。
		for j: int in 7: # 底部宽、轴处收紧。
			sheet.add(Vector3(edge.x,j/6.,edge.y),Vector2(u,j/6.),Color.WHITE,1.)
	sheet.stitch(24,6)
	for i: int in 14: # 前十三个球面收拢水膜边缘，最后一颗跟随中心回弹。
		sheet.oval(Transform3D.IDENTITY,Vector3.ONE,Color.WHITE,2.+i,4 if rig.compact else 5,7 if rig.compact else 9)
	return sheet.mesh()

## 在 [param point] 加入一次受 [param force] 推动、初始半径 [param start] 的水冠。同物体的邻近入水事件合并到一张膜。
func _lift(point: Vector2, force: float, start: float) -> void:
	for crest: Crown in crests: # 物理接触和泳姿动画可能同时请求。
		if crest.age<.105 and crest.p.distance_squared_to(point)<.051:
			crest.force = maxf(force,crest.force)
			return
	if crests.size()>=sheets.instance_count:
		return
	var film := Crown.new() # 水膜寿命随起跳速度增长。
	film.p = point
	film.origin = start
	film.force = force
	film.life = .317*sqrt(force)
	film.phase = dice.randf()*TAU
	crests.append(film)

## 将 [param shader] 交给 [param target] 下最多 [param count] 个光栅化实例。
func _pool(target: SubViewport, shader: Shader, count: int) -> MultiMesh:
	var batch := MultiMesh.new() # 当前帧只提交有内容的前缀。
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.instance_count = count
	batch.visible_instance_count = 0
	batch.mesh = QuadMesh.new()
	var pass_2d := MultiMeshInstance2D.new() # 合并在同一辅助画布。
	var surface := ShaderMaterial.new() # 无全局状态。
	surface.shader = shader
	pass_2d.multimesh = batch
	pass_2d.material = surface
	target.add_child(pass_2d)
	if target==rig.impacts:
		impulses.append(batch)
	return batch

## 新建与环波共享扰动缓存的指尖批次，返回固定容量的实例池，不占用战斗和飞溅的波纹名额。
func make_wake() -> MultiMesh:
	return _pool(rig.impacts,preload("res://shaders/adventure/sunlit_stream/wake.gdshader"),94 if rig.compact else 144)

## 返回单只水黾的六处弯月面，沿用已有扰动视口。
func make_dimples() -> MultiMesh:
	return _pool(rig.impacts,preload("res://shaders/adventure/sunlit_stream/meniscus.gdshader"),6)

## 每帧写入接触之前清零游标，暂停时保留最后一帧。
func begin() -> void:
	used = 0
	lamps = 0
	hot = 0

## 根据真实火浪 [param fire] 的进度，在 [param p] 对应的世界位置绘制宽为 [param width] 米的火羽。
func burn(fire: JalapenoFireVisual, p: Vector2, width: float) -> void:
	var age := fire._elapsed-fire.wave_delay # 包括倍速和暂停，传播延时不影响结算。
	if age<0. or hot>=heat.instance_count or absf(p.x)>7.5:
		return
	heat.set_instance_transform(hot,Transform3D(Basis.IDENTITY,Vector3(p.x,.0,p.y)))
	heat.set_instance_custom_data(hot,Color(age,width,fire.variation,.0))
	hot += 1

## 一个落水的阳光或水涡。[param point] 为世界落点，[param power] 是亮度或深度，[param vortex] 指示禁种水涡。
func trace(point: Vector2, power: float, vortex: bool) -> void:
	if lamps>=marks.instance_count or absf(point.x)>7.5 or absf(point.y+.5)>6.:
		return
	var diameter := 1.57 if vortex else 1.89 # 与种植格宽同量级的光圈。
	var phase := time*3.+point.y*.5 # 旋向随河面而变化。
	marks.set_instance_transform_2d(lamps,Transform2D(.0,diameter*rig.impact_scale,.0,(point+ORIGIN)*rig.impact_scale))
	marks.set_instance_custom_data(lamps,Color(phase,1.66 if vortex else 1.,power,1. if vortex else 0.))
	lamps += 1

## [param point] 是真实沸腾位置，用 [param power] 控制局部温度，[param amount] 团薄雾各自消散。
func boil(point: Vector2, power: float, amount: int) -> void:
	for i: int in mini(amount,clouds.instance_count-steam.size()): # 限制大范围连续爆炸时的透明叠画。
		var vapor := Vapour.new() # 每团受热的位置和时间都有差异。
		vapor.phase = dice.randf()*TAU
		vapor.power = sqrt(power)*dice.randf_range(.71,1.34)
		vapor.p = point+Vector2.from_angle(vapor.phase)*vapor.power*dice.randf_range(.081,.38)
		vapor.age = -dice.randf_range(.043,.89)
		vapor.life = dice.randf_range(1.23,2.14)
		vapor.bubbles = i%3==0
		steam.append(vapor)

## 从 [param point] 附近浮出 [param amount] 颗气泡，按 [param scale] 区分小鱼换气和大物入水。
func exhale(point: Vector2, amount: int, scale: float = 1.) -> void:
	for i: int in mini(amount,froth.instance_count-air.size()): # 超过预算时保留已可见的气泡。
		var bubble := Bubble.new() # 尺寸最大的一颗先浮出。
		bubble.phase = dice.randf()*TAU
		bubble.radius = scale*(.042 if i==0 else dice.randf_range(.013,.034))
		bubble.life = dice.randf_range(.47,1.16)
		bubble.age = -(.013 if i==0 else dice.randf_range(.08,.217)+(.042-bubble.radius/scale)*9.4)
		bubble.p = point+Vector2.from_angle(bubble.phase)*dice.randf_range(.018,.142)*scale
		air.append(bubble)

## 在 [param delta] 秒中将浮到水面的气泡合批，较大的一颗破开时留下一个小涟漪。
func _breathe(delta: float) -> void:
	var count := 0 # 处于水面上的数量。
	for i: int in range(air.size()-1,-1,-1): # 删除破裂的薄膜。
		var bubble := air[i] # 受轻微侧流影响的泡心。
		bubble.age += delta
		bubble.p += Vector2(.082+.016*sin(bubble.phase),.053*cos(bubble.phase+bubble.age*4.8))*delta
		if bubble.age<0.:
			continue
		if bubble.age>=bubble.life:
			if bubble.radius>.026:
				ripple(bubble.p,.102,.247,bubble.radius)
			air.remove_at(i)
			continue
		froth.set_instance_transform(count,Transform3D(Basis.IDENTITY,Vector3(bubble.p.x,0.,bubble.p.y)))
		froth.set_instance_custom_data(count,Color(bubble.age/bubble.life,bubble.phase,bubble.radius,1.))
		count += 1
	froth.visible_instance_count = count

## 在 [param delta] 秒内让余汽从热源散入光中。后续小气泡带动的波纹不会惊鱼。
func _evaporate(delta: float) -> void:
	var count := 0 # 只提交已经离开水面且还没消散的汽团。
	for i: int in range(steam.size()-1,-1,-1): # 倒序循环以安全删除过期实例。
		var vapor := steam[i] # 单个温度带。
		vapor.age += delta
		if vapor.age<0.:
			continue
		if vapor.age>=vapor.life:
			steam.remove_at(i)
			continue
		if vapor.bubbles:
			vapor.bubbles = false
			ripple(vapor.p,.192,.46,.041)
			exhale(vapor.p,2,.718)
		var t := vapor.age/vapor.life # 汽团归一化时间。
		var size := (.54+.93*t)*vapor.power # 随上升距离展开。
		var alpha := .463*smoothstep(0.,.21,t)*(1.-smoothstep(.26,1.,t)) # 两端都平滑消失。
		var center := Vector3(vapor.p.x+.39*t*t+t*.15*sin(vapor.phase+t*4.),(.061+.79*t)*vapor.power,vapor.p.y+.092*t) # 微风带来的横移。
		clouds.set_instance_transform(count,Transform3D(Basis.from_scale(Vector3.ONE*size),center))
		clouds.set_instance_custom_data(count,Color(t,vapor.phase,alpha,minf(vapor.power,1.)))
		count += 1
	clouds.visible_instance_count = count

## 为 [param point] 下方登记真实接触投影。[param radii] 是米制半径，[param opacity] 是浓度，[param rim] 控制背光水线。
func shade(point: Vector2, radii: Vector2, opacity: float, rim: float = 1.) -> void:
	if used>=SHADOWS or absf(point.x)>7.45 or absf(point.y+.5)>5.94:
		return
	var span := radii*rig.impact_scale*4. # 扩展边界容纳折射弧光。
	shades.set_instance_transform_2d(used,Transform2D(0.,span,0.,(point+ORIGIN)*rig.impact_scale))
	shades.set_instance_custom_data(used,Color(.67,.74,opacity,rim))
	used += 1

## 按 [param angle] 旋转 [param point] 的睡莲投影，半径 [param radius] 与叶片真实轮廓同步，不在切口处描边。
func shade_pad(point: Vector2, radius: float, angle: float) -> void:
	if used>=SHADOWS or absf(point.x)>7.45 or absf(point.y+.5)>5.94:
		return
	var span := radius*rig.impact_scale*4. # 保留水线外侧的微小折射带。
	shades.set_instance_transform_2d(used,Transform2D(0.,span,0.,(point+ORIGIN)*rig.impact_scale))
	shades.set_instance_custom_data(used,Color(cos(angle),sin(angle),.813,2.))
	used += 1

## 新建上限为 [param count] 的穿林雨专用波纹，复用同一扰动缓存，不挤掉战场的破水与脚步。
func make_rain(count: int) -> MultiMesh:
	return _pool(rig.impacts,preload("res://shaders/adventure/sunlit_stream/impulse.gdshader"),count)

## 回弹的细雨只抛出一颗水珠。[param point] 为真实落点，[param leaf] 为真时从浮叶表面起跳。
func rebound(point: Vector2, leaf: bool) -> void:
	if beads.size()>=droplets.instance_count/2:
		return
	var drop := Drop.new() # 复用飞沫池，体积小到二次接水时不再产生多余波。
	drop.p = Vector3(point.x,.061 if leaf else .016,point.y)
	drop.v = Vector3(dice.randf_range(-.081,.197),dice.randf_range(.54,.94),dice.randf_range(-.17,.19))
	drop.radius = dice.randf_range(.006,.012)
	beads.append(drop)

## 在 [param point] 掀起强度 [param force]、波及 [param radius] 米的波包，初始水线 [param start] 米。
## 轻微尾流不反复惊鱼；优先保留大的冲击。
func ripple(point: Vector2, force: float, radius: float, start: float = 0.) -> void:
	if rings.size()>=waves.instance_count:
		var least := 0 # 活跃波中剩余能量最少者。
		for i: int in rings.size(): # 仅池满时选择。
			if rings[i].force*(rings[i].life-rings[i].age)<rings[least].force*(rings[least].life-rings[least].age):
				least = i
		if force<rings[least].force*(1.-rings[least].age/rings[least].life):
			return
		rings.remove_at(least)
	var ring := Ring.new() # 事件只保存传播所需数据。
	ring.p = point
	ring.force = force
	ring.start = start
	ring.size = radius
	ring.life = .37+sqrt(radius)*1.13
	rings.append(ring)
	if force>=.24:
		disturbed.emit(point,force,radius)

## [param point] 的一次冲击同时推动周围水、鱼和漂浮物。用 [param force] 调节强度，[param radius] 调节波及范围，
## [param count] 为水珠数，[param start] 为初始接触环半径。
func splash(point: Vector2, force: float, radius: float, count: int, start: float = 0.) -> void:
	ripple(point,force,radius,start)
	if count>=4:
		splashed.emit(point,force,start<.043 and force<1.3)
	if force>.46 and count>=6:
		_lift(point,force,start)
	for i: int in mini(count,droplets.instance_count-beads.size()): # 过载只限制细珠，不跳过主浪。
		var drop := Drop.new() # 每颗按自己的弹道落水。
		var speed := sqrt(force)*dice.randf_range(.68,2.29) # 喷溅速度。
		var direction := Vector2.from_angle(dice.randf()*TAU) # 围绕接触点分散。
		var base := point+direction*(start+.025) # 起飞位置。
		drop.p = Vector3(base.x,.029,base.y)
		drop.v = Vector3(direction.x*speed,sqrt(force)*dice.randf_range(.88,2.21),direction.y*speed)
		drop.radius = clampf(dice.randf_range(.004,.021)*sqrt(force),.004,.036)
		beads.append(drop)

## 树梢一滴水从 [param height] 米高处落下，向 [param point] 有轻微水平漂移。不单独创建粒子节点。
func drip(point: Vector2, height: float) -> void:
	detach(Vector3(point.x-.063,height,point.y),dice.randf_range(.014,.022),.094)

## 从枝梢的真实 [param center] 释放半径 [param radius] 米的露水，保留 [param horizontal] 米每秒的横向惯性。
func detach(center: Vector3, radius: float, horizontal: float) -> void:
	if beads.size()>=droplets.instance_count:
		return
	var drop := Drop.new() # 与水花统一使用米制弹道。
	drop.p = center
	drop.v = Vector3(horizontal,-.28,.0)
	drop.radius = radius
	drop.dew = true
	beads.append(drop)

## [param point] 的暖色脉冲，按 [param strength] 调节爆炸当帧的闪度；[param lane] 为真时扩展到整行。
func ignite(point: Vector2, strength: float, lane: bool = false) -> void:
	flare = Vector4(point.x,point.y,strength*.89,.64+strength*.38)
	if lane:
		ribbon = Vector2(point.y,1.38)
	else:
		boil(point,strength,10 if strength<2. else 17)
	melt = 3.1

## 霜线从 [param point] 传播到各行，在原反射里凝霜，不改变战斗状态。
func freeze(point: Vector2) -> void:
	freeze_at = point
	melt = 1.
	cold = 4.52

## 各个写入者更新完数量后才决定是否绘制。静止时复用全透明结果，基础水波不依赖此视口。
func _refresh_impulses() -> void:
	var active := false # 任一实际可见的扰动实例均可唤醒视口。
	for batch: MultiMesh in impulses: # 数量为 -1 时整批可见。
		if batch.visible_instance_count!=0:
			active = true
			break
	if active==disturbed_last_frame:
		return
	disturbed_last_frame = active
	rig.impacts.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_ONCE

## 推进 [param delta] 秒弹道并提交当前帧的全部局部扰动。
func advance(delta: float) -> void:
	time += delta
	if hot!=heat.visible_instance_count:
		heat.visible_instance_count = hot
		rig.burning = hot>0
	if lit!=(lamps>0):
		lit = lamps>0
		rig.traces.render_target_update_mode = SubViewport.UPDATE_ALWAYS if lit else SubViewport.UPDATE_DISABLED
		rig.water.set_shader_parameter(&"has_marks",lit)
	marks.visible_instance_count = lamps
	shades.visible_instance_count = used
	if not steam.is_empty():
		_evaporate(delta)
	if not air.is_empty():
		_breathe(delta)
	for i: int in range(crests.size()-1,-1,-1): # 入水到散开只跨十几帧。
		crests[i].age += delta
		if crests[i].age>=crests[i].life:
			crests.remove_at(i)
	for i: int in crests.size(): # 旧水冠回落以后复用同一实例范围。
		var film := crests[i] # 单一接触面。
		var center := Vector3(film.p.x+.076*film.age,0.,film.p.y) # 跟随水流的位移与外圈一致。
		sheets.set_instance_transform(i,Transform3D(Basis.IDENTITY,center))
		sheets.set_instance_custom_data(i,Color(film.age/film.life,film.force,film.origin,film.phase))
	sheets.visible_instance_count = crests.size()
	for i: int in range(beads.size()-1,-1,-1): # 逆序移除回到水面的微粒。
		var drop := beads[i] # 当前水珠。
		drop.p += drop.v*delta
		drop.p.y -= GRAVITY*delta*delta*.5
		drop.v.y -= GRAVITY*delta
		if drop.p.y<=0.:
			if drop.dew:
				var power := smoothstep(.019,.046,drop.radius) # 较大的凝露把水面压得更深。
				splash(Vector2(drop.p.x,drop.p.z),lerpf(.31,.67,power),lerpf(.791,1.59,power),4+roundi(6.*power),.018)
			elif drop.radius>.016:
				ripple(Vector2(drop.p.x,drop.p.z),drop.radius*3.7,.29)
			beads.remove_at(i)
	for i: int in beads.size(): # 提交剩余水珠，离开波面后由重力拉长轮廓。
		var drop := beads[i] # 当前可见实例。
		var size := Vector3(1.,1.+.18*absf(drop.v.y),1.)*drop.radius # 速度相关的长短轴。
		droplets.set_instance_transform(i,Transform3D(Basis.from_scale(size),drop.p))
	droplets.visible_instance_count = beads.size()
	for i: int in range(rings.size()-1,-1,-1): # 在下一次上传前释放消散波。
		var ring := rings[i] # 主波包。
		ring.age += delta
		ring.p.x += .076*delta
		if ring.age>=ring.life:
			rings.remove_at(i)
	for i: int in rings.size(): # 按实际外半径分配光栅面积。
		var ring := rings[i] # 当前传播位置。
		var t := ring.age/ring.life # 归一化时刻。
		var radius := ring.start+ring.size*t*(1.36-.36*t) # 后期传播减慢。
		var pitch := .108+.162*sqrt(ring.size) # 波长随冲击大小增长。
		var bound := radius+pitch*.46 # 为前端的过渡光带预留空间。
		var intensity := ring.force*.24*(1.-t)*(1.-t*.67) # 几何与粘性耗散。
		waves.set_instance_transform_2d(i,Transform2D(0.,2.*bound*rig.impact_scale,0.,(ring.p+ORIGIN)*rig.impact_scale))
		waves.set_instance_custom_data(i,Color(radius/bound,pitch/bound,intensity,.1))
	waves.visible_instance_count = rings.size()
	_refresh_impulses()
	flare.z *= exp(-delta*3.2)
	ribbon.y *= exp(-delta*1.59)
	if cold>0.:
		cold = maxf(0.,cold-delta*melt)
		frost = Vector4(freeze_at.x,freeze_at.y,(4.52-cold)*8.3,smoothstep(0.,2.61,cold))
		rig.water.set_shader_parameter(&"frost",frost)
	rig.water.set_shader_parameter(&"ignition",flare)
	rig.water.set_shader_parameter(&"fireline",ribbon)
