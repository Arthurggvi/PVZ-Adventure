extends SpatterComponent
class_name SpatterComponentWinterMelon

## 冰西瓜传入的减速持续时间，单位为秒。
var time_be_decelerated :float = 3.0


## 对 [param enemy] 结算 [param damage_per_enemy] 伤害，复用附魔的 [param receipt] 给实际承伤者追加寒冷。
func attack_enemy(enemy: Character000Base, damage_per_enemy: int, receipt: Variant = null) -> void:
	var result: Dictionary = receipt if receipt is Dictionary else {} # 没有附魔时也需要识别转伤。
	super.attack_enemy(enemy, damage_per_enemy, result)
	var recipient := HpComponent.hit_recipient(result) # 致死后不追加寒冷或冰色。
	if is_instance_valid(recipient) and _can_spatter_character(recipient, -1):
		recipient.be_ice_decelerate(time_be_decelerated)
