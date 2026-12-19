extends Zombie000Base
class_name Zombie022Ladder

## 当前可以被搭梯子的植物
var plant_ladder:Plant000Base
var allow_any_ladder_target := false
signal ladder_placed(plant: Plant000Base, ladder_entity: Ladder)
@onready var zombie_ladder_1: Sprite2D = $Body/BodyCorrect/Ladder/Zombie_ladder_1

@export_group("动画")
@export var is_place_ladder:bool=false
@export var is_drop_ladder:= false
## 搭梯子失败
@export var is_fail_ladder:=false

## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	hp_component.signal_armor2_death.connect(drop_ladder)
	attack_component = attack_component as AttackComponentZombieLadder
	attack_component.signal_ladder.connect(start_ladder)

## 梯子掉落
func drop_ladder():
	is_drop_ladder = true
	attack_component = attack_component as AttackComponentZombieLadder
	attack_component.is_can_ladder = false
	attack_component.update_is_attack_factors(true, AttackComponentBase.E_IsAttackFactors.Anim)

	move_component.update_move_factor(true, MoveComponent.E_MoveFactor.IsAnimGap)
	var recovery: Tween = create_action_tween(self) # 掉梯后经过同等动作时长才能继续走路。
	recovery.tween_interval(0.2)
	await recovery.finished
	move_component.update_move_factor(false, MoveComponent.E_MoveFactor.IsAnimGap)


## 对 [param plant] 开始搭梯动画，暂停啃食直到动作结算。
func start_ladder(plant: Plant000Base) -> void:
	if not Relations.can_target(self, plant):
		return
	plant_ladder = plant
	is_place_ladder = true
	attack_component.update_is_attack_factors(false, AttackComponentBase.E_IsAttackFactors.Anim)
	is_fail_ladder = false
	SoundManager.play_character_SFX(&"ladder_zombie")

## 动画到达放梯帧时复核原目标；只有搭设成功才消耗身上的梯子。
func ladder_once() -> void:
	if not is_place_ladder or is_death:
		return
	var attack: AttackComponentZombieLadder = attack_component as AttackComponentZombieLadder # 攻击组件提供当前搭梯资格。
	var target: Plant000Base = plant_ladder # 保留动画开始时的目标，避免动作末段换挂其他植物。
	plant_ladder = null
	is_place_ladder = false
	var placed: Ladder # 格子成功接纳梯子时才会得到实体。
	if not is_drop_ladder and Relations.can_target(self, target) and attack.get_plant_can_ladder(target) == target:
		placed = target.plant_cell.be_ladder(adventure_tier_id if are_tier_skills_active() else &"", target)
	is_fail_ladder = not is_instance_valid(placed)
	if is_fail_ladder:
		attack.is_can_ladder = not is_drop_ladder
	else:
		ladder_placed.emit(target, placed)
		hp_component.apply_unblocked_loss(hp_component.curr_hp_armor2, BulletRegistry.AttackMode.Norm, false, false, false)
	attack.update_is_attack_factors(true, AttackComponentBase.E_IsAttackFactors.Anim)

func _on_hypnotized() -> void:
	super()
	if is_place_ladder:
		plant_ladder = null
		is_place_ladder = false
		is_fail_ladder = true
		var attack := attack_component as AttackComponentZombieLadder
		attack.is_can_ladder = not is_drop_ladder
		attack.update_is_attack_factors(true, AttackComponentBase.E_IsAttackFactors.Anim)
