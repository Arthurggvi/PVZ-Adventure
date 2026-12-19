## 裂荚射手原版双向射击：一个时钟、两个索敌方向、两个独立头部动作。
extends AttackComponentBulletBase
class_name AttackComponentBulletSplitPea

## 后头原生攻击动画请求。
const SECOND_ATTACK_REQUEST := &"parameters/OneShot 2/request"
## 后头独立动画倍率，与前头攻击倍率共用同一攻速来源。
const REAR_RATE_PROPERTY := &"parameters/TimeScale 3/scale"
## 原版共享计数器的两个索敌时点相隔 25 个百分之一秒。
const REAR_GAP: float = 0.25
## 原版每轮从 150 个计时单位减去 0～14 个单位。
const PERIOD_JITTER_TICKS: int = 14
## 前头原始动作倍率，使前后头首次离手时刻对齐。
const CLASSIC_FRONT_RATE: float = 6.0
## 后头原始动作倍率，单次动作必须短于双发间隔。
const CLASSIC_REAR_RATE: float = 4.5
## 配方模式保留旧的双动作状态机及其表现时标。
const RIFT_REAR_RATE: float = 3.0
## true 表示下一时点只检查后头；false 表示同时分别检查两头。
var _rear_only_phase: bool = false
## 普通裂荚的逻辑离手队列；配方模式保留原有动画回调。
const Volley = preload("res://scripts/character/components/attack_behavior_component/split_pea_volley.gd")
## 本株普通战斗的离手时序及冻结增弹；配方模式为空。
var _volley: Volley


## [param events] 为入树前已验证的转职选择；同一植株只安装一个队列。
func configure_promotions(events: Array[Dictionary]) -> void:
	if _volley != null:
		return
	_volley = Volley.new()
	_volley.configure(self, events, _fire_native)
	add_child(_volley)


## 普通战斗选用单次后头动作；配方基座仍使用原有双动作释放事务。
func _ready() -> void:
	if is_instance_valid(animation_tree):
		animation_tree.set(&"parameters/RearMode/blend_amount", 0.0 if cadence == null else 1.0)
		if cadence == null:
			animation_tree.set(ATTACK_ANIMATION_RATE_PROPERTY, CLASSIC_FRONT_RATE)
	super()
	if cadence == null:
		if _volley == null:
			configure_promotions([])
		bullet_attack_cd_timer.one_shot = true
		_ensure_classic_clock.call_deferred()


## 同步前后头的攻击专用速度，不重复乘角色全局动画速度。
func _refresh_attack_rate() -> void:
	super()
	if is_instance_valid(animation_tree):
		var base_rate: float = CLASSIC_REAR_RATE if cadence == null else RIFT_REAR_RATE # 后头模式对应的原始倍率。
		animation_tree.set(REAR_RATE_PROPERTY, base_rate * _attack_rate_multiplier)


## 仅忽略是否有目标这一因素。展示、死亡及其他禁用原因仍阻止原版时钟。
func _classic_can_run() -> bool:
	if not is_enabling or not is_inside_tree() or not is_instance_valid(bullets):
		return false
	if not owner is Plant000Base or owner.is_death or owner.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		return false
	for factor: E_IsAttackFactors in is_attack_factors: # 保留启用、角色及动画门禁。
		if factor != E_IsAttackFactors.RayEnemy and not is_attack_factors[factor]:
			return false
	return true


## 无敌人时原版计数器也继续走；新植株从随机计数位置开始。
func _ensure_classic_clock() -> void:
	if not _classic_can_run() or not bullet_attack_cd_timer.is_stopped():
		return
	var remaining: float = float(randi_range(0, roundi(attack_cd * 100.0))) * 0.01 # 首次随机剩余基础秒数。
	_rear_only_phase = remaining <= REAR_GAP
	var delay: float = remaining if _rear_only_phase else remaining - REAR_GAP # 下一次原版索敌事件。
	bullet_attack_cd_timer.start_scaled(maxf(0.001, delay))


## 原生双头独立计数器支持无目标生产；外部配方保留原门禁。
func supports_native_unbound_payload() -> bool:
	return cadence == null

## 普通战斗继续对外报告索敌状态，但不因敌人进入区域而重置计数器。
func attack_start() -> void:
	if cadence != null:
		super()
		return
	bullet_attack_cd_timer.phase_paused = false
	signal_change_is_attack.emit(true)
	_ensure_classic_clock()


## 没有敌人不停止时钟；确实禁用时清理未完成的攻击请求。
func attack_end() -> void:
	if cadence != null:
		super()
		return
	signal_change_is_attack.emit(false)
	if is_instance_valid(owner) and not owner.is_death and not owner.phase_allows_attack():
		bullet_attack_cd_timer.phase_paused = true
		# 双头真实离手表保留，不在胶片执行；未发生攻击不重新计数。
		return
	bullet_attack_cd_timer.phase_paused = false
	if _classic_can_run():
		_ensure_classic_clock()
	else:
		bullet_attack_cd_timer.stop()
		set_cancel_attack()


## 普通模式在两个时点各自索敌，配方模式继续由现有调度器驱动。
func _on_bullet_attack_cd_timer_timeout() -> void:
	if cadence != null:
		super()
		return
	if not _classic_can_run():
		return
	if owner.is_cold_frozen():
		bullet_attack_cd_timer.start_scaled(0.001)
		return
	if not _rear_only_phase:
		_request_classic_head(0)
		_request_classic_head(1)
		_rear_only_phase = true
		bullet_attack_cd_timer.start_scaled(REAR_GAP)
	else:
		_request_classic_head(1)
		_rear_only_phase = false
		var period: float = attack_cd - float(randi_range(0, PERIOD_JITTER_TICKS)) * 0.01 # 本轮完整攻击周期（基础秒）。
		bullet_attack_cd_timer.start_scaled(maxf(0.001, period - REAR_GAP))


## [param channel] 为前头 0 或后头 1；只读该方向的原生检测区域和受击资格。
func _has_direction_target(channel: int) -> bool:
	if phase_charges_unbound():
		return channel >= 0 and channel < markers_2d_bullet.size()
	if not detect_component.is_enabling or channel >= detect_component.all_ray_area.size():
		return false
	if detect_component.uses_active_scope():
		if not detect_component.active_lane_targets(owner.lane, 1.0 if channel == 0 else -1.0, -1, true).is_empty():
			return true
	else:
		var ray: Area2D = detect_component.all_ray_area[channel]
		for area: Area2D in ray.get_overlapping_areas():
			var enemy := area.owner as Character000Base
			if enemy is Zombie000Base and (enemy.is_hypno or enemy.retiring_from_battle):
				continue
			if detect_component._judge_enemy_is_can_be_attack(enemy):
				return true
	return channel == 1 and is_instance_valid(reflected_target(channel, can_attack_zombie_status))



## [param channel] 本次尝试攻击的头。没有目标时既不播放动作也不发射空弹。
func _request_classic_head(channel: int) -> void:
	if _has_direction_target(channel):
		if _volley != null:
			_volley.arm(channel, _rear_only_phase)
		var request: StringName = attack_para if channel == 0 else SECOND_ATTACK_REQUEST # 对应头部 OneShot。
		animation_tree.set(request, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## 配方两头共享本次索敌许可，只有获准的整组动作才会触发原生取弹。
func _start_attack_animation_group() -> void:
	super()
	animation_tree.set(SECOND_ATTACK_REQUEST, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## 两个头部动作任一活跃即报告繁忙，供配方调度器判断。
func attack_animation_busy() -> bool:
	return super() or _is_attack_one_shot_active(SECOND_ATTACK_REQUEST)


## 禁用普通植株时取消未离手的动画；保留配方模式原有取消协议。
func set_cancel_attack() -> void:
	if _volley != null:
		_volley.cancel()
	if cadence == null and is_instance_valid(animation_tree):
		animation_tree.set(attack_para, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		animation_tree.set(SECOND_ATTACK_REQUEST, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


## 前头动画离手。
func _shoot_bullet() -> void:
	_release_head(0)


## 后头动画离手；原版第二颗豌豆来自下一个独立索敌时点。
func _shoot_bullet_2() -> void:
	_release_head(1)


## [param channel] 本头的弹口及配方通道；原生子弹沿用统一伤害、事件和火炬等弹体接口。
func _release_head(channel: int) -> void:
	if not is_instance_valid(owner) or owner.is_death or owner.is_cold_frozen() or not is_enabling:
		return
	if cadence != null or shoot_override.is_valid():
		dispatch_external_payload(channel)
	# 普通模式实际发弹由获准的逻辑队列驱动，动画回调不再消费弹药。


## [param channel] 单颗原生豌豆；[param damage_weight] 仅缩放本颗弹伤害，保留统一事件入口。
func _fire_native(channel: int, damage_weight: float) -> void:
	if not _classic_can_run() or owner.is_cold_frozen():
		return
	signal_shoot_bullet.emit()
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(attack_bullet_type)
	var origin: Vector2 = markers_2d_bullet[channel].global_position # 动画后的真实离手点。
	var direction: Vector2 = detect_component.ray_area_direction[channel] # 与索敌方向相同的弹道。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = get_bullet_paras(origin, direction)
	var key := Bullet000NormBase.E_InitParasAttr.DamageMultiplier
	params[key] = float(params[key]) * damage_weight # 实弹和迷雾延迟实例化共用伤害快照。
	if _try_store_native(scene, params):
		play_throw_sfx(origin)
		return
	var bullet: Bullet000Base = scene.instantiate() # 标准豌豆弹体。
	signal_bullet_instantiated.emit(bullet)
	bullet.init_bullet(params)
	ProjectileRuntime.attach(bullets, bullet)
	play_throw_sfx(origin)
