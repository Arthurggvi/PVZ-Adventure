extends Plant000Base
class_name Plant008PeaShooterDouble

## 双发射手与普通豌豆射手共用贴合相同脸部和茎部原分件的转职配饰。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_peashooter_promotion_art.gd")

## 原生索敌与双发动画共用的发弹组件。
@onready var attack_component: AttackComponentBulletBase = $AttackComponent


## 按冻结出战快照安装本株的转职配饰。
func _ready() -> void:
	super()
	if plant_type != CharacterRegistry.PlantType.P008PeaShooterDouble or plant_spawn_profile == null:
		return
	# 转职次数决定累计配饰，和射弹变种及星级独立。
	var rank: int = plant_spawn_profile.promotion_tier()
	if rank > 0:
		PromotionArt.apply_to_body($Body/BodyCorrect, rank)


## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
