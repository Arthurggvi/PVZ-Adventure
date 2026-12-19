## 技能效果到现有特殊控制系统的适配点，不创建平行冻结或负面状态引擎。
extends RefCounted
class_name CharacterSkillControlGateway

## [param context] 是本次战局；[param target] 必须是允许寒冷的普通敌人。
## [param freeze_seconds] 和 [param followup_seconds] 均为非负游戏秒。
## 复用 AdventureDeepCold，气球/持杆跳跳遵守原有“只能减速”规则；Boss/设施不绕过免疫。
## 仅施加控制，不隐式造成寒冰菇 20 点伤害、珊瑚抑制或波次暂停。
static func apply_deep_cold(context: CharacterSkillContext, target: Zombie000Base,
		freeze_seconds: float, followup_seconds: float = 0.0) -> bool:
	if not is_finite(freeze_seconds) or freeze_seconds <= 0.0 \
			or not is_finite(followup_seconds) or followup_seconds < 0.0:
		return false
	return _apply(context, target, freeze_seconds + followup_seconds, freeze_seconds, true)

## 对 [param context] 的 [param target] 施加 [param seconds] 游戏秒的特殊减速。
## 与深寒共享资格与状态合并，仅实际延长控制时进入技能冷却。
static func apply_slow(context: CharacterSkillContext, target: Zombie000Base, seconds: float) -> bool:
	return _apply(context, target, seconds, 0.0, true)

## 在 [param context] 核验 [param target] 并提交 [param slow] 和 [param freeze] 游戏秒。
## [param require_extension] 决定已有更长控制时是否拒绝本次提交。
static func _apply(context: CharacterSkillContext, target: Zombie000Base, slow: float, freeze: float,
		require_extension: bool = false) -> bool:
	if not CharacterSkillTargetQuery.can_receive_cold(context, target, false):
		return false
	var source: RepeaterShotContext = context.state_source() # 状态本身持有阶段身份，旧阶段自动失效。
	return source != null and AdventureDeepCold.apply_to(target, source, slow, freeze,
		AdventureIceShroomCast.ALL_ZOMBIE_STATUSES, require_extension)
