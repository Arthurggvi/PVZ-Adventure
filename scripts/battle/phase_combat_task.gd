## 已承诺的非投射攻击。子类冻结原生几何、来源与执行参数，不重新读取已退场植株。
extends RefCounted
class_name PhaseCombatTask

## 本任务一次执行最多创建的原生弹体数；范围结算等不生成弹体的工作保留一单位。
## 队列按此声明限制同一物理步的实例化峰值，不减少已经承诺的攻击。
var release_cost: int = 1

## 原战场的执行窗口开启后仅调用一次。
func execute() -> void:
	pass

## 跨阶段、清场或销毁时撤销尚未执行的资源。
func discard() -> void:
	pass
