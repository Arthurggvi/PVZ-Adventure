## 魔术菇四种特殊攻击的唯一执行服务；计数由母株负责，效果只读取冻结出战身份。
extends RefCounted

const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
## 与逆时草共用小鬼的出生、名额、坡面及波次移交。
const ImpTransformation = preload("res://scripts/adventure/research/imp_transformation.gd")
const Cards = preload("res://scripts/adventure/research/magicshroom_card_factory.gd")
const Stage = preload("res://scripts/fx/magicshroom_stage_effect.gd")
const Query = preload("res://scripts/battle/plant_target_query.gd")
const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
const Hit = preload("res://scripts/battle/projectiles/combat/projectile_hit_transaction.gd")
## 大变死尸的基础伤害，继承离手星级与攻击增益。
const DEAD_DAMAGE: int = 400
## 所有可受击的普通僵尸状态；目标仍须通过当前战场视口与阵营门禁。
const TARGET_STATES: int = 31
## 特殊攻击完成时由帽子转职授予的真实临时护甲。
const ARMOR_REWARD: int = 50
## 复制体保留物种、等阶及攻击属性，生命与装备耐久缩减至一半。
const HAT_HEALTH_FACTOR: float = 0.5
## 临时魅惑复制体从真正出生计时，不因控制、攻速或母株死亡延长。
const HAT_LIFETIME_SECONDS: float = 12.0
## 变形保留原剩余有效生命（含防具）的最小比例。
const TRANSFORM_RETAIN_FRACTION: float = 0.35

## [param kind] 已达门槛的特殊事件；[param shot] 捕获离手来源。
## [param origin]、[param forward] 为原生正向出手几何。返回是否已实际执行或被相位队列接纳。
static func submit(kind: String, shot: RepeaterShotContext, origin: Vector2, forward: Vector2,
		reward_armor: bool, policy: BattlePhasePolicy) -> bool:
	if shot == null or not shot.is_active():
		return false
	if not BattlePhasePolicy.execution_open(shot.game):
		if not is_instance_valid(policy):
			return false
		var cost: int = 3 if kind == "magic_knife" else 1
		return policy.store_committed_attack(Deferred.capture(execute.bind(kind,shot,origin,forward,reward_armor),cost))
	return execute(kind,shot,origin,forward,reward_armor)

## 在原战场执行一个已经到达门槛的特殊事件。目标缺失不虚构攻击成功。
static func execute(kind: String, shot: RepeaterShotContext, origin: Vector2, forward: Vector2, reward_armor: bool) -> bool:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return false
	var succeeded: bool = false
	match kind:
		"magic_knife":
			_knives(shot,origin,forward)
			succeeded = true
		"magic_dead":
			var target: Zombie000Base = _pick_target(shot,kind)
			if target != null:
				_dead(shot,target)
				succeeded = true
		"magic_hat":
			var target: Zombie000Base = _pick_target(shot,kind)
			if target != null:
				_hat(shot,target)
				succeeded = true
		"magic_laugh":
			var target: Zombie000Base = _pick_target(shot,kind)
			if target != null:
				succeeded = _transform(shot,target)
	if succeeded and reward_armor:
		var owner: Plant000Base = shot.source_plant(false) # 最后一击同步关卡结算仍可兑现已提交奖励。
		if owner != null and owner.hp_component is HpComponentPlant:
			(owner.hp_component as HpComponentPlant).grant_bonus_armor(ARMOR_REWARD)
	return succeeded

## 在真实场上均匀随机选取一名合法敌方普通僵尸，不将Boss、友军或无敌阶段当作候选。
static func _pick_target(shot: RepeaterShotContext, kind: String) -> Zombie000Base:
	var candidates: Array[Zombie000Base] = []
	for actor: Character000Base in shot.game.plant_target_query.field(shot.game):
		var target := actor as Zombie000Base
		if target == null or not Query.eligible(target,TARGET_STATES) or not target.hurt_box_component.is_in_battle_view():
			continue
		if kind == "magic_hat":
			if not target.can_receive_hypnosis() or not is_instance_valid(target.hp_stage_change_component) or not target.hp_component is HpComponentZombie:
				continue
		elif kind == "magic_laugh":
			if target.hp_component.living_health_fraction() >= 0.5 or not target.can_receive_negative_effects():
				continue
			if target.zombie_type == CharacterRegistry.ZombieType.Z025Imp or not shot.game.zombie_manager.can_spawn_zombie_in_lane(CharacterRegistry.ZombieType.Z025Imp,target.lane):
				continue
		candidates.append(target)
	return candidates.pick_random() if not candidates.is_empty() else null

## 400点普通伤害仍走真实生命、装备、护卫与击杀归因；只有实际死亡冻结亡语抑制标签。
static func _dead(shot: RepeaterShotContext, target: Zombie000Base) -> void:
	var point: Vector2 = target.global_position
	var lane: int = target.lane
	var scope: CombatHitScope = CombatHitScope.for_cause(CombatHitScope.DeathCause.NORMAL)
	scope.attacker_id = shot.source_id
	scope.hit_tags |= CombatHitScope.HitTag.SUPPRESS_DEATH_EFFECTS
	var damage: int = shot.scaled_damage(DEAD_DAMAGE)
	var armor: float = 1.0
	if shot.attack_context != null:
		damage = shot.attack_context.damage_for_hit(damage,target)
		armor = shot.attack_context.armor_multiplier
	var reward: int = shot.attack_context.reward_frame_for_hit(damage) if shot.attack_context != null else -1
	var casualty: Zombie000Base = Hit.apply_zombie_damage(target,damage,BulletRegistry.AttackMode.Norm,true,armor,Vector2i(0,-1),null,scope)
	if shot.attack_context != null:
		shot.attack_context.resolve_hit_kill(casualty,reward)
	Stage.spawn(shot,point,lane,Stage.Style.DEAD)

## 正向散射三枚真实飞刀；牌面规则不适用于飞刀。
static func _knives(shot: RepeaterShotContext, origin: Vector2, forward: Vector2) -> void:
	for index: int in 3:
		var card := Rules.SuitPayload.new()
		card.suit = Rules.Suit.KNIFE
		Cards.spawn(shot,origin,forward.rotated(float(index-1)*Cards.FAN_HALF_ANGLE),card,false)

## 锁定时捕获独立复制体血池、等阶和已有状态；帽子落地时复用原生魅惑克隆工厂。
static func _hat(shot: RepeaterShotContext, target: Zombie000Base) -> void:
	var state: Dictionary = AdventureHypnoClone.capture(target, HAT_HEALTH_FACTOR,
		HAT_LIFETIME_SECONDS, _on_hat_expired.bind(shot))
	state["allows_loot_drops"] = false # 不复制经济掉落资格；血池按捕获策略缩放。
	var scheduler: ZombieUpdateScheduler = shot.game.zombie_manager.periodic_updates
	var captured: float = scheduler.active_seconds()
	var rules: Dictionary[String,Dictionary] = {}
	Stage.spawn(shot,target.global_position,target.lane,Stage.Style.HAT,
		_spawn_hat_clone.bind(state,shot,rules,captured))

## [param state] 在锁定时已冻结；落地后队列复核本战局并执行真实友军出生。
static func _spawn_hat_clone(state: Dictionary, shot: RepeaterShotContext, rules: Dictionary[String,Dictionary], captured: float) -> void:
	if shot.is_active() and BattlePhasePolicy.execution_open(shot.game):
		shot.game.zombie_manager.periodic_updates.enqueue_battle_spawn(AdventureHypnoClone.spawn.bind(state,shot,rules,captured))

## 自然消散只播放魔术光效，不产生击杀、掉落或亡语。
static func _on_hat_expired(clone: Zombie000Base, shot: RepeaterShotContext) -> void:
	Stage.spawn(shot,clone.global_position,clone.lane,Stage.Style.VANISH)

## [param shot] 所属战场将 [param target] 变成保留最低血池的同阶小鬼，转换成功才播放演出。
static func _transform(shot: RepeaterShotContext, target: Zombie000Base) -> bool:
	var tiers: Array[StringName] = AdventureZombieTierCatalog.tier_ids() # 使用当前正式等阶顺序。
	var rank: int = maxi(2, tiers.find(target.adventure_tier_id)) # 同等阶，最低三阶。
	var tier: StringName = tiers[clampi(rank, 0, tiers.size() - 1)] # 小鬼生成前安装。
	var point := target.global_position # 原体退役前冻结表演位置。
	var lane := target.lane # 舞台沿用原行。
	if ImpTransformation.replace(shot, target, tier, TRANSFORM_RETAIN_FRACTION) == null:
		return false
	Stage.spawn(shot, point, lane, Stage.Style.LAUGH)
	return true
