## 电球沿真实世界轨迹穿透，独立按半秒节奏向附近敌人放电。
extends Node2D
class_name ElectricPeaProjectile

## 从共享图集播放球面与方向电光的飞行表现。
const ProjectileVisual = preload("res://scripts/fx/electric_pea_flight_sprite.gd")
## 原版电球在坡面坐标内的飞行速率，单位为世界像素每秒。
const SPEED: float = 180.0
## 每次邻近放电之间的游戏秒数。
const BOLT_INTERVAL: float = 0.5
## 三种普通球的循环片段。
const PROJECTILE_CLIPS: Array[StringName] = [&"projectile", &"projectile2", &"projectile3"]

## 只为坡面保留连续电球的地块投影，完成同步受击结算后重读。
const LANE_GEOMETRY_META: StringName = &"_electric_pea_lane_centers"

## 冻结战局、伤害与来源；须在入树前配置。
var shot: ElectricPeaShotContext
## 离手前设置的坡面相对方向；入树后固定，不吸附邻行或追随母株。
var flight_direction: Vector2 = Vector2.RIGHT
## 入树时冻结的坡面相对速度，单位为世界像素每秒；所有方向保持相同速率。
var velocity: Vector2 = Vector2.ZERO
## 最近物理帧的世界速度，包含屋顶高度变化，供弹体表现对齐真实运动。
var frame_velocity: Vector2 = Vector2.ZERO
## 仅离手时读取的原始地块，用于冻结枪口到地面中心的高度差。
var launch_origin: PlantCell
## 已离手的学校快照不保留地块节点，只保留原生高度校准。
var frozen_launch_height_offset: float = INF
## 是否为分裂后代，决定尺寸、伤害及是否仍可分裂。
var is_child_ball: bool = false
## 原生中球或侧球的伤害权重；分裂保留原球权重，独立于后代与火炬倍率。
var damage_weight: float = 1.0
## 放电的当前攻击行，随斜向飞行更新。
var _lane: int = -1
## 原始飞行坡面，母株移除不改变已经离手的轨迹。
var _slope: MainGameSlope
## 当前坡面相对高度，按固定二维速度推进，单位为世界像素。
var _level_y: float = 0.0
## 枪口到地格中心的固定高度差；后代继承，避免跨行定位受弹体离地高度影响。
var _lane_height_offset: float = 0.0
## 距下次放电的游戏秒数；首轮采用原版随机相位。
var _bolt_remaining: float = 0.0
## 每枚球的直击记录，独立于每轮放电目标。
var _contact_ids: Dictionary[int, bool] = {}
## 本颗球的实际承伤去重；多枚弹体各自允许独立伤害，保护者代伤同弹只结算一次。
var _hit_scope: CombatHitScope = CombatHitScope.new()
## 每枚球独立碰撞大小和连续碰撞查询器。
var _query: ElectricPeaFlightQuery
## 生存秒数限制永久追随弹体的镜头造成的泄漏。
var _elapsed: float = 0.0
## 跟随速度调整的寿命上界。
var _lifetime: float = 0.0
## 外部派生球可提供自身寿命上限（秒）；0保留原版射程推导。
var lifetime_limit: float = 0.0
## 折算转职后的坡面相对飞行速率，单位为世界像素每秒。
var _speed: float = SPEED
## 小球仅乘一次比例，普通球保持离手伤害。
var _damage_multiplier: float = 1.0
## 独立电球同样只接受一次火炬；不修改多球共享出手快照。
var torchwood_infusion: RefCounted
## 普通点火与转职分别去重，后代继承同一资格。
var torchwood_base_boosted: bool = false
## 独立电球复用同一个表面实现；只在真正过火时绑定。
const HeatSurface = preload("res://scripts/fx/bullet_effect/torchwood_heat_surface.gd")
var _heat_applied: bool = false
## 电球扫掠的独立引爆账本，护卫代伤也只计一次。
const TorchCharge = preload("res://scripts/adventure/research/torchwood_charge_ledger.gd")
var _torchwood_charge_ledger: RefCounted
const TorchContact = preload("res://scripts/adventure/research/torchwood_flight_contact.gd")
const TorchLoki = preload("res://scripts/adventure/research/torchwood_loki_payload.gd")
## 跟随逻辑物理帧更新的方向性电球表现，暂停时保持静止。
var _flight_visual: ProjectileVisual


## 入树后建立独立表现和放电计时；无有效战局时直接释放。
func _ready() -> void:
	if shot == null or not shot.is_active():
		_retire()
		return
	# 暂停时仍核对战场身份，换场立即清掉旧弹。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lane = shot.lane if _lane < 0 else _lane
	z_index = _lane * 50 + 45
	_slope = shot.game.main_game_slope
	_level_y = _height_above_slope(global_position)
	if is_finite(frozen_launch_height_offset):
		_lane_height_offset = frozen_launch_height_offset
	elif is_instance_valid(launch_origin):
		var ground: Vector2 = launch_origin.get_global_rect().get_center() # 普通棋盘用格心校准。
		if shot.board.uses_projected_combat_lanes():
			ground = launch_origin.get_spawn_global_position()
		_lane_height_offset = _height_above_slope(ground) - _level_y
	launch_origin = null
	_speed = SPEED * shot.promotions.speed_multiplier
	velocity = flight_direction.normalized() * _speed
	frame_velocity = velocity
	_bolt_remaining = BOLT_INTERVAL if is_child_ball else randf_range(0.0, BOLT_INTERVAL)
	_lifetime = maxf(8.0 * SPEED, _screen_rect().size.x * 2.0) / _speed
	if lifetime_limit>0.0:
		_lifetime=minf(_lifetime,lifetime_limit)
	var size_multiplier: float = shot.promotions.split_size if is_child_ball else 1.0 # 小球缩小碰撞与美术。
	_damage_multiplier = damage_weight * (shot.promotions.split_damage if is_child_ball else 1.0)
	_damage_multiplier *= _torchwood_factor()
	_query = ElectricPeaFlightQuery.new(size_multiplier)
	var clip: StringName = PROJECTILE_CLIPS.pick_random() # 保留三种球面循环与原有战斗随机数顺序。
	_flight_visual = ProjectileVisual.new()
	_flight_visual.configure(shot.appearance_rank, is_child_ball, clip)
	_flight_visual.scale *= size_multiplier
	add_child(_flight_visual)
	if torchwood_infusion != null:
		_flight_visual.modulate *= Color.WHITE.lerp(torchwood_infusion.tint(), 0.35)
	elif torchwood_base_boosted:
		_flight_visual.modulate *= Color(1.2, 0.85, 0.58)
	_flight_visual.advance_visual(_elapsed, frame_velocity)
	_apply_torchwood_heat()
	if shot.matrix_damage > 0:
		ElectricPeaMatrix.register_ball(self)


## 向 [param point] 转向至多 [param turn_radians] 弧度。无活动战场或无有效方向时返回失败。
func apply_field_attraction(point: Vector2, turn_radians: float) -> bool:
	if is_queued_for_deletion() or shot==null or not shot.is_active() or velocity.is_zero_approx() or turn_radians<=0.0:
		return false
	var desired: Vector2 = (point-global_position).normalized() # 世界坐标转向，不直接传送弹体。
	if desired.is_zero_approx():
		return false
	velocity=velocity.rotated(clampf(velocity.angle_to(desired),-turn_radians,turn_radians))
	flight_direction=velocity.normalized()
	return true


## [param delta] 为游戏物理秒数。单段直接扫掠，跨越屋顶折点时保留原分段时序。
func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or shot == null or not shot.is_active():
		_retire()
		return
	if get_tree().paused or not BattlePhasePolicy.execution_open(shot.game):
		return
	_elapsed += delta
	if _elapsed >= _lifetime:
		_retire()
		return
	var start: Vector2 = global_position # 本帧真实起点，用于恢复世界速度。
	var start_y: float = _level_y # 保存上一帧的坡面相对高度，不累积屋顶投影误差。
	var advance: Vector2 = velocity * delta # 正向、反向及竖向使用同一速率，不靠tan放大斜向速度。
	_level_y += advance.y
	var finish_x: float = start.x + advance.x # 不继承母株或移动平台的横向位移。
	var finish_y: float = _level_y # 坡面相对高度持续线性变化，经过邻行也不拐平。
	var has_slope: bool = is_instance_valid(_slope) # 常规战场不需要构造折线数组。
	var finish := Vector2(finish_x, finish_y + _slope.get_all_slope_y(finish_x) if has_slope else finish_y) # 世界终点。
	frame_velocity = (finish - start) / delta if delta > 0.0 else velocity
	var cohort: ElectricPeaFlightQuery.FlightCohort # 只在确认单段与相邻弹体连续执行时复用世界几何。
	var segmented: bool = false # 普通平地和未跨段的屋顶都走原单段入口。
	if has_slope:
		var points := ElectricPeaFlightQuery.path_points(start, finish, _slope, start_y, finish_y) # 仅有坡面时需要折点数组。
		segmented = points.size() > 2
		if segmented:
			var eligible := ElectricPeaFlightQuery.all_targets(shot.game) # 跨折点保留本步起始资格。
			for index: int in range(1, points.size()): # 回调可能改变实际起点、战局或暂停状态。
				_move_segment(global_position, points[index], eligible, null)
				if not _can_continue_flight():
					return
	if not segmented:
		var candidates := ElectricPeaFlightQuery.raw_targets(shot.game) # 单段在几何粗筛后检查资格。
		cohort = _query.begin_projectile_candidates(shot.game, self, candidates)
		if _move_segment(start, finish, candidates, cohort) and not _can_continue_flight():
			return
	_flight_visual.advance_visual(_elapsed, frame_velocity)
	_bolt_remaining -= delta
	if _bolt_remaining <= 0.0:
		_bolt_remaining = BOLT_INTERVAL
		ElectricPeaBolt.discharge(shot, global_position, _lane, roundi(shot.bolt_damage * _damage_multiplier),
			torchwood_infusion, _charge_ledger(), cohort)
	var screen: Rect2 = _screen_rect().grow(ElectricPeaFlightQuery.HALF_SIZE) # 给球体边缘留下可见空间。
	if not screen.has_point(global_position):
		_retire()


## 返回扫掠后能否继续移动和放电。同步暂停保留真实高度，离场或分裂立即停止旧球。
func _can_continue_flight() -> bool:
	if is_queued_for_deletion() or not shot.is_active():
		_retire()
		return false
	if get_tree().paused:
		_level_y = _height_above_slope(global_position)
		return false
	return true


## 按弹体的真实地面投影更新攻击行；离板侧弹只选实际存在的最近行，不改变飞行方向。
func _refresh_lane() -> void:
	if not is_child_ball and is_zero_approx(velocity.y):
		return
	var ground: Vector2 = global_position + Vector2(0.0, _lane_height_offset) # 抵消枪口离地高度后再定位。
	var lane: int # 浮台棋盘只按弹体自己的脚点判断是否跨行。
	if shot.board.uses_projected_combat_lanes():
		lane = shot.board.lane_at_foot_y(shot.game.to_local(ground).y)
	elif not is_instance_valid(_slope):
		# 平面格心只依赖棋盘几何，电球与其他弹种交替处理也不必重建。
		lane = shot.board.nearest_flat_lane(ground, _lane)
	else:
		var cohort := ElectricPeaFlightQuery.current_projectile_cohort(shot.game, self) # 同批弹体可共享场地几何。
		lane = ElectricPeaFlightQuery.nearest_lane(shot.board, ground, _slope, _lane) \
			if cohort == null else _nearest_cached_lane(cohort, ground)
	if _lane != lane:
		_lane = lane
		z_index = _lane * 50 + 45


## 只有坡面需要按 [param cohort] 的连续弹体范围重采地形；[param ground] 是当前地面投影。
## 维持原生格心登记顺序和等距判定，失效后读取最新平台位置。
func _nearest_cached_lane(cohort: ElectricPeaFlightQuery.FlightCohort, ground: Vector2) -> int:
	var geometry: Dictionary = cohort.get_meta(LANE_GEOMETRY_META, {}) # 批次独占的坡面几何。
	if geometry.get("generation", -1) != cohort.geometry_generation or geometry.get("board") != shot.board \
			or geometry.get("slope") != _slope:
		var sampled_centers := PackedVector2Array() # 在各格心的实际横坐标处展开坡面。
		var sampled_rows := PackedInt32Array() # 每个中心的实际攻击行，兼容空洞及不规则地块。
		for cell: PlantCell in shot.board.cells(): # 折线和平台当前位姿均参与投影。
			if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree():
				continue
			var center: Vector2 = cell.get_global_rect().get_center() # 舞台当前位姿下的格心。
			center.y -= ElectricPeaFlightQuery.height_at(_slope, center.x)
			sampled_centers.append(center)
			sampled_rows.append(cell.row_col.x)
		geometry = {"generation": cohort.geometry_generation, "board": shot.board, "slope": _slope,
			"centers": sampled_centers, "rows": sampled_rows}
		cohort.set_meta(LANE_GEOMETRY_META, geometry)
	var centers: PackedVector2Array = geometry.centers # 只读访问批次内的格心。
	var rows: PackedInt32Array = geometry.rows # 原地格登记顺序的攻击行。
	var point: Vector2 = ground # 将弹体投影展开至同一平面。
	point.y -= ElectricPeaFlightQuery.height_at(_slope, ground.x)
	var closest: float = INF # 平面最短平方距离。
	var lane: int = _lane # 如果当前没有可见格则沿用已知行。
	for index: int in range(centers.size()): # 用原距离函数和严格小于比较，保留跨行同距顺序。
		var distance: float = point.distance_squared_to(centers[index]) # 本弹到当前格心的平方距离。
		if distance < closest:
			closest = distance
			lane = rows[index]
	return lane


## 沿 [param start] 至 [param finish] 搜索 [param candidates]，先结算最近的真实接触。
## [param cohort] 为当前单段可共享的查询范围，多段飞行各段实时读取目标。
## 返回是否发生了需要重新核对战场与暂停状态的接触。
func _move_segment(start: Vector2, finish: Vector2, candidates: Array[Character000Base],
		cohort: ElectricPeaFlightQuery.FlightCohort) -> bool:
	var mask: int = 0 # 仅有地形或屏障时才需计算本球贯穿类型。
	var obstacle: Vector2 = Vector2.INF # 空旷平地没有障碍，仍逐段查询可被临时屏障改变的棋盘。
	if is_instance_valid(shot.game.main_game_slope) or shot.board.has_linear_projectile_obstacles():
		mask = AttackInteraction.blocking_mask(AttackInteraction.Kind.PROJECTILE, is_child_ball or shot.promotions.split_count <= 0)
		obstacle = AttackPath.first_contact(shot.game, start, finish, _lane if is_zero_approx(velocity.y) and not is_child_ball else -1, mask)
	elif cohort != null and shot.board.torchwood_geometry == null \
			and cohort.outside_segment(start, finish, _query):
		global_position = finish
		_refresh_lane()
		return false
	if obstacle.is_finite():
		if obstacle.is_equal_approx(start):
			shot.board.notify_projectile_obstacle_contact(obstacle, mask)
			_retire()
			return true
		finish = obstacle
	var nearby := _query.overlapping_target_indices(candidates, start, finish, cohort) # 截至首个障碍物的有序候选。
	if nearby.is_empty() and not obstacle.is_finite() and shot.board.torchwood_geometry == null:
		global_position = finish
		_refresh_lane()
		return false
	var torch_contact: Dictionary = _next_torch_contact(start, finish) # 真实接触按比例插入敌人序列。
	var contacts: Array[Dictionary] = [] # 先排序，碰撞顺序独立于场景树顺序。
	for index: int in nearby: # 结算前消费全部有序下标。
		var reference: Variant = candidates[index] # 前一坡段的伤害可能使原候选失效。
		if not is_instance_valid(reference) or _contact_ids.has(reference.get_instance_id()) \
				or not ElectricPeaFlightQuery.can_hit(reference):
			continue
		var target: Character000Base = reference # 已通过当前实例与攻击状态检查。
		if (target is EnemyStructureBase \
				and is_zero_approx(velocity.y) and not is_child_ball and target.lane != _lane):
			continue
		var area: Area2D = target.hurt_box_component.hurt_box_real # 真实区域仍需通过禁用和释放检查。
		var fraction: float = _query.candidate_contact_fraction(index, area, start, finish, cohort) # 连出生重叠一起检查。
		if is_finite(fraction):
			contacts.append({"target": target, "fraction": fraction})
	if contacts.is_empty() and shot.board.torchwood_geometry == null and not obstacle.is_finite():
		global_position = finish
		_refresh_lane()
		return false
	if contacts.size() > 1:
		contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.fraction) < float(b.fraction)) # a、b 为两次待结算接触。
	var splitting: bool = not is_child_ball and shot.promotions.split_count > 0 # 后代始终继续穿透。
	for contact: Dictionary in contacts: # 每次攻击后重查战局与下一个目标。
		if not shot.is_active() or get_tree().paused:
			return true
		if obstacle.is_finite() and float(contact.fraction) >= 1.0:
			break # 同点先阻挡，再判其他接触。
		for _torch_step: int in 2: # 两类强化独立去重，回调失效也不会形成无限循环。
			if torch_contact.is_empty() or float(torch_contact.fraction) > float(contact.fraction):
				break
			if _consume_torch_contact(torch_contact, start, finish):
				return true
			torch_contact = _next_torch_contact(start, finish)
		var target: Variant = contact.target # 弱引用经受击回调可能已经失效。
		if not is_instance_valid(target) or not ElectricPeaFlightQuery.can_hit(target):
			continue
		var target_id: int = target.get_instance_id() # 即使后续死亡仍能屏蔽子球出生碰撞。
		_contact_ids[target_id] = true
		global_position = start.lerp(finish, float(contact.fraction))
		_refresh_lane()
		var kind := ElectricPeaShotContext.HitKind.SPLIT if splitting else ElectricPeaShotContext.HitKind.CONTACT # 只有母球首次合法接触可触发分裂，后代不再递归。
		var receipt: Dictionary = {} # 火炬效果沿用真实承伤者，不在电球源快照上污染其他电球。
		shot.hit(target, roundi(shot.contact_damage * _damage_multiplier), kind, _hit_scope, receipt, not torchwood_base_boosted and torchwood_infusion == null and torch_contact.is_empty())
		if torchwood_infusion != null and TorchCharge.valid_receipt(receipt):
			var ledger: RefCounted = _charge_ledger() # 接触与放电共享本球的预算。
			var weight: float = ledger.consume(receipt.recipient.get_instance_id(), TorchCharge.DIRECT_WEIGHT) if ledger != null else 0.0
			torchwood_infusion.after_hit(receipt.recipient, weight)
		if splitting:
			if shot.is_active():
				# 接触与分裂作为同一事件完成；若受击回调暂停，后代留在命中点等待恢复。
				_split(target_id)
			_retire()
			return true
		if not shot.is_active() or get_tree().paused:
			return true
	for _torch_step: int in 2: # 此段最多兑现两类强化。
		if torch_contact.is_empty() or (obstacle.is_finite() and float(torch_contact.fraction) >= 1.0):
			break
		if _consume_torch_contact(torch_contact, start, finish):
			return true
		torch_contact = _next_torch_contact(start, finish)
	global_position = finish
	_refresh_lane()
	if obstacle.is_finite():
		shot.board.notify_projectile_obstacle_contact(obstacle, mask)
		_retire()
	return true


## 仅带引爆的电球需要跨真实命中保留账本；同一球的周期放电与接触共用。
func _charge_ledger() -> RefCounted:
	if torchwood_infusion == null or not torchwood_infusion.rules.has("torchwood_detonation"):
		return null
	if _torchwood_charge_ledger == null:
		_torchwood_charge_ledger = TorchCharge.new()
	return _torchwood_charge_ledger


## 普通与转职火炬以同一加算公式结算，不污染多球共享攻击上下文。
func _torchwood_factor() -> float:
	return Bullet000Base.combined_torchwood_factor(torchwood_base_boosted, torchwood_infusion)

## 沿 [param start] 到 [param finish] 查找下一处火炬接触，无有效火焰索引或强化已完成时返回空字典。
## 每段至多获得基础和转职两次强化，接触顺序和其他目标共用同一条扫掠线。
func _next_torch_contact(start: Vector2, finish: Vector2) -> Dictionary:
	if shot.board.torchwood_geometry == null or (torchwood_base_boosted and torchwood_infusion != null):
		return {}
	return TorchContact.first_shape(self, _query.probe_shape(), Transform2D(0.0,start), finish-start,
		func(torch: Plant023TorchWood) -> bool: return TorchContact.independent_eligible(torch, not torchwood_base_boosted, torchwood_infusion == null))

## 过火与接触目标按扫掠顺序结算。洛基成功变形即停止旧球的直击、放电与分裂。
func _consume_torch_contact(contact: Dictionary, start: Vector2, finish: Vector2) -> bool:
	var torch: Plant023TorchWood = contact.torch # 查询已经确认当前真实接触。
	if not is_instance_valid(torch):
		return false
	var previous: float = _torchwood_factor()
	var new_infusion: RefCounted = torch.capture_infusion() if torchwood_infusion == null else null
	torchwood_base_boosted = true
	if new_infusion != null:
		torchwood_infusion = new_infusion
	_damage_multiplier *= _torchwood_factor() / previous
	if new_infusion != null:
		_flight_visual.modulate *= Color.WHITE.lerp(new_infusion.tint(), 0.35)
		new_infusion.present(start.lerp(finish, float(contact.fraction)), flight_direction)
		_apply_torchwood_heat()
		if new_infusion.randomize_payload:
			global_position = start.lerp(finish, float(contact.fraction))
			return TorchLoki.morph_electric(self, new_infusion, shot.morph_source_multiplier * _damage_multiplier)
	elif previous < _torchwood_factor():
		_flight_visual.modulate *= Color(1.2, 0.85, 0.58)
		_apply_torchwood_heat()
	return false

## 实际球面和方向光层沿用原生图集与现有材质，不创建额外节点。
func _apply_torchwood_heat() -> void:
	if _heat_applied or not (torchwood_base_boosted or torchwood_infusion != null) or DisplayServer.get_name() == "headless":
		return
	_heat_applied = true
	HeatSurface.apply_tree(_flight_visual)

## 在撞击点向整圈分层散射；[param parent_target_id] 标记小球出生时必须绕过的母命中目标。
func _split(parent_target_id: int) -> void:
	var count: int = shot.promotions.split_count # 各子球随机占据不同扇区，避免重合方向。
	var segment: float = TAU / count # 等分整圈；三颗子球的基准方向彼此相隔120度。
	var phase: float = randf_range(0.0, TAU) # 每次分裂整体旋转，避免固定向右的偏向。
	var jitter: float = minf(segment * 0.1, deg_to_rad(12.0)) # 有限抖动保证三颗不会全部挤入同一半圆。
	for index: int in range(count): # 各子球从同一个命中点离手并独立放电。
		var child: ElectricPeaProjectile = get_script().new() # 同一弹体实现，后代不再分裂。
		child.shot = shot
		child.damage_weight = damage_weight
		child.torchwood_infusion = torchwood_infusion
		child.torchwood_base_boosted = torchwood_base_boosted
		child.is_child_ball = true
		child._lane = _lane
		child._lane_height_offset = _lane_height_offset
		child._contact_ids[parent_target_id] = true
		child.flight_direction = Vector2.from_angle(phase + float(index) * segment + randf_range(-jitter, jitter))
		child.position = get_parent().to_local(global_position)
		ProjectileRuntime.attach(get_parent(), child)


## 将 [param point] 换算为扣除当前坡面的世界高度。
func _height_above_slope(point: Vector2) -> float:
	return point.y - ElectricPeaFlightQuery.height_at(_slope, point.x)


## 返回当前镜头的世界可见矩形，兼容平移和缩放。
func _screen_rect() -> Rect2:
	return get_canvas_transform().affine_inverse() * get_viewport_rect()

## End the simulation immediately; queue_free only handles tree ownership.
func _retire() -> void:
	set_physics_process(false)
	queue_free()
