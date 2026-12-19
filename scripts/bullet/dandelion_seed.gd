## 沿选定攻击行慢速漂移，接触时复用直击和小范围爆炸结算。
extends Bullet000NormBase
class_name DandelionSeed

## 横向初速、最终漂移速度与减速时间，单位为世界像素每秒、战斗秒。
const NORMAL_SPEED: Vector3 = Vector3(100.0, 30.0, 10.0)
const WIND_SPEED: Vector3 = Vector3(150.0, 250.0, 40.0)
const WIND_DRIFT_TIME: float = 3.0
## 换行的初速和收尾阻力，单位分别为世界像素每秒和每秒平方。
const LANE_SPEED: float = 100.0
const LANE_RESISTANCE: float = 70.0
## 高度漂移在两秒内降为零。
const HEIGHT_DRIFT_TIME: float = 2.0
## 独立爆炸和共享状态处理入口。
const Impact = preload("res://scripts/bullet/dandelion_seed_impact.gd")
## 共用原生矩形扫掠与接触事务。
const Contact = preload("res://scripts/battle/projectiles/combat/projectile_rectangle_contact.gd")
## 入树前冻结的蒲公英转职配置类型。
const Rules = preload("res://scripts/adventure/research/dandelion_promotion_rules.gd")
const Feedback = preload("res://scripts/adventure/research/dandelion_promotion_visual.gd") ## 转职表现仅修饰原素材。
## 失去目标时全场共享索敌的最短重查间隔（战斗秒）。
const REACQUIRE_INTERVAL: float = 0.15
## 视口外缓冲，单位为世界像素。
const VIEW_EDGE_MARGIN: float = 80.0
## 原版正常弹身和小种子的美术比例范围。
const NORMAL_SCALE: Vector2 = Vector2(0.85, 0.90)
const WIND_SCALE: Vector2 = Vector2(0.65, 0.75)
## 原战场和来源快照。无须保持母株存活。
var _shot: RepeaterShotContext
## 入树前冻结的转职规则。
var _rules: Rules
## 离手时确定是否具有空间制导能力；空场漂移也保留该能力。
var _guided: bool = false
## 当前制导身份，0 表示当前无目标；不持有跨帧角色引用。
var _locked_id: int = 0
## 空场或目标失效后的重查时钟，合法锁定期间不遍历场上敌人。
var _search_remaining: float = 0.0
## 制导种子的累计实际行程，防止追踪绕行无限延长原射程。
var _travelled: float = 0.0
## 共享矩形连续碰撞查询器，以场景真实形状尺寸初始化。
var _contact_query: Contact
## 分裂弹不会继续生成分裂弹。
var _child: bool = false
## 分裂弹离手所在行；普通弹由原株提供。
var _origin_lane: int = -1
## 母弹触发对象及实际承伤者不得成为同次派生弹的目标。
var _excluded: Dictionary[int, bool] = {}
## 小种子使用更快的初速和更低的弹身高度。
var _wind: bool = false
## 存活后的战斗秒数，供横向与高度漂移计算。
var _age: float = 0.0
## 横向出手速度及高度初速度，随原弹种单次采样。
var _initial_x_speed: float = 100.0
var _initial_height_speed: float = 10.0
## 发射高度；漂移时扣除当前高度浮动后保持该基准。
var _launch_height: float = 0.0
## 当前地面投影的平面纵坐标，不含随 X 变化的地形高度。
var _ground_base: float = 0.0
## 本物理步的真实路径起点。
var _step_start: Vector2
## 本物理步的真实路径终点。
var _step_finish: Vector2
## 本物理步终点地面投影，接触时按路径比例读取。
var _step_ground_end: float = 0.0
## 仅在公共扫掠执行期间为真，独立命中使用当前地面投影。
var _sweeping: bool = false
## 当前同步命中冻结的真实受击行，不受制导及死亡回调改变。
var _impact_lane: int = -1
## 当前同步命中冻结的世界爆点。
var _impact_point: Vector2
## 与本次直击共享的实际爆炸地块；盘外接触没有地块。
var _impact_cell: PlantCell
## 伤害计算复用发射时的定值，直击的目标修正不会传播给溅射。
var _splash_damage: int = 0
@onready var _art: Node2D = $Body/DandelionSeedVisual ## 原PAM弹身，镜像时保持竖直。
@onready var _collision: CollisionShape2D = $Area2DAttack/CollisionShape2D ## 小种子使用独立碰撞矩形。

## 在入树前安装 [param shot] 和 [param damage]。若 [param wind] 为真，使用原版小种子弹道。
func configure(shot: RepeaterShotContext, damage: int, wind: bool, rules: Rules, target_id: int = 0,
		child: bool = false, origin_lane: int = -1, excluded: Dictionary[int, bool] = {}) -> void:
	_shot = shot
	_rules = rules
	_locked_id = target_id
	_guided = target_id != 0 and not wind and not child
	# 空间制导沿用原生无行限制协议，梯子、地形及角色共用同一真实扫掠。
	if _guided:
		is_activate_lane = false
	_child = child
	_origin_lane = shot.lane if origin_lane < 0 else origin_lane
	_excluded = excluded.duplicate()
	max_attack_num = rules.contacts
	unique_target_hits = true
	for identity: int in _excluded: # 保持真实接触去重，不消耗穿透名额。
		exclude_contact(identity)
	attack_validity = shot.is_active
	attack_value = damage
	morph_source_multiplier = shot.damage_multiplier # 此弹直接初始化绝对攻值，显式记录出战倍率。
	_splash_damage = damage
	_wind = wind
	_initial_x_speed = randf_range(WIND_SPEED.x, WIND_SPEED.y) if wind else NORMAL_SPEED.x
	_initial_height_speed = randf_range(-20.0, -10.0) if wind else 10.0
	hit_scope = CombatHitScope.for_area()
	hit_scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION

## 发射高度以起始行的真实脚线为准，进入相邻行时逐渐修正偏移。
func _ready() -> void:
	super()
	# 种子只由当前物理段判定接触，保留原区域的层级以兼容外部机制。
	if area_2d_attack.area_entered.is_connected(_dispatch_native_area_entered):
		area_2d_attack.area_entered.disconnect(_dispatch_native_area_entered)
	if _shot == null or not is_attack_active() or not _shot.game.zombie_manager.is_lane_open(_origin_lane) or (not _guided and not _shot.game.zombie_manager.is_lane_open(lane)):
		queue_free()
		return
	_ground_base = _row_base(_origin_lane)
	_launch_height = _ground_base + _slope_y(global_position.x) - global_position.y
	if _guided:
		_set_flight_lane(_origin_lane) # 发射时所在行；锁定目标行不再参与碰撞许可。
	body.rotation = 0.0
	body.scale.x *= signf(direction.x)
	var visual_scale: Vector2 = WIND_SCALE if _wind else NORMAL_SCALE # 小种子只缩放自己的美术和原版矩形。
	_art.scale *= randf_range(visual_scale.x, visual_scale.y)
	if _wind:
		(_collision.shape as RectangleShape2D).size.y = 35.0
		_collision.position.y = 12.5
	_contact_query = Contact.new(_collision)
	Feedback.style_seed(_art, bullet_effect, _rules, _child) # 颜色、大小只影响画面。
	impact_resolved.connect(_resolve_splash)

## [param delta] 为战斗秒。制导只生成物理路径，实际碰撞由公共连续扫掠裁决。
func _physics_process(delta: float) -> void:
	if _shot == null or not is_attack_active() or (not _guided and not _shot.game.zombie_manager.is_lane_open(lane)):
		queue_free()
		return
	_age += delta
	var drift_time: float = WIND_DRIFT_TIME if _wind else NORMAL_SPEED.z # 原版减速时长。
	var settle_speed: float = WIND_SPEED.z if _wind else NORMAL_SPEED.y # 原版稳定漂移速度。
	var speed_now: float = lerpf(_initial_x_speed, settle_speed, minf(1.0, _age / drift_time)) # 当前速度。
	var previous: Vector2 = global_position # 本物理步真实起点。
	var drift_age: float = minf(_age, HEIGHT_DRIFT_TIME) # 原版高度漂移时间。
	var lift: float = _initial_height_speed * drift_age * (1.0 - drift_age / (HEIGHT_DRIFT_TIME * 2.0)) # 正值向上。
	var target: Character000Base = _guidance_target(delta) if _guided else null # 本步有效制导目标。
	var locked_area: Area2D = null # 已知实时受击框加入公共几何查询，但无优先命中权。
	var finish: Vector2 # 本步实际世界终点。
	var ground_end: float # 本步终点的平面地面投影。
	if is_instance_valid(target):
		locked_area = target.hurt_box_component.hurt_box_real
		var point: Vector2 = _aim_point(target) # 真实启用形状的世界中心。
		var aim: Vector2 = point - (_collision.global_position - previous) # 将弹体碰撞中心对准目标。
		var row: int = _aim_lane(target, point) # 只决定影子投影与飞行高度，不限制碰撞。
		finish = previous.move_toward(aim, speed_now * delta)
		var distance: float = previous.distance_to(aim) # 真实路径的全程距离。
		var fraction: float = minf(1.0, speed_now * delta / distance) if distance > 0.0 else 1.0 # 同步插值脚线。
		ground_end = lerpf(_ground_base, _row_base(row), fraction)
	else:
		var row: int = _nearest_open_lane(_ground_base) if _guided else lane # 失锁后沿当前空间恢复原生漂移。
		if row < 0:
			queue_free()
			return
		var remaining: float = _row_base(row) - _ground_base # 尚未回到目标脚线的距离。
		var across_speed: float = minf(LANE_SPEED, sqrt(2.0 * LANE_RESISTANCE * absf(remaining))) # 原版换行阻尼。
		ground_end = move_toward(_ground_base, _row_base(row), across_speed * delta)
		var next_x: float = previous.x + direction.x * speed_now * delta # 原生前向漂移。
		finish = Vector2(next_x, ground_end + _slope_y(next_x) - _launch_height - lift)
	_step_start = previous
	_step_finish = finish
	_step_ground_end = ground_end
	_sweeping = true
	var continues: bool = _contact_query.advance(self, previous, finish, locked_area) # 唯一碰撞与穿透执行入口。
	_sweeping = false
	if not continues:
		return
	_ground_base = ground_end
	if _guided:
		_travelled += previous.distance_to(global_position)
		# 真正跨行后更新表现行；失去制导时高度连续，不跳到目标行的脚线。
		_set_flight_lane(_nearest_open_lane(_ground_base))
		_launch_height = _ground_base + _slope_y(global_position.x) - global_position.y - lift
	bullet_shadow.global_position = Vector2(global_position.x, _ground_base + _slope_y(global_position.x))
	var view: Rect2 = BloomerangFlightQuery.screen_rect(self).grow(VIEW_EDGE_MARGIN) # 保留原视口缓冲。
	var range_used: float = _travelled if _guided else absf(global_position.x - start_world_position.x) # 制导按实际行程计。
	if range_used >= max_distance or (direction.x >= 0.0 and global_position.x >= view.end.x) \
			or (direction.x < 0.0 and global_position.x <= view.position.x):
		_finish_projectile(ExitCause.RANGE)

## [param x] 为世界横坐标；无坡面时返回零高度。
func _slope_y(x: float) -> float:
	return BloomerangFlightQuery.height_at(_shot.game.main_game_slope, x)

## [param row] 为已经验证的真实行，返回不含坡度的出怪脚线。
func _row_base(row: int) -> float:
	return _shot.game.zombie_manager.all_zombie_rows[row].zombie_create_position.global_position.y

## [param row] 与 [param x] 决定当前地形上的实际脚点。
func _ground_y(row: int, x: float) -> float:
	return _row_base(row) + _slope_y(x)

## [param ground] 为平面地面投影；返回最近开放行，无开放行时返回 -1。
func _nearest_open_lane(ground: float) -> int:
	var manager: ZombieManager = _shot.game.zombie_manager # 使用当前棋盘开放行。
	var best: int = -1 # 无合法行时保留空结果。
	var distance: float = INF # 当前最短纵向距离。
	for row: int in manager.all_zombie_rows.size(): # 只比较开放行。
		if not manager.is_lane_open(row):
			continue
		var candidate: float = absf(_row_base(row) - ground) # 与脚线距离。
		if candidate < distance:
			distance = candidate
			best = row
	return best

## [param row] 是空间飞行所在行，只用于原生层级及兼容读者，不赋予该行独占碰撞权。
func _set_flight_lane(row: int) -> void:
	if row >= 0 and lane != row:
		lane = row
		z_index = row * 50 + 45

## [param point] 为本步真实接触点，返回对应的平面地面投影。
func _ground_at_contact(point: Vector2) -> float:
	if not _sweeping:
		return _ground_base
	var motion: Vector2 = _step_finish - _step_start # 本次真实直线路径。
	var fraction: float = clampf((point - _step_start).dot(motion) / motion.length_squared(), 0.0, 1.0) if motion.length_squared() > 0.0 else 0.0 # 接触比例。
	return lerpf(_ground_base, _step_ground_end, fraction)

## [param target] 的物理受击区当前启用形状决定制导点，空形状返回 INF。
func _aim_point(target: Character000Base) -> Vector2:
	var area: Area2D = target.hurt_box_component.hurt_box_real # 真实承伤区。
	if not is_instance_valid(area) or not area.monitorable or (area.collision_layer & area_2d_attack.collision_mask) == 0:
		return Vector2.INF
	var primary := area.get_node_or_null(^"CollisionShape2D") as CollisionShape2D # 常见单形状快速入口。
	if is_instance_valid(primary) and not primary.disabled and primary.shape != null:
		return primary.to_global(primary.shape.get_rect().get_center())
	var best: Vector2 = Vector2.INF # 多形状时选最近启用形状，避免追逐区域原点或已禁用框。
	var distance: float = INF # 当前最近点的距离平方。
	for owner_id: int in area.get_shape_owners(): # 读取真实形状所有者。
		if area.is_shape_owner_disabled(owner_id):
			continue
		var pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id) # 当前真实变换。
		for index: int in area.shape_owner_get_shape_count(owner_id): # 每个启用形状独立候选。
			var shape: Shape2D = area.shape_owner_get_shape(owner_id, index) # 实际物理形状。
			if shape == null:
				continue
			var point: Vector2 = pose * shape.get_rect().get_center() # 当前形状中心。
			var candidate: float = global_position.distance_squared_to(point) # 最近真实受击点。
			if candidate < distance:
				distance = candidate
				best = point
	return best

## [param target] 的可接触行中选择最接近 [param ground] 的开放行；普通角色仅覆盖本行。
func _target_contact_lane(target: Character000Base, ground: float) -> int:
	if target is ZB000Base:
		return _nearest_open_lane(ground)
	var manager: ZombieManager = _shot.game.zombie_manager # 逻辑行开放状态。
	var best: int = -1 # 无开放的受击行。
	var distance: float = INF # 多行载具按实际命中投影选行。
	if not target is Zombie000Base:
		return target.lane if manager.is_lane_open(target.lane) else -1
	for row: int in manager.all_zombie_rows.size(): # 普通及多行僵尸统一使用覆盖协议。
		if not manager.is_lane_open(row) or not target.covers_attack_lane(row):
			continue
		var candidate: float = absf(_row_base(row) - ground) # 选择实际接触附近的覆盖行。
		if candidate < distance:
			distance = candidate
			best = row
	return best

## [param target] 与真实受击中心 [param point] 确定制导地面投影；不改变接触资格。
func _aim_lane(target: Character000Base, point: Vector2) -> int:
	if target is ZB000Base:
		return _nearest_open_lane(point.y + 30.0 - _slope_y(point.x)) # 大型敌人按受击点投影。
	return _target_contact_lane(target, _ground_base)

## [param target] 必须仍可实际命中，且当前受击形状与开放行有效。
func _valid_lock(target: Character000Base) -> bool:
	if not DetectComponent.matches_homing_target(target, can_attack_zombie_status) or not _shot.game.is_ancestor_of(target):
		return false
	if not _can_attack_character(target, false):
		return false
	var point: Vector2 = _aim_point(target) # 无真实形状不能维持制导。
	return point.is_finite() and _aim_lane(target, point) >= 0

## [param delta] 推进空场重查；有效锁定不重新遍历敌人，失效时立即从当前位置寻找新目标。
func _guidance_target(delta: float) -> Character000Base:
	if _locked_id != 0:
		var target: Character000Base = instance_from_id(_locked_id) as Character000Base if is_instance_id_valid(_locked_id) else null # 身份可能已经释放。
		if _valid_lock(target):
			return target
		_locked_id = 0
		_search_remaining = 0.0
	_search_remaining -= delta
	if _search_remaining > 0.0:
		return null
	_search_remaining = REACQUIRE_INTERVAL
	var best: Character000Base = null # 前向最近的合法未接触目标。
	var distance: float = INF # 距离平方，避免开方。
	for candidate: Character000Base in _shot.game.plant_target_query.field_targets(_shot.game, can_attack_zombie_status): # 共享战场候选快照。
		if not _valid_lock(candidate):
			continue
		var point: Vector2 = _aim_point(candidate) # 当前真实受击中心。
		var row: int = _aim_lane(candidate, point) # 新锁定仍遵守转职开放范围。
		if not _rules.all_lanes and absi(row - _origin_lane) > 1:
			continue
		if (point.x - global_position.x) * direction.x < 0.0:
			continue # 不向原发射方向后方重新拉扯。
		var candidate_distance: float = global_position.distance_squared_to(point) # 从种子而非母株计算。
		if best == null or candidate_distance < distance or (candidate_distance == distance and candidate.get_instance_id() < best.get_instance_id()):
			best = candidate
			distance = candidate_distance
	if is_instance_valid(best):
		_locked_id = best.get_instance_id()
	return best

## [param enemy] 保留原生阵营、受击状态与去重；空间制导不按锁定身份或目标行筛掉真实接触。
## [param check_lane] 为通用行约束参数，非制导种子保持原版选行。
func _can_attack_character(enemy: Character000Base, check_lane: bool = true) -> bool:
	if not is_instance_valid(enemy) or enemy.is_hypno or _promotion_hit_ids.has(enemy.get_instance_id()):
		return false
	if _guided:
		return super(enemy, false) and _target_contact_lane(enemy, _ground_at_contact(global_position)) >= 0
	if check_lane and enemy is Zombie000Base:
		return enemy.covers_attack_lane(lane) and super(enemy, false)
	return super(enemy, check_lane)

## 每次独立碰撞重置爆炸去重账本；同一弹直接接触的身份由原生穿透入口持续记忆。
func attack_once(enemy: Character000Base):
	if is_instance_valid(enemy) and not _can_attack_character(enemy):
		return
	var outer_lane: int = _impact_lane # 同弹同步重入时保留外层命中的空间上下文。
	var outer_point: Vector2 = _impact_point # 外层实际接触点。
	var outer_cell: PlantCell = _impact_cell # 外层已冻结的爆炸地块。
	_impact_point = global_position
	_impact_lane = _target_contact_lane(enemy, _ground_at_contact(_impact_point)) if _guided and is_instance_valid(enemy) else lane
	_impact_cell = Impact.center_cell(_shot, _impact_lane, Vector2(_impact_point.x, _ground_y(_impact_lane, _impact_point.x))) if _impact_lane >= 0 else null
	hit_scope.reset_claims()
	for identity: int in _excluded: # 分裂源身份在每个爆炸账本中同样排除。
		hit_scope.exclude_identity(identity)
	super(enemy)
	_impact_lane = outer_lane
	_impact_point = outer_point
	_impact_cell = outer_cell

## [param direct] 为已命中的接触对象；[param _point] 由公共事务发出，空间上下文在扣血前冻结。
func _resolve_splash(direct: Character000Base, _point: Vector2) -> void:
	if not is_attack_active() or not is_instance_valid(direct) or _impact_lane < 0:
		return
	var row: int = _impact_lane # 本次命中冻结的行，绝不读取远端制导行。
	var point: Vector2 = _impact_point # 本次真实碰撞点。
	if direct.get_instance_id() == _locked_id:
		_locked_id = 0 # 保留剩余穿透额度；下一步重新制导，普通拦截仍维持原锁定。
		_search_remaining = 0.0
	var receipt: Dictionary = _resolved_receipt if _resolved_receipt is Dictionary else {} # 直击真实承伤回执。
	Impact.apply_status(_rules, _shot, receipt)
	Impact.splash(self, _rules, _shot, direct, row, _impact_cell, scale_payload_damage(_splash_damage), _excluded)
	if _rules.split and not _child and not receipt.is_empty() and not receipt.get("duplicate_hit", false):
		var blocked: Dictionary[int, bool] = {direct.get_instance_id(): true} # 不再攻击产生分裂的源敌人。
		var recipient: Character000Base = receipt.get("recipient") as Character000Base # 真实承伤者也排除。
		if is_instance_valid(recipient):
			blocked[recipient.get_instance_id()] = true
		_spawn_children.call_deferred(point, row, blocked) # 碰撞回调不直接修改物理树。

## 在物理回调结束后把分裂交给同一弹体工厂，避免碰撞树重入。
func _spawn_children(point: Vector2, row: int, blocked: Dictionary[int, bool]) -> void:
	Impact.spawn_children(self, _shot, _rules, point, row, blocked, scale_payload_damage(_splash_damage))

## 仅合并转职密集爆裂的表现；[param _enemy] 不参与伤害判定。
func _should_show_impact(_enemy: Character000Base) -> bool:
	return Feedback.allow_impact(_rules, _shot, _impact_cell)

## 同步命中事务期间，特效从冻结的真实接触点播放，而非目标受击区中心。
## 环境碰撞没有角色命中上下文时沿用现有特效位置。
func has_impact_context() -> bool:
	return _impact_lane >= 0

## 由本弹原生爆裂表现读取；仅在 [method has_impact_context] 为真时有效。
func impact_effect_position() -> Vector2:
	return _impact_point

## 普通目标的爆裂层级按实际受击行，僵王仍由公共表现入口安排绝对层级。
func impact_effect_layer() -> int:
	return _impact_lane * 50 + 45
