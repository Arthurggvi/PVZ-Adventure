## 杨桃在原生攻击动画开始时分配弹口，蓄力提示与离手共用同一套世界弹道。
extends AttackComponentBulletBase
const UmbrellaAim = preload("res://scripts/adventure/research/umbrella_reflection.gd")
const AimRoutes = preload("res://scripts/adventure/research/starfruit_aim_routes.gd")
## 使用星弹同款圆盘顶点保留 64 段抗锯齿边界。
const Disc := preload("res://scripts/fx/canvas_disc.gd")
## 单圈光晕三角形顺序，首次蓄力时生成，同一脚本内只读。
static var _halo_indices := PackedInt32Array()
## 弹口镶边与亮芯的固定顶点，原点在弹口中央。
static var _pin_vertices := PackedVector2Array()
## 先提交尖端，再按深色镶边和亮芯的次序叠加弹口圆盘。
static var _pin_indices := PackedInt32Array()
const PhaseAim = preload("res://scripts/adventure/research/starfruit_phase_aim.gd")

## 仅表示原生星弹外观，允许学校将其作为待发数据保存。
var native_star_exit: bool = false

## 五个原始方向之间最大的夹角约为90度，弹口偏移需要额外留出少量修正空间。
const MIN_ALIGNMENT: float = AimRoutes.MIN_ALIGNMENT
## 紧贴弹口的目标可直接射击，避免实体重叠时的方向盲区，单位为世界像素平方。
const CLOSE_AIM_DISTANCE_SQUARED: float = AimRoutes.CLOSE_AIM_DISTANCE_SQUARED
## 与原生星弹的线性速度一致，单位为世界像素每秒。
const STAR_SPEED: float = 300.0
## 提前量只参考近期走位，避免远处急停的目标导致弹道大幅偏移。
const MAX_LEAD_SECONDS: float = 1.2
## 超过该位移速度视为跳变，按当前位置瞄准，单位为世界像素每秒。
const MAX_TRACKED_SPEED: float = 180.0
## 原生动画方法轨道的离手刻点，单位为动画秒。
const RELEASE_TIME: float = 0.833333
## 深色轮廓让方向提示在雪地和高亮特效中仍可辨认。
const OUTLINE := Color(0.24, 0.11, 0.16)
## 星角蓄力与短指向使用暖金色，亮芯接近白色。
const GOLD := Color(1.0, 0.66, 0.18)
## 星芒与短指向的最高亮度。
const CORE := Color(1.0, 0.97, 0.76)

## 非空时使用原生星弹索敌；外部武器配方继续使用自己的开火规则。
var _game: MainGameManager
## 贯穿金星可通过旧屋顶表面，仍会被雪山等实体坡拦截。
var _include_roof := true
## 一次转向的载荷资格在入场冻结。
var _aim_trait: bool = false
## 无直接锁但有真实二段路线时，保留原生出射而非吞掉整轮。
var _indirect_volley: bool = false
## 与原生弹口同序；尽量让每个可用弹口负责一个不同敌人。
var _locks: Array[AimRoutes.AimLock] = []
## 已经蓄力的游戏时间，用于估计敌人的实际位移。
var _elapsed: float = 0.0
## 已经蓄力的动画时间，用于绘制与原生时标同步的预亮。
var _charge: float = 0.0
## 只在原生离手回调内开放本轮快照。
var _releasing := false

## 普通待机不更新星角特效。
func _ready() -> void:
	super()
	set_process(false)

## [param game] 提供全场检测和直线障碍，[param piercing] 表示本轮金星能穿过旧屋顶表面。
func enable_starfruit_aim(game: MainGameManager, piercing: bool, aim_trait: bool = false) -> void:
	_game = game
	_include_roof = not piercing
	_aim_trait = aim_trait
	detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.FIELD,-1.0,_target_route_exists)

## 金星实际星角和一次转向路径共用此门禁；无阻挡棋盘先走最短的几何判定。
func _target_route_exists(target: Character000Base) -> bool:
	var point: Node2D = DetectComponent.homing_target_point(target)
	if not is_instance_valid(point) or not is_instance_valid(bullets):
		return false
	var center: Vector2 = point.global_position # 目标的实际受击点。
	# 空旷棋盘上，瞄准的折线两段必定通畅。仍逐次检查目标的实际距离。
	if _aim_trait and not markers_2d_bullet.is_empty() and AimRoutes.unobstructed(_game) \
			and markers_2d_bullet[0].global_position.distance_squared_to(center) <= 2000.0 * 2000.0:
		return true
	for index: int in markers_2d_bullet.size():
		var origin: Vector2 = markers_2d_bullet[index].global_position
		var ray: Vector2 = bullets.global_transform.basis_xform(detect_component.ray_area_direction[index]).normalized()
		if _route_point(origin,ray,target,center).is_finite():
			return true
		if _aim_trait and _redirect_route(origin,ray,center):
			return true
	return false

## 实际金星锁定路线，含既有反射；无合法射线返回非有限坐标。
func _route_point(origin: Vector2, ray: Vector2, target: Character000Base, center: Vector2) -> Vector2:
	return AimRoutes.route_point(_game,origin,ray,target,center,_include_roof)

## 仅一次转向：原生弹先飞行0.9秒再转向；两段均必须通过原有障碍判定。
func _redirect_route(origin: Vector2, ray: Vector2, center: Vector2) -> bool:
	var turn: Vector2 = origin+ray*STAR_SPEED*Bullet008Star.AIM_DELAY
	return origin.distance_squared_to(center)<=2000.0*2000.0 and _clear_path(origin,turn) and _clear_path(turn,center)

## 冷却到期时为这一轮分配目标，然后请求原生攻击动作。
## 普通五角原生散射不需要真实目标；带派生陨石的转职暂不声明。
func supports_native_unbound_payload() -> bool:
	return true

func request_attack_animation() -> void:
	if phase_charges_unbound():
		if not attack_animation_busy():
			super()
		return
	if _game == null:
		super()
		return
	if not _can_wind_up() or attack_animation_busy() or not _locks.is_empty():
		return
	_locks.resize(markers_2d_bullet.size())
	var world_basis: Transform2D = bullets.global_transform # 原生方向定义在弹道容器局部空间。
	var world_rays := PackedVector2Array() # 一轮候选共用五条原始世界弹道。
	for ray: Vector2 in detect_component.ray_area_direction: # 与弹口保持场景中的顺序。
		world_rays.append(world_basis.basis_xform(ray).normalized())
	if _assign_targets(_game.detect_component_global.field_homing_targets(can_attack_zombie_status), world_rays) == 0:
		_assign_targets(detect_component.get_all_enemy_can_be_attacked(), world_rays)
	if not _update_directions():
		# 瞄准转职的合法二段攻击不依赖直接锁，原生方向在真实离手时兑现。
		_indirect_volley = _aim_trait and is_instance_valid(detect_component.first_active_target())
		if not _indirect_volley:
			_locks.clear()
			return
	super()
	set_process(true)
	queue_redraw()

## 从 [param candidates] 筛出地面敌人，按 [param world_rays] 优先分配近敌，返回分配的弹口数。
func _assign_targets(candidates: Array[Character000Base], world_rays: PackedVector2Array) -> int:
	var origins := PackedVector2Array() # 冻结本次真实炮口。
	for muzzle: Marker2D in markers_2d_bullet:
		origins.append(muzzle.global_position)
	return AimRoutes.assign(_game,origins,world_rays,global_position,can_attack_zombie_status,candidates,_include_roof,_locks)

## [param delta] 为游戏步长。仅在蓄力期间更新亮线及所指的实际方向。
func _process(delta: float) -> void:
	if not _can_wind_up():
		set_cancel_attack()
		return
	_elapsed += delta
	_charge += delta * float(animation_tree.get(&"parameters/TimeScale/scale")) \
		* float(animation_tree.get(ATTACK_ANIMATION_RATE_PROPERTY))
	if not _indirect_volley and not _update_directions():
		set_cancel_attack()
	else:
		queue_redraw()

## 返回正在战斗且可以蓄力或离手。
func _can_wind_up() -> bool:
	return is_instance_valid(_game) and _game == Global.main_game and _game.board != null \
		and get_tree().current_scene == _game \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME \
		and is_instance_valid(bullets) and is_attack_res and not owner.is_queued_for_deletion() \
		and not owner.is_death and not owner.is_cold_frozen()

## 刷新已锁定弹口，不在同一轮把提示跳向其他敌人。返回是否还有能真实出射的方向。
func _update_directions() -> bool:
	var has_target := false # 至少一颗金星有意图时才完成原生五向齐射。
	for index: int in range(_locks.size()): # 每帧最多检查五个锁定，不遍历场上敌人。
		var lock: AimRoutes.AimLock = _locks[index] # 未分配弹口继续保留原生散射。
		if lock == null:
			continue
		lock.direction = Vector2.ZERO
		if not is_instance_valid(lock.target) or not is_instance_valid(lock.point) \
				or not DetectComponent.matches_homing_target(lock.target, can_attack_zombie_status):
			continue
		var origin: Vector2 = markers_2d_bullet[index].global_position # 使用当帧动画弹口。
		var center: Vector2 = lock.point.global_position # 当前实际受击点。
		var velocity: Vector2 = (center - lock.start) / maxf(_elapsed, 0.05) # 避免用头一帧微小误差外推。
		var lead: float = minf(origin.distance_to(center) / STAR_SPEED, MAX_LEAD_SECONDS) # 用飞行时长换算提前量。
		var aim: Vector2 = center + velocity * lead if velocity.length_squared() <= MAX_TRACKED_SPEED * MAX_TRACKED_SPEED else center # 跳变后仍朝向真实敌人。
		var nominal: Vector2 = bullets.global_transform.basis_xform(detect_component.ray_area_direction[index]).normalized() # 检查是否仍在该星角方向。
		if not _can_aim(origin, aim, nominal):
			aim = center
			if not _can_aim(origin, aim, nominal):
				aim = UmbrellaAim.aim(_game,origin,nominal,lock.target,-1,8,MIN_ALIGNMENT)
				if not aim.is_finite():
					continue
		lock.direction = (aim - origin).normalized()
		has_target = true
	return has_target

## 检查从 [param origin] 朝 [param aim] 离手时是否符合 [param nominal] 的扇区及直射阻挡。
func _can_aim(origin: Vector2, aim: Vector2, nominal: Vector2) -> bool:
	return AimRoutes.can_aim(_game,origin,aim,nominal,_include_roof)

func _clear_path(origin: Vector2, destination: Vector2) -> bool:
	return AimRoutes.clear_path(_game,origin,destination,_include_roof)

## 原生学校五向依然存入原生弹药缓冲；共享一份实际执行时的星角计划。
func _shoot_bullet() -> void:
	if not native_star_exit or not phase_charges_unbound() or shoot_override.is_valid():
		super()
		return
	if not is_enabling or not owner.phase_allows_attack() or owner.is_death or owner.is_cold_frozen():
		return
	var origins := PackedVector2Array()
	var rays := PackedVector2Array()
	for index: int in markers_2d_bullet.size():
		origins.append(markers_2d_bullet[index].global_position)
		rays.append(detect_component.ray_area_direction[index])
	var plan: RefCounted = PhaseAim.capture(origins,rays,global_position,_include_roof) # 全轮只求一次分配。
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(attack_bullet_type)
	signal_shoot_bullet.emit()
	for index: int in origins.size():
		var params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant] = get_bullet_paras(origins[index],rays[index])
		params[Bullet000NormBase.E_InitParasAttr.NativeStarPlan]=plan
		params[Bullet000NormBase.E_InitParasAttr.NativeStarRay]=index
		_try_store_native(scene,params)
		play_throw_sfx(origins[index])

## 原生动画的唯一离手刻点。失效的蓄力不产生子弹，外部配方仍消费原生动画回调。
func release_volley() -> void:
	if phase_charges_unbound():
		_shoot_bullet() # 冻结原生五个方向，绝不提前锁定迷雾角色。
		return
	if _game == null:
		_shoot_bullet()
		return
	if not _can_wind_up() or (not _update_directions() and
			not (_indirect_volley and is_instance_valid(detect_component.first_active_target()))):
		set_cancel_attack()
		return
	_releasing = true
	_shoot_bullet()
	_releasing = false
	_clear_windup()

## 清掉未出手的蓄力；已经离手的动作继续原有收招。
func set_cancel_attack() -> void:
	if _locks.is_empty() or _releasing:
		return
	_clear_windup()
	animation_tree.set(attack_para, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)

## 收起短提示并停止为这一株逐帧更新。
func _clear_windup() -> void:
	_locks.clear()
	_indirect_volley = false
	_elapsed = 0.0
	_charge = 0.0
	set_process(false)
	queue_redraw()

## 返回 [param index] 本轮的弹道容器局部方向；空方向保留原生散射。
func release_direction(index: int) -> Vector2:
	var nominal: Vector2 = detect_component.ray_area_direction[index] # 提供给普通和额外齐射的原生方向。
	if not _releasing or _locks[index] == null or _locks[index].direction.is_zero_approx():
		return nominal
	return bullets.global_transform.affine_inverse().basis_xform(_locks[index].direction).normalized()

## 将原生 [param origin] 弹口的 [param ray] 替换为承诺的离手方向，保留原生弹体与伤害参数。
func get_bullet_paras(origin: Vector2, ray: Vector2) -> Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]:
	if _releasing:
		var index: int = detect_component.ray_area_direction.find(ray) # 原生弹口传入对应的原始方向。
		if index >= 0:
			ray = release_direction(index)
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = super(origin, ray)
	if native_star_exit:
		params[Bullet000NormBase.E_InitParasAttr.NativeStarExit] = true
	return params

## 光晕与弹口标记沿用原生实心圆的内圈和外缘。只在首次出现锁定方向时构建。
static func _prepare_aim_discs() -> void:
	_halo_indices = Disc.copy_disc_indices()
	_pin_vertices = Disc.disc_vertices(Vector2.ZERO, 5.0)
	var offset := _pin_vertices.size() # 亮芯紧跟在深色轮廓的顶点之后。
	_pin_vertices.append_array(Disc.disc_vertices(Vector2.ZERO, 3.3))
	# 尖端的四角按光轴及其垂线的正负方向排列。
	var tip := PackedVector2Array([Vector2.RIGHT * 4.0, Vector2.UP * 3.5, Vector2.LEFT * 4.0, Vector2.DOWN * 3.5]) # 用于生成尖端索引的局部轮廓。
	for corner: int in Geometry2D.triangulate_polygon(tip): # 旋转只改变位置，角点顺序固定。
		_pin_indices.append(_pin_vertices.size() + corner)
	_pin_indices.append_array(_halo_indices)
	for vertex: int in _halo_indices: # 保留亮芯自身的三角形顺序。
		_pin_indices.append(offset + vertex)


## 只点亮已锁定的星角。短光束由真弹口伸向真实出射方向，并随离手刻点收紧亮度。
func _draw() -> void:
	var progress: float = clampf(_charge / RELEASE_TIME, 0.0, 1.0) # 按原攻击动画播放进度渐亮。
	var opacity: float = lerpf(0.5, 1.0, progress) # 第一个蓄力帧即有可读轮廓。
	if _locks.is_empty():
		return
	if _halo_indices.is_empty():
		_prepare_aim_discs()
	var halo := Disc.disc_vertices(Vector2.ZERO, lerpf(9.0, 14.0, progress)) # 五个弹口共用当前半径。
	var glow := Disc.disc_colors(Color(GOLD, opacity * 0.24)) # 先于光束提交的暖色光晕。
	var pin := Disc.disc_colors(Color(OUTLINE, opacity)) # 当前蓄力帧的镶边与亮芯颜色。
	pin.append_array(Disc.disc_colors(Color(CORE, opacity)))
	for _corner: int in 4: # 尖端四角共用亮芯颜色。
		pin.append(Color(CORE, opacity))
	for index: int in range(_locks.size()): # 空闲散射的弹口没有锁定提示。
		var lock: AimRoutes.AimLock = _locks[index] # 与实际离手读取同一个方向。
		if lock == null or lock.direction.is_zero_approx():
			continue
		var world: Vector2 = markers_2d_bullet[index].global_position # 实际动画弹口随星角移动。
		var start: Vector2 = to_local(world) # 转换到本画布，不依赖种植格是否移动。
		var axis: Vector2 = (to_local(world + lock.direction) - start).normalized() # 短束轴线。
		var side: Vector2 = axis.orthogonal() # 菱形的短轴。
		var tip: Vector2 = start + axis * lerpf(20.0, 46.0, progress) # 保持在本株附近，避免铺满棋盘。
		var base: Vector2 = start + axis * 8.0 # 亮线从星角亮芯之后展开。
		var placement := Transform2D(0.0, start) # 仅平移圆心，方向仍由原生弹口计算。
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _halo_indices, placement * halo, glow)
		draw_line(base, tip, Color(OUTLINE, opacity), 5.0, true)
		draw_line(base, tip, Color(GOLD, opacity), 2.5, true)
		var vertices: PackedVector2Array = placement * _pin_vertices # 每束标记按当前弹道追加菱形尖端。
		vertices.append(tip + axis * 4.0)
		vertices.append(tip + side * 3.5)
		vertices.append(tip - axis * 4.0)
		vertices.append(tip - side * 3.5)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _pin_indices, vertices, pin)
