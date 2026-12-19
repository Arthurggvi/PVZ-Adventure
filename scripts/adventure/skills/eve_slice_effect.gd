## 星图绘制：进入待命后，鼠标拖动或单指划过敌人即可立即斩击。
extends CharacterSkillEffect

## [param rank] 的首刀后有效战斗秒数。
static func duration(rank: int) -> float:
	return CharacterSkillRoster.rank_value(3.0, 6.0, rank)

## [param rank] 的每次切割伤害。
static func damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(100.0, 200.0, rank))

func rank_description(rank: int) -> String:
	return "空手滑过敌人即可斩击，每刀%d伤害。首刀命中后计时%s秒。最多%d刀、%d次命中，每次滑动最多斩击6个不同目标。" % [
		damage(rank), String.num(duration(rank), 2), roundi(duration(rank) * 6), roundi(duration(rank) * 20)]

func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"持续时长": "%ss" % String.num(duration(rank), 2), "每刀伤害": str(damage(rank)),
		"切割上限": str(roundi(duration(rank) * 6)), "总命中上限": str(roundi(duration(rank) * 20))}

func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and not context.game.character_skill_runtime.has_eve_slice()

func execute(context: CharacterSkillContext) -> bool:
	return can_execute(context) and context.game.character_skill_runtime.grant_eve_slice(context, duration(context.rank), damage(context.rank))
