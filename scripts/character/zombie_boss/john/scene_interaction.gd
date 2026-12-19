## 约翰四招的局部环境交互；只读原动作、接触点和事件表，不改身体、镜头或战斗状态。
extends RefCounted
## 已批准的电浆紫、白热芯和稀疏余烬琥珀色。
const VIOLET := Color(0.73, 0.14, 1.0)
## 冲击与自击雷的白热内核色。
const WHITE := Color(1.0, 0.89, 1.0)
## 践踏余烬在地面留下的暖色反射。
const AMBER := Color(1.0, 0.61, 0.15)
## 与 barrage_overload 的原事件目标索引保持一致。
const STRIKE_TARGETS := ["ltank", "rtank", "lshoulder", "rshoulder"]
## 与原 earthbreaker_eruption.CENTER 相同的实际熔炉透镜世界位置。
const LENS_CENTER := Vector2(670.0, 322.5)
## 角色表现根的实例身份；不强持有跨场景节点。
var _owner_id := 0
## 仅弱引用当前场景已有导演。
var _director_ref: WeakRef
## 本帧最多四个真实世界源，与乔使用不同 owner 租约。
var _sources: Array[Vector4] = []
## 本帧环境主色，已有约翰紫光通道仍独立保留。
var _color := VIOLET
## 本帧局部压力；只进入既有共享材质的微形变通道。
var _strain := 0.0

## [param owner] 为既有表现根，[param director] 为其所在战斗的熔炉导演。
func bind(owner: Node2D, director: Node) -> void:
	release()
	if not is_instance_valid(owner) or not is_instance_valid(director) or not director.has_method("set_skill_lights"):
		return
	_owner_id = owner.get_instance_id()
	_director_ref = weakref(director)

## [param action]、[param time] 沿用动作名与物理秒数；[param feet]、[param light] 已是世界坐标。
## [param fx] 只读当前原生特效；[param anchors] 是扩展招式同帧的局部身体锚点。
func apply(action: StringName, time: float, feet: Vector4, light: Vector4, fx: Node2D, anchors: Dictionary = {}) -> void:
	var owner := instance_from_id(_owner_id) as Node2D if _owner_id != 0 else null # 当前真实表现根。
	var director := _director_ref.get_ref() as Node if _director_ref != null else null # 当前场景租约入口。
	if not is_instance_valid(owner) or not is_instance_valid(director):
		release(); return
	_sources.clear(); _strain = 0.0; _color = VIOLET
	if is_instance_valid(fx):
		match action:
			&"stomp": _stomp(feet, light, fx)
			&"stellar": _stellar(owner, light, fx)
			&"earthbreaker": _earthbreaker(owner, time, light, fx, anchors)
			&"barrage": _barrage(owner, time, feet, fx, anchors)
	director.call("set_skill_lights", _owner_id, _sources, _strain, _color)

## [param feet] 是实际双脚接触点；[param light]、[param fx] 复用原始蓄力与 5.1 事件坐标。
func _stomp(feet: Vector4, light: Vector4, fx: Node2D) -> void:
	var age: float = fx.clock - 5.1 # 实际 9.7 秒落地对应的原时钟，不重计事件。
	if age < 0.0:
		_push(Vector2(light.x, light.y), maxf(light.z, 90.0), light.w * 0.20)
		_strain = clampf(float(fx.power) * 0.15, 0.0, 0.2)
		return
	var impact := exp(-age * 5.5) # 落地后只剩局部受力衰减，没有第二次冲击。
	var radius := 125.0 + minf(age, 0.6) * 420.0 # 从真实足底逐渐扩开的有限压力影响。
	_push(Vector2(feet.x, feet.y), radius, impact * 1.45)
	_push(Vector2(feet.z, feet.w), radius, impact * 1.45)
	_color = VIOLET.lerp(WHITE, exp(-age * 16.0) * 0.65).lerp(AMBER, smoothstep(0.18, 0.9, age) * 0.45)
	_strain = clampf(impact, 0.0, 1.0)

## [param owner] 转换真实掌心与尾迹；[param light]、[param fx] 使用原球心、半径及脱手时钟。
func _stellar(owner: Node2D, light: Vector4, fx: Node2D) -> void:
	if not fx.visible or light.w < 0.004:
		return
	var age: float = fx.clock - 7.2 # 实际 15.9 秒脱手，沿用原事件坐标。
	var release_flash := exp(-maxf(age, 0.0) * 10.0) if age >= 0.0 else 0.0 # 脱手当帧白热内核。
	_push(Vector2(light.x, light.y), maxf(110.0, light.z * 1.4), light.w * 0.30 + release_flash * 0.45)
	if age < 0.0 and fx.points.size() >= 10:
		for hand: int in [8, 9]: # 与原恒星供能路径使用同一对真实掌心。
			_local(owner, fx.points[hand], 150.0, float(fx.power) * 0.18)
	elif age >= 0.0:
		for fraction: float in [0.35, 0.80]: # 原尾迹上的两个反光锚点，不创建新弹体。
			_local(owner, fx.orb + Vector2(float(fx.wake_length) * fraction, 0.0), maxf(130.0, float(fx.radius) * 0.75), light.w * 0.20 * (1.0 - fraction))
	_color = VIOLET.lerp(WHITE, 0.25 + release_flash * 0.45)
	_strain = clampf(float(fx.power) * 0.16 + release_flash * 0.55, 0.0, 1.0)

## [param time]、[param fx] 读取原 8.4 落地与 9.42 喷发；[param anchors]、[param light] 来自同帧身体。
## [param owner] 只用于蓄能阶段的局部到世界转换；冲击后使用特效已经锁定的世界足点。
func _earthbreaker(owner: Node2D, time: float, light: Vector4, fx: Node2D, anchors: Dictionary) -> void:
	var age := time - 8.4 # 与原地面场完全相同的动作时间。
	var foot: Vector2 = fx.get("_foot") # 原效果已经锁定的真实落脚点。
	var scene := fx.get("_scene") as RefCounted # 原熔炉联动包络，不复制计时器。
	var controls: Vector4 = scene.get("controls") # 原压暗、注入、喷发与二次脉冲值。
	var impact := exp(-maxf(age, 0.0) * 5.0) if age >= 0.0 else 0.0 # 原落地的局部反光余量。
	if age < 0.0:
		_local(owner, anchors.get("core", Vector2.ZERO), 190.0, light.w * 0.18)
		_push(foot, 145.0, light.w * 0.22)
	else:
		_push(foot, 160.0 + minf(age, 0.4) * 300.0, impact * 1.5)
		_conduction(fx.get("_conduction"), foot, age)
		_push(LENS_CENTER, 260.0 + controls.z * 125.0, controls.z * 0.55 + controls.w * 0.40)
	_color = VIOLET.lerp(WHITE, clampf(impact * 0.55 + controls.w * 0.30, 0.0, 0.65))
	_strain = clampf(impact * 0.85 + controls.w * 0.55 + controls.y * 0.18, 0.0, 1.0)

## [param conductor] 只读原钢梁图；[param foot] 是锁定足点，[param age] 是原冲击秒数。
func _conduction(conductor: Node, foot: Vector2, age: float) -> void:
	var points: PackedVector2Array = conductor.get("_points") # 原真实钢梁世界节点。
	var distances: PackedFloat32Array = conductor.get("_distance") # 原落脚最短路径，保持导通顺序。
	var picks: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO] # 足点左右各选一个实际受光节点。
	for index: int in range(mini(128, mini(points.size(), distances.size()))): # 固定图上限，不扫描战斗演员。
		var local_age := age - float(distances[index]) / 7031.25 # 与原传导 shader 使用相同速度。
		var energy := 0.20 * exp(-maxf(local_age, 0.0) * 2.3) * float(local_age >= 0.0) + 1.6 * exp(-pow((local_age - 0.035) / 0.047, 2.0)) * float(local_age >= -0.025) + 0.70 * exp(-pow((local_age - 1.02) / 0.16, 2.0)) # 传导的低频反射包络，沿用原前沿截止。
		var side := int(points[index].x >= foot.x) # 实际足点左右的空间分组。
		if energy * 0.28 > picks[side].w:
			picks[side] = Vector4(points[index].x, points[index].y, 165.0, energy * 0.28)
	for source: Vector4 in picks: # 最多两条原钢梁附近的局部反射。
		_push(Vector2(source.x, source.y), source.z, source.w)

## [param time]、[param fx] 使用原弹幕与自击雷事件；[param feet]、[param anchors] 沿用真实身体。
## [param owner] 只转换位置；既不发射光弹，也不修改事件数组和 565/11 数量。
func _barrage(owner: Node2D, time: float, feet: Vector4, fx: Node2D, anchors: Dictionary) -> void:
	var events := fx.get("_schedule") as RefCounted # 正在驱动几何的同一份只读事件表。
	var peak := 0.0 # 只选当前可见自击雷中最强的局部反光，不重发事件。
	var target := Vector2.ZERO # 当前最强自击雷的真实局部命中点。
	for row: Array in events.get("strikes"): # 原十一条事件及各自的真实寿命。
		var age := time - float(row[0]) # 当前事件出生后的实际秒数。
		var life := float(row[5]) # 原几何使用的可见寿命。
		if age < 0.0 or age >= life:
			continue
		var gain := float(row[2]) # 原事件强度，不改写记录。
		var energy := (1.0 - exp(-age * 150.0)) * exp(-age * 10.0) * (1.0 - smoothstep(life * 0.77, life, age)) * gain # 与原自击雷同一包络。
		if age < 0.065: energy += gain * 0.55 * (1.0 - smoothstep(0.018, 0.065, age))
		if energy > peak:
			peak = energy; target = anchors[STRIKE_TARGETS[int(row[1])]]
	if peak > 0.004:
		_local(owner, target, 250.0, peak * 0.70)
		_push(Vector2(feet.z, feet.w), 165.0, peak * 0.40)
	if time < 9.9:
		for hand: String in ["lhand", "rhand"]: # 原供能后的实际双掌，而非固定画面坐标。
			_local(owner, anchors[hand], 155.0, float(fx.charge_power) * 0.25)
	else:
		_projectiles(owner, fx.reflection_points)
	_color = VIOLET.lerp(WHITE, minf(0.65, peak * 0.42))
	_strain = clampf(peak * 0.40 + float(fx.muzzle_energy.length()) * 0.04, 0.0, 0.8)

## [param points] 是原几何同帧的至多十二个弹头采样；[param owner] 负责真实坐标转换。
func _projectiles(owner: Node2D, points: PackedVector3Array) -> void:
	var candidates: Array[Vector4] = [] # 有界实际弹头候选，不扩增发射事件。
	for index: int in range(mini(12, points.size())): # 原反光采样上限。
		var point := points[index] # 真实弹头局部位置与原强度。
		var world := owner.to_global(Vector2(point.x, point.y)) # 与几何相同的世界弹头位置。
		if Rect2(-300.0, -100.0, 1800.0, 950.0).has_point(world):
			candidates.append(Vector4(world.x, world.y, 110.0 + minf(point.z, 2.0) * 25.0, point.z * 0.25))
	while _sources.size() < 4 and not candidates.is_empty():
		var best := 0; var score := -1.0 # 当前最有贡献的候选编号和分数。
		for index: int in range(candidates.size()): # 最多十二项，按实际空间间距减少堆叠。
			var candidate := candidates[index]; var spacing := 180.0 # 当前候选与已有源的最近距离。
			for source: Vector4 in _sources: spacing = minf(spacing, Vector2(candidate.x, candidate.y).distance_to(Vector2(source.x, source.y))) # 已选的至多四源。
			var value := candidate.w * (0.15 + spacing / 180.0) # 同强度时优先照亮不同实际弹道段。
			if value > score: best = index; score = value
		_sources.append(candidates.pop_at(best))

## [param world]、[param radius] 均为世界像素；[param gain] 为有限非负反光增益。
func _push(world: Vector2, radius: float, gain: float) -> void:
	if _sources.size() < 4 and gain > 0.004:
		_sources.append(Vector4(world.x, world.y, radius, gain))

## [param owner] 转换原局部 [param point]、[param radius]；[param gain] 不参与位置缩放。
func _local(owner: Node2D, point: Vector2, radius: float, gain: float) -> void:
	_push(owner.to_global(point), radius * absf(owner.global_scale.x), gain)

## 正常结束、删除或场景退出时仅清自己的新通道，保留原 John 字段和乔的租约。
func release() -> void:
	var director := _director_ref.get_ref() as Node if _director_ref != null else null # 场景可能已经先退出。
	if is_instance_valid(director) and _owner_id != 0:
		director.call("clear_skill_lights", _owner_id)
	_owner_id = 0; _director_ref = null; _sources.clear()
