extends Bullet000ParabolaBase

## 普通僵尸被黄油定身的秒数；僵王只承受黄油伤害，不受定身影响。
@export var butter_time:float = 4.0

## [param enemy] 是碰撞对象，黄油只定身生命回执中的存活僵尸。
func _attack_enemy(enemy: Character000Base) -> void:
	var receipt: Variant = require_impact_receipt() if use_native_payload_status and enemy is Zombie000Base else null # 普通黄油也识别护卫。
	super(enemy)
	var recipient := HpComponent.hit_recipient(receipt) # 跨行代伤不再次检查弹道所在行。
	if recipient is Zombie000Base and _can_attack_character(recipient, false):
		recipient.be_butter(butter_time)
