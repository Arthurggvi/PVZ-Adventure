## 原生冒险的战斗查询、出怪和选卡入口；主线持有原会话，独立模式通过策略提供本局快照。
extends RefCounted
class_name AdventureCombatAccess

## [param level] 的模式战斗上下文；原版、主线及乱流默认没有此独立上下文。
static func mode_context(level: ResourceLevelData) -> AdventureCombatContext:
	return level.battle_policy.adventure_context() if level != null and level.battle_policy != null else null

## [param level] 是否使用真实冒险卡牌、装备和阶段运行时，不代表有主线奖励权限。
static func owns_combat(level: ResourceLevelData) -> bool:
	return mode_context(level) != null or AdventureSession.owns_battle(level)

## 返回 [param level] 所属主线地区的出怪频率倍率，独立玩法即使复用同一棋盘也保持一倍。
## 用原间隔除以倍率，保留各关编队、波数和首波准备时间。
static func spawn_rate_for(level: ResourceLevelData) -> float:
	if not AdventureSession.owns_battle(level) or level.battle_policy != null or AdventureSession.active_stage == null:
		return 1.0
	var region := AdventureStageRegistry.region_for(AdventureSession.active_stage.stage_id) # 续战与重开沿用同一关卡身份。
	return AdventureStageRegistry.REGION_SPAWN_RATES.get(region, 1.0)

## 在 [param zombie] 入树前应用 [param level] 的敌方出生规则，失败时由工厂回收实例。
## 主线按等阶和装备结算后的血量缩放一次，包含无等阶的运输舰载机。独立玩法由各自的策略处理。
static func prepare_enemy_spawn(level: ResourceLevelData, zombie: Zombie000Base) -> bool:
	if level.battle_policy != null:
		return level.battle_policy.prepare_enemy_spawn(zombie)
	if not AdventureSession.owns_battle(level) or AdventureSession.active_stage == null \
			or AdventureSession.active_stage.environment == null:
		return true
	var factor: float = AdventureSession.active_stage.environment.mainline_zombie_health_multiplier # 本关普通与噩梦共用。
	if factor == 1.0:
		return true
	var health := zombie.get_node_or_null("HpComponent") as HpComponentZombie # 入树后由组件按新上限初始化当前血量。
	if health == null:
		return false
	health.max_hp = AdventureZombieTierCatalog.scaled(health.max_hp, factor)
	health.max_hp_armor1 = AdventureZombieTierCatalog.scaled(health.max_hp_armor1, factor)
	health.max_hp_armor2 = AdventureZombieTierCatalog.scaled(health.max_hp_armor2, factor)
	var stages := zombie.get_node_or_null("HpStageChangeComponent") as HpStageChangeComponent # 空阈值由组件根据最终血量计算。
	if stages != null:
		stages.scale_spawn_thresholds(factor, factor)
	return true

## [param level] 的阶段身份；保持主线连续阶段实时读取。
static func phase_for(level: ResourceLevelData) -> StagePhaseDefinition:
	var context: AdventureCombatContext = mode_context(level) # 独立模式提供唯一阶段。
	return context.phase if context != null else AdventureSession.get_active_phase(level)

## [param level] 的正式阶段是否仍可执行人物技能。
static func is_active(level: ResourceLevelData) -> bool:
	var context: AdventureCombatContext = mode_context(level) # 模式的正式开战和结果锁由策略控制。
	if context != null:
		return context.active and context.is_current()
	return AdventureSession.owns_battle(level) and AdventureSession.challenge_state in [
		AdventureSession.ChallengeState.NORMAL_ACTIVE, AdventureSession.ChallengeState.NIGHTMARE_ACTIVE,
		AdventureSession.ChallengeState.TERMINAL_ACTIVE]

## 确认 [param level] 的 [param cards]，主线等待正式提交，独立模式仍由其策略同步裁决。
static func confirm_cards(level: ResourceLevelData, cards: Array[Card]) -> bool:
	if mode_context(level) != null:
		return level.battle_policy.confirm_native_cards(cards)
	return await AdventureSession.confirm_selected_cards(cards)
