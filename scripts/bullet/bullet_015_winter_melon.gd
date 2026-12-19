extends Bullet000ParabolaBase
class_name Bullet015WinterMelon


## 直接命中与溅射共享的减速持续秒数。
@export var time_be_decelerated :float = 3.0
## 冰西瓜溅射伤害与减速组件。
@onready var spatter_component: SpatterComponentWinterMelon = $SpatterComponent

func _ready() -> void:
	super()
	spatter_component.time_be_decelerated = time_be_decelerated

## [param enemy] 决定溅射排除对象，直击寒冷由实际承伤者接收。落空时不沿用上一击回执。
func _attack_enemy(enemy: Character000Base) -> void:
	var receipt: Variant = require_impact_receipt() if use_native_payload_status and is_instance_valid(enemy) else null # 只为实际直击申请回执。
	super(enemy)
	spatter_component.spatter_all_area_zombie(enemy, lane)
	var recipient := HpComponent.hit_recipient(receipt) # 溅射期间目标也可能阵亡。
	if is_instance_valid(recipient) and _can_attack_character(recipient, false):
		recipient.be_ice_decelerate(time_be_decelerated)
