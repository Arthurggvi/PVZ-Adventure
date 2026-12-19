## 少量真实接触采样：沿 V10 同一吸积盘投影出生，只有掠过精灵不透明像素时才附着。
extends Node2D
const CAP := 24 # 本场额外近镜样本上限，不替代原光痕池。
const CONTACT_CAP := 26 # 同时附着的余烬数。
const STEP := 1.0/24.0 # 固定接触采样间隔。
var _orbit: Image # 已有数学透镜表的一次 CPU 读取；无逐帧读回。
var _rng := RandomNumberGenerator.new() # 视觉随机独立。
var _particles: Array[Dictionary] = [] # 轨道样本。
var _contacts: Array[Dictionary] = [] # 精灵局部锚点。
var _glow: GradientTexture2D # 32 像素共享点扩散函数。
var _pending := 0.0 # 采样累计时间。
var _clock := 0.0 # 与导演共用的盘面角时钟。
var _low := false # 低档减少额外探针。
var hits := 0 # 实际附着/反弹验收计数。
## 默认空；不改变原生像素接触，只分开测量首次底图观察与后续查询。
var _profile: Node

## 单次同步余烬采样步的近场候选快照。只保留整数身份及真实脚点，不跨帧持有角色。
class ContactCandidates:
	## 按权威演员登记顺序保存有效身份，保持首次命中的原有优先级。
	var ids := PackedInt64Array()
	## 与 ids 一一对应的粗筛中心。
	var centers := PackedVector2Array()
	## 有实际候选查询时才建立快照。
	var built: bool = false

	## [param actors] 为本场真实登记表；同步采样期间不推进演员或战斗回调。
	func gather(actors: Dictionary) -> void:
		if built:
			return
		built = true
		for id: int in actors: # 无效或退场者与原粗筛规则一致。
			var actor := instance_from_id(id) as Character000Base # 不保存角色强引用。
			if not is_instance_valid(actor) or actor.is_death or not actor.is_inside_tree():
				continue
			ids.append(id)
			centers.append(actor.global_position - Vector2(0,34))

## [param lens] V10 已导入的轨道透镜表；[param glow] 局部反馈共用纹理。
func configure(lens: Texture2D, glow: GradientTexture2D, low: bool) -> void:
	var started: int = Time.get_ticks_usec() if _profile != null else 0 # 独立记录已有透镜CPU读回及解压。
	_orbit = lens.get_image()
	if _orbit.is_compressed():
		_orbit.decompress()
	if _profile != null: _profile.call("record", &"ember_orbit_init", Time.get_ticks_usec() - started, 16, 5)
	_glow = glow
	_low = low
	_rng.seed = 17821
	for i in range(CAP if not low else 15): # 初始错开相位，不一次性填满视野。
		_particles.append({})
		_spawn(i,false,true)

## [param i] 有界粒子编号；[param burst] 回火时从活跃高温扇区出生。
func _spawn(i: int, burst: bool, initial: bool = false) -> void:
	var life := _rng.randf_range(1.4,2.7) # 游戏秒。
	_particles[i] = {"r":_rng.randf_range(18.0,31.0),"phase":(-PI*.5+_rng.randf_range(-.4,.4) if burst else _rng.randf()*TAU),"lift":_rng.randf_range(4.7,9.0),"radial":_rng.randf_range(.9,4.1),"life":life,"age":_rng.randf()*life if initial else 0.0,"previous":Vector2.INF,"position":Vector2.INF,"visible":false,"size":_rng.randf_range(1.2,2.6)}

## 同 V10 轨道透镜表的 RGBA 两组 16 位有符号坐标。
func _lens(r: float, a: float) -> Vector2:
	var size := _orbit.get_size() # 实际数学图尺寸。
	var x := clampi(int(fposmod((a+PI)/TAU,1.0)*size.x),0,size.x-1)
	var y := clampi(int(clampf((r-6.0)/36.0,0.0,.999)*size.y),0,size.y-1)
	var c := _orbit.get_pixel(x,y) # 只读 CPU 副本。
	return (Vector2(roundf(c.r*255.0)*256.0+roundf(c.g*255.0),roundf(c.b*255.0)*256.0+roundf(c.a*255.0))/65535.0*2.0-Vector2.ONE)*960.0

## [param p] 以盘面投影计算真实掠射样本；返回 XY 与近景权重。
func _project(p: Dictionary) -> Vector3:
	var q: float = clampf(p.age/p.life,0.0,1.0) # 生命周期。
	var z: float = p.lift*smoothstep(0.0,1.0,q) # 抬升高度。
	var r: float = p.r+p.radial*q*q # 径向扩散。
	var omega: float = .34+2.4*pow(7.0/p.r,1.35) # 与主盘角速度公式一致。
	var a: float = p.phase+omega*p.age*(1.0-.36*p.radial*q/maxf(6.0,r)) # 公转相位。
	var d: float = 39.0+r*.9702957*sin(a)-z*.2419219 # 透视距离。
	if d<3.0:
		return Vector3.INF
	var v := 637.5*Vector2(r*cos(a),r*.2419219*sin(a)+z*.9702957)/d # 倾角投影。
	var point := Vector2(556.8,206.4)+Vector2(.8910065*v.x-.4539905*v.y,-.4539905*v.x-.8910065*v.y)+_lens(r,a)*exp(-z/2.8)
	var world := point*(1500.0/960.0)-Vector2(200,0) # 与实际战场一致。
	var front := smoothstep(1.65,4.45,z)*smoothstep(25.0,35.0,60.0-d)
	return Vector3(world.x,world.y,front)

## [param old] 至 [param point] 是实际余烬短段；[param actors] 为场内登记表。
## [param candidates] 只在当前同步采样步复用粗筛中心，真实精灵透明度仍逐点检查。
func _collide(old: Vector2, point: Vector2, actors: Dictionary, candidates: ContactCandidates) -> bool:
	if _contacts.size()>=CONTACT_CAP or old.distance_to(point)>140.0:
		return false
	var middle := (old+point)*.5 # 运动段粗筛中心。
	var checked := 0 # 近处精灵透明测试预算。
	candidates.gather(actors)
	var samples := PackedVector2Array([old.lerp(point,.25),old.lerp(point,.55),old.lerp(point,.85),old.lerp(point,1.0)]) # 原四个世界采样点。
	for index: int in candidates.ids.size(): # 复用本步中心，不再逐粒子读取全体节点位置。
		if middle.distance_squared_to(candidates.centers[index])>115.0*115.0:
			continue
		var id: int = candidates.ids[index] # 原登记身份，仅近处才解析节点。
		var actor := instance_from_id(id) as Character000Base # 当前同步步内仍需核对生命周期。
		if not is_instance_valid(actor) or actor.is_death or not actor.is_inside_tree():
			continue
		for identity: int in actors[id].parts: # 演员材质登记表存实例ID，而非Sprite2D引用。
			var part := instance_from_id(identity) as Sprite2D # 护甲脱落的旧裁片安全返回null。
			if not is_instance_valid(part) or not part.is_visible_in_tree() or part.self_modulate.a<.5:
				continue
			var bounds: Rect2 = part.get_rect() # 同一同步段复用原裁片边界，四点仍用原生转换。
			for world: Vector2 in samples: # 保留原采样顺序及数量。
				var local: Vector2 = part.to_local(world) # 动画局部锚点。
				if not bounds.has_point(local):
					continue
				checked += 1
				if checked>12:
					return false
				var alpha_started: int = Time.get_ticks_usec() if _profile != null else 0 # 只计真实原生透明判断。
				var opaque: bool = part.is_pixel_opaque(local) # 恰好调用一次，保留原有精确像素与翻转坐标规则。
				if _profile != null: _profile.call("alpha", part.texture, Time.get_ticks_usec() - alpha_started)
				if not opaque:
					continue
				var label: String = String(part.name).to_lower() # 命中后只规范化一次裁片名。
				var metal: bool = actor is Zombie000Base and (actor as Zombie000Base).iron_type != Zombie000Base.IronType.Null and (label.contains("bucket") or label.contains("door") or label.contains("armor") or label.contains("helmet"))
				var impact: Vector2 = part.to_global(local) # 接触瞬间位置。
				_contacts.append({"id":part.get_instance_id(),"local":local,"world":impact,"velocity":Vector2(_rng.randf_range(20,65),_rng.randf_range(-72,-24)),"age":0.0,"life":_rng.randf_range(.7,1.35) if not metal else .38,"metal":metal})
				hits+=1
				return true
	return false

## [param speed] V10 同一速度增益；[param density] 同一爆闪密度增益。
func advance(delta: float, speed: float, density: float, actors: Dictionary) -> void:
	if _orbit==null or _glow==null:
		return
	_clock += delta*speed
	for i in range(_contacts.size()-1,-1,-1): # 火星本体冷却；光痕仍由 V10 缓冲负责。
		var c: Dictionary = _contacts[i]
		c.age += delta
		if c.age>=c.life:
			_contacts.remove_at(i)
	_pending += delta
	if _pending>=STEP:
		var step_started: int = Time.get_ticks_usec() if _profile != null else 0 # 包含投影、候选粗筛与真实alpha子调用。
		var dt := minf(_pending,.10) # 低帧率避免跨越过远。
		_pending = 0.0
		var candidates := ContactCandidates.new() # 仅本次24Hz同步检测步存在，下一步重新读取真实演员。
		for i in range(_particles.size()): # 有界的近景接触子集。
			var p: Dictionary = _particles[i]
			p.age += dt*speed
			if p.age>=p.life:
				_spawn(i,density>1.5)
				continue
			var projected := _project(p) # 真实投影坐标。
			p.visible = projected.is_finite() and projected.z>.56 and p.age>.15 and p.age<p.life*.88
			if not p.visible:
				p.previous = Vector2.INF
				continue
			var point := Vector2(projected.x,projected.y) # 世界点。
			p.position = point
			if p.previous.is_finite() and _collide(p.previous,point,actors,candidates):
				_spawn(i,density>1.5)
			else:
				p.previous = point
		if _profile != null: _profile.call("record", &"ember_step", Time.get_ticks_usec() - step_started, 8, 5)
	queue_redraw()

func _draw() -> void:
	if _glow==null:
		return
	for p in _particles: # 只补少量近镜接触探针，点状而非新拖尾。
		if p.visible and p.position.is_finite():
			var point: Vector2 = to_local(p.position)
			var radius: float = p.size
			draw_texture_rect(_glow,Rect2(point-Vector2.ONE*radius*2.0,Vector2.ONE*radius*4.0),false,Color(1,.58,.20,.58))
	for c in _contacts: # 已碰到身体的局部高温核。
		var part := instance_from_id(c.id) as Sprite2D # 角色退场自动取消附着。
		var point: Vector2 = c.world # 铁器反弹与身体锚点互斥。
		if c.metal:
			point += c.velocity*c.age+Vector2(0,c.age*c.age*130.0)
		elif is_instance_valid(part) and part.is_visible_in_tree():
			point = part.to_global(c.local)
		else:
			continue
		var q: float = c.age/c.life # 冷却从白热到暗红。
		var pos := to_local(point)
		var r := lerpf(3.6,1.0,q)
		draw_texture_rect(_glow,Rect2(pos-Vector2.ONE*r*2.0,Vector2.ONE*r*4.0),false,Color(1.0,lerpf(.83,.18,q),lerpf(.36,.025,q),pow(1.0-q,.75)))
		draw_circle(pos,maxf(.6,r*.32),Color(1.0,lerpf(.96,.30,q),lerpf(.75,.03,q),1.0-q),true,-1.0,true)

func reset() -> void:
	_contacts.clear()
	_pending = 0.0
	for i in range(_particles.size()): # 阶段切换重置，既有池容量不变。
		_spawn(i,false,true)
	queue_redraw()
