## 发射子弹的原生攻击组件；攻击专用倍率只影响攻击时钟和攻击动画分支。
extends AttackComponentBase
class_name AttackComponentBulletBase

## 常规攻击混合树中独立的攻击分支，不改变待机、生产或成长动画的父级时标。
const ATTACK_ANIMATION_RATE_PROPERTY: StringName = &"parameters/TimeScale 2/scale"
const ReleaseClock = preload("res://scripts/character/components/attack_behavior_component/attack_release_clock.gd")
const ShotGeometry = preload("res://scripts/battle/plant_shot_geometry.gd")
## 贯穿载荷使用已有入行计划而非锁定单个近端敌人。
const LaneRailPlan = preload("res://scripts/battle/plant_attack_plan.gd")
const Reflection = preload("res://scripts/adventure/research/umbrella_reflection.gd")
## 同株动画树，原生超时仍通过 OneShot 请求触发射击。
@onready var animation_tree: AnimationTree = get_node_or_null("../AnimationTree") as AnimationTree
## 保留进度、手动暂停与零速语义的原生攻击冷却。
@onready var bullet_attack_cd_timer: SpeedTimer = $BulletAttackCdTimer
## 角色原有速度因素乘积；与攻击专用来源分开保存，避免给其他行为加速。
var _owner_speed_product: float = 1.0
## 以来源实例 ID 保存相对攻速加成，撤销来源不会覆盖其他来源。
var _attack_rates := CombatAttackRate.new()
## 攻击来源的合成倍率，1 表示没有额外攻速。
var _attack_rate_multiplier: float = 1.0
## 场景是否具有独立攻击分支；缺少该属性时只调整攻击时钟。
var _has_attack_animation_rate: bool = false
## 就绪时读取一次的攻击分支原始倍率，刷新或重挂不会重复乘算。
var _attack_animation_base: float = 1.0
## 持续范围攻击的单次执行入口，空值使用原生动画发射；不创建额外计时器。
var _continuous_attack: Callable
## 持续模式在基础攻速下的脉冲周期，单位为秒。
var _continuous_interval: float = 0.5
## 持续模式必须显式声明是否可生产无目标的冻结脉冲。
var _continuous_target_requirement: PayloadTargetRequirement = PayloadTargetRequirement.LIVE_TARGET

## 可攻击的植物状态位，初始化时继承检测组件设置。
var can_attack_plant_status: int = 1
## 可攻击的僵尸状态位，初始化时继承检测组件设置。
var can_attack_zombie_status: int = 1
## 是否按行约束子弹命中，初始化时继承检测组件设置。
var is_lane: bool = true
## 动画树中请求一次原生攻击的参数路径。
@export var attack_para: StringName = &"parameters/OneShot/request"
## 正常速度下的基础攻击间隔，单位为秒。
@export var attack_cd: float = 1.5
## 固定直射在动态行投影棋盘允许修正炮口至真实受击区的路径。
@export var align_dynamic_lane_shots: bool = false
## 贯穿直射入行后保持原生水平轴，不将整行弹道倾斜为单目标射线。
@export var projected_lane_rail: bool = false
## 原生后向弹道允许反射；不自动授予任意武器全场索敌。
@export var allow_reverse_reflection: bool = false
## 原生攻击片段的模拟刻点与时长；未迁移的特殊武器仍使用其专属协议。
@export var simulation_release_times: PackedFloat32Array = PackedFloat32Array()
@export var simulation_release_duration: float = 0.0
@export var simulation_release_owner_method: StringName = &""
const FactionRules = preload("res://scripts/battle/combat_relations.gd")
var _armed_faction_revision: int = 0

func _allows_faction_release() -> bool:
	return not (owner is Zombie000Base) or (not owner.is_death \
		and owner.phase_allows_attack() and is_enabling \
		and _armed_faction_revision == owner.faction_revision)

func apply_owner_faction() -> void:
	_armed_faction_revision = -1
	cancel_simulation_releases()
	if is_instance_valid(animation_tree):
		animation_tree.set(attack_para, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	super()

var _release_clock: ReleaseClock
## 原生射击创建的子弹类型。
@export var attack_bullet_type: BulletRegistry.BulletType = BulletRegistry.BulletType.Bullet001Pea
## 一次射击使用的弹口，各弹口与检测区域方向一一对应。
@export var markers_2d_bullet: Array[Marker2D]
@export_group("发射子弹音效")
## 原生射击播放的角色音效名。
@export var attack_sfx: StringName = &"Throw"
## 子弹已实例化但尚未初始化时发出，供单株效果补充弹体行为。
signal signal_bullet_instantiated(bullet: Bullet000Base)
## 一次原生射击开始时发出，不按弹口数量重复发送。
signal signal_shoot_bullet
## 物种可提供一次齐射实现，保留同一套攻击时钟与动画触发入口。
enum PayloadTargetRequirement { LIVE_TARGET, UNBOUND }
var _override_target_requirement: PayloadTargetRequirement = PayloadTargetRequirement.LIVE_TARGET
## 直接替换回调默认要求真实目标；能力与回调由安装方法一次提交。
var _shoot_override: Callable
var shoot_override: Callable:
	get:
		return _shoot_override
	set(value):
		install_shoot_override(value, PayloadTargetRequirement.LIVE_TARGET)

func install_shoot_override(callback: Callable, requirement: PayloadTargetRequirement) -> void:
	if _shoot_override == callback and _override_target_requirement == requirement:
		return
	_shoot_override = callback
	_override_target_requirement = requirement
	if is_node_ready() and owner is Character000Base and is_instance_valid(owner.battle_phase_policy):
		refresh_phase_permissions()
## 原生离手通道，独立双头武器可在不同刻点消费同组取弹。
var payload_release_channel: int=0
## 可选节奏策略，只替代原生计时调度，不替代索敌、动画或速度系统。
var cadence: BulletAttackCadence
## 当前战斗的子弹容器，子弹初始化位置以该容器局部坐标表示。
var bullets: Node2D

## 初始化原生攻击周期，缓存攻击分支原值，再合成已有角色和攻击来源倍率。
func _ready() -> void:
	if not simulation_release_times.is_empty():
		_install_release_clock()
	super()
	bullet_attack_cd_timer.base_wait_time = attack_cd
	for property: Dictionary in (animation_tree.get_property_list() if animation_tree!=null else []): # 只读取真实存在的动态动画参数。
		if StringName(property.get("name", "")) == ATTACK_ANIMATION_RATE_PROPERTY:
			_has_attack_animation_rate = true
			_attack_animation_base = float(animation_tree.get(ATTACK_ANIMATION_RATE_PROPERTY))
			break
	owner_update_speed(GlobalUtils.get_dic_product(owner.influence_speed_factors))
	if is_instance_valid(Global.main_game):
		bullets = Global.main_game.bullets
	can_attack_plant_status = detect_component.can_attack_plant_status
	can_attack_zombie_status = detect_component.can_attack_zombie_status
	is_lane = detect_component.is_lane
	if align_dynamic_lane_shots and owner is Plant000Base and detect_component.uses_active_scope():
		detect_component.active_linear_muzzles = markers_2d_bullet
		detect_component.active_linear_radius = Global.bullet_registry.linear_contact_radius(attack_bullet_type)
	if allow_reverse_reflection and owner is Plant000Base and detect_component.uses_active_scope():
		detect_component.set_active_extension(get_instance_id(), _reflection_target)

## 只对真实向左的炮口查询反射路径。
func reflected_target(channel: int, states: int) -> Character000Base:
	if not allow_reverse_reflection or channel < 0 or channel >= markers_2d_bullet.size() \
			or channel >= detect_component.ray_area_direction.size() or not is_instance_valid(bullets):
		return null
	var direction: Vector2 = detect_component.ray_area_direction[channel]
	if direction.x > -0.99:
		return null
	var game: MainGameManager = detect_component._query_game()
	return Reflection.reflected_target(game,markers_2d_bullet[channel].global_position,
		Vector2.LEFT,owner.lane,states,int(attack_bullet_type))

func _reflection_target(states: int) -> Character000Base:
	for channel: int in markers_2d_bullet.size():
		var target: Character000Base = reflected_target(channel,states)
		if is_instance_valid(target):
			return target
	return null

## [param speed_product] 为角色原有速度乘积；攻击来源不会反写角色速度或其他行为计时器。
func owner_update_speed(speed_product: float):
	_owner_speed_product = speed_product
	_refresh_attack_rate()

## [param source_id] 来源身份，[param bonus] 非负相对攻速加成，0或负数撤销。
func set_attack_rate_source(source_id: int,bonus: float) -> void:
	if _attack_rates.set_bonus(source_id,bonus):
		_attack_rate_multiplier=_attack_rates.multiplier()
		_refresh_attack_rate()

## [param source_id] 独立攻速减速来源，[param rate] 0至1，1撤销；不改变其他行为时标。
func set_attack_slowdown_source(source_id: int,rate: float) -> void:
	if _attack_rates.set_scale(source_id,rate):
		_attack_rate_multiplier=_attack_rates.multiplier()
		_refresh_attack_rate()

## SpeedTimer 自行保留进度及暂停状态；独立攻击分支只乘一次攻击倍率，父级时标保持原生控制。
func _refresh_attack_rate() -> void:
	if not is_instance_valid(bullet_attack_cd_timer):
		return
	var rate: float = _owner_speed_product * (cadence.cooldown_rate(_attack_rate_multiplier,_attack_rates.scale_product()) if cadence!=null else _attack_rate_multiplier) # 普通攻击与持续伤害共用攻速合成。
	bullet_attack_cd_timer.set_speed_scale(rate)
	if _has_attack_animation_rate:
		animation_tree.set(ATTACK_ANIMATION_RATE_PROPERTY, _attack_animation_base * _attack_rate_multiplier)

## [param interval] 是基础攻速下的正周期；[param callback] 为空时恢复原生动画攻击。
## 持续模式保留原生目标条件，同一个SpeedTimer保持暂停、零速和离树语义。
func configure_continuous_attack(interval: float, callback: Callable, requirement: PayloadTargetRequirement = PayloadTargetRequirement.LIVE_TARGET) -> void:
	if callback.is_valid() and (not is_finite(interval) or interval <= 0.0):
		push_error("持续攻击周期必须为有限正数")
		return
	cancel_simulation_releases()
	_continuous_attack = callback
	_continuous_target_requirement = requirement
	_continuous_interval = interval
	bullet_attack_cd_timer.stop()
	bullet_attack_cd_timer.base_wait_time = interval if callback.is_valid() else attack_cd
	_refresh_attack_rate()
	set_requires_target(true)

## 仅归还 [param callback] 对应的持续模式，旧控制器离场不能覆盖后来安装的回调。
func clear_continuous_attack(callback: Callable) -> void:
	if _continuous_attack == callback:
		configure_continuous_attack(attack_cd, Callable())

## 本基类的原生固定弹口只依赖射向；派生武器以自身能力覆盖，禁止脚本路径判断。
func supports_native_unbound_payload() -> bool:
	return true

func supports_unbound_phase_charge() -> bool:
	if _continuous_attack.is_valid():
		return _continuous_target_requirement == PayloadTargetRequirement.UNBOUND
	if shoot_override.is_valid():
		return _override_target_requirement == PayloadTargetRequirement.UNBOUND
	return supports_native_unbound_payload()

## 原生投射物在数据阶段使用的瞄准契约；投手/追踪由派生组件声明。
func phase_payload_aim() -> PhaseAttackPayload.Aim:
	return PhaseAttackPayload.Aim.FIXED

## 只有没有逐弹配置监听器时，才可直接快照原生参数并延后实例化。
func _try_store_native(scene: PackedScene, params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant], entry_y: float = INF) -> bool:
	if not phase_charges_unbound() or signal_bullet_instantiated.has_connections():
		return false
	var policy: BattlePhasePolicy = owner.battle_phase_policy
	return policy.store_native_projectile(scene, params, phase_payload_aim(), entry_y)

## 开始原生攻击；持续模式完整等待一个缩放后的周期，普通模式保留首次随机等待。
func attack_start():
	if is_instance_valid(bullet_attack_cd_timer):
		bullet_attack_cd_timer.phase_paused = false
	super()
	if cadence != null:
		cadence.resume(bullet_attack_cd_timer)
		return
	if bullet_attack_cd_timer.is_stopped():
		if _continuous_attack.is_valid():
			bullet_attack_cd_timer.start_scaled(_continuous_interval)
		else:
			bullet_attack_cd_timer.start_scaled(maxf(randf_range(0, attack_cd / 3.0), 0.001))
			# 修改后续基础周期不会重置当前短等待，也不会留下迟到重启的协程。
			bullet_attack_cd_timer.base_wait_time = attack_cd

## 结束原生攻击并取消当前等待，不清除角色或技能来源倍率。
func attack_end():
	super()
	if not is_enabling:
		cancel_simulation_releases()
	if owner is Character000Base and not owner.phase_allows_attack():
		if is_instance_valid(bullet_attack_cd_timer):
			bullet_attack_cd_timer.phase_paused = true
		set_cancel_attack()
		return
	if is_instance_valid(bullet_attack_cd_timer):
		bullet_attack_cd_timer.phase_paused = false
	if cadence != null:
		cancel_simulation_releases()
		cadence.suspend(bullet_attack_cd_timer)
	else:
		bullet_attack_cd_timer.stop()
	set_cancel_attack()

## 同一时钟只执行一种攻击：持续脉冲直接结算，普通发射仍等待动画方法轨道。
func _on_bullet_attack_cd_timer_timeout() -> void:
	if owner is Character000Base and not owner.phase_allows_attack():
		return
	if owner is Plant000Base and (owner.is_cold_frozen() or owner.is_activity_blocked()):
		if cadence != null:
			cadence.tick(bullet_attack_cd_timer) # 同帧到期仍保存资格，原生零速计时器保持暂停。
			cadence.cancel_request()
		return # 冻结与到期同帧时也不发布持续脉冲或新的攻击动画。
	if _continuous_attack.is_valid():
		if is_enabling and is_attack_res:
			_continuous_attack.call()
		return
	if cadence == null or cadence.tick(bullet_attack_cd_timer):
		request_attack_animation()

## 请求物种原生射击动画；高低形态等差异由原组件覆盖，不复制调度器。
## 允许全屏武器声明自身实际的开火资格来源。
func attack_gate_detector() -> DetectComponent:
	return detect_component

func request_attack_animation() -> void:
	var gate: DetectComponent = attack_gate_detector()
	if is_instance_valid(gate) and gate.uses_active_scope() and _requires_target and not phase_charges_unbound() \
			and not gate.judge_is_have_enemy():
		return
	if _release_clock != null:
		_release_clock.arm()
	_start_attack_animation_group()

## 索敌许可通过后启动完整原生动作；多头武器在此处一起请求同组动作。
func _start_attack_animation_group() -> void:
	if owner is Zombie000Base:
		_armed_faction_revision = owner.faction_revision
	animation_tree.set(attack_para, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## 逻辑时钟仅在已有原生刻点表的武器上启用；维持原生角色与攻击倍率。
func _install_release_clock() -> void:
	_release_clock = ReleaseClock.new()
	_release_clock.configure(simulation_release_times, simulation_release_duration,
		_release_from_clock, _simulation_release_rate)
	add_child(_release_clock)
	bullet_attack_cd_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS

func _simulation_release_rate() -> float:
	if not is_instance_valid(animation_tree):
		return 0.0
	return maxf(0.0, float(animation_tree.get(&"parameters/TimeScale/scale"))
		* float(animation_tree.get(ATTACK_ANIMATION_RATE_PROPERTY)))

func _release_from_clock() -> void:
	if not is_instance_valid(owner) or owner.is_death or not is_enabling or not owner.phase_allows_attack():
		return
	if owner is Plant000Base and (owner.is_cold_frozen() or owner.is_activity_blocked()):
		return
	if _continuous_attack.is_valid():
		return
	if simulation_release_owner_method == &"":
		_shoot_bullet()
	else:
		owner.call(simulation_release_owner_method)

func configure_simulation_extra_releases(count: int, action: Callable) -> bool:
	return _release_clock != null and _release_clock.configure_extra(count, action)

func cancel_simulation_releases() -> void:
	if _release_clock != null:
		_release_clock.cancel()

## 将 [param action] 追加到原生攻击时钟；[param seconds] 为不随攻速改变的游戏秒。
func schedule_simulation_followup(seconds: float, action: Callable) -> bool:
	return _release_clock != null and _release_clock.schedule_followup(seconds, action)

## 仅取消随机追射，保留正常攻击节奏。
func cancel_simulation_followups() -> void:
	if _release_clock != null:
		_release_clock.cancel_followups()

## [param channel] 原生离手通道；外部配方接管时绝不再执行固定原版弹药。
func dispatch_external_payload(channel: int=0) -> bool:
	if not _allows_faction_release():
		return false
	if owner is Character000Base and not owner.phase_allows_attack():
		return false
	if owner is Plant000Base and (owner.is_cold_frozen() or owner.is_activity_blocked()):
		return false
	if not shoot_override.is_valid():
		return false
	payload_release_channel=channel
	shoot_override.call()
	return true

## 返回实际攻击动作是否仍在进行；多分支和独立播放器由原生组件报告各自的状态。
func attack_animation_busy() -> bool:
	if _release_clock != null:
		return _release_clock.busy()
	return _is_attack_one_shot_active(attack_para)

## 根据 [param request_path] 读取同一 OneShot 的活动标志。动画树未就绪或参数不可用时返回假。
func _is_attack_one_shot_active(request_path: StringName) -> bool:
	if not is_instance_valid(animation_tree):
		return false
	var active_path := StringName(str(request_path).trim_suffix("/request") + "/active") # 与发起动作的请求位于同一节点。
	var active: Variant = animation_tree.get(active_path) # OneShot 提供布尔值，缺失的属性读成空值。
	return active is bool and active

## 保留物种覆盖的取消入口，基础组件不强制打断正在播放的攻击动画。
func set_cancel_attack():
	pass

## 动画调用的一次射击；冻结植物与暂停行动的僵尸不发射，物种齐射覆盖仍使用原入口。
func _shoot_bullet():
	if not _allows_faction_release():
		return
	if owner is Character000Base and not owner.phase_allows_attack():
		return
	if owner is Plant000Base and (owner.is_cold_frozen() or owner.is_activity_blocked()):
		if cadence != null:
			cadence.cancel_request()
		return # 阻止冻结前已经排队的动画回调越过零速控制。
	if _continuous_attack.is_valid():
		return
	if owner is Zombie000Base and owner.is_action_suspended():
		return
	if dispatch_external_payload():
		return
	var release_params: Array[Dictionary] = []
	if owner is Zombie000Base:
		for i: int in range(markers_2d_bullet.size()):
			release_params.append(get_bullet_paras(markers_2d_bullet[i].global_position, detect_component.ray_area_direction[i]))
	signal_shoot_bullet.emit()
	for i: int in range(markers_2d_bullet.size()): # 每个弹口独立创建并初始化一颗子弹。
		var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(attack_bullet_type)
		if phase_charges_unbound() and not signal_bullet_instantiated.has_connections():
			var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = get_bullet_paras(markers_2d_bullet[i].global_position, detect_component.ray_area_direction[i])
			if _try_store_native(scene, params):
				play_throw_sfx(markers_2d_bullet[i].global_position)
				continue
			# 不生成一个伪目标的抛射弹；数据缓冲拒绝时由适配器保护该次瞄准。
			if phase_payload_aim() != PhaseAttackPayload.Aim.FIXED:
				continue
		var bullet: Bullet000Base = scene.instantiate() # 保留原生逐弹观察者的调用顺序。
		signal_bullet_instantiated.emit(bullet)
		var bullet_paras: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = release_params[i] if not release_params.is_empty() else get_bullet_paras(markers_2d_bullet[i].global_position, detect_component.ray_area_direction[i])
		bullet.init_bullet(bullet_paras)
		ProjectileRuntime.attach(bullets, bullet)
		if projected_lane_rail and bullet is BulletLinear000Base and not phase_charges_unbound() \
				and ShotGeometry.uses_projection(Global.main_game):
			# 仅实际出膛且有高差时创建原有入行轨迹，不增加逐帧选敌。
			var muzzle: Vector2 = markers_2d_bullet[i].global_position
			var plan = LaneRailPlan.lane_rail(Global.main_game, owner.lane, owner.lane,
				muzzle, detect_component.ray_area_direction[i], muzzle.y, can_attack_zombie_status)
			if is_finite(plan.entry_y):
				bullet.change_y(plan.entry_y)
		play_throw_sfx(markers_2d_bullet[i].global_position)

## [param marker_2d_bullet_glo_pos] 为弹口世界坐标；[param ray_direction] 为该弹口的射击方向。
## 返回原生命中参数及本次攻击上下文；非植物来源不生成植物词条快照。
func get_bullet_paras(marker_2d_bullet_glo_pos: Vector2, ray_direction: Vector2) -> Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]:
	if align_dynamic_lane_shots and not projected_lane_rail and owner is Plant000Base:
		ray_direction = ShotGeometry.aim(self, marker_2d_bullet_glo_pos, ray_direction, owner.lane)
	return get_unaligned_bullet_paras(marker_2d_bullet_glo_pos, ray_direction)

## 已完成载荷级规划的方向直接写入参数；散射不得逐颗再次瞄准。
func get_unaligned_bullet_paras(marker_2d_bullet_glo_pos: Vector2, ray_direction: Vector2) -> Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]:
	return {
		Bullet000NormBase.E_InitParasAttr.IsActivateLane: is_lane,
		Bullet000NormBase.E_InitParasAttr.BulletLane: owner.lane,
		Bullet000NormBase.E_InitParasAttr.Position: bullets.to_local(marker_2d_bullet_glo_pos),
		Bullet000NormBase.E_InitParasAttr.Direction: ray_direction,
		Bullet000NormBase.E_InitParasAttr.CanAttackPlantState: can_attack_plant_status,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: can_attack_zombie_status,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier: (
			(owner as Plant000Base).battle_damage_multiplier
			if owner is Plant000Base else 1.0),
		Bullet000NormBase.E_InitParasAttr.AttackContext: (
			(owner as Plant000Base).capture_attack_context()
			if owner is Plant000Base else null),
		Bullet000NormBase.E_InitParasAttr.PlantHitScope: (
			CombatHitScope.for_plant_attack(owner) if owner is Zombie000Base or owner is ZB000Base else null),
	}

## 播放当前原生攻击音效。[param point] 为实际弹口，无参数的齐射用首个弹口。
func play_throw_sfx(point: Vector2 = Vector2.INF) -> void:
	var origin: Vector2 = point # 不从逻辑列号估算动态甲板上的枪口。
	if not origin.is_finite() and not markers_2d_bullet.is_empty():
		origin = markers_2d_bullet[0].global_position
	SoundManager.play_character_SFX(attack_sfx, owner, origin)
