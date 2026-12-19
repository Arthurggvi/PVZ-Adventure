## 石楠花飞镖。跨行制导、逐目标穿透，生命和防具交给通用弹体结算。
extends BulletLinear000Base
class_name HeathSeekerDart

## 石楠专用出手快照按路径解析，不依赖全局类缓存刷新时机。
const Volley = preload("res://scripts/adventure/research/heath_seeker_volley.gd")
## 弹身和原生命中光晕沿用石楠花的转职色标。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_heath_seeker_promotion_art.gd")

## 原版飞镖每秒最多转过的弧度。
const TURN_RATE: float = 2.75 * TAU
## 飞镖随机初速区间，单位为战场像素每秒。
const SPEED_RANGE: Vector2 = Vector2(650.0, 750.0)
## 原版弹身的随机显示比例。
const SCALE_RANGE: Vector2 = Vector2(0.5, 0.8)
## 每枚飞镖的最大存活战斗秒数。
const LIFETIME: float = 5.0
## 空场飞行时复查全局敌人的间隔，单位为战斗秒。
const EMPTY_SEARCH_INTERVAL: float = 0.10

## 不依赖母株的本轮攻击和当前战场引用。
var _shot: RepeaterShotContext
## 同一轮所有根弹与派生弹共享的转职和击杀冷却账本。
var _volley: Volley
## 碎花弹不能再次分裂，独立接触上限为两次。
var _child: bool = false
## 当前制导对象，失效或已经命中后重新选择。
var _target: Character000Base
## 当前飞镖已经飞行的时间，暂停期间不累计。
var _age: float = 0.0
## 空场重新查询前剩余的游戏秒数。
var _search_delay: float = 0.0
## 此发最后一次合法命中的伤害，已包含发射者修正。
var _final_damage: int = 0
## 本次接触是否以终结伤害结束飞行，只在同步命中结算中使用。
var _terminal_hit: bool = false
## 原版逐帧弹身，随机比例只影响美术。
@onready var _art: Node2D = $Body/HeathSeekerDartVisual

## 入树前安装 [param shot] 的战场门禁和 [param piercing]、[param final_damage] 两档冻结伤害。
func configure(shot: RepeaterShotContext, piercing: int, final_damage: int,
		volley: Volley = null, child: bool = false, blocked_id: int = 0) -> void:
	_shot = shot
	_volley = volley
	_child = child
	if child:
		max_attack_num = 2
		exclude_contact(blocked_id)
	if _volley != null and (_volley.has_rule("heath_split") or _volley.has_rule("heath_kill_blast")):
		hit_scope = CombatHitScope.new() # 只在需要死亡点时采集，逐接触重置去重账本。
		hit_scope.attacker_id = shot.source_id
		hit_scope.before_death = _volley.remember_death
	attack_validity = shot.is_active
	attack_value = piercing
	morph_source_multiplier = shot.damage_multiplier # 绝对攻值已由出战快照结算。
	_final_damage = final_damage
	unique_target_hits = true
	allow_rear_armor_bypass = false
	speed = randf_range(SPEED_RANGE.x, SPEED_RANGE.y)
	z_index = 4000

## 首帧对准初始散射方向，受击区域和弹身沿同一方向转动。
func _ready() -> void:
	super()
	_art.scale *= randf_range(SCALE_RANGE.x, SCALE_RANGE.y) * (0.55 if _child else 1.0)
	area_2d_attack.rotation = direction.angle()
	if _child:
		area_2d_attack.scale *= 0.55 # 小飞镖的碰撞尺寸与美术同步。
	if _volley != null:
		if _volley.appearance_rank > 0:
			PromotionArt.apply_to_visual(_art, _volley.appearance_rank)
			PromotionArt.apply_to_visual($BulletEffect/HeathSeekerHitVisual, _volley.appearance_rank)
		if _volley.has_rule("heath_frost"):
			_art.modulate = Color(0.65, 0.9, 1.3) # 复用原弹体，冷色区分凝冰。
			combat_hit_resolved.connect(_on_heath_receipt)
		if _volley.has_rule("heath_flow") or _volley.has_rule("heath_split") or _volley.has_rule("heath_kill_blast"):
			impact_resolved.connect(_on_heath_impact)
		if _volley.has_rule("heath_exit_blast"):
			projectile_exited.connect(_on_heath_exit)

## 用 [param delta] 推进寿命与有限转向，移动和障碍处理交给原生线性运动组件。
func _physics_process(delta: float) -> void:
	if not is_attack_active():
		queue_free()
		return
	_age += delta
	if _age >= LIFETIME:
		_finish_projectile(ExitCause.RANGE)
		return
	var has_target: bool = is_instance_valid(_target) and _is_new_target(_target) # 已释放的引用不传给强类型资格检查。
	if not has_target:
		_search_delay -= delta
		if _search_delay <= 0.0:
			_target = _nearest_target()
			has_target = is_instance_valid(_target)
			_search_delay = 0.0 if has_target else EMPTY_SEARCH_INTERVAL
	if has_target:
		var point: Node2D = DetectComponent.homing_target_point(_target) # 大型僵王、坡面或平台以实际受击区为准。
		var aim: Vector2 = (get_parent() as Node2D).to_local(point.global_position) - position # 与线性移动组件使用同一坐标系。
		var angle: float = clampf(direction.angle_to(aim), -TURN_RATE * delta, TURN_RATE * delta) # 不直接瞬转到目标。
		direction = direction.rotated(angle).normalized()
		body.rotation = direction.angle()
		area_2d_attack.rotation = body.rotation
	super(delta)

## 返回 [param enemy] 是否仍可被这枚飞镖追踪和伤害，排除已经接触过的角色。
func _is_new_target(enemy: Character000Base) -> bool:
	return (
		DetectComponent.matches_homing_target(enemy, can_attack_zombie_status)
		and _can_attack_character(enemy, false)
		and not _promotion_hit_ids.has(enemy.get_instance_id())
	)

## 从全局检测中找最近的合格僵尸；没有僵尸时才选最近的障碍物。[param skip] 是本次正在结算的目标。
func _nearest_target(skip: Character000Base = null) -> Character000Base:
	var target: Character000Base = null # 尚未找到合格对象。
	var best_distance: float = INF # 用世界距离平方比较同类候选。
	var field: DetectComponent = _shot.game.detect_component_global # 跟原生全场追踪植物共享查找范围。
	for candidate: Character000Base in field.get_all_enemy_can_be_attacked(): # 保留全局检测的入场和阵营规则。
		if candidate == skip or not _is_new_target(candidate):
			continue
		var point: Node2D = DetectComponent.homing_target_point(candidate) # 真实受击形状中心。
		var distance: float = global_position.distance_squared_to(point.global_position) # 同类目标优先锁最近。
		var is_structure: bool = candidate is EnemyStructureBase # 先比较僵尸与设施的类别，再比较距离。
		if target != null and is_structure != (target is EnemyStructureBase):
			if is_structure:
				continue
			best_distance = INF
		if distance < best_distance:
			target = candidate
			best_distance = distance
	return target

## 用 [param area] 的实际接触决定穿透或终结，设施也占用一次接触额度。
func _on_area_2d_attack_area_entered(area: Area2D) -> void:
	if is_queued_for_deletion() or not is_attack_active():
		return
	var enemy := area.owner as Character000Base # 梯子和地形仍使用通用弹体入口。
	if enemy == null:
		var was_ladder: bool = area.owner is Ladder # 通用梯子耗尽额度直接回收，不发正常退出事件。
		var previous_contacts: int = curr_attack_num # 只补足真实梯子终结的华彩资格。
		super(area)
		if was_ladder and is_queued_for_deletion() and curr_attack_num > previous_contacts and _volley != null:
			_volley.dart_exit(global_position)
		return
	if not _is_new_target(enemy) or curr_attack_num >= max_attack_num:
		return
	var next_target: Character000Base = _nearest_target(enemy) if curr_attack_num + 1 < max_attack_num else null # 保留下一目标才能继续穿透。
	_terminal_hit = next_target == null
	if hit_scope != null:
		hit_scope.reset_claims() # 单弹去重仍由原接触ID维护，防止同一接触代伤重复。
	attack_once(enemy)
	_terminal_hit = false
	_target = next_target if is_instance_valid(next_target) else null
	_search_delay = 0.0

## [param receipt] 由通用弹体发出，仅给实际承伤者施加凝冰。
func _on_heath_receipt(receipt: Dictionary, _point: Vector2, _contact_id: int) -> void:
	_volley.apply_frost(receipt, can_attack_zombie_status)

## [param _enemy] 为原接触目标；实际击杀必须使用伤害入口返回的死者。
func _on_heath_impact(_enemy: Character000Base, _point: Vector2) -> void:
	var facing: Vector2 = (get_parent() as Node2D).global_transform.basis_xform(direction).normalized() # 小飞镖以世界方向展开。
	_volley.dart_kill(last_impact_casualty, _child, attack_value, scale_payload_damage(_final_damage), facing, torchwood_infusion, torchwood_base_boosted)

## 原生正常弹道退出事件；清场直接释放不发出此事件。
func _on_heath_exit(_cause: ExitCause, point: Vector2) -> void:
	_volley.dart_exit(point)

## [param damage] 是已经冻结的穿透伤害。[param _enemy] 的成长与防具修正仍由公共入口应用。
func _modify_impact_damage(damage: int, _enemy: Character000Base) -> int:
	return scale_payload_damage(_final_damage) if _terminal_hit else damage

## 判定接触 [param enemy] 后是否继续飞行，终结命中立即回收实体。
func _continues_after_hit(enemy: Character000Base) -> bool:
	return not _terminal_hit and super(enemy)

## 穿透途中每次接触都能脱离出独立的原版命中特效。
func _copies_continuing_hit_effect() -> bool:
	return true
