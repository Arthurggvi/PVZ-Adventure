## 同一次石楠齐射的冻结转职、击杀归因与延迟派生；母株退场后仅保留原战局快照。
extends RefCounted
class_name HeathSeekerVolley

## 小飞镖继承离手伤害的比例，不重复计算星级。
const CHILD_FACTOR: float = 0.30
## 爆炸固定基础伤害，击杀爆炸对僵王减半。
const KILL_DAMAGE: int = 600
const EXIT_DAMAGE: int = 1200
## 原生弹体及小范围爆炸外观仅在需要派生时加载。
const DART_PATH: String = "res://scenes/bullet/heath_seeker_dart.tscn"
const BlastVisual = preload("res://scripts/fx/bullet_effect/heath_seeker_blast_visual.gd")

## 本次正式出手的战场快照。
var shot: RepeaterShotContext
## 发射株的冻结外观转数，供全部主弹和碎花小弹继承。
var appearance_rank: int = 0
## 卡片稳定 UID；同物种的其他卡不享受流转。
var _uid: String
## 已冻结的非数值转职及额外发射数。
var _rules: Dictionary[String, bool] = {}
var _extra_darts: int = 0
## 来源卡弱引用；下一次用卡时旧飞镖不能返还新的冷却。
var _card_ref: WeakRef
## 本次齐射已消费的冷却秒数及已归因死亡身份。
var _refunds: int = 0
var _credited: Dictionary[int, bool] = {}
## 实际死亡前的受击中心与攻击行，避免死亡动作改变爆点。
var _death_points: Dictionary[int, Dictionary] = {}

## 入树前解析本株 [param event] 和来源卡 [param uid]。
func configure(uid: String, event: Dictionary) -> void:
	_uid = uid
	var kind: String = str(event.get("kind", "")) # 每阶书目由统一目录验证。
	if kind == "heath_darts":
		_extra_darts += maxi(0, int(event.get("count", 0)))
	else:
		_rules[kind] = true

## [param base_count] 为原版根弹数量，先加算再翻倍。
func dart_count(base_count: int) -> int:
	return (base_count + _extra_darts) * (2 if has_rule("heath_double") else 1)

## 查询冻结词条 [param kind]，不再读取当前研究卡。
func has_rule(kind: String) -> bool:
	return _rules.has(kind)

## 在第一枚飞镖发射时绑定 [param source] 及当次冷却的实际卡。
func begin(source: RepeaterShotContext) -> void:
	shot = source
	if not has_rule("heath_flow") or not is_instance_valid(shot.game.card_manager):
		return
	var slots: CardSlotBattle = shot.game.card_manager.card_slot_battle # 当前实际出战槽。
	var card: Card = slots.find_plant_card_by_uid(_uid) if is_instance_valid(slots) else null # 仅来源卡。
	if is_instance_valid(card):
		_card_ref = weakref(card)
		card.signal_card_use_end.connect(_invalidate_card, CONNECT_ONE_SHOT)

## 下一次使用 [param _card] 时结束旧齐射的返还资格。
func _invalidate_card(_card: Card) -> void:
	_card_ref = null

## 仅在真正扣除致死生命前记录 [param enemy] 的实际位置。
func remember_death(enemy: Character000Base) -> void:
	if not is_instance_valid(enemy):
		return
	var point: Vector2 = AdventureJalapenoFootprint.hit_center(enemy) # 世界空间真实受击点。
	var row: int = enemy.lane if not enemy is ZB000Base else lane_at(point) # 僵王按实际受击位置投影。
	_death_points[enemy.get_instance_id()] = {"point":point, "row":row}

## [param point] 是飞镖的世界坐标，使用现有行投影为局部查询提供格距。
func lane_at(point: Vector2) -> int:
	return shot.game.zombie_manager.get_boss_lane_at_y(point.y + 30.0)

## [param receipt] 为真实命中回执，凝冰作用于仍存活的实际承伤者。
func apply_frost(receipt: Dictionary, statuses: int) -> void:
	if not shot.is_active() or receipt.is_empty() or receipt.get("duplicate_hit", false):
		return
	var target := receipt.get("recipient") as Character000Base # 不给原接触的代伤目标重复上状态。
	if not is_instance_valid(target) or target.is_death or target.is_hypno:
		return
	AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.DEEP_COLD,
		shot.source_id, 3.0, 5.0, {"battle":shot, "statuses":statuses})
	AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.BRITTLENESS, shot.source_id, 20.0)

## 对本齐射的真实死者 [param casualty] 去重，流转仅统计普通僵尸。
## 返回是否首次登记此死亡；爆炸击杀也可返还冷却，但不递归派生爆炸或碎花。
func credit(casualty: Character000Base) -> bool:
	if not shot.is_same_battle() or not is_instance_valid(casualty) or not casualty.is_death \
			or not (casualty is Zombie000Base or casualty is ZB000Base):
		return false
	var identity: int = casualty.get_instance_id() # 同一次实际死亡只计一次。
	if _credited.has(identity):
		return false
	_credited[identity] = true
	if casualty is Zombie000Base and has_rule("heath_flow") and _refunds < 20 and _card_ref != null:
		var card: Card = _card_ref.get_ref() as Card # 已离场或已再次用卡时拒绝返还。
		if is_instance_valid(card) and not card.is_queued_for_deletion() and card._is_cooling:
			_refunds += 1
			card.adventure_adjust_remaining_cooldown(-1.0)
	return true

## [param casualty] 是飞镖直接杀死的实际敌人；[param child] 为碎花弹。
## 两档 [param piercing]、[param terminal] 已包含原出战倍率。
func dart_kill(casualty: Character000Base, child: bool, piercing: int, terminal: int, facing: Vector2, infusion: RefCounted = null, base_boosted: bool = false) -> void:
	if not credit(casualty):
		return
	if not has_rule("heath_split") and not has_rule("heath_kill_blast"):
		return # 仅流转的齐射不读取死亡位置。
	var identity: int = casualty.get_instance_id() # 死亡前记录只消费一次。
	if not _death_points.has(identity):
		remember_death(casualty)
	var data: Dictionary = _death_points.get(identity, {}) # 不向延迟回调传递尸体引用。
	_death_points.erase(identity)
	if not shot.is_active() or data.is_empty():
		return
	if has_rule("heath_split") and not child:
		_spawn_children.call_deferred(self, data.point, int(data.row), identity, piercing, terminal, facing, infusion, base_boosted)
	if has_rule("heath_kill_blast"):
		_blast.call_deferred(self, data.point, int(data.row), KILL_DAMAGE, true)

## [param point] 是正常弹道的消失点。跨阶段或场景清场不触发。
func dart_exit(point: Vector2) -> void:
	if shot.is_active() and has_rule("heath_exit_blast"):
		_blast.call_deferred(self, point, lane_at(point), EXIT_DAMAGE, false)

## 延迟创建两枚小飞镖，参数与母弹离手快照一致；仅穿透一次（最多接触两个不同目标）。
## [param source] 强引用齐射至本次派生完成，[param blocked_id] 不可再次作为命中目标。
static func _spawn_children(source: HeathSeekerVolley, point: Vector2, row: int, blocked_id: int,
		piercing: int, terminal: int, facing: Vector2, infusion: RefCounted, base_boosted: bool) -> void:
	if not source.shot.is_active():
		return
	if not source.shot.game.zombie_manager.is_lane_open(row):
		row = source.shot.lane # 跨行小飞镖仍从真实死亡点发射。
	if not source.shot.game.zombie_manager.is_lane_open(row):
		return
	var scene: PackedScene = load(DART_PATH) as PackedScene # 母弹同场景，避免并行资源和注册环。
	var host: Node2D = source.shot.game.bullets # 统一战场容器，不依赖母弹节点。
	if scene == null or not is_instance_valid(host):
		return
	for offset: float in [-0.55, 0.55]: # 两个独立发射方向；随后仍全场制导。
		var vector: Vector2 = facing.rotated(offset).normalized() # 继承击杀时飞行方向。
		var dart: Bullet000NormBase = scene.instantiate() as Bullet000NormBase # 复用原生飞镖。
		var local_point: Vector2 = host.to_local(point + vector * 10.0) # 小幅散射，不在尸体中心重叠。
		dart.init_bullet({
			Bullet000NormBase.E_InitParasAttr.BulletLane:row,
			Bullet000NormBase.E_InitParasAttr.Position:local_point,
			Bullet000NormBase.E_InitParasAttr.Direction:(host.to_local(point + vector * 11.0) - local_point).normalized(),
			Bullet000NormBase.E_InitParasAttr.AttackContext:source.shot.attack_context,
		})
		dart.call(&"configure", source.shot, roundi(piercing * CHILD_FACTOR),
			roundi(terminal * CHILD_FACTOR), source, true, blocked_id)
		dart.torchwood_infusion = infusion # 延迟派生只保存不可变强化快照，不引用已经离场的母弹。
		dart.torchwood_base_boosted = base_boosted
		dart.morph_source_multiplier = source.shot.damage_multiplier * CHILD_FACTOR * Bullet000Base.combined_torchwood_factor(base_boosted, infusion)
		ProjectileRuntime.attach(host, dart)

## 在 [param point] 附近真实一格范围结算独立爆炸；[param half_boss] 仅用于引爆。
## 爆炸只统计自身击杀，不再触发直接飞镖专属事件。
static func _blast(source: HeathSeekerVolley, point: Vector2, row: int, damage: int, half_boss: bool) -> void:
	var battle: RepeaterShotContext = source.shot # 延迟执行前再查原战场。
	if not battle.is_active() or not point.is_finite():
		return
	var profile := CombatExplosionProfile.new()
	var shape := RectangleShape2D.new()
	shape.size = battle.pitch_at(point, row)
	profile.shape = shape
	profile.hit_offset = Vector2.ZERO
	profile.collision_mask = RepeaterFieldQueries.ENEMY_HURT_MASK
	var scope := CombatHitScope.for_area() # 每次独立爆炸仅命中每个真实承伤者一次。
	scope.attacker_id = battle.source_id
	scope.hit_tags |= CombatHitScope.HitTag.EXPLOSION
	var areas: Array[Area2D] = CombatExplosion.query_areas(battle.game.get_world_2d().direct_space_state, profile, point)
	var radius: int = 0 if half_boss and battle.game.zombie_manager.is_lane_open(row) else -1 # 华彩按消失位置的真实空间相交，不依赖发射行。
	for target: Character000Base in CombatExplosion.plant_blast_targets(areas, row, radius, 31):
		if not battle.is_active():
			break
		if not CombatExplosion.can_hit_plant_blast(target, row, radius, 31):
			continue
		var amount: int = roundi(float(damage) * 0.5) if half_boss and target is ZB000Base else damage # Boss只对引爆减半。
		var context: PlantAttackContext = battle.attack_context # 折锐等目标增伤共用原生入口。
		if context != null:
			amount = context.modify_damage(amount, target)
		var armor: float = context.armor_multiplier if context != null else 1.0 # 保留装备、护卫和减伤。
		var casualty: Character000Base = CombatExplosion.hit_plant_blast_target(target, amount, false, armor, scope)
		battle.on_kill(casualty)
		source.credit(casualty)
	if battle.is_same_battle():
		BlastVisual.spawn(battle.game, point, shape.size, not half_boss)
