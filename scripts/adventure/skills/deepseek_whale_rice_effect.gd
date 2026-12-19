## 白饭之力同步结算植物本体治疗，饭粒与回春光只跟随真实恢复的位置。
extends CharacterSkillEffect

## 让战场表现配合 Cut-in 退场，不推迟实际回血。
const Visual = preload("res://scripts/adventure/skills/deepseek_whale_field_visual.gd")

## 返回 [param rank] 级的百分比本体治疗说明。
func rank_description(rank: int) -> String:
	return "立即为全场存活的友方植物各恢复其最大生命值的 %d%%。开战时进入冷却。" % _percent(rank)

## 返回 [param rank] 对应的最大生命治疗百分比。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"生命恢复": "+%d%%" % _percent(rank)}

## [param context] 仍处在可施放阶段时允许查找受伤的植物。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 以 [param context] 的档位治疗每个血池一次，满血或没有恢复的施放不消耗冷却。
func execute(context: CharacterSkillContext) -> bool:
	var battle: RepeaterShotContext = context.state_source() # 在同步治疗回调前绑定原阶段。
	var fraction: float = _percent(context.rank) / 100.0 # 用各株当前战斗最大生命值计算。
	var anchors := PackedVector2Array() # 暖光落点只记录实际回复的植物。
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(context): # 包含承托、保护与伴生层。
		if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
			continue
		var health: HpComponent = plant.hp_component # 使用本体限幅及原生治疗信号。
		if not is_instance_valid(health) or health.curr_hp >= health.max_hp:
			continue
		var foot: Vector2 = plant.global_position # 治疗监听可能更换本株，先取脚点。
		if health.heal(roundi(health.max_hp * fraction)) > 0:
			anchors.append(foot)
	if anchors.is_empty():
		return false
	Visual.play(battle, Visual.Motif.RICE, BoardQueries.bounds(context.board.cells()), anchors)
	return true

## 返回 [param rank] 的整数治疗百分点。
static func _percent(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(20.0, 80.0, rank))
