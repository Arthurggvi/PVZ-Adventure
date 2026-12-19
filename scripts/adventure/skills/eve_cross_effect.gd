## 南十字星：随机独立敌人落星，真实十字格与统一技能伤害结算。
extends CharacterSkillEffect

const Meteor = preload("res://scripts/adventure/skills/eve_meteor_cast.gd")

## [param rank] 的落星数上限。
static func count(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(4.0, 7.0, rank))

## [param rank] 的普通十字伤害，中心为两倍。
static func damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(800.0, 1200.0, rank))

## [param rank] 的独立主动魅惑概率。
static func charm(rank: int) -> float:
	return CharacterSkillRoster.rank_value(0.3, 0.7, rank)

func rank_description(rank: int) -> String:
	return "随机瞄准至多%d名敌人降下流星，对中心及四向各两格的十字范围造成%d点伤害（中心双倍），施加8秒沉默，并以%s%%概率魅惑存活普通僵尸。" % [count(rank), damage(rank), String.num(charm(rank)*100.0, 2)]

func rank_metrics(rank: int) -> Dictionary[String,String]:
	return {"落星数量":str(count(rank)), "十字伤害":str(damage(rank)), "中心伤害":str(damage(rank)*2), "沉默":"8s", "魅惑":"%s%%" % String.num(charm(rank)*100.0,2)}

func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and not Meteor.candidates(context).is_empty()

func execute(context: CharacterSkillContext) -> bool:
	return can_execute(context) and Meteor.launch(context, count(context.rank), damage(context.rank), charm(context.rank), false)
