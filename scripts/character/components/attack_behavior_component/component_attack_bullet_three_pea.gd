## 原生齐射与转职共享当前攻击行。额外发数由同一时钟排开，不创建等待协程。
extends AttackComponentBulletBase
class_name AttackComponentBulletThreePea

## 并入同路的相邻豌豆出生间距，单位为世界像素。
const MERGED_PEA_SPACING: float = 18.0
## 原始齐射补发间隔与高能脉冲间隔，单位为游戏秒；连发倍率在实际压缩后统一应用。
const PEA_INTERVAL: float = 0.080
const LASER_INTERVAL: float = 0.20
## 连发时间扩大到原来的两倍，保持每轮发数、单发伤害与普通单发不变。
const BURST_INTERVAL_SCALE: float = 2.0
## 齐射占周期的最大比例，剩余时间留给下一次原生攻击动画。
const BURST_CYCLE_SHARE: float = 0.84
## 裁出棋盘外余量，保留临近进场的敌人。
const OFFBOARD_MARGIN: float = 72.0
## 延迟加载独立弹型，不将战斗贴图纳入启动入口。
const LASER_SCENE: String = "res://scenes/bullet/bullet_three_pea_laser.tscn"
const KINETIC_SCENE: String = "res://scenes/bullet/bullet_three_pea_kinetic.tscn"
## 命中规则由单株冻结，已离手的攻击与火炬升级都保留这份规则。
const ImpactRules = preload("res://scripts/bullet/three_pea_impact_rules.gd")
const AttackPlan = preload("res://scripts/battle/plant_attack_plan.gd")
const ImpactSnapshot = preload("res://scripts/bullet/three_pea_impact_snapshot.gd")
const LaserTask=preload("res://scripts/character/components/attack_behavior_component/three_pea_laser_phase_task.gd")
## 终结增伤步长与技能目录共用，实际发数仍由每轮冻结配额决定。
const Books = preload("res://scripts/adventure/research/research_threepeater_promotion_books.gd")
## 三路光束保持同一配色体系，在近白芯下仍有微小差别。
const LANE_TINTS := [Color(0.16, 1.0, 0.67), Color(0.51, 1.0, 0.42), Color(0.19, 0.88, 1.0)]

## 绑定在三个动画口型内的高能炮口，按画面从上到下对应逻辑攻击行。
@export var laser_muzzles: Array[Marker2D] = []

## 高能和动能源自合法冻结路径。
var laser_enabled: bool = false
var kinetic_enabled: bool = false
## 终结用于增伤计数的同路发数上限；零表示未选择终结。
var finisher_cap: int = 0

## 已点火的齐射冻结战局与出膛伤害，不持有已退场的母株。
var _shot: RepeaterShotContext
## 已选择的实体弹场景，后续批次直接复用。
var _pea_scene: PackedScene
## 可贯穿的脉冲场景，首次出膛才加载。
var _laser_scene: PackedScene
## 普通豌豆的待发轮数；每轮每条逻辑路径一发。
var _pea_rounds: int = 0
## 本轮冻结总发数及洪流全伤批次；战中补种只改变下一次齐射。
var _pea_total_rounds: int = 0
var _pea_flood_rounds: int = 0
## 激光各逻辑路径剩余的脉冲次数，边路多余发数先并回本行。
var _laser_rounds := PackedInt32Array([0, 0, 0])
## 每路原生全伤脉冲配额，合流时与增补半伤脉冲分别计数。
var _laser_full_rounds := PackedInt32Array([0, 0, 0])
## 当前齐射内的剩余延时和固定间隔。
var _next_pulse: float = 0.0
var _pulse_interval: float = 0.0
## 单株的催折计数由此对象共享；非命中类分支保持空值。
var _impact_rules: ImpactRules
## 此次齐射冻结方向和战局的命中回调。
var _shot_impact: Callable
## 记录此次齐射各实际攻击行已发射的弹量，从上至下。
var _fired_in_lane: Dictionary[int,int] = {}

## 保留跨行索敌，子弹按实际选中的攻击行命中。
func _ready() -> void:
	super()
	is_lane = true
	set_physics_process(false)

## 从 [param rule] 读取一次真实的命中型转职配置。
func configure_impact(rule: Dictionary) -> void:
	if _impact_rules == null:
		_impact_rules = ImpactRules.new()
	_impact_rules.configure(rule)

## 三路固定方向及高能脉冲均可冻结为无目标载荷。
func supports_native_unbound_payload() -> bool:
	return true

## 开始或恢复索敌时先沿用原生首发等待，再同步后续齐射周期，不重启首发时钟。
func attack_start() -> void:
	super()
	_sync_volley_cycle(false)

## 下一轮请求不能覆盖仍在兑现的齐射；补种、攻速来源改变后重新计算后续周期。
func request_attack_animation() -> void:
	if _has_pending():
		return
	_sync_volley_cycle(true)
	super()

## [param count] 是冻结的每路发数；激光为极窄棋盘保留三路全部合流的容量。
func _possible_pulses(count: int) -> int:
	return count * 3 if laser_enabled else count

## [param count] 为实际发数，[param rate] 为合成攻击时钟倍率。
## 先按原节奏计算压缩后的间隔，再整体放慢，防止满层时增大常量被压缩抵消。
func _burst_spacing(count: int, rate: float) -> float:
	var raw_interval: float = LASER_INTERVAL if laser_enabled else PEA_INTERVAL # 原有未压缩连发间隔。
	var gaps: int = maxi(1, _possible_pulses(count) - 1) # 原有最大可能脉冲间隙数。
	return BURST_INTERVAL_SCALE * minf(raw_interval, (attack_cd / rate) * BURST_CYCLE_SHARE / gaps)

## [param restart_running] 为真时，周期变动发生于请求或离手刻点，重设正在运行的下一轮时钟。
## 外部配方接管时不介入其专有节奏；低层若能完成整串连发，维持原始攻击周期。
func _sync_volley_cycle(restart_running: bool) -> void:
	if not is_instance_valid(bullet_attack_cd_timer) or not is_instance_valid(owner) or cadence != null or shoot_override.is_valid():
		return
	var count: int = owner.shots_per_ray() # 下轮真实配额，已离手的本轮仍持有原快照。
	var rate: float = maxf(0.1, bullet_attack_cd_timer.speed_scale) # 与原生 SpeedTimer 共用攻速合成。
	var gaps: int = maxi(0, _possible_pulses(count) - 1) # 单发无需延长周期。
	var period: float = maxf(attack_cd, _burst_spacing(count, rate) * gaps * rate / BURST_CYCLE_SHARE) # 基础时钟秒，保证整轮可兑现。
	if is_equal_approx(period, bullet_attack_cd_timer.base_wait_time):
		return
	if restart_running and not bullet_attack_cd_timer.is_stopped():
		bullet_attack_cd_timer.start_scaled(period)
	else:
		bullet_attack_cd_timer.base_wait_time = period

## 原版动画刻点开始第一次齐射；只有实际拥有多发时才启动物理时间表。
func _shoot_bullet() -> void:
	if dispatch_external_payload():
		return
	var game: MainGameManager = Global.main_game # 核对动画仍属于当前战场。
	if not _can_fire(game) or _has_pending():
		return # 额外攻速或重复动画请求不得丢弃上轮已承诺的发数。
	_sync_volley_cycle(true)
	var count: int = owner.shots_per_ray() # 洪流、陷阵及边路均从各路径的真实配额出发。
	if not laser_enabled and not kinetic_enabled and count == 1 and _impact_rules == null and finisher_cap == 0:
		_fire_peas(game, false)
		play_throw_sfx()
		return
	_shot = RepeaterShotContext.from_plant(owner)
	if _shot == null:
		return
	var frozen: RepeaterShotContext = _shot # 命中词条和弹体直接持有出膛快照，原株退场不撤销已发攻击。
	_fired_in_lane.clear()
	if _impact_rules != null:
		var impact:=ImpactSnapshot.new()
		impact.configure(_impact_rules,frozen,-1.0 if _direction(1).x<0.0 else 1.0)
		_shot_impact=ImpactSnapshot.apply_bound.bind(impact)
	if laser_enabled:
		if _laser_scene == null:
			_laser_scene = load(LASER_SCENE) as PackedScene
		_laser_rounds.fill(count)
		_laser_full_rounds.fill(1)
	else:
		_pea_rounds = count
		_pea_total_rounds = count
		_pea_flood_rounds = owner.flood_shots_per_ray()
	var rate: float = maxf(0.1, bullet_attack_cd_timer.speed_scale) # 冻结本轮真实攻速；下一轮才采样新的倍率。
	_pulse_interval = _burst_spacing(count, rate)
	_next_pulse = _pulse_interval
	if not laser_enabled:
		play_throw_sfx() # 整串实弹用一次出膛声，避免十二轮重叠占用音轨。
	_fire_pulse()
	if _has_pending():
		set_physics_process(true)
	else:
		_clear_pending()

## 一次待发序列是否还有额外批次。
func _has_pending() -> bool:
	return _pea_rounds > 0 or _laser_rounds[0] > 0 or _laser_rounds[1] > 0 or _laser_rounds[2] > 0

## 清掉尚未出膛的攻击；实体弹已有独立战局快照。
func _clear_pending() -> void:
	_pea_rounds = 0
	_pea_total_rounds = 0
	_pea_flood_rounds = 0
	_laser_rounds.fill(0)
	_laser_full_rounds.fill(0)
	_shot = null
	_shot_impact = Callable()
	set_physics_process(false)

## 推进 [param delta]；倍速下可在同一帧补齐到期批次，循环上界由单轮发数决定。
func _physics_process(delta: float) -> void:
	if is_instance_valid(owner) and not owner.is_death and not owner.phase_allows_attack():
		return # 未离手的原生多批次节奏保留到黑白恢复。
	if _shot == null or not _shot.is_active() or not _can_fire(_shot.game):
		_clear_pending()
		return
	_next_pulse -= delta
	while _next_pulse <= 0.0 and _has_pending():
		_next_pulse += _pulse_interval
		_fire_pulse()
		if not _shot.is_active() or not _can_fire(_shot.game):
			break
	if not _has_pending() or not _shot.is_active():
		_clear_pending()

## [param game] 必须是仍活动的当前战场；冻结或离开攻击行会停止后续出膛。
func _can_fire(game: MainGameManager) -> bool:
	return is_instance_valid(game) and game.is_ancestor_of(self) and is_instance_valid(bullets) \
		and is_instance_valid(owner) and not owner.is_death and not owner.is_queued_for_deletion() \
		and owner.phase_allows_attack() and not owner.is_cold_frozen() and owner.action_rate() > 0.0 and not owner.is_sleeping \
		and game.zombie_manager.is_lane_open(owner.lane)

## 从已冻结配额发出一批；本行合流的激光依次放出，每发独立命中整行。
func _fire_pulse() -> void:
	if laser_enabled:
		_fire_lasers(_shot.game)
		var origin: Vector2 = markers_2d_bullet[0].global_position if not markers_2d_bullet.is_empty() else owner.global_position # 合流发射的可见弹口。
		SoundManager.play_threepeater_laser_SFX(self, origin)
	else:
		_pea_rounds -= 1
		_fire_peas(_shot.game, true)

## 返回 [param ray] 当前的实际攻击方向，缺少配置时回退到水平向右。
func _direction(ray: int) -> Vector2:
	var directions: Array[Vector2] = detect_component.ray_area_direction # 保留原有三轴朝向。
	return directions[mini(ray, directions.size() - 1)] if not directions.is_empty() else Vector2.RIGHT

## [param game] 的三路豌豆或动能弹共用入行与合流。[param enhanced] 为真时装入本轮来源及剪裁范围。
func _fire_peas(game: MainGameManager, enhanced: bool) -> void:
	var manager: ZombieManager = game.zombie_manager # 原生真实行状态。
	var lane: int = owner.lane # 读出当前炮口所在行。
	var rows: Array[ZombieRow] = manager.all_zombie_rows # 行高由关卡装配。
	var muzzle: Vector2 = markers_2d_bullet[0].global_position # 三路原生炮口。
	var source_y: float = rows[lane].zombie_create_position.global_position.y # 跨行相对高度基准。
	if _pea_scene == null:
		_pea_scene = load(KINETIC_SCENE) as PackedScene if kinetic_enabled else Global.bullet_registry.get_bullet_scenes(attack_bullet_type)
	var merged: int = 0 # 窄棋盘两个外侧方向都可以并回本路。
	var view: Rect2 = BloomerangFlightQuery.screen_rect(self) if enhanced else Rect2() # 每批只读取一次视口位置。
	var fold_top: bool = not manager.is_lane_open(lane - 1) # 缺失或关闭的上邻行并到本行。
	var fold_bottom: bool = not manager.is_lane_open(lane + 1) # 缺失或关闭的下邻行同理。
	var merge_splats: bool = enhanced and not kinetic_enabled and attack_bullet_type == BulletRegistry.BulletType.Bullet001Pea \
		and _pea_total_rounds > 1 # 密集实弹共用目标的原生溅射反馈。
	var finisher: bool = enhanced and finisher_cap > 0 # 每次只在确实选了终结时维护计数。
	var boosts: Vector3i = _finish_multipliers(fold_top, fold_bottom) if finisher else Vector3i.ONE # 针对实际末发。
	var ray_order := Vector3i(1, 0, 2) if finisher and fold_top else Vector3i(0, 1, 2) # 同路先发前弹再补尾弹。
	for index: int in range(3): # 每批仍消耗原先三个逻辑发数。
		var ray: int = ray_order[index] # 同批中的实际派发次序。
		var target_lane: int = lane + ray - 1 # 初始瞄准的攻击行。
		var fold: bool = (ray == 0 and fold_top) or (ray == 2 and fold_bottom) # 不发向关闭的相邻行。
		var direction: Vector2 = _direction(1 if fold else ray) # 折返弹沿用本行方向。
		var origin: Vector2 = muzzle # 折返弹稍落后但独立碰撞。
		if fold:
			target_lane = lane
			merged += 1
			origin -= direction.normalized() * (MERGED_PEA_SPACING * merged)
		var nominal_y: float = muzzle.y + rows[target_lane].zombie_create_position.global_position.y - source_y
		var entry_y: float = AttackPlan.lane_entry_y(game,lane,target_lane,origin,direction,nominal_y,
			can_attack_zombie_status,not phase_charges_unbound() and owner.phase_allows_aim())
		if not enhanced and phase_charges_unbound():
			var native: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = get_bullet_paras(origin, direction)
			native[Bullet000NormBase.E_InitParasAttr.BulletLane] = target_lane
			if _try_store_native(_pea_scene, native, entry_y):
				continue
		var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = _parameters(origin, direction, target_lane, enhanced) # 源星级倍率只应用一次。
		if enhanced:
			var weight: float = 1.0 if _pea_rounds == _pea_total_rounds - 1 or _pea_rounds < _pea_flood_rounds else 0.5 # 原生首发及付费洪流弹全伤，普通转职增补弹半伤。
			params[Bullet000NormBase.E_InitParasAttr.DamageMultiplier] = _shot.damage_multiplier * weight
		if boosts[ray] > 1:
			params[Bullet000NormBase.E_InitParasAttr.DamageMultiplier] += _shot.damage_multiplier * Books.FINISHER_EXTRA_DAMAGE_PER_SHOT * float(boosts[ray] - 1)
			params[Bullet000NormBase.E_InitParasAttr.FinisherHighlight] = true
		if enhanced:
			params[Bullet000NormBase.E_InitParasAttr.NativeMergePeaSplats] = merge_splats
			var edge: float = _edge_x(rows[target_lane], view, direction.x)
			params[Bullet000NormBase.E_InitParasAttr.NativeMaxDistance] = absf(edge - origin.x) + OFFBOARD_MARGIN
			if phase_charges_unbound():
				if _try_store_native(_pea_scene, params, entry_y):
					continue
		var bullet: BulletLinear000Base = _pea_scene.instantiate()
		bullet.init_bullet(params)
		if enhanced and kinetic_enabled:
			bullet.set("terrain", game.main_game_slope)
		ProjectileRuntime.attach(bullets, bullet)
		if is_finite(entry_y):
			bullet.change_y(entry_y)

## 计入本批实际送往各行的发数。[param fold_top] 与 [param fold_bottom] 描述发射时的行状态。
## 只在末批返回各行尾弹的倍率；边路按末发前实际合流的发数计算。
func _finish_multipliers(fold_top: bool, fold_bottom: bool) -> Vector3i:
	var actual: Vector3i=Vector3i(owner.lane-1,owner.lane,owner.lane+1) # 当前炮口对应的实际攻击行。
	if fold_top:
		actual.x=actual.y
	if fold_bottom:
		actual.z=actual.y
	for ray: int in 3:
		_fired_in_lane[actual[ray]]=_fired_in_lane.get(actual[ray],0)+1
	var boosts:=Vector3i.ONE
	if _pea_rounds>0:
		return boosts
	if not fold_top:
		boosts.x=mini(finisher_cap,_fired_in_lane[actual.x])
	if not fold_bottom:
		boosts.z=mini(finisher_cap,_fired_in_lane[actual.z])
	var tail: int=2 if fold_bottom else (0 if fold_top else 1) # 同一实际行最后一发。
	boosts[tail]=mini(finisher_cap,_fired_in_lane[actual.y])
	return boosts

## [param game] 的每条有效路径同时各发一次，重合路线只增加后续脉冲数。
func _fire_lasers(game: MainGameManager) -> void:
	var manager: ZombieManager = game.zombie_manager # 合流复核地形行，兼容阶段性脱落。
	var lane: int = owner.lane # 同一时间表以原始攻击行为基准。
	var rows: Array[ZombieRow] = manager.all_zombie_rows # 实际攻击行基线。
	var center_height: float = laser_muzzles[1].global_position.y # 以中间口型取得当前齐射的统一入行高度。
	var source_y: float = rows[lane].zombie_create_position.global_position.y # 本行基准高度。
	var direction: Vector2 = _direction(1) # 高能沿各自的轨道水平贯穿。
	var view: Rect2 = BloomerangFlightQuery.screen_rect(self) # 同帧三路共用一个实际镜头范围。
	# 保留各逻辑路径的配额，只有真正发射时才折返；跨行后剩余外路可自然展开。
	var fold_top: bool=not manager.is_lane_open(lane-1) # 上侧是否折回中路。
	var fold_bottom: bool=not manager.is_lane_open(lane+1) # 下侧是否折回中路。
	for channel: int in range(3): # 恢复原本的上、中、下派发顺序。
		if (channel==0 and fold_top) or (channel==2 and fold_bottom):
			continue
		var ray: int=channel # 实际口对应的逻辑配额。
		if channel==1:
			# 合流时原有全伤脉冲先于半伤；尚未发射的外路配额仍可跨行展开。
			ray=_middle_laser_quota(fold_top,fold_bottom)
		if ray<0 or _laser_rounds[ray]<=0 or not _shot.is_active():
			continue
		_laser_rounds[ray]-=1
		var target_lane: int=lane+channel-1
		var row: ZombieRow = rows[target_lane] # 读真实生成线而非按固定格宽估算。
		var muzzle: Marker2D = laser_muzzles[channel] # 本路从实际开火的口型中心出光。
		var lane_shift: float = row.zombie_create_position.global_position.y - source_y # 用真实行距投影坡面。
		var entry_y: float = AttackPlan.lane_entry_y(game,lane,target_lane,muzzle.global_position,direction,
			center_height+lane_shift,can_attack_zombie_status,owner.phase_allows_aim())
		var rail_end := Vector2(_edge_x(row,view,direction.x),entry_y if is_finite(entry_y) else center_height+lane_shift)
		var params: Dictionary = _parameters(muzzle.global_position, direction, target_lane, true) # 额外脉冲使用半伤。
		if _laser_full_rounds[ray] > 0:
			_laser_full_rounds[ray] -= 1
		else:
			params[Bullet000NormBase.E_InitParasAttr.DamageMultiplier] *= 0.5
		var front: bool=_impact_rules!=null and _impact_rules.requires_forward_order()
		if phase_charges_unbound() and not BattlePhasePolicy.execution_open(game):
			game.battle_phase_policy.store_committed_attack(LaserTask.capture(_shot,_laser_scene,params,rail_end,
				lane,lane_shift,LANE_TINTS[channel],_pulse_interval,front,is_finite(entry_y)))
			continue
		var laser: Bullet000NormBase=_laser_scene.instantiate()
		laser.init_bullet(params)
		ProjectileRuntime.attach(bullets, laser)
		laser.call("fire",muzzle,rail_end,game.main_game_slope,lane,lane_shift,LANE_TINTS[channel],
			_pulse_interval,front,is_finite(entry_y))

## 中路实际口选一个仍有效的逻辑配额，优先保留原有全伤顺序。
func _middle_laser_quota(fold_top: bool,fold_bottom: bool) -> int:
	for ray: int in [1,0,2]: # 全伤轮优先；外路只在关闭时参加合流。
		if (ray==0 and not fold_top) or (ray==2 and not fold_bottom):
			continue
		if _laser_rounds[ray]>0 and _laser_full_rounds[ray]>0:
			return ray
	for ray: int in [1,0,2]: # 全伤兑现后才消费增补脉冲。
		if (ray==0 and not fold_top) or (ray==2 and not fold_bottom):
			continue
		if _laser_rounds[ray]>0:
			return ray
	return -1

## 返回 [param row] 对应 [param view] 内外的战斗边界；[param forward] 决定朝向。
func _edge_x(row: ZombieRow, view: Rect2, forward: float) -> float:
	return maxf(row.zombie_create_position.global_position.x, view.end.x) if forward >= 0.0 else view.position.x

## [param origin]、[param direction]、[param target_lane] 是实际出膛数据。
## [param enhanced] 时同批共用冻结来源和命中词条，避免每枚重取复杂战场状态。
func _parameters(origin: Vector2, direction: Vector2, target_lane: int, enhanced: bool) -> Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]:
	if not enhanced:
		var native: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = get_bullet_paras(origin, direction) # 原版沿用父类参数。
		native[Bullet000NormBase.E_InitParasAttr.BulletLane] = target_lane
		return native
	return {
		Bullet000NormBase.E_InitParasAttr.IsActivateLane: true,
		Bullet000NormBase.E_InitParasAttr.BulletLane: target_lane,
		Bullet000NormBase.E_InitParasAttr.Direction: direction,
		Bullet000NormBase.E_InitParasAttr.Position: bullets.to_local(origin),
		Bullet000NormBase.E_InitParasAttr.CanAttackPlantState: can_attack_plant_status,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: can_attack_zombie_status,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier: _shot.damage_multiplier,
		Bullet000NormBase.E_InitParasAttr.AttackContext: _shot.attack_context,
		Bullet000NormBase.E_InitParasAttr.AttackSource: _shot,
		Bullet000NormBase.E_InitParasAttr.NativeReleaseBudget: true,
		Bullet000NormBase.E_InitParasAttr.ImpactEffect: _shot_impact,
	}
