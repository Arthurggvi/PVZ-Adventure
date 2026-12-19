## 主动技能单次效果协议：只有 effect 实现战斗写入，运行时负责资格与冷却。
## 具体技能通过继承此资源实现，不允许持有玩家存档或永久运行态。
extends Resource
class_name CharacterSkillEffect

## 返回 [param _rank] 级的实际效果说明；空文字沿用技能资源上的固定说明。
func rank_description(_rank: int) -> String:
	return ""

## 返回 [param _rank] 级按名称索引的独立读数。各级沿用同一名称，空字典表示没有效果读数。
func rank_metrics(_rank: int) -> Dictionary[String, String]:
	return {}

## 返回 [param _rank] 级需要具备的阳光余额；0 表示该技能无阳光费用。
## 运行时用它更新按钮可用性，实际扣费由技能在结算点完成。
func sun_cost(_rank: int) -> int:
	return 0

## [param context] 是施放瞬间冻结的战局上下文；返回本次是否允许结算。
## 不得修改战场，本方法可在 UI 状态查询或激活校验中被多次调用。
func can_execute(_context: CharacterSkillContext) -> bool:
	return false

## 仅允许有多候选事务的效果在一次同步接触失败后保留预约；空回调仍显式取消。
func retry_failed_contact() -> bool:
	return false

## 为 [param context] 发起一次施放。返回 true 表示已结算，或已安排本场阶段内的接触。
## [param resolve] 接收一个返回提交结果的同步 Callable；传入空 Callable 表示取消。
## 默认立即兑现；有起手的技能把 resolve 交给战场时间轴，仅在接触或取消时调用一次。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	return bool(resolve.call(execute.bind(context)))

## [param context] 为已校验的本局身份；只有真正提交效果时才返回 true 并启动冷却。
## 延时行为交给战场持有的临时节点或时间轴，不能在此处 await 后重新提交。
func execute(_context: CharacterSkillContext) -> bool:
	return false
