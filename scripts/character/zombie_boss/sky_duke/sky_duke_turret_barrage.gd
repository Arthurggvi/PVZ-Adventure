## 苍穹公爵从画面上方调度的炮塔导弹，沿用原有战斗弹体。
extends RefCounted

## 与地面炮塔共用的合法目标、弹体及默认伤害。
const Ordnance := preload("res://scripts/character/zombie/cannon_turret/cannon_turret_ordnance.gd")
## 支援按相同时钟交接云海远景与真实导弹。
const SupportTimeline := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_air_support_timeline.gd")
## 初始精灵中心高于有效画面上缘的逻辑像素数。
const ENTRY_MARGIN: float = 18.0
## 同批次相邻入场高度的逻辑像素差，减轻重复锁定时的精灵重叠。
const ENTRY_STAGGER: float = 5.0
## 离目标中心的最大横向偏移比例，以该平台一个格宽计。
const ENTRY_LATERAL: float = 0.27
## 空中支援三批的首发索引，二阶段在最后一批追加两枚。
const SUPPORT_WAVE_STARTS: Array[int] = [0, 3, 7]
## 各枚支援弹的首选入场横移，以视口宽度为单位，来自两侧的长弧依批展开。
const SUPPORT_SWEEP: Array[float] = [-0.29, -0.37, -0.31, 0.31, 0.38, 0.29, 0.35, -0.34, 0.32, -0.28, 0.36, -0.33]
## 相邻支援批次间的战斗秒数。锁定不等待此间隔。
const SUPPORT_WAVE_SECONDS: float = 0.40
## 同一批内连续落地之间的战斗秒数，避免多次地爆盖住同一帧。
const SUPPORT_IMPACT_GAP: float = 0.11


## 从上方发射至多 [param amount] 枚原炮塔导弹并返回已放入 [param game] 的数量。
## [param launcher] 提供伤害来源与原生伤害修正，[param random] 控制等权目标和入场位置。
## [param air_support] 为真时在发令帧锁定目标，按支援波次从高空切入后俯冲。
## 一轮先选有植物的不同方块，再补空方块；合法方块全用过后才允许重复锁定。
static func launch(game: MainGameManager, amount: int, launcher: Character000Base,
		random: RandomNumberGenerator, air_support: bool = false) -> int:
	if amount <= 0 or not is_instance_valid(game) or not is_instance_valid(launcher) \
			or launcher.is_death or launcher.is_queued_for_deletion() or not game.is_ancestor_of(launcher) \
			or not is_instance_valid(launcher.hp_component) or not is_instance_valid(game.zombie_manager) \
			or not game.zombie_manager.is_game_running() or game.board == null or not game.board.configured \
			or not is_instance_valid(game.bullets) or not game.bullets.is_inside_tree() or game.bullets.is_queued_for_deletion():
		return 0
	var targets := Ordnance.collect_targets(game) # 保留每个浮台的实际四格引用。
	if targets.planted.is_empty() and targets.vacant.is_empty():
		return 0
	var pressure := Ordnance.collect_pressure(game) # 已在飞行的炮塔导弹也参与分散。
	var unpicked_planted: Array[Array] = targets.planted.duplicate() # 本轮未使用的有植物方块。
	var unpicked_vacant: Array[Array] = targets.vacant.duplicate() # 本轮未使用的空方块。
	var bullets: Node2D = game.bullets # 原子弹层负责飞行、拦截和战局回收。
	var to_view: Transform2D = bullets.get_canvas_transform() # 战斗世界到实际有效视口。
	var to_world: Transform2D = to_view.affine_inverse() # 发射点最终仍交付原炮弹的世界接口。
	var view: Rect2 = bullets.get_viewport_rect() # 去除黑边后的有效画幅。
	var base_damage: int=(launcher as ZB000Base).skill_int("missile_damage",Ordnance.DEFAULT_DAMAGE) if launcher is ZB000Base else Ordnance.DEFAULT_DAMAGE
	var damage: int = launcher.hp_component.outgoing_damage(base_damage) # 对整次齐射快照本体的发射伤害。
	var lift: Vector2 = Vector2.DOWN * CannonTurretMissile.LIFT # 精灵中心到航线地面投影的原生高度偏移。
	for shot: int in amount: # 实际发射数只由本次请求及合法棋盘决定。
		if unpicked_planted.is_empty() and unpicked_vacant.is_empty():
			unpicked_planted.assign(targets.planted)
			unpicked_vacant.assign(targets.vacant)
		var candidates: Array[Array] = unpicked_planted if not unpicked_planted.is_empty() else unpicked_vacant # 当前一轮的首选组。
		var footprint: Array[PlantCell] = Ordnance.pick_target(candidates, pressure, random) # 锁定时选择在途压力最小的合法方块。
		candidates.erase(footprint)
		var pitch: Vector2 = game.board.local_pitch(footprint[0]).max(Vector2.ONE) # 在原炮弹中，每一格消耗原有的飞行时间。
		var center := _target_center(footprint) # 使用与落点一致的四格中心作为首帧航向。
		var drift: float = randf_range(-ENTRY_LATERAL, ENTRY_LATERAL) if random == null \
			else random.randf_range(-ENTRY_LATERAL, ENTRY_LATERAL) # 两种齐射保留相同的随机抽样顺序。
		var support: CannonTurretMissile.SupportFlight # 只有空中支援分配高空曲线。
		var origin: Vector2 # 精灵在画外的初始世界中心。
		var axis: Vector2 # 首帧弹头的真实世界方向。
		if air_support:
			support = _support_flight(center, shot, drift, view, to_view, to_world)
			origin = support.origin
			axis = (support.turn - origin).normalized()
		else:
			var entry_x: float = (to_view * (center + Vector2(drift * pitch.x, 0.0))).x # 为所属平台保留横向入场位置。
			origin = to_world * Vector2(entry_x, view.position.y - ENTRY_MARGIN - ENTRY_STAGGER * (shot % 3))
			# 高处平台也留出原生末段前的追踪距离，保持初始航向向下。
			origin.y = minf(origin.y, center.y - lift.y - pitch.y * (CannonTurretMissile.DESCENT_CELLS + 0.01))
			axis = (center - (origin + lift)).normalized()
		var missile := Ordnance.MISSILE_SCENE.instantiate() as CannonTurretMissile # 每发依然可由对空弹药单独拦截。
		missile.configure(game, footprint, pitch, origin, axis, damage, launcher, support)
		ProjectileRuntime.attach(bullets, missile)
		missile.collect_target_pressure(pressure)
	return amount


## 从 [param shot] 的编队位置、[param center] 的世界落点和已有的 [param drift] 横向偏移生成支援航线。
## [param view] 提供实际画幅，[param to_view] 和 [param to_world] 负责转换同一帧的坐标。
static func _support_flight(center: Vector2, shot: int, drift: float, view: Rect2, to_view: Transform2D,
		to_world: Transform2D) -> CannonTurretMissile.SupportFlight:
	var profile: int = shot % SUPPORT_SWEEP.size() # 每个最多十二枚队形内的弹体索引。
	var wave: int = SUPPORT_WAVE_STARTS.bsearch(profile, false) - 1 # 从同批首发起累计起步延迟。
	var rank: int = profile - SUPPORT_WAVE_STARTS[wave] # 批内位置决定额外高度和到达间隔。
	var target_x: float = (to_view * center).x # 以实际落点的画面横坐标布置长弧。
	var sweep: float = view.size.x * (SUPPORT_SWEEP[profile] + 0.075 * drift) # 在编队方向内微调横向飞行距离。
	var inset: float = view.size.x * 0.078 # 首帧不贴在画幅左右边缘。
	var entry_x: float = clampf(target_x + sweep, view.position.x + inset, view.end.x - inset) # 首选侧的可见入场横坐标。
	if absf(entry_x - target_x) < absf(sweep) * 0.62:
		# 靠边地块从另一侧切入，仍有足够空间画出弧线。
		entry_x = clampf(target_x - sweep, view.position.x + inset, view.end.x - inset)
	var flight := CannonTurretMissile.SupportFlight.new() # 入树后由同一原生弹体消费。
	flight.origin = to_world * Vector2(entry_x, view.position.y - view.size.y * (0.060 + 0.008 * rank))
	flight.turn = to_world * Vector2(lerpf(entry_x, target_x, 0.59), view.position.y + view.size.y * (0.10 + 0.020 * rank))
	flight.delay = SupportTimeline.REAL_ENTRY + SUPPORT_WAVE_SECONDS * wave
	flight.duration = SupportTimeline.FIRST_IMPACT - SupportTimeline.REAL_ENTRY + SUPPORT_IMPACT_GAP * rank
	return flight


## 返回 [param cells] 当前世界中心的平均值，与原炮塔导弹的跟踪坐标一致。
static func _target_center(cells: Array[PlantCell]) -> Vector2:
	var center := Vector2.ZERO # 只聚合本次实际锁定的四格。
	for cell: PlantCell in cells: # 浮台的平移由每格当前全局变换体现。
		center += cell.get_global_transform() * (cell.size * 0.5)
	return center / float(cells.size())
