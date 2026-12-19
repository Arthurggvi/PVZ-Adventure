## 原生啃咬索敌、移动门禁和生命路由不变；实际出手由豆腐火鸡的源动画时钟执行。
extends AttackComponentZombieNorm

func _ready() -> void:
	super()
	set_physics_process(false)

## 原有索敌事件仍同步让角色停步。
func attack_start() -> void:
	signal_change_is_attack.emit(true)

func attack_end() -> void:
	signal_change_is_attack.emit(false)

## 不运行通用八帧啃咬；真正的源动画 peck 事件是唯一伤害入口。
func _physics_process(_delta: float) -> void:
	pass
