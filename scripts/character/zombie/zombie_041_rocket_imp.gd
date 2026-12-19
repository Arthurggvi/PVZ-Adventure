## 火箭小鬼的索敌、啃咬和受击沿用陆地僵尸规则；死亡后立即交接外观。
extends Zombie000Base
class_name Zombie041RocketImp

## 按战斗状态切换逐帧动作，并检查咬合反馈和死亡交接。
@onready var _presentation: RocketImpPresentation = %AnimComponent
## 第一次死亡入口即锁定，保护原生掉血、等阶和战场移除流程。
var _death_processed: bool = false


## 逐帧素材以标记节点提供头部坐标，供原有状态特效定位。
func _ready() -> void:
	head1_path_candidate.assign([NodePath("Body/HeadAnchor")])
	super()


## 灰烬伤害也使用物种自身的坠落帧。
func _preserves_blast_death_animation() -> bool:
	return true


## 先快照受击时的姿态，再由基类结算死亡；直接清场时不生成坠落外观。
func character_death() -> void:
	if _death_processed:
		return
	_death_processed = true
	_presentation.stop_anim()
	if not is_death and hp_component.death_effects_allowed():
		_presentation.handoff_death()
	move_component.disable_component(ComponentNormBase.E_IsEnableFactor.Death)
	super()
	queue_free()
