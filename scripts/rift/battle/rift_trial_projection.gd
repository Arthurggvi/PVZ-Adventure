## 纯单场试炼参数快照；由预算和原生出生适配器共同读取，不持有角色/场景或执行战斗行为。
extends RefCounted
class_name RiftTrialProjection

## 普通僵尸本体、防具及 Boss 独立生命倍率。
var body_factor: float = 1.0
var armor_factor: float = 1.0
var boss_factor: float = 1.0
## 低固有威胁亡语条件；多个已选试炼按显式数值叠加。
var _bursts: Array[Dictionary] = []
## 主题全局倍率及概率根实体规则，独立于生命投影。
var theme_effects: RiftThemeTrialEffects=RiftThemeTrialEffects.new()

## [param raw] 单条试炼定义；只接受已经实现的投影机制。
static func valid_definition(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("label") is String:
		return false
	if raw.has("theme"):
		return RiftThemeTrialEffects.valid(raw)
	var has_effect: bool = false # 不能以空标签充当实际试炼。
	for key: String in raw: # 不默默忽略未实现的机制。
		if key == "label":
			continue
		has_effect = true
		if key in ["body_factor", "armor_factor", "boss_factor"]:
			var value: Variant = raw[key] # 已配置倍率。
			if not (value is int or value is float) or not is_finite(value) or float(value) <= 0.0:
				return false
		elif key in ["score_below", "death_damage"]:
			if not PlantCardInstance.is_positive_integer(raw[key]):
				return false
		elif key=="death_damage_by_cycle":
			if not raw.has("death_damage") or not raw[key] is Array or raw[key].is_empty() or raw[key][0]!=raw.death_damage:
				return false
			var previous: int=0 # 冻结周期伤害表逐项验证。
			for amount: Variant in raw[key]:
				if not PlantCardInstance.is_positive_integer(amount) or int(amount)<previous:
					return false
				previous=int(amount)
		else:
			return false
	return has_effect and raw.has("score_below") == raw.has("death_damage")

## [param rules] 当前规则，[param history] 已验证试炼选择历史。
static func compile(rules: RiftCycleRules, history: Array, profile: RiftDifficultyProfile = null) -> RiftTrialProjection:
	var result := RiftTrialProjection.new() # 单场快照。
	if profile != null:
		result.body_factor = profile.body_factor
		result.armor_factor = profile.armor_factor
		result.boss_factor = profile.boss_factor
	if rules == null:
		return result
	for record: Dictionary in history: # 不读取战斗期间的可变 Run。
		var definition: Dictionary=rules.trial_definition(str(record.id),int(record.get("floor",1))) # 旧诊断无层号时按首周期。
		if bool(record.get("event_reverse",false)):
			definition=definition.duplicate(true)
			for key: String in ["body_factor","armor_factor","boss_factor",str(definition.get("global_limit",""))]:
				if definition.has(key):
					definition[key]=maxf(0.1,2.0-float(definition[key]))
			result.theme_effects.add_reversed(definition)
		else:
			result.theme_effects.add(definition)
		result.body_factor *= float(definition.get("body_factor", 1.0))
		result.armor_factor *= float(definition.get("armor_factor", 1.0))
		result.boss_factor *= float(definition.get("boss_factor", 1.0))
		if definition.has("death_damage"):
			result._bursts.append({"score_below": int(definition.score_below), "damage": int(definition.death_damage)})
	return result

## [param reference_score] 实际物种/出生形态的一阶固有威胁分。只使用统一权威评分，不读取第二张容量表。
func death_damage(reference_score: int) -> int:
	var damage: int=0 # 每条试炼分别匹配，叠加固定爆炸伤害。
	if reference_score<0:
		return 0
	for rule: Dictionary in _bursts: # 当前生效的低威胁条件。
		if reference_score<int(rule.score_below):
			damage+=int(rule.damage)
	return damage
