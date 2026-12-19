## 仙人掌原生高低动画与冻结转职齐射。
extends AttackComponentBulletBase
class_name AttackComponentBulletCactus

## 原生低形态射击 OneShot 的请求路径，供请求、取消和占用查询共同引用。
const LOW_ATTACK_REQUEST := &"parameters/StateMachine/BlendTree/OneShot/request"
## 原生高形态射击 OneShot 的请求路径，供请求、取消和占用查询共同引用。
const HIGH_ATTACK_REQUEST := &"parameters/StateMachine/BlendTree 2/OneShot/request"
## 原生低形态射击子动画的速率。
const LOW_RATE := &"parameters/StateMachine/BlendTree/TimeScale/scale"
## 原生高形态射击子动画的速率。
const HIGH_RATE := &"parameters/StateMachine/BlendTree 2/TimeScale/scale"
## 原动作的播放倍率；额外攻速仅乘射击子动画。
const NATIVE_SHOOT_SPEED: float = 3.0
## 五连发在基础速度下每两发间隔的游戏秒数。
const BURST_GAP: float = 0.115
## 连发内部最多按此速率加快，避免弹针重叠成一条线。
const BURST_MAX_RATE: float = 1.75
## 扇形总开角60度，最外两颗落在角度边界。
const FAN_HALF_ANGLE: float = PI / 6.0
## 发射几何与攻击技能使用同一枚原生弹体。
const Power = BulletLinear007Cactus.Power
## 只在原生仙人掌出战时使用这一战场运行时。
const CactusVolley = preload("res://scripts/adventure/research/cactus_volley.gd")
## 黑白针组只保存已冻结的离手参数。
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
## 同轮弹幕只给每位实际承伤者施加一次状态。
const VolleyMarks = preload("res://scripts/adventure/research/cactus_volley_marks.gd")
const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
## 突破额外四颗针各有十分之一伤害，保留五连发外观。
const BURST_EXTRA_DAMAGE: float = 0.1
## 扇形每颗针保留一半伤害，以覆盖范围换取单体集中度。
const SCATTER_DAMAGE: float = 0.5
## 仅当前发射轮使用；已飞出的针持有自己的同轮资格。
var _volley_marks: VolleyMarks

## 动画状态机的目标形态。
var is_rise: bool = false
## 本株可应用的弹体或齐射词条。
var _powers: int = 0
## 高低形态共用的转职攻速百分点。
var _flat_attack_bonus: float = 0.0
## 散射计数只在原生射击事件成功发出后递增。
var _volley_count: int = 0
## 当前五连发剩余的子弹数。
var _burst_remaining: int = 0
## 当前五连发到下颗的基础秒数。
var _burst_left: float = 0.0
## 齐射开始时冻结的战场与来源。
var _shot: RepeaterShotContext
## 本轮的空中追踪对象，低形态为空。
var _air_target: Zombie000Base
## 当前齐射开始时的高低形态，不在半途改变目标位。
var _volley_states: int = 1
## 仅相位生产时按需读取原动画的高位离手坐标。
var _phase_high_local := Vector2.INF

## 原生探测能同时看到地面与空中；普通子弹只打当前形态对应的目标。
func _ready() -> void:
	super()
	can_attack_zombie_status = Zombie000Base.E_BeAttackStatusZombie.IsNorm
	set_physics_process(false)
	if _powers != 0:
		install_shoot_override(_fire_promotion_volley, PayloadTargetRequirement.UNBOUND)
		_refresh_form_rate()

## 植物入树前冻结 [param events]，攻速在真实射击组件就绪后安装。
func configure_promotions(events: Array[Dictionary]) -> void:
	for effect: Dictionary in events: # 已通过研究目录的物种与等级校验。
		_flat_attack_bonus += float(effect.get("attack_rate", 0.0))
		match effect.kind:
			"cactus_guided": _powers |= Power.GUIDED
			"cactus_pierce": _powers |= Power.PIERCE
			"cactus_wound": _powers |= Power.WOUND
			"cactus_shock": _powers |= Power.SHOCK
			"cactus_flood": _powers |= Power.FLOOD
			"cactus_thunder": _powers |= Power.THUNDER
			"cactus_burst": _powers |= Power.BURST
			"cactus_scatter": _powers |= Power.SCATTER

## 正式出战时让制导分支监听全场空中目标；低形态沿用本行射线。
func enable_guided_field_detection() -> void:
	if (_powers & Power.SCATTER) != 0:
		detect_component.set_active_extension(get_instance_id(), _fan_target)
	if (_powers & Power.GUIDED) != 0 and is_instance_valid(Global.main_game):
		detect_component.add_field_homing_targets(Global.main_game.detect_component_global,
			Zombie000Base.E_BeAttackStatusZombie.IsSky)

## 仅已经积累三次真实普通攻击后，第四轮离散扇形弹道才提供额外开火资格。
func _fan_target(states: int) -> Character000Base:
	if (_powers & Power.SCATTER) == 0 or _volley_count % 4 != 3 or markers_2d_bullet.is_empty() \
			or not is_instance_valid(bullets) or _burst_remaining > 0:
		return null
	var game: MainGameManager = detect_component._query_game()
	if not is_instance_valid(game):
		return null
	var origin: Vector2 = markers_2d_bullet[0].global_position
	var forward: Vector2 = bullets.global_transform.basis_xform(detect_component.ray_area_direction[0]).normalized()
	# 未升起时只查询低形态真实弹口；制导空中索敌由既有全场路线负责。
	var mask: int = states & can_attack_zombie_status
	if mask == 0:
		return null
	var route: Dictionary = Routes.fan(game, origin, forward, mask, FAN_HALF_ANGLE, int(attack_bullet_type), 10)
	return route.get("target") as Character000Base

## 沿用原生射击时钟。射击专用调速不会修改升降与待机。
func _refresh_attack_rate() -> void:
	super()
	if _powers == 0 or not is_instance_valid(animation_tree):
		return
	var low_bonus: float = 0.5*_attack_rates.scale_product() if (_powers & Power.GUIDED) != 0 else 0.0 # 制导的地面专用部分。
	animation_tree.set(LOW_RATE, NATIVE_SHOOT_SPEED * (_attack_rate_multiplier + (low_bonus if is_rise else 0.0)))
	animation_tree.set(HIGH_RATE, NATIVE_SHOOT_SPEED * (_attack_rate_multiplier - (0.0 if is_rise else low_bonus)))

## 切换 [param value] 为动画即将进入的形态；用新形态调整时钟而保留已有进度。
func on_cactus_update_is_rise(value: bool) -> void:
	if is_rise == value:
		return
	is_rise = value
	if _powers != 0:
		_refresh_form_rate()

## 形态与二、三转独立加点，全部按攻速百分点相加。
func _refresh_form_rate() -> void:
	var ground_bonus: float = 0.5 if not is_rise and (_powers & Power.GUIDED) != 0 else 0.0 # 只加速低形态。
	set_attack_rate_source(get_instance_id(), _flat_attack_bonus + ground_bonus)

## 原生低形态与转职针组均可提交无目标攻击。
func supports_native_unbound_payload() -> bool:
	return true

## 攻击周期到期后请求当前形态的原生射击动画。
func request_attack_animation() -> void:
	if not phase_charges_unbound() and (not detect_component.judge_is_have_enemy() or not is_attack_res):
		return
	var request_path: StringName = HIGH_ATTACK_REQUEST if is_rise else LOW_ATTACK_REQUEST # 沿用索敌选出的目标形态。
	animation_tree.set(request_path, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

## 返回当前播放分支的射击占用。升降期间由原生动画门禁控制攻击许可。
func attack_animation_busy() -> bool:
	if not is_instance_valid(animation_tree):
		return false
	var playback := animation_tree.get(&"parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback # 实际姿态可能尚未追上目标形态。
	match playback.get_current_node():
		&"BlendTree":
			return _is_attack_one_shot_active(LOW_ATTACK_REQUEST)
		&"BlendTree 2":
			return _is_attack_one_shot_active(HIGH_ATTACK_REQUEST)
	return false

## 原生取消入口覆盖两种形态；正在飞行的尖刺不依赖施法者。
func set_cancel_attack() -> void:
	animation_tree.set(LOW_ATTACK_REQUEST, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	animation_tree.set(HIGH_ATTACK_REQUEST, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

## 升降结束后依据 [param value] 更新攻击状态位。
func update_bullet_can_attack_zombie_status(value: bool) -> void:
	can_attack_zombie_status = Zombie000Base.E_BeAttackStatusZombie.IsSky if value else Zombie000Base.E_BeAttackStatusZombie.IsNorm

## 读取已经随仙人掌场景装入的高位动画，避免硬编码枪口偏移。
func _phase_high_mouth() -> Vector2:
	var marker: Marker2D = markers_2d_bullet[0]
	if not _phase_high_local.is_finite():
		var player: AnimationPlayer = owner.get_node("AnimationPlayer")
		var clip: Animation = player.get_animation(&"Cactus_shootinghigh")
		var track: int = clip.find_track(^"Body/BodyCorrect/Marker2DBullet:position", Animation.TYPE_VALUE)
		if track>=0 and clip.track_get_key_count(track)>0:
			_phase_high_local=clip.track_get_key_value(track,0)
		else:
			push_error("Missing cactus high muzzle animation track")
			return marker.global_position
	return (marker.get_parent() as Node2D).to_global(_phase_high_local)

## 原版针也支持胶片高低形态，不需要安装转职运行时。
func _shoot_bullet() -> void:
	if _powers!=0 or shoot_override.is_valid() or not phase_charges_unbound():
		super()
		return
	if not is_enabling or owner.is_death or owner.is_cold_frozen() or not owner.phase_allows_attack():
		return
	var shot: RepeaterShotContext=RepeaterShotContext.from_plant(owner)
	if shot==null:
		return
	var mouth: Vector2=markers_2d_bullet[0].global_position
	var direction: Vector2=detect_component.ray_area_direction[0].normalized()
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant]=get_unaligned_bullet_paras(mouth,direction)
	params[Bullet000NormBase.E_InitParasAttr.AttackValidity]=shot.is_active
	var scene: PackedScene=Global.bullet_registry.get_bullet_scenes(attack_bullet_type)
	params[Bullet000NormBase.E_InitParasAttr.NativeCactusHighMouth]=_phase_high_mouth()
	owner.battle_phase_policy.store_native_projectile(scene,params,PhaseAttackPayload.Aim.FIXED)
	signal_shoot_bullet.emit()
	play_throw_sfx(mouth)

## 沿用原发射事件、弹口与射线。迟到的回调只能在当前正式战局生成子弹。
func _fire_promotion_volley() -> void:
	if not is_enabling or owner.is_death or _burst_remaining > 0:
		return
	var capture: RepeaterShotContext = RepeaterShotContext.from_plant(owner) # 整轮共用同一份不持有母株的快照。
	if capture == null or not is_instance_valid(bullets):
		return
	_volley_states = can_attack_zombie_status
	_air_target = null
	if not phase_charges_unbound() and (_powers & Power.GUIDED) != 0 and (_volley_states & Zombie000Base.E_BeAttackStatusZombie.IsSky) != 0:
		_air_target = _find_volley_air_target()
		if _air_target == null:
			return # 升降或失去最后一个空中目标后，旧动画回调不再空放。
	_shot = capture
	_volley_marks = VolleyMarks.new()
	_volley_count += 1
	detect_component.need_judge = true # 下一轮攻击能力已经改变；不凭空积累散射次数。
	var fan: bool = (_powers & Power.SCATTER) != 0 and _volley_count % 4 == 0 # 每三次普通攻击后是一次扇形。
	signal_shoot_bullet.emit()
	play_throw_sfx()
	_emit_shots(10 if fan else 1, SCATTER_DAMAGE if fan else 1.0)
	if (_powers & Power.BURST) != 0:
		_burst_remaining = 4
		_burst_left = BURST_GAP
		set_physics_process(true)
	else:
		_clear_volley()

## 推进本轮五连发。[param delta] 属于战斗时间，冻结保留余量，死亡与外部禁用取消后续发射。
func _physics_process(delta: float) -> void:
	if is_instance_valid(owner) and not owner.is_death and not owner.phase_allows_attack():
		return # 相位关闭只暂停未离手连发；已经入队的针组独立执行。
	if _shot == null or not _shot.is_active() or owner.is_death or not is_enabling:
		_clear_volley()
		return
	if owner.is_cold_frozen():
		return
	_burst_left -= delta * minf(BURST_MAX_RATE, _owner_speed_product * _attack_rate_multiplier)
	while _burst_left <= 0.0 and _burst_remaining > 0:
		_emit_shots(1, BURST_EXTRA_DAMAGE)
		_burst_remaining -= 1
		_burst_left += BURST_GAP
	if _burst_remaining == 0:
		_clear_volley()

## 清掉尚未发出的部分；已发子弹保留出手时的快照。
func _clear_volley() -> void:
	_burst_remaining = 0
	_shot = null
	_volley_marks = null
	_air_target = null
	set_physics_process(false)

## 从真实弹口锁定最近的全场空中目标，保留本行射线的近端补充。
func _find_volley_air_target() -> Zombie000Base:
	if detect_component.judge_zombie_in_sky(markers_2d_bullet[0].global_position):
		return detect_component.enemy_can_be_attacked as Zombie000Base
	return null

## 发出 [param count] 颗实际弹体；[param damage_weight] 缩放本组伤害，状态资格由整轮共享。
func _emit_shots(count: int, damage_weight: float = 1.0) -> void:
	if not phase_charges_unbound() and (_powers & Power.GUIDED) != 0 and (_volley_states & Zombie000Base.E_BeAttackStatusZombie.IsSky) != 0 \
			and (not is_instance_valid(_air_target) or not DetectComponent.matches_homing_target(_air_target, _volley_states)):
		_air_target = _find_volley_air_target()
		if _air_target == null:
			return
	var mouth: Vector2 = markers_2d_bullet[0].global_position # 使用当前形态动画的原生弹口。
	var forward: Vector2 = detect_component.ray_area_direction[0].normalized() # 保留坡面的原生发射方向。
	if is_instance_valid(_air_target):
		var point: Node2D = DetectComponent.homing_target_point(_air_target) # 空中目标以真实受击点来校正起射侧。
		var toward: Vector2 = (bullets.to_local(point.global_position) - bullets.to_local(mouth)).normalized() # 与弹体局部方向使用同一空间。
		if toward != Vector2.ZERO and toward.dot(forward) <= 0.0:
			forward = toward # 在侧后方时从正确的一侧起射，再继续平滑制导。
	var paras: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = get_bullet_paras(mouth, forward) # 只读地复用同一轮的基础参数。
	if count == 1 and not is_instance_valid(_air_target):
		forward = paras[Bullet000NormBase.E_InitParasAttr.Direction] # 动态甲板的单发沿用真实瞄准。
	paras[Bullet000NormBase.E_InitParasAttr.DamageMultiplier] *= damage_weight
	paras[Bullet000NormBase.E_InitParasAttr.AttackContext] = _shot.attack_context
	paras[Bullet000NormBase.E_InitParasAttr.AttackValidity] = _shot.is_active
	paras[Bullet000NormBase.E_InitParasAttr.CanAttackZombieState] = _volley_states
	var target: Zombie000Base = _air_target if is_instance_valid(_air_target) else null # 已退场的锁定目标不传入强类型入口。
	if count > 1 or target != null:
		paras[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
	paras[Bullet000NormBase.E_InitParasAttr.Direction] = forward # 单发与扇形保持各自原生轴。
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(attack_bullet_type) # 沿用现有投射物资源。
	if phase_charges_unbound():
		owner.battle_phase_policy.store_committed_attack(Deferred.capture(CactusVolley.execute_deferred.bind(_shot, scene, _powers, _volley_marks, mouth, _phase_high_mouth(), paras, count), count))
		return
	CactusVolley.emit(_shot, scene, _powers, _volley_marks, mouth, paras, count, target, signal_bullet_instantiated.emit)
