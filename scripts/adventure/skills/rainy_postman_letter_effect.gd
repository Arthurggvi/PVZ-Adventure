## 予你信函只负责预约并打开一封信；借来的技能仍由原始资源决定费用、动作、命中与数值。
extends CharacterSkillEffect

## 独立施放中的纸张与候选事务。
const Letter = preload("res://scripts/adventure/skills/rainy_postman_letter.gd")

## [param rank] 直接作为被抽中技能的等级，不要求拥有其角色。
func rank_description(rank: int) -> String:
	return "打开一封信，随机施放其他角色的一个%d级主动技能（固定技能保持1级）。沿用其原生费用及实际可施放条件，不继承被动或角色身份。" % rank

## [param rank] 级的读数。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"借用技能等级": str(rank)}

## 多个候选在一次合法施放内可以继续抽取，最终取消才释放预约。
func retry_failed_contact() -> bool:
	return true

## [param context] 必须为有效战斗且能够创建信封。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and is_instance_valid(context.game.canvas_layer_ui)

## [param resolve] 仍为本槽的原生提交回调；借用动作不装配额外技能槽。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	if not can_execute(context):
		return false
	var source: RepeaterShotContext = context.state_source() # 信封及后续借用均使用本局身份。
	if source == null:
		return false
	var letter := Letter.new(context, source, resolve) # 每次打开的信件独占一份有限候选列表。
	context.game.canvas_layer_ui.add_child(letter)
	return true
