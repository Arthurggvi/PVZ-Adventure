extends Plant000Base
class_name Plant029SplitPea

## 前后头共用的单发豌豆配饰图集和装配入口。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_peashooter_promotion_art.gd")

## 原生双头攻击组件，负责共享时钟与分头连发。
@onready var attack_component: AttackComponentBulletSplitPea = $AttackComponent


## 用冻结的卡片转数装配前后两头，两个方向仍各自使用原生动作。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier(), true)
	super()


## 用 [param events] 冻结本株方向增弹，入树前不启动任何攻击。
func configure_promotions(events: Array[Dictionary]) -> void:
	var attack := get_node(^"AttackComponent") as AttackComponentBulletSplitPea # 入树前 onready 尚未绑定。
	attack.configure_promotions(events)


## 初始化正常出战角色信号连接
func ready_norm_signal_connect():
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)


## 裂荚本身的攻击周期已按原版随机取样；不再用全株随机速度二次扭曲周期。
func init_random_speed() -> void:
	update_speed_factor(1.0, E_Influence_Speed_Factor.InitRandomSpeed)
