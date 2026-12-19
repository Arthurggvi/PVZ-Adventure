## TMC-507：复用本局植物历史和原生生命免疫；演出只消费事务结果。
extends CharacterSkillEffect

## [param rank] 的保护秒数。
static func immunity(rank: int) -> float:
	return CharacterSkillRoster.rank_value(0.2,3.0,rank)

## [param rank] 的研究所说明。
func rank_description(rank: int) -> String:
	return "使全场植物回到五秒前的状态，并获得%s秒无敌。不回溯僵尸、阳光、波次或卡槽。" % String.num(immunity(rank),2).trim_suffix(".0")

## [param rank] 的独立指标。
func rank_metrics(rank: int) -> Dictionary[String,String]:
	return {"回溯":"5s","无敌":"%ss" % String.num(immunity(rank),2).trim_suffix(".0")}

## [param context] 具有完整五秒本阶段历史才可发动。
func can_execute(context: CharacterSkillContext) -> bool:
	if context == null or not context.is_active():
		return false
	var history: Node = context.game.character_skill_runtime.plant_history()
	return is_instance_valid(history) and bool(history.can_rewind())

## [param context] 的同步逻辑提交；不通过美术帧重复结算。
func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	return bool(context.game.character_skill_runtime.plant_history().rewind(context,immunity(context.rank)))
