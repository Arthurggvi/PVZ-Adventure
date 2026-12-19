extends HurtBoxComponent
## 僵尸被被攻击盒子组件
class_name HurtBoxComponentZombie

## 被检测受击框
@onready var hurt_box_detection: Area2D = %HurtBoxDetection
## 攻击时被检测受击框（大嘴花、窝瓜可以检测到）
@onready var hurt_box_detection_on_attack: Area2D = %HurtBoxDetectionOnAttack
## 攻击时受击框修正x位置
@export var x_correct_on_attack:float = -20

## 攻击时受击框出现
func change_area_attack_appear(value: bool):
	if is_instance_valid(hurt_box_detection_on_attack):
		if value:
			hurt_box_detection_on_attack.position.x = x_correct_on_attack
		else:
			hurt_box_detection_on_attack.position.x = 0

## 被魅惑
func _ready() -> void:
	super()
	if owner is Zombie000Base:
		owner.register_faction_participant(self)
		if owner.combat_faction() == Character000Base.Relations.Side.FRIENDLY:
			apply_owner_faction()

func apply_owner_faction() -> void:
	var friendly: bool = owner.combat_faction() == Character000Base.Relations.Side.FRIENDLY
	hurt_box_detection.set_deferred("collision_layer", 32 if friendly else 4)
	hurt_box_real.set_deferred("collision_layer", 1024 if friendly else 512)
	call_deferred("update_area_monitorable", hurt_box_detection_on_attack, is_enabling and not friendly)

## 同步 [param area] 的监测资格 [param v]，魅惑后专供植物攻击的区域始终关闭。
func update_area_monitorable(area: Area2D, v: bool) -> void:
	super(area, v and (area != hurt_box_detection_on_attack or owner.combat_faction() != Character000Base.Relations.Side.FRIENDLY))
