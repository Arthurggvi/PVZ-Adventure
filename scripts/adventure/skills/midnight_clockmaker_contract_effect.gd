## 时间契约：沿用现有出战卡和真实种植事务，借用名额不会直接清空冷却。
extends CharacterSkillEffect

## [param rank] 级的债务偿还比例。
static func repayment(rank: int) -> float:
	return CharacterSkillRoster.rank_value(1.0,0.6,rank)

## [param rank] 的实际效果说明。
func rank_description(rank: int) -> String:
	return "接下来3张不同的出战植物卡可无视剩余冷却直接种植。成功使用时将透支的剩余冷却按%s%%加入新的冷却，仍需正常阳光及种植资格。开战即就绪。" % String.num(repayment(rank)*100.0,2).trim_suffix(".0")

## [param rank] 的成长读数。
func rank_metrics(rank: int) -> Dictionary[String,String]:
	return {"透支卡牌":"3张","偿还比例":"%s%%" % String.num(repayment(rank)*100.0,2).trim_suffix(".0")}

## [param context] 必须存在真实出战卡槽。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and is_instance_valid(context.sun_slots()) and not context.sun_slots().curr_cards.is_empty()

## [param context] 只授权真实卡牌，不直接种植或改变阳光。
func execute(context: CharacterSkillContext) -> bool:
	return can_execute(context) and context.game.character_skill_runtime.grant_time_contract(context,repayment(context.rank))
