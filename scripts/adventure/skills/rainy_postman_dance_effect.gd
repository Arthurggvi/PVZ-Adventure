## 雨中舞将卡牌的冷却计时按有限游戏秒提速，不改基础冷却或剩余比例。
extends CharacterSkillEffect

## 仅在真正装配该主动时加载雨幕及卡槽演出。
const Dance = preload("res://scripts/adventure/skills/rainy_postman_dance.gd")

## [param rank] 级的持续游戏秒。
static func duration(rank: int) -> float:
	return CharacterSkillRoster.rank_value(4.0, 12.0, rank)

## [param rank] 级的额外恢复速度比例。
static func recovery_bonus(rank: int) -> float:
	return CharacterSkillRoster.rank_value(0.80, 1.0, rank)

## 返回与战斗同源的 [param rank] 描述。
func rank_description(rank: int) -> String:
	return "接下来的%s秒内，所有出战卡牌冷却恢复速度提高%s%%。" % [String.num(duration(rank), 2).trim_suffix(".0"), String.num(recovery_bonus(rank) * 100.0, 2).trim_suffix(".0")]

## [param rank] 的研究对比。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"持续时长": "%ss" % String.num(duration(rank), 2).trim_suffix(".0"), "冷却恢复速度": "+%s%%" % String.num(recovery_bonus(rank) * 100.0, 2).trim_suffix(".0")}

## [param context] 必须具有正式卡栏。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and is_instance_valid(context.game.card_slot_root) and not context.game.card_slot_root.curr_cards.is_empty()

## 把 [param context] 与 [param resolve] 交给时间轴，收幕时才开始完整加速期。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	if not can_execute(context):
		return false
	var source: RepeaterShotContext = context.state_source() # 延时与限时效果共享阶段身份。
	if source == null:
		return false
	var dance := Dance.new(context, source, resolve, duration(context.rank), recovery_bonus(context.rank)) # 本次唯一演出和加速来源。
	context.game.canvas_layer_ui.add_child(dance)
	return true
