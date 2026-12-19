## 可选的攻击节奏策略；复用攻击组件唯一的 SpeedTimer 和原生动画离手点。
extends RefCounted
class_name BulletAttackCadence

## [param timer] 宿主原有攻击时钟；开始或恢复节奏。
func resume(_timer: SpeedTimer) -> void:
	pass

## [param timer] 停止或暂停节奏，保留策略所需进度。
func suspend(_timer: SpeedTimer) -> void:
	pass

## [param timer] 原生超时；返回是否应请求一次原生攻击动画。
func tick(_timer: SpeedTimer) -> bool:
	return false

## 原生攻击动画离手被禁用或冻结时撤销本次动画请求，不丢失待发资格。
func cancel_request() -> void:
	pass

## 节奏策略可以固定基础周期；控制减速仍由原攻击来源保留。
func cooldown_rate(multiplier: float, _slowdown: float) -> float:
	return multiplier
