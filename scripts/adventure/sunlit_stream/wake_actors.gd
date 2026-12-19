## 接住原生泳圈、旗子和林溪角色的水面动作。战斗组件只发事件，不依赖本关的相机、天气或美术资源。
extends Node2D

## 水面相机和独立碰撞事件。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 装备离手后由碎片层接管。
const Props := preload("res://scripts/adventure/sunlit_stream/wake_props.gd")
## 五位水客沿用项目的普通僵尸骨架。
const Swimmer := preload("res://scripts/character/zombie/sunlit_stream/swimmer.gd")
## 水下姿势不修改潜水者的实际攻击和受击状态。
const Diver := preload("res://scripts/adventure/sunlit_stream/underwater.gd")
## 按注册表辨认入水物种，正式阶段不会改变玩家其他地图的僵尸。
const Species := CharacterRegistry.ZombieType

## 只为当前在水中的个体记录一点湿度与摆动惯性。
class Trim:
	## 浮具根节点，内部仍然是原生动画控制的精灵。
	var tube: Node2D
	## 仅旗手持有完整旗杆和受风的旗面。
	var flag: Node2D
	## 雨天浸透时旗布的反光。
	var cloth: Sprite2D
	## 潜水者露在水面之下的姿态。
	var below: Diver
	## 进入水面的战斗时间，单位秒。
	var time := .0
	## 下一次挑起旗面或轻点水面的秒数。
	var next := .0
	## 上一次抖落水滴的时间。
	var flap := -11.
	## 泳圈受挤时的摆幅，由受击或近距离游动带来。
	var kick := .0
	## 下次允许响应相邻泳圈挤碰的秒数。
	var quiet := 0.
	## 错开不同个体的小动作。
	var phase := 0.
	## 本轮横移的上一个世界坐标，单位像素。
	var last: Vector2
	## 当前帧的同一行泳圈接触，下一帧先清除。
	var touching := false

## 本场战斗的溪面。
var stream: Stream
## 回收装备不依赖角色继续存活。
var props := Props.new()
## 水上的姿态只在进入水面至离水期间保留。
var present: Dictionary[int,Trim] = {}
## 将相邻泳圈在 61 像素宽的行内分桶。每个桶只留最靠后的一只，拥挤时不求全对。
var neighbors: Dictionary[Vector2i,Trim] = {}
## 只改变表现层，避免同一组僵尸同步抖旗。
var dice := RandomNumberGenerator.new()
## 触水声的间隔与帧率无关。
var sound_at := .0
## 战斗时间，单位秒。
var clock := .0

## 在 [param creek] 里安装本局的挂件。
func install(creek: Stream) -> void:
	stream = creek
	dice.randomize()
	props.name = "Flotsam"
	add_child(props)
	props.install(creek)

## [param actor] 刚生成时绑定一次。使用 [param rows] 的稳定行表，选卡预览不会接入关卡监听。
func register(actor: Zombie000Base, rows: Array[Array]) -> void:
	if actor is Swimmer:
		actor.rows = rows
		actor.costume.illuminate(stream.optics.view.get_texture())
		actor.contact.connect(_contact.bind(actor))

## 首次入水时只找到 [param actor] 已存在的部件。运动时直接读写这些引用。
func arrive(actor: Zombie000Base) -> void:
	if not actor is Zombie001Norm and not actor is Zombie012Snorkle:
		return
	var trim := Trim.new() # 节拍在本次入水前不会生效。
	trim.next = dice.randf_range(.63,1.7)
	trim.phase = dice.randf_range(.0,TAU)
	trim.last = actor.shadow.global_position
	trim.kick = .92
	if actor is Zombie012Snorkle:
		trim.below = Diver.new()
		add_child(trim.below)
		trim.below.install(stream.optics.view.get_texture())
	else:
		trim.tube = actor.get_node_or_null(^"Body/BodyCorrect/Zombie_duckytube") as Node2D
		if actor.zombie_type==Species.Z002Flag:
			trim.flag = actor.get_node_or_null(^"Body/BodyCorrect/Zombie_flag") as Node2D
			trim.cloth = actor.get_node_or_null(^"Body/BodyCorrect/Zombie_flag/Zombie_flag") as Sprite2D
	present[actor.get_instance_id()] = trim

## 在 [param identity] 死亡、离水或重置时解除表现，不占用下一次入水状态。
func leave(identity: int) -> void:
	var trim := present.get(identity) as Trim # 同帧销毁时允许释放多次。
	if trim==null:
		return
	if is_instance_valid(trim.below):
		trim.below.queue_free()
	for gear: Node2D in [trim.tube,trim.flag]: # 不能把父节点的附加倾角留给原生落水动画。
		if is_instance_valid(gear):
			gear.transform = Transform2D.IDENTITY
	if is_instance_valid(trim.cloth):
		trim.cloth.self_modulate = Color.WHITE
	present.erase(identity)

## 让 [param identity] 的外圈在受击时下压，状态与动画上的闪白分开。
func bump(identity: int) -> void:
	if present.has(identity):
		present[identity].kick = minf(1.,present[identity].kick+.53)

## [param delta] 为经过暂停控制的实际秒数。装备物理跟随局内倍速。
func begin(delta: float) -> void:
	var step := delta*Engine.time_scale # 运动和棋盘、护甲动画同速。
	clock += step
	neighbors.clear()
	if not props.pieces.is_empty():
		props.advance(step)

## 以 [param p] 为水面横向和纵深坐标，[param scene] 为屏幕投影，返回高度 [param height] 处的世界三维点。
func _raised(p: Vector2, scene: Vector2, height: float) -> Vector3:
	var base := stream.optics.footprint(scene) if height>.0 else p # 保持落珠的起点与旗面位置重合。
	var eye := stream.optics.camera.position # 取与水面相交的同一条射线。
	return Vector3(base.x,.0,base.y).lerp(eye,height/maxf(eye.y,.27))

## 当前 [param actor] 在水面 [param p] 的一帧反应，[param delta] 为实际秒数。
func swim(actor: Zombie000Base, p: Vector2, delta: float) -> void:
	var trim := present.get(actor.get_instance_id()) as Trim # 未装饰的其他物种保留通用水花。
	if trim==null:
		return
	var step := delta*Engine.time_scale # 保持角色倍速与浮具一致。
	trim.time += step
	var pos := actor.shadow.global_position # 受击漂移和位移都按实际行走距离算。
	var slip := (pos-trim.last).length() # 单帧行程，避免慢速时过量推开浮萍。
	trim.last = pos
	if actor is Swimmer:
		actor.rain = stream.weather.rain
		if actor.zombie_type==Species.Z068Punter and not actor.broken:
			_raft(trim,p,slip)
		elif actor.zombie_type==Species.Z067Angler:
			_kick(trim,p,actor)
	if trim.below!=null:
		var down := actor.curr_be_attack_status==Zombie000Base.E_BeAttackStatusZombie.IsDownPool # 仅水下有影。
		trim.below.visible = down
		if down:
			var shine := stream.fireflies.reveal(p) # 罐中萤火照亮邻近的潜泳者。
			trim.below.global_position = pos+Vector2(0.,actor.swim_box_component.waterline_offset)
			trim.below.pose(trim.time,stream.weather.shade,stream.weather.blue,shine,actor.is_hypno)
			if slip>.0:
				stream.drift.skim(p,Vector2.LEFT,minf(.61,slip*.19))
		return
	if is_instance_valid(trim.flag):
		_flag(trim,p,pos)
	if is_instance_valid(trim.tube) and trim.tube.visible:
		_rock(trim,p,actor.lane,step)

## [param trim] 的浮圈绕腹部滚动，同一条 [param lane] 内挤到邻居时短暂压扁。[param p] 为水面位置，[param delta] 为游戏秒数。
func _rock(trim: Trim, p: Vector2, lane: int, delta: float) -> void:
	var key := Vector2i(floori(trim.last.x/61.),lane) # 只检测同一行邻桶。
	var together := false # 靠在一起时只在首次接触发声。
	for column: int in range(key.x-1,key.x+2): # 棋盘最多跨一个相邻桶。
		var other := neighbors.get(Vector2i(column,lane)) as Trim # 已访问的同一行伙伴。
		if other==null or absf(other.last.x-trim.last.x)>54.:
			continue
		together = true
		if not trim.touching and trim.time>trim.quiet and other.time>other.quiet and delta>0.:
			trim.quiet = trim.time+2.7
			other.quiet = other.time+2.7
			trim.kick = 1.
			other.kick = .92
			stream.surface.ripple(p,.264,.67,.18)
			if sound_at<clock and dice.randf()<.53:
				stream.score.squeak(p)
				sound_at = clock+5.6
		break
	trim.touching = together
	neighbors[key] = trim
	var pivot := Vector2(43.,73.) # 父层以脚为原点，回转中心需落在泳圈上。
	var swing := sin(trim.phase+trim.time*3.72) # 无受击时只轻轻晃动。
	trim.kick *= exp(-5.2*delta)
	var turn := .035*swing+trim.kick*.094 # 橡胶回弹的最大角度，弧度。
	var squash := Vector2(1.+.036*trim.kick,1.-.11*trim.kick) # 保持气量的近似。
	trim.tube.rotation = turn
	trim.tube.scale = squash
	trim.tube.position = pivot-(pivot*squash).rotated(turn)+Vector2(.0,.86*swing+trim.kick*2.1)

## [param trim] 握住的旗杆以手心为转轴。由 [param pos] 与 [param p] 求旗角真实抛出的水滴。
func _flag(trim: Trim, p: Vector2, pos: Vector2) -> void:
	if not is_instance_valid(trim.cloth) or not trim.cloth.is_visible_in_tree():
		return
	if trim.time>=trim.next:
		trim.flap = trim.time
		trim.next = trim.time+dice.randf_range(5.7,9.3)
		var corner := trim.cloth.to_global(Vector2(15.,-4.)) # 旗尖附近沿旗杆的局部偏移。
		var height := clampf((pos.y-corner.y)*.009,.15,1.1) # 水上高度，米。
		var start := _raised(p,get_canvas_transform()*corner,height) # 布随风扬起时同时甩出两滴。
		stream.surface.detach(start,.024,.24)
		stream.surface.detach(start+Vector3(-.037,.069,.0),.014,-.13)
	var time := trim.time-trim.flap # 蓄水后先低垂，再扬起。
	var rain := maxf(stream.weather.rain,.81*(1.-smoothstep(.0,1.41,trim.time))) # 第一次接水的湿痕最明显。
	var pull := .131*exp(-time*4.1)*sin(time*16.3) # 松开的布边有一次阻尼回摆。
	var tilt := -.057*rain+.032*sin(trim.time*2.93+trim.phase)+pull # 控制握杆角度。
	var palm := Vector2(1.,52.) # 旗手现有动画中的手心。
	trim.flag.rotation = tilt
	trim.flag.position = palm-palm.rotated(tilt)
	trim.cloth.self_modulate = Color.WHITE.lerp(Color("aec4cc"),.31*rain+.22*exp(-time*1.83))

## [param trim] 的竹筏在 [param p] 滑动 [param slip] 像素时分出两股尾迹，停止时不凭空冒泡。
func _raft(trim: Trim, p: Vector2, slip: float) -> void:
	if slip<=.04 or trim.time<trim.next:
		return
	trim.next = trim.time+.34
	for side: float in [-1.,1.]: # 竹筏偏宽，每侧各一个细浪。
		var trail := p+Vector2(.37,side*.123) # 近景水面坐标，米。
		stream.surface.ripple(trail,.197,.61,.076)
		stream.drift.skim(trail,Vector2.LEFT,.59)

## [param actor] 的脚尖到最低点才从 [param p] 扰动一小片水。[param trim] 保存下一次踢水时刻。
func _kick(trim: Trim, p: Vector2, actor: Swimmer) -> void:
	if trim.time<trim.next or sin(actor.age*2.2)<.952 or actor.is_hard_controlled():
		return
	trim.next = trim.time+2.37
	stream.surface.splash(p+Vector2(-.317,.039),.231,.479,3,.042)

## [param actor] 从 [param origin] 发出的 [param kind] 事件。只有脱手的物件使用初速度 [param impulse]，碰撞位置取实际关节。
func _contact(kind: StringName, origin: Vector2, impulse: Vector2, actor: Swimmer) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree() or not is_instance_valid(actor.shadow) or stream.shot!=Stream.Shot.LIVE:
		return
	var level := actor.shadow.to_global(Vector2(.0,actor.swim_box_component.waterline_offset)).y # 沿用当前行真实水线。
	var place := Vector2(origin.x,level) # 同行只影响触水点，不会把高举的帽檐投进上一行。
	var p := stream.optics.footprint(get_canvas_transform()*place) # 水面平面坐标，米。
	match kind:
		&"bob":
			stream.surface.ripple(p,.19,.43,.036)
			stream.surface.rebound(p,false)
		&"yank":
			stream.surface.splash(p,.52,.88,7,.069)
			stream.drift.skim(p,Vector2.RIGHT,.91)
		&"fry",&"shoe":
			props.toss(kind,origin,level,impulse,.67,-.2,.31 if kind==&"fry" else 1.86)
		&"pole":
			stream.surface.splash(p,.38,.682,4,.038)
			stream.surface.exhale(p,2,.66)
		&"lift":
			stream.surface.ripple(p,.28,.63,.049)
			stream.surface.drip(p,.125)
		&"brace":
			stream.surface.ripple(p,.26,.648,.183)
		&"wash":
			props.toss(&"parasol",origin,level,Vector2(-57.,-47.),.816,PI-.24,3.11)
			var start := _raised(p,get_canvas_transform()*origin,.78) # 伞翻过去时水珠先倒进怀里。
			for i: int in 8: # 无需独立粒子系统，跟随本场的雨滴水面。
				var sign_x := float(i)-3.5 # 让水珠落在伞缘不同处。
				stream.surface.detach(start+Vector3(.027*sign_x,.013*i,.0),.023,.21-.047*sign_x)
		&"flies":
			stream.fireflies.escape(stream.optics.footprint(get_canvas_transform()*origin))
			stream.surface.ripple(p,.268,.69,.086)
			stream.surface.exhale(p,2,.61)
		&"raft":
			props.raft(place)
		&"sun_hat",&"bamboo_hat",&"cap":
			props.toss(kind,origin,level,impulse,.79,.18,4.3)
		&"shaft":
			props.toss(&"bamboo",origin,level-4.,impulse,.72,-.269,3.9)
		&"torn":
			props.toss(kind,origin,level,impulse,.92,-.44,3.47)
		&"float":
			props.toss(&"bobber",origin,level,Vector2(12.,-31.),.57,.62,4.39)
		&"bottle":
			props.toss(kind,origin,level,impulse,.84,-.23,6.7)
