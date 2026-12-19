extends AttackComponentZombieNorm
class_name AttackComponentZombieLadder

## 是否可以搭梯子
var is_can_ladder:=true
## 发射搭梯子信号
signal signal_ladder(plant:Plant000Base)

func _physics_process(delta: float) -> void:
	# 保留等阶梯子的优先搭建资格；普通大蒜才接管原作啃食。
	if is_instance_valid(detect_component) and (not is_classic_garlic_target(detect_component.enemy_can_be_attacked) or not is_can_ladder or not is_instance_valid(get_plant_can_ladder(detect_component.enemy_can_be_attacked))) and advance_classic_garlic(delta):
		return
	if is_enabling and is_attack_res and not owner.is_action_suspended():
		if _advance_bite_interval() and is_instance_valid(detect_component.enemy_can_be_attacked):
			## 如果可以搭梯子
			if is_can_ladder:
				var plant_ladder: Plant000Base = get_plant_can_ladder(detect_component.enemy_can_be_attacked) # 已占格或目标失效时继续啃食。
				if is_instance_valid(plant_ladder):
					is_can_ladder = false
					signal_ladder.emit(plant_ladder)
					return
			var amount: int = int(curr_attack_value_per_min * delta * 8) # 原啃食间隔的伤害。
			if owner.is_hypno:
				amount = owner.hp_component.outgoing_damage(amount)
			_apply_bite(detect_component.enemy_can_be_attacked, amount)


## 查询 [param enemy] 所在格能否搭梯；默认优先南瓜壳，再选符合条件的主体植物。
## 已有梯子或植物失效时返回空值。动画结束时也使用此查询复核原目标。
func get_plant_can_ladder(enemy: Character000Base) -> Plant000Base:
	var plant: Plant000Base = enemy as Plant000Base # 只接受索敌命中的植物。
	if not Relations.can_target(owner, plant):
		return null
	var cell: PlantCell = plant.plant_cell # 重读目标当前的格子及梯子状态。
	if not is_instance_valid(cell) or cell.is_queued_for_deletion() or is_instance_valid(cell.ladder):
		return null
	var ladder_zombie: Zombie022Ladder = owner as Zombie022Ladder # 达到相应等阶才可对普通植物搭梯。
	var target: Plant000Base = plant if is_instance_valid(ladder_zombie) \
			and ladder_zombie.allow_any_ladder_target else cell.get_plant_ladder() # 确认梯子的实际依附对象。
	if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion():
		return null
	return target
