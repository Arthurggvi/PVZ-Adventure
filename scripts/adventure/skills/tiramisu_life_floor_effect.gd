## 不凋花：只授予同战局的本体生命下限，真正伤害继续走原生防护与血池结算。
extends CharacterSkillEffect

## [param rank] 级持续游戏秒。
static func duration(rank: int) -> float:
	return CharacterSkillRoster.rank_value(3.0, 9.0, rank)

## [param rank] 级生命下限。
static func minimum(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(1.0, 200.0, rank))

## [param rank] 级真实效果说明。
func rank_description(rank: int) -> String:
	return "接下来的%s秒内，全场植物受到的伤害不会使其生命降至%d点以下。已低于下限时不额外治疗，保护也适用于期间新种植的植物。" % [String.num(duration(rank),2).trim_suffix(".0"), minimum(rank)]

## [param rank] 级成长对比。
func rank_metrics(rank: int) -> Dictionary[String,String]:
	return {"持续时长": "%ss" % String.num(duration(rank),2).trim_suffix(".0"), "生命下限": str(minimum(rank))}

## [param context] 必须为有效战场。空场可提前开启保护。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## [param context] 冻结该等级参数并交给原角色技能运行时统一计时。
func execute(context: CharacterSkillContext) -> bool:
	return can_execute(context) and context.game.character_skill_runtime.grant_plant_floor(context, minimum(context.rank), duration(context.rank))
