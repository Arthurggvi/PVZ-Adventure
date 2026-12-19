extends Plant000Base
class_name Plant047SpikeRock

const SpikeRules = preload("res://scripts/character/plant/spike_attack_rules.gd")
## 攻击关键帧查询可受击目标的范围检测组件。
@onready var detect_component: DetectComponent = $DetectComponent
## 每次攻击造成的伤害。
@export var attack_value := 20
## 外部脉冲时钟与数值路由（时空裂隙）；默认使用原生动画。
var external_attack_clock: bool = false
var attack_mode: BulletRegistry.AttackMode = BulletRegistry.AttackMode.Real
@export_group("动画状态")
@export var is_attack := false
## 按剩余耐久切换地刺王外观。
@onready var hp_stage_change_component: HpStageChangeComponent = $HpStageChangeComponent
var _resolving_crush: bool = false

func ready_norm_signal_connect():
	super()
	detect_component.configure_phase_contact(DetectComponent.PhaseContactMode.PULSE)
	detect_component.signal_phase_preparation_changed.connect(func(value: bool): is_attack = value)
	detect_component.signal_can_attack.connect(func(): is_attack = true)
	detect_component.signal_not_can_attack.connect(func(): is_attack = false)
	hp_component.signal_hp_loss.connect(hp_stage_change_component.judge_body_change)

## 保留待机动作随机性；原生双段攻击不继承表现用随机速率。
func init_random_speed():
	super()
	refresh_character_skill_attack_rate()

## 攻击分支独立消费角色攻速，外层继续处理冻结、转职及行动倍率。
func refresh_character_skill_attack_rate() -> void:
	if not external_attack_clock:
		var visual_rate: float = influence_speed_factors.get(E_Influence_Speed_Factor.InitRandomSpeed, 1.0)
		$AnimationTree.set("parameters/StateMachine/SpikeRock_attack/TimeScale/scale",
			1.16667 * character_skill_attack_rate / maxf(0.001, visual_rate))

func _attack_once():
	if not external_attack_clock:
		strike()

func strike() -> void:
	SpikeRules.strike(self, detect_component, battle_damage(attack_value), attack_mode)

## 基础耐久 450，每次扣 50。强化后的整数耐久向上取整，避免第九次后仍剩余生命。
func be_flattened_from_enemy(character: Character000Base):
	if _resolving_crush or is_death or is_queued_for_deletion():
		return
	_resolving_crush = true
	SpikeRules.counter_vehicle(character)
	be_hit_from(ceili(hp_component.max_hp / 9.0), character, BulletRegistry.AttackMode.Norm,
		true, true, CombatHitScope.PlantImpact.CRUSH)
	_resolving_crush = false
