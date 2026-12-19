## 转职卷心菜继续从原生离手帧发射，在单株内排定额外投掷。
extends Plant000Base
class_name Plant033CabbagePult

## 卷心菜投手的配饰与战斗共用脸部挂点。
const CabbagePultArt = preload("res://scripts/adventure/plant_art/adventure_cabbage_pult_promotion_art.gd")
## 统一处理同一战场内的特殊落点。
const Landing = preload("res://scripts/adventure/research/cabbage_landing.gd")
## 共享投掷规则与学校冻结载荷。
const Volley=preload("res://scripts/adventure/research/cabbage_volley.gd")
const Deferred=preload("res://scripts/battle/phase_deferred_call.gd")
const Power=Volley.Power

## 原生动画、检测和目标快照。
@onready var attack_component: AttackComponentBulletPultBase = $AttackComponent
## 当前卡冻结的转职词条。
var _powers: int = 0
## 本轮快照，母株退场前已发弹体可继续使用。
var _shot: RepeaterShotContext
## 本轮的有限投掷队列，最多三发主投、五发裂叶和各一次补投。
var _pending: Array[Volley.Toss] = []
## 本轮排程时间，空队列停止更新。
var _elapsed: float = 0.0
## 实际发射所需的共用范围命中与特效。
var _landing: Node2D

## 以本株冻结的出战转数安装配饰，使头部动画同时驱动配饰。
func _ready() -> void:
	if plant_spawn_profile != null:
		CabbagePultArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## [param events] 是入树前从出战卡解析出的卷心菜词条。
func configure_promotions(events: Array[Dictionary]) -> void:
	for event: Dictionary in events: # 当前阶选择在卡片事务内已经校验。
		match String(event.kind):
			"cabbage_gold": _powers |= Power.GOLD
			"cabbage_triple": _powers |= Power.TRIPLE
			"cabbage_hell": _powers |= Power.HELL
			"cabbage_split": _powers |= Power.SPLIT
			"cabbage_homerun": _powers |= Power.HOMERUN
			"cabbage_again": _powers |= Power.AGAIN
			"cabbage_black": _powers |= Power.BLACK
			"cabbage_two_hundred": _powers |= Power.BOOST

## 正式战斗才安装转职；裂叶通过原攻击时钟查询相邻行。
func ready_norm_signal_connect() -> void:
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
	set_physics_process(false)
	if _powers == 0:
		return
	attack_component.install_shoot_override(_release_volley,AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	if _powers & Power.SPLIT:
		attack_component.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD)

## 在本行和相邻行选出最多 [param limit] 个前方活目标，[param omit] 已被锁定。
func _nearby_targets(limit: int,omit: Character000Base) -> Array[Zombie000Base]:
	return Volley.nearby(attack_component.detect_component.active_candidates(),limit,omit)

## 原生离手时冻结一次计划；黑白仅提交数据，不能读取真实敌人。
func _release_volley() -> void:
	var shot: RepeaterShotContext=RepeaterShotContext.from_plant(self)
	if shot==null or attack_component._aimed_lane<0:
		return
	if attack_component.phase_charges_unbound():
		var origin: Vector2=attack_component.markers_2d_bullet[0].global_position
		var task: PhaseCombatTask=Deferred.capture(Volley.execute_deferred.bind(shot,_powers,attack_component.can_attack_zombie_status,global_position.x,origin,attack_component.attack_sfx))
		battle_phase_policy.store_committed_attack(task)
		attack_component.signal_shoot_bullet.emit()
		return
	_send_due(INF)
	_shot=shot
	_landing=Landing.for_battle(shot.game)
	_elapsed=0.0
	var primary: Character000Base=attack_component.last_target_enemy if is_instance_valid(attack_component.last_target_enemy) else null
	var extras: Array[Zombie000Base]=[] # 未选裂叶时保留类型明确的空候选。
	if (_powers & Power.SPLIT)!=0:
		extras=_nearby_targets(5,primary)
	_pending=Volley.build(shot,_powers,primary,attack_component.last_target_enemy_global_pos,attack_component._aimed_lane,extras)
	attack_component.signal_shoot_bullet.emit()
	_send_due(0.0)

## 推进 [param delta] 个游戏秒；冻结时暂停剩余投掷。
func _physics_process(delta: float) -> void:
	if not is_cold_frozen():
		_elapsed += delta
		_send_due(_elapsed)

## 发送到 [param now] 为止已到期的投掷。未发送的旧批次无法穿过阶段边界。
func _send_due(now: float) -> void:
	if _shot == null or not _shot.is_active() or is_death:
		_pending.clear()
	while not _pending.is_empty() and _pending[0].at <= now:
		_throw(_pending.pop_front())
	set_physics_process(not _pending.is_empty())
	if _pending.is_empty():
		_shot = null

## 发出 [param toss]，目标仍有效时取当前真实受击点，离场时使用先前快照。
func _throw(toss: Volley.Toss) -> void:
	var origin: Vector2=attack_component.markers_2d_bullet[0].global_position
	Volley.fire(_shot,_powers,attack_component.can_attack_zombie_status,toss,origin,_landing,attack_component.signal_bullet_instantiated.emit)
	attack_component.play_throw_sfx(origin)

## 测试及原生发射共用同一概率入口。
func _roll_payload() -> int:
	return Volley.roll_payload(_powers)
