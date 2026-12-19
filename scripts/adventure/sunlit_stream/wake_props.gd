## 溪面上脱手的道具。原生路障与铁桶沿用掉甲节点，其余来自装备自己的分件。只保存仍可见的物件。
extends Node2D

## 与角色手中道具共用原稿和转轴。
const Parts := preload("res://scripts/character/zombie/sunlit_stream/art.gd")
## 借用战场已经存在的水、浮萍与天气。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 投影坐标系和睡莲的漂流速度一致。
const Channel := preload("res://scripts/adventure/sunlit_stream/channel.gd")
## 水下折射与落头、断臂使用同一条世界坐标水线。
const SINK := preload("res://shaders/adventure/sunlit_stream/sink.gdshader")
## 同屏额度只影响小道具。不会丢失攻击或改变本体生命周期。
const LIMIT := 26
## 每件物品保存干重造成的下沉时刻和入水纵截面，不创建额外刚体。
class Flotsam:
	## 只有容器节点持有生命周期。原生护甲对应原本的 ZombieDropBase。
	var root: Node2D
	## 旋转的物件，保留自带的纹理、比例与偏移。
	var hull: Node2D
	## 入水后飞溅幅度、浮力以及淡出时间由材质区别。
	var kind: StringName
	## 水面高度和半径，逻辑像素。
	var line: float
	## 没入水下时侧边缘的高度。
	var radius: float
	## 世界空间速度，像素每秒。
	var v: Vector2
	## 刚刚脱落时的角速度，弧度每秒。
	var spin: float
	## 水平后保留的偏转角，弧度。
	var heel: float
	## 浸水之后浮动的持续秒数，铁桶接近零。
	var buoyancy: float
	## 首次入水前为负，之后只累计此物件的浮沉时间。
	var wet := -1.
	## 各件的相位差避免同一根筏子分开的竹节同步振荡。
	var seed: float
	## 湿边只针对自身的可见纹理。
	var mask := ShaderMaterial.new()
	## 触水后发生的第二次事件已处理，例如瓶塞脱离。
	var opened := false

## 摄像机和水面事件都属于这一场战斗。
var stream: Stream
## 只影响散落方向和信件奇遇，不与波次的随机数混用。
var dice := RandomNumberGenerator.new()
## 由水线统一推进的独立漂浮物。
var pieces: Array[Flotsam] = []
## 当前水波着色器的秒数，暂停时停下。
var seconds := .0

## 与承载它的 [param creek] 同进同出，不访问其他场景。
func install(creek: Stream) -> void:
	stream = creek
	dice.randomize()

## 把世界坐标 [param p] 送到移动的水面相机。
func _project(p: Vector2) -> Vector2:
	return stream.optics.footprint(get_canvas_transform()*p)

## 接管 [param piece] 的原生掉甲轨迹，在 [param level] 处分流浮力。没有符合的外壳则交还通用落水逻辑。
func armor(piece: ZombieDropBase, level: float) -> bool:
	var plate := piece.drop_body.get_child(0) as Sprite2D if piece.drop_body.get_child_count()>0 else null # 区别头、断臂与盔甲。
	if plate==null or plate.name not in [&"Anim_bucket",&"Anim_cone"] or pieces.size()>=LIMIT:
		return false
	var cone := plate.name==&"Anim_cone" # 路障底部先拍水，铁桶带着气泡直落。
	var item := Flotsam.new() # 首帧读取原生骨架刚传来的位置和速度。
	piece.is_active = false
	item.root = piece
	item.hull = piece.drop_body
	item.kind = &"cone" if cone else &"bucket"
	item.line = level
	item.radius = 17. if cone else 20.
	item.v = Vector2(piece.velocity.x-26.,piece.velocity.y-39.)
	item.spin = piece.rotation_speed-.77
	item.heel = -1.12 if cone else -.37
	item.buoyancy = 2.87 if cone else .055
	_enter(item,plate)
	return true

## 给 [param item] 绑定水线。[param art] 是原生盔甲或独立小物件的显示节点。
func _enter(item: Flotsam, art: Sprite2D) -> void:
	item.seed = dice.randf_range(.0,TAU)
	item.mask.shader = SINK
	item.mask.set_shader_parameter(&"line",item.line)
	art.use_parent_material = false
	art.material = item.mask
	pieces.append(item)

## 把 [param kind] 从 [param origin] 抛到水线 [param level]，初速度 [param impulse] 为逻辑像素每秒。
## [param scale_factor] 用来匹配手中尺寸，[param heel] 为最终漂浮角度，[param drift] 控制贴水停留秒数。
func toss(kind: StringName, origin: Vector2, level: float, impulse: Vector2, scale_factor := .85, heel := .0, drift := 3.4) -> void:
	if pieces.size()>=LIMIT or not origin.is_finite():
		return
	var item := Flotsam.new() # 每件物品只占一个可见节点。
	var art: Sprite2D # 贴图与手持版本共享。
	if kind==&"shoe":
		art = Sprite2D.new()
		art.texture = preload("res://assets/reanim/Zombie_outerleg_foot.png")
		add_child(art)
	else:
		art = Parts.piece(self,kind)
	art.global_position = origin
	art.scale *= scale_factor
	item.root = art
	item.hull = art
	item.line = level
	item.kind = kind
	item.v = impulse
	item.spin = dice.randf_range(-2.1,2.1)
	item.heel = heel
	item.buoyancy = drift
	item.radius = clampf(art.get_rect().size.y*art.scale.y*.29,2.1,14.)
	match kind:
		&"bamboo",&"lash":
			item.spin *= .164
			art.rotation = heel*.28
		&"sun_hat",&"bamboo_hat",&"cap":
			item.radius = 5.6
		&"bottle":
			art.rotation = .19
			item.spin = -.54
		&"parasol":
			art.rotation = .28
			item.spin = 4.28
		&"fry":
			art.rotation = -.9
			item.spin = 7.3
	_enter(item,art)

## 以 [param place] 为筏底中心崩开竹节。两根绳圈先松落，一根中梁随后缓慢打转。
func raft(place: Vector2) -> void:
	var p := _project(place) # 水花和逃开的鱼由同一个作用点驱动。
	stream.surface.splash(p,1.23,1.67,20,.31)
	stream.surface.exhale(p,5,1.18)
	for i: int in 5: # 竹节保留筏子装配时的前后差。
		var side := float(i)-2. # 远近方向，中心为零。
		var pin := place+Vector2(sin(i*3.7)*4.,-12.+side*4.2) # 保留原筏竹的水平错位。
		toss(&"bamboo",pin,place.y+side*6.,Vector2(side*17.+dice.randf_range(-18.,18.),-22.-i*9.),.91,side*.071,dice.randf_range(2.3,4.2))
	for side: float in [-1.,1.]: # 松开的绳圈比竹子更快吸水下沉。
		toss(&"lash",place+Vector2(side*37.,-7.),place.y+side*4.,Vector2(side*42.,-83.),.92,side*.8,.39)

## 部件 [param item] 到达水面 [param point] 时只触发一次波纹。瓶中物发生在开塞的一瞬。
func _land(item: Flotsam, point: Vector2) -> void:
	item.wet = .0
	item.v *= Vector2(.58,.0)
	match item.kind:
		&"bucket":
			stream.surface.splash(point,1.03,1.17,15,.14)
			stream.surface.exhale(point,5,1.17)
		&"cone",&"parasol",&"bottle":
			stream.surface.splash(point,.69,1.046,9,.141)
		&"fry":
			stream.surface.splash(point,.52,.82,7,.08)
			stream.drift.skim(point,Vector2.LEFT,1.12)
		&"bamboo",&"lash":
			stream.surface.ripple(point,.28,.71,.18)
		&"bobber",&"paper",&"letter",&"rolled",&"cork":
			stream.surface.ripple(point,.142,.52,.056)
		_:
			stream.surface.splash(point,.44,.85,6,.096)

## 重物翻身时放出最后一口气，浅瓶则打开。只有极少数 [param item] 会在 [param point] 触发本局唯一的湿情书。
func _unseal(item: Flotsam, point: Vector2) -> void:
	item.opened = true
	match item.kind:
		&"bucket":
			stream.surface.exhale(point+Vector2(.094,.044),4,.72)
		&"bottle":
			var p := item.hull.global_position # 瓶塞和纸页从同一只瓶口出发。
			p.x -= 31.
			toss(&"cork",p,item.line-4.,Vector2(-83.,-93.),.68,.89,5.7)
			toss(&"rolled",p,item.line+5.,Vector2(-41.,-41.),.64,.38,4.2)
			toss(&"paper",p,item.line-3.,Vector2(-68.,-51.),.69,-.67,4.8)
			if not stream.drift.has_letter and dice.randf()<.071:
				stream.drift.letter(_project(Vector2(p.x-33.,item.line+14.)))
			else:
				toss(&"letter",p,item.line+12.,Vector2(-102.,-63.),.72,-.24,6.4)
		&"parasol":
			stream.surface.splash(point,.82,1.11,12,.19)

## [param delta] 为本帧实际战斗秒数，倒序移除物件，刚脱出的信纸从下一帧开始更新。
func advance(delta: float) -> void:
	seconds += delta
	for i: int in range(pieces.size()-1,-1,-1): # 先完成新事件，避免下标随回收变化。
		var item := pieces[i] # 场景退出时原生部件可能已先行离树。
		if not is_instance_valid(item.root) or not item.root.is_inside_tree() or not is_instance_valid(item.hull):
			pieces.remove_at(i)
			continue
		if item.wet<.0:
			_fall(item,delta)
		else:
			_float(item,delta)
		if item.wet>item.buoyancy+1.18:
			item.root.queue_free()
			pieces.remove_at(i)
			continue
		item.mask.set_shader_parameter(&"seconds",seconds)
		item.mask.set_shader_parameter(&"evening",stream.optics.sky.y)

## [param item] 脱手后保留角动量。用 [param delta] 秒内的抛物线首次与水面相交作为入水时刻。
func _fall(item: Flotsam, delta: float) -> void:
	var p := item.hull.global_position+item.v*delta+Vector2(.0,250.*delta*delta) # 原版掉甲重力为每平方秒 500 像素。
	item.v.y += 500.*delta
	item.hull.rotation += item.spin*delta
	if item.v.y>=0. and p.y>=item.line-item.radius:
		p.y = item.line-item.radius
		_land(item,_project(Vector2(p.x,item.line)))
	item.hull.global_position = p

## [param item] 浮力衰减后的纵向下沉独立于水平流速。[param delta] 用于阻尼，避免不同帧率改变搁浅时间。
func _float(item: Flotsam, delta: float) -> void:
	item.wet += delta
	var t := item.wet # 入水后的秒数。
	var p := item.hull.global_position # 实际漂浮位置。
	var drag := exp(-2.11*delta) # 水阻随时间指数衰减。
	var current := Channel.SPEED+2.17*sin(t*1.29+item.seed) # 漂流瓶靠近叶影时略微转向。
	item.v.x = lerpf(current,item.v.x,drag)
	p.x += delta*item.v.x
	var point := _project(Vector2(p.x,item.line)) # 只给水面作用一次，不随下沉深度挪动水花。
	if not item.opened and t>=.144:
		_unseal(item,point)
	var dive := maxf(.0,t-item.buoyancy) # 吸水或装满水之后开始下沉。
	var settle := exp(-3.9*t)*cos(11.1*t) # 最初的下压和一次回弹。
	var trim := .22 if item.kind in [&"paper",&"rolled",&"letter",&"bamboo"] else .46 # 纸页平卧在水膜上。
	p.y = item.line-item.radius*(trim+(1.-trim)*settle)+sin(t*4.3+item.seed)*1.32+minf(52.,dive*(20.+38.*dive))
	if item.kind==&"fry":
		p.x -= 93.*delta
		p.y += 1.66*sin(t*24.)
	item.hull.global_position = p
	item.hull.rotation = lerp_angle(item.hull.rotation,item.heel+.13*sin(t*2.61+item.seed)+dive*.42,1.-exp(-delta*3.7))
	var wetness := 1.-smoothstep(.0,.93,dive) # 水面阴影和边缘一同褪去。
	item.root.modulate.a = wetness*(1.-.23*smoothstep(1.,3.21,t))
	if wetness>.1:
		var width := .45 if item.kind==&"bamboo" else .074+item.radius*.008 # 竹竿用较长的投影。
		stream.surface.shade(point,Vector2(width,width*.47),.42*wetness,.58)
		if item.kind in [&"cone",&"bucket",&"parasol",&"bottle"]:
			stream.drift.anchor(point,width*.84)
