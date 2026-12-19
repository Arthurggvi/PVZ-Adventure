## 冻结海洋立即结算全场深寒，战场演出在切入退场时亮相。
extends CharacterSkillEffect

## 大肥鱼三个主动共用的短时战场演出。
const Visual = preload("res://scripts/adventure/skills/deepseek_whale_field_visual.gd")

## 返回 [param rank] 级的完整效果说明；冻后才消耗后续减速时长。
func rank_description(rank: int) -> String:
	var seconds: String = String.num(_phase_seconds(rank), 2).trim_suffix(".0") # 研究所和战场取同一档。
	return "使全场可受寒冷的敌方僵尸冻结 %s 秒，解冻后减速 %s 秒。开战即可使用。" % [seconds, seconds]

## 以先冻结、后减速的顺序展示 [param rank] 级两段时间。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	var seconds: String = String.num(_phase_seconds(rank), 2).trim_suffix(".0") # 两段时间同阶增长。
	return {"冻结": seconds + "s", "解冻减速": seconds + "s"}

## [param context] 必须仍属于可施放的战斗阶段。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 对 [param context] 的普通敌人立即施加深寒；至少延长一个有效状态才提交冷却。
func execute(context: CharacterSkillContext) -> bool:
	var battle: RepeaterShotContext = context.state_source() # 演出不能越过战场或阶段身份。
	var seconds: float = _phase_seconds(context.rank) # 冻结与冻后减速各占一段。
	var anchors := PackedVector2Array() # 只标注实际接受了寒冷的位置。
	for target: Character000Base in context.hostile_targets(false): # Boss 和设施沿用控制免疫。
		var zombie := target as Zombie000Base # 普通僵尸登记使用地面脚点。
		if CharacterSkillControlGateway.apply_deep_cold(context, zombie, seconds, seconds):
			anchors.append(zombie.global_position)
	if anchors.is_empty():
		return false
	Visual.play(battle, Visual.Motif.FROST, BoardQueries.bounds(context.board.cells()), anchors)
	return true

## 返回 [param rank] 每段深寒的游戏秒数，被动加时由状态模块结算。
static func _phase_seconds(rank: int) -> float:
	return CharacterSkillRoster.rank_value(3.0, 7.0, rank)
