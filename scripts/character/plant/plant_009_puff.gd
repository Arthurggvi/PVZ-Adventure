extends Plant000Base
class_name Plant009Puff

## 战斗与卡面共用的小喷菇帽顶配饰。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_puff_promotion_art.gd")

@onready var attack_component: AttackComponentBulletBase = $AttackComponent


## 按冻结出战快照装配配饰，睡眠和射击继续使用原动画。
func _ready() -> void:
	super()
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())


## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
