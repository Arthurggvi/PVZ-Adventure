## 大喷菇唯一传播范围所有者。普通喷射、全行转职、持续喷射复用同一索敌与显示端点。
extends RefCounted
class_name AdventureFumeRange

## 世界传播几何及原生战场边界。
const Path = preload("res://scripts/adventure/research/fume_path.gd")
const Extent = preload("res://scripts/battle/plant_attack_extent.gd")
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 植物拥有本对象，反向引用使用弱引用避免生命周期环。
var _plant: WeakRef
## 原始有限射程及默认索敌范围。
var _native_reach: float = 350.0
var _native_scope: int
## 只在初始化冻结原生粒子参数；不改变共享材质。
var _particles: Array[Dictionary] = []
## 全行转职是否有效。
var _full_row: bool = false
## 本帧相同炮口只做一次传播求交。
var _geometry_frame: int = -1
var _geometry_board_id: int = 0
var _geometry_revision: int = -1
var _geometry_mouth: Vector2
var _geometry_end: Vector2
var _geometry_lane: int = -1
var _geometry_facing: float = 1.0
var _geometry_reach: float = 0.0

## [param plant] 已完成原生粒子登记；安装该植物唯一的传播过滤器。
func configure(plant: Plant011FumeShroom) -> void:
	_plant = weakref(plant)
	var detector: DetectComponent = plant.attack_component.detect_component # 保留原生索敌范围，供全行效果解除时恢复。
	_native_scope = detector.active_scope
	_native_reach = maxf(1.0, detector.active_reach)
	for particles: GPUParticles2D in plant.all_bullet_fx: # 各发射器只在装配时读取一次共享材质。
		var material := particles.process_material as ShaderMaterial # 喷雾前缘使用材质的初速上限。
		var speeds: Variant = material.get_shader_parameter(&"initial_speed") if material != null else null # 初速区间，单位为像素每秒。
		var front_speed: float = _native_reach / particles.lifetime # 未指定速度时按原生射程和寿命估算。
		if speeds is Vector2 and speeds.y > 0.0:
			front_speed = speeds.y
		_particles.append({"node": weakref(particles), "front_speed": front_speed,
			"amount": particles.amount, "visibility": particles.visibility_rect})
	detector.configure_active_scope(_native_scope, _native_reach, can_reach)
	refresh()

## [param enabled] 改变射程，不拆除所有喷雾共享的传播约束。
func set_full_row(enabled: bool) -> void:
	if _full_row == enabled:
		return
	_full_row = enabled
	_geometry_frame = -1
	var plant: Plant011FumeShroom = _source()
	if is_instance_valid(plant):
		var detector: DetectComponent = plant.attack_component.detect_component
		detector.configure_active_scope(_native_scope, -1.0 if enabled else _native_reach, can_reach)
		refresh()

## 源株弱引用；已离场不保留节点。
func _source() -> Plant011FumeShroom:
	return _plant.get_ref() as Plant011FumeShroom if _plant != null else null

## [param origin] 为实际炮口；返回正向或镜像方向的本次名义射程。
func projectile_reach(origin: Vector2, original: float) -> float:
	if not _full_row:
		return maxf(0.0, original)
	var plant: Plant011FumeShroom = _source()
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(plant) or not is_instance_valid(game):
		return _native_reach
	var detector: DetectComponent = plant.attack_component.detect_component
	var facing: float = signf(detector.ray_area_direction[0].x)
	var view: Rect2 = plant.get_canvas_transform().affine_inverse() * plant.get_viewport_rect()
	var edge: float = Extent.right_limit(game, plant) if facing > 0.0 else view.position.x
	return maxf(_native_reach, (edge - origin.x) * facing)

## 本帧同一炮口的有效传播终点；变化后按真实几何重新计算。
func _endpoint(plant: Plant011FumeShroom, mouth: Vector2, facing: float, reach: float) -> Vector2:
	var frame: int = Engine.get_physics_frames()
	var board: BoardRuntime = Global.main_game.board
	if board == null:
		return mouth
	var board_identity: int = board.get_instance_id()
	if frame != _geometry_frame or board_identity != _geometry_board_id or board.attack_obstacle_revision != _geometry_revision or not mouth.is_equal_approx(_geometry_mouth) or plant.lane != _geometry_lane \
			or facing != _geometry_facing or not is_equal_approx(reach, _geometry_reach):
		_geometry_frame = frame
		_geometry_board_id = board_identity
		_geometry_revision = board.attack_obstacle_revision
		_geometry_mouth = mouth
		_geometry_lane = plant.lane
		_geometry_facing = facing
		_geometry_reach = reach
		_geometry_end = Path.endpoint(Global.main_game, mouth, plant.lane, facing, reach)
	return _geometry_end

## [param target] 是共享行索引候选；用同一传播终点排除坡面后的目标。
func can_reach(target: Character000Base) -> bool:
	var plant: Plant011FumeShroom = _source()
	if not is_instance_valid(plant) or not is_instance_valid(target) or not is_instance_valid(Global.main_game):
		return false
	var detector: DetectComponent = plant.attack_component.detect_component
	var mouth: Vector2 = plant.attack_component.markers_2d_bullet[0].global_position
	var facing: float = signf(detector.ray_area_direction[0].x)
	var reach: float = projectile_reach(mouth, _native_reach)
	var radius: float = detector.active_linear_radius
	var distance: float = maxf(0.0, (_endpoint(plant, mouth, facing, Path.contact_reach(reach, radius)).x - mouth.x) * facing)
	if distance <= 0.0:
		return false
	var extent: float = distance + radius
	return Query.in_direction(Query.bounds(target), mouth.x - facing * radius, facing, extent)

## [param states] 为攻击状态掩码；正常及持续脉冲不使用另一套目标判定。
func targets(states: int) -> Array[Character000Base]:
	var plant: Plant011FumeShroom = _source()
	if not is_instance_valid(plant) or not is_instance_valid(Global.main_game):
		return []
	var detector: DetectComponent = plant.attack_component.detect_component
	var mouth: Vector2 = plant.attack_component.markers_2d_bullet[0].global_position
	var facing: float = signf(detector.ray_area_direction[0].x)
	return Path.targets(Global.main_game, plant.lane, mouth, facing, projectile_reach(mouth, _native_reach),
		detector.active_linear_radius, states)

## 从动画喷口到实际传播末端计算烟雾寿命。粒子数量只随逻辑射程变化，避免喷口摆动重启发射。
func refresh() -> void:
	var plant: Plant011FumeShroom = _source() # 喷雾所属植株。
	var game: MainGameManager = Global.main_game # 仅在战场装配完成后计算传播距离。
	if not is_instance_valid(plant) or not is_instance_valid(game) or game.board == null or not is_instance_valid(plant.plant_cell):
		return
	var detector: DetectComponent = plant.attack_component.detect_component # 与索敌共用攻击朝向。
	var mouth: Vector2 = plant.attack_component.markers_2d_bullet[0].global_position # 伤害射程的起点。
	var facing: float = signf(detector.ray_area_direction[0].x) # 镜像射击时为负。
	var stop: Vector2 = _endpoint(plant, mouth, facing, projectile_reach(mouth, _native_reach)) # 地形裁切后的世界终点。
	var distance: float = maxf(0.0, (stop.x - mouth.x) * facing) # 实际逻辑射程，单位为世界像素。
	var ratio: float = distance / _native_reach # 全行喷雾按相同密度增加粒子。
	for profile: Dictionary in _particles: # 每株只维护原生粒子的基线。
		var particles: GPUParticles2D = profile.node.get_ref() as GPUParticles2D # 动画喷口在伤害起点前方。
		if not is_instance_valid(particles):
			continue
		var travel: float = (stop.x - particles.global_position.x) * facing # 烟雾前缘剩余的世界像素。
		particles.visible = travel > 0.0
		if travel <= 0.0:
			continue
		var lifetime: float = maxf(0.01, travel / float(profile.front_speed)) # 前缘到达终点所需秒数。
		var amount: int = maxi(1, ceili(float(profile.amount) * ratio)) # 保持原生发射密度。
		if not is_equal_approx(particles.lifetime, lifetime):
			particles.lifetime = lifetime
		if particles.amount != amount:
			particles.amount = amount
		particles.visibility_rect = (profile.visibility as Rect2).merge(Rect2(-80.0, -100.0, distance + 160.0, 200.0))
