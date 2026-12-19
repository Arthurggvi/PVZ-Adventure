## 辣椒抛射弹。直击与固定溅射共享承伤去重，落地衍生效果独立结算。
extends Bullet000ParabolaBase

## 每个次目标固定溅射20点基础伤害，不与目标数量均分。
const SPLASH_DAMAGE: int = 20
## 原版固定飞行时间（基础战斗秒）。
const FLIGHT_TIME: float = 1.2
## 原版角速度区间为 10～20 rad/s；选择中值用于分层旋转。
const SPIN: float = 15.0
## 现有战场目标资格。
const Query = preload("res://scripts/battle/plant_target_query.gd")
## 普攻和转职共用的真实落点范围。
const PepperArea = preload("res://scripts/adventure/research/pepperpult_area.gd")
## 带词条的原生投手离手来源，兼容无转职来源的旧弹体。
const Shot = preload("res://scripts/bullet/pepperpult_shot_context.gd")
## 当前真实落地位置，供原版脚点命中特效读取。
var _impact_foot: Vector2 = Vector2.INF
## 地面溅射中心与空中/身体命中表现严格分开。
const Anchor = preload("res://scripts/battle/imported_impact_anchor.gd")
## 弹体接触受击框的视觉锚点。
var _impact_point: Vector2 = Vector2.INF

## [param params] 复用原生投射物离手来源与攻击增益；一次命中群组共享代伤去重。
func init_bullet(params: Dictionary[E_InitParasAttr, Variant]) -> void:
	super(params)
	hit_scope = CombatHitScope.for_cause(CombatHitScope.DeathCause.FIRE)
	hit_scope.attacker_id = attack_source.source_id if attack_source != null else 0

## 保持现有跟踪、动态地形及保护伞处理；正常投手按原版飞行时长推进。
func _ready() -> void:
	super()
	if flight_binding == null:
		movement_component.all_time = FLIGHT_TIME

## [param delta] 推进已有弹道；同轮有效且未退场的燃烧辣椒旋转。
func _physics_process(delta: float) -> void:
	if not is_attack_active():
		queue_free()
		return
	body.rotation = fposmod(body.rotation + delta * SPIN, TAU)
	super(delta)

## 返回本次命中的实际脚点；地形截断不冒充下方僵尸落点。
func impact_presentation_position() -> Vector2:
	return _impact_point if _impact_point.is_finite() else global_position

## [param enemy] 为原生接触者；空目标代表弧线终点，仍结算落点溅射。
func _attack_enemy(enemy: Character000Base) -> void:
	var game: MainGameManager = Global.main_game # 只使用此弹仍所属的实际战场。
	_impact_point = Anchor.contact(enemy,global_position)
	var direct_id: int = enemy.get_instance_id() if is_instance_valid(enemy) else 0 # 直击对象不重复吃本弹溅射。
	_impact_foot = enemy.global_position if enemy is Zombie000Base else global_position
	if enemy == null and is_instance_valid(game) and lane >= 0 and lane < game.zombie_manager.all_zombie_rows.size():
		# 弧线终点附近的实际地面高度，不以空中弹身中心作为溅射中心。
		var landing: Vector2 = movement_component.end_global_pos # 无目标时的实际弧线终点。
		var floor_y: float = game.zombie_manager.all_zombie_rows[lane].zombie_create_position.global_position.y # 当前行基线。
		var floor_cell: PlantCell = game.board.nearest_cell(Vector2(landing.x, floor_y), lane) # 只借用地表高度，不吸附横坐标。
		_impact_foot = Vector2(landing.x, floor_cell.get_spawn_global_position().y if floor_cell != null else floor_y)
	var center: PlantCell = game.board.cell_at_ground_point(_impact_foot, lane) if is_instance_valid(game) and game.board != null else null # 真实落点格。
	var shot := attack_source as Shot # 储弹后也只读取冻结来源。
	var radius: int = shot.splash_radius() if shot != null else 1 # 普通范围不变。
	var candidates: Array[Character000Base] = PepperArea.grid_targets(game, center, radius, can_attack_zombie_status, direct_id) # 扣血前冻结名单。
	if shot != null and shot.traits != 0:
		hit_scope.before_death = shot.apply_fire_traits # 溅射分支继承同一个致死前观察口。
	super(enemy)
	var direct_receipt: Variant = _impact_receipt() # 实际承伤者可能已转移到护卫。
	var landed: bool = _apply_fire_reaction(direct_receipt, shot) # 直击即使致死也能留下地火。
	if not is_attack_active() or not is_instance_valid(game):
		return
	if landed and shot != null and shot.traits & Shot.Trait.PHOSPHORUS:
		PepperArea.ignite(shot, _impact_foot, lane)
	_splash(candidates, shot)
	if shot != null and shot.traits & Shot.Trait.METEORITE and is_attack_active():
		PepperArea.meteorite(shot, _impact_foot, lane, hit_scope.propagation)

## 对 [param candidates] 结算普通溅射，共用 [param shot] 的命中词条，不重复生成地火或陨石。
func _splash(candidates: Array[Character000Base], shot: Shot) -> void:
	if candidates.is_empty():
		return
	var scope: CombatHitScope = hit_scope.with_added_tags(CombatHitScope.HitTag.AREA | CombatHitScope.HitTag.FIRE_SPLASH) # 不污染直击身份。
	for reference: Variant in candidates: # 前一个目标死亡时可能同步释放后续候选。
		if not is_instance_valid(reference):
			continue
		var target := reference as Character000Base # 只将仍存在的候选交给受击资格查询。
		if not is_attack_active() or not Query.eligible(target, can_attack_zombie_status):
			continue
		var damage: int = scale_payload_damage(roundi(SPLASH_DAMAGE * source_damage_multiplier)) # 每个次目标独立的基础伤害。
		if attack_context != null:
			damage = attack_context.damage_for_hit(damage, target)
		if damage <= 0:
			continue
		var frame: int = attack_context.reward_frame_for_hit(damage) if attack_context != null else -1 # 当前命中的击杀奖励资格。
		var receipt: Dictionary = {} # 每个次目标独立回执；整颗弹共享同一实际承伤身份。
		var casualty: Character000Base # 只认本次伤害的真实死亡者。
		if target is Zombie000Base:
			var armor: float = attack_context.armor_multiplier if attack_context != null else 1.0 # 只作用于防具消耗。
			casualty = HitTransaction.apply_zombie_damage(target, damage, bullet_mode, false, armor, Vector2i(0,-1), receipt, scope)
		else:
			target.be_attacked_bullet(damage, bullet_mode, true, false, 0, -1, receipt, scope)
			casualty = receipt.get("casualty") as Character000Base
		_apply_fire_reaction(receipt, shot)
		if torchwood_infusion != null:
			receipt["hit_tags"] = scope.hit_tags
			note_torchwood_receipt(receipt, true)
		if attack_context != null:
			attack_context.resolve_hit_kill(casualty, frame)

## [param receipt] 确认真实接触后返回真。格挡不取消 [param shot] 的命中词条，解冻与火把重燃仍要求实伤。
## 直击和溅射的致死命中都已由扣血前观察口处理，存活者在这里登记一次。
func _apply_fire_reaction(receipt: Variant, shot: Shot) -> bool:
	if not receipt is Dictionary or receipt.get("duplicate_hit", false):
		return false
	var target := receipt.get("recipient") as Character000Base # 护卫接手时不在原碰撞者上挂状态。
	if not is_instance_valid(target):
		return false
	if target.is_death or target.is_queued_for_deletion():
		return int(receipt.get("actual_loss", 0)) > 0
	if int(receipt.get("actual_loss", 0)) > 0:
		target.cancel_ice()
		if target is Zombie027Explorer:
			target.relight_from_fire()
	if shot != null and shot.traits != 0:
		shot.apply_fire_traits(target)
	return true
