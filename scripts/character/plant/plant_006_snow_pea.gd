extends Plant000Base
class_name Plant006SnowPea

## 战斗、图鉴和卡面共用的冬装转职外观。
const WinterArt = preload("res://scripts/adventure/plant_art/adventure_snow_pea_promotion_art.gd")

@onready var attack_component: AttackComponentBulletBase = $AttackComponent

## 入树后按已冻结的转职次数装配冬装。
func _ready() -> void:
	super()
	if plant_spawn_profile != null:
		WinterArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())


## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
