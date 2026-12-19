extends Plant000Base
class_name Plant014ScaredyShroom

## 使用出生时冻结的转职次数装配常驻服饰。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_scaredy_promotion_art.gd")

@onready var scaredy_component: ScaredyComponent = $ScaredyComponent

@export_group("动画状态")
@export var is_scared := false

@onready var attack_component: AttackComponentBulletBase = $AttackComponent



## 在原生状态材质和动画就绪前挂上配饰。
func _ready() -> void:
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 档位与本卡具体的转职路线无关。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super()


func ready_norm_signal_connect():
	super()
	scaredy_component.signal_scaredy_start.connect(change_is_scared.bind(true))
	scaredy_component.signal_scaredy_end.connect(change_is_scared.bind(false))

	for component:ComponentNormBase in scaredy_component.scaredy_influence_components:
		scaredy_component.signal_scaredy_start.connect(component.disable_component.bind(ComponentNormBase.E_IsEnableFactor.Scaredy))
		scaredy_component.signal_scaredy_end.connect(component.enable_component.bind(ComponentNormBase.E_IsEnableFactor.Scaredy))
	signal_update_speed.connect(attack_component.owner_update_speed)

## 害怕组件信号发射改变植物害怕状态
func change_is_scared(curr_is_scared:bool):
	self.is_scared = curr_is_scared
