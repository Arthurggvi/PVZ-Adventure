extends Plant000Base
class_name Plant004WallNut

## 坚果战斗和卡面共用的冬装转职外观。
const WinterArt = preload("res://scripts/adventure/plant_art/adventure_wallnut_promotion_art.gd")

@onready var hp_stage_change_component: HpStageChangeComponent = $HpStageChangeComponent

## 用出战时冻结的转职次数装配冬装，主体动画和换壳沿用原节点。
func _ready() -> void:
	super()
	if plant_spawn_profile != null:
		WinterArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())


func ready_norm_signal_connect():
	super()
	## 连接信号
	hp_component.signal_hp_loss.connect(hp_stage_change_component.judge_body_change)
