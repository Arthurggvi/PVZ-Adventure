## 寒冰菇原版逐目标结算与冒险转职共享一次真实引爆。
extends RefCounted
class_name AdventureIceShroomCast

const Classic = preload("res://scripts/adventure/research/ice_shroom_classic_rules.gd")
const ALL_ZOMBIE_STATUSES: int = 63
var _battle: RepeaterShotContext
## 出生时冻结的技能规则。
var _rules: Dictionary[String, Dictionary] = {}
## 每次施法最多命中同一角色一次，排除换行及同步回调重入。
var _visited: Dictionary[int, bool] = {}
var _frozen_count: int = 0
## 世界、皇朝使用明确的全场时限；有实际冻结目标时采用本次最长真实冻结。
var _longest_freeze: float = 0.0
var _deep_extra: float = 0.0
var _quick_extra: float = 0.0
## 独立玩法冻结的基础秒数；零使用原生随机/水面规则。
var _fixed_freeze_seconds: float = 0.0

## [param plant] 的真实引爆；无转职与有转职统一走这一入口。
static func try_cast(plant: Plant015IceShroom, uid: String, events: Array[Dictionary], fixed_freeze: float = 0.0) -> bool:
	var cast: AdventureIceShroomCast = prepare_cast(plant, events, fixed_freeze)
	if cast == null:
		return false
	cast._detonate(uid, plant.get_instance_id())
	return true

## 提前冻结独立施法器；尚未确定任何目标。
static func prepare_cast(plant: Plant015IceShroom, events: Array[Dictionary], fixed_freeze: float = 0.0) -> AdventureIceShroomCast:
	if not is_finite(fixed_freeze) or fixed_freeze < 0.0:
		return null
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(plant) or not is_instance_valid(game) or not game.is_ancestor_of(plant):
		return null
	var cast := AdventureIceShroomCast.new()
	cast._fixed_freeze_seconds = fixed_freeze
	cast._battle = RepeaterShotContext.new()
	cast._battle.game = game
	cast._battle.board = game.board
	cast._battle.round_index = game.curr_game_round
	cast._battle.phase = AdventureSession.get_active_phase(game.game_para)
	if not cast._battle.is_active():
		return null
	for event: Dictionary in events:
		cast._rules[String(event.kind)] = event
	cast._deep_extra = float(cast._rules.get("ice_shroom_deep_cold", {}).get("extra_seconds",0.0))
	cast._quick_extra = float(cast._rules.get("ice_shroom_quick_freeze", {}).get("extra_freeze_seconds",0.0))
	return cast

## 设施和Boss仍走现有独立门禁；冻结水面/珊瑚窗口采用原版3秒及转职延长。
func _detonate(uid: String, source_id: int) -> void:
	var manager: ZombieManager = _battle.game.zombie_manager
	var extension: float = _deep_extra + _quick_extra
	var water_freeze: float = _fixed_freeze_seconds if _fixed_freeze_seconds > 0.0 else Classic.WATER_FREEZE_SECONDS
	manager.resolve_ice_blast(water_freeze + extension, Classic.CHILL_SECONDS, _freeze_zombie)
	EventBus.push_event("ice_shroom_dispel_fireballs",[])
	if not _battle.is_active():
		return
	# 随机逐目标冻结没有唯一的全场时长；以最长实际冻结为准，无可冻目标时采用基准5秒。
	var fallback: float = _fixed_freeze_seconds if _fixed_freeze_seconds > 0.0 else Classic.MEAN_FREEZE_SECONDS
	var duration: float = _longest_freeze if _longest_freeze > 0.0 else fallback + extension
	if _rules.has("ice_shroom_world"):
		AdventureIceShroomWorld.start(_battle,manager.zombie_wave_manager,source_id,duration)
	if _rules.has("ice_shroom_dynasty"):
		var dynasty: Dictionary = _rules["ice_shroom_dynasty"]
		AdventureBoardAttackRate.apply_to_board(_battle,source_id,duration,
			float(dynasty.heal_fraction),float(dynasty.attack_rate_multiplier))
	if _battle.is_same_battle():
		_reward_cards(uid)

## 对真实受击者先采样旧寒冷和物种状态，再并行启动减速、冻结并施加基础冻伤。
func _freeze_zombie(zombie: Zombie000Base) -> void:
	if not _battle.is_active() or not _is_battle_target(zombie):
		return
	var identity: int = zombie.get_instance_id()
	if _visited.has(identity):
		return
	_visited[identity] = true
	if Classic.can_chill(zombie):
		var frozen_eligible: bool = Classic.can_freeze(zombie)
		var freeze: float = 0.0
		if frozen_eligible:
			freeze = _fixed_freeze_seconds if _fixed_freeze_seconds > 0.0 else Classic.freeze_seconds(zombie, Classic.already_chilled(zombie))
		var total: float = Classic.CHILL_SECONDS
		var deep: bool = _rules.has("ice_shroom_deep_cold")
		if frozen_eligible:
			freeze += _deep_extra + _quick_extra
			total += 2.0 * _deep_extra + _quick_extra
		elif deep:
			total += _deep_extra
		var remaining: float = 0.0 # 只有本次实际写入的冻结才决定联动时长。
		if deep:
			# 深寒使用同一独立抗火状态，两个期限从爆发同时开始。
			remaining = AdventureDeepCold.resolve(zombie, _battle, total, freeze, ALL_ZOMBIE_STATUSES).freeze
		else:
			# 原版先开始20秒减速；普通冻结覆盖既有冻结计时而非事后追加减速。
			remaining = zombie.apply_ice_shroom_cold(freeze, total)
		if frozen_eligible:
			# 真伤模式跳过二类防具，仍按原有一类防具和冒险减伤结算。
			zombie.hp_component.Hp_loss(Classic.FREEZE_DAMAGE,BulletRegistry.AttackMode.Real,true,false)
		if _is_battle_target(zombie) and remaining > 0.0:
			_longest_freeze = maxf(_longest_freeze, remaining)
			_frozen_count += 1
	# 冻原是独立新增附伤，保留原有不依赖寒冷免疫的设计。
	if _battle.is_active() and _is_battle_target(zombie) and _rules.has("ice_shroom_tundra"):
		_apply_tundra(zombie)

## 只处理当前战场、当前受击资格的正式敌方角色。
func _is_battle_target(zombie: Zombie000Base) -> bool:
	return is_instance_valid(zombie) and not zombie.is_death and not zombie.is_queued_for_deletion() \
		and not zombie.retiring_from_battle and zombie.is_inside_tree() and _battle.game.is_ancestor_of(zombie) \
		and not zombie.is_hypno and zombie.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and is_instance_valid(zombie.hurt_box_component) and zombie.hurt_box_component.can_be_hit()

## 冻原的最大生命比例附伤与脆弱仍使用已配置的独立转职。
func _apply_tundra(zombie: Zombie000Base) -> void:
	var rule: Dictionary = _rules["ice_shroom_tundra"]
	var hp: HpComponentZombie = zombie.hp_component as HpComponentZombie
	var damage: int = roundi(float(hp.max_hp)*float(rule.max_health_fraction))
	hp.apply_hit(damage,BulletRegistry.AttackMode.Real,true,false)
	AdventurePlantNegativeEffects.apply(zombie,AdventurePlantNegativeEffects.Kind.BRITTLENESS,0,float(rule.brittleness))

## 既有卡牌奖励归属与独立剩余冷却不改变。
func _reward_cards(uid: String) -> void:
	if not is_instance_valid(_battle.game.card_manager):
		return
	var slots: CardSlotBattle = _battle.game.card_manager.card_slot_battle
	if not is_instance_valid(slots):
		return
	var source: Card = slots.find_plant_card_by_uid(uid)
	if _frozen_count > 0:
		if is_instance_valid(source) and _rules.has("ice_shroom_regeneration"):
			source.adventure_multiply_remaining_cooldown(pow(1.0-float(_rules["ice_shroom_regeneration"].fraction),_frozen_count))
		if _rules.has("ice_shroom_quick_freeze"):
			slots.sun_value += _frozen_count*int(_rules["ice_shroom_quick_freeze"].sun_per_target)
	if _rules.has("ice_shroom_echo"):
		var multiplier: float = float(_rules["ice_shroom_echo"].remaining_multiplier)
		for card: Card in slots.curr_cards:
			if is_instance_valid(card) and not card.is_queued_for_deletion() and card != source and card.card_context == Card.CardContext.Battle:
				card.adventure_multiply_remaining_cooldown(multiplier)
