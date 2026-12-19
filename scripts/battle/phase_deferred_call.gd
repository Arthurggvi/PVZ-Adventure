## 既有相位队列的冻结调用载荷：仅接受不依赖活动母株的离手快照。
extends PhaseCombatTask

## 任务的静态执行入口及冻结参数。
var _action: Callable

## [param action] 必须持有冻结战局与实际攻击参数，不绑定活动母株。
static func capture(action: Callable, cost: int = 1) -> PhaseCombatTask:
	var task = new() # 与普通非投射任务共用队列，不产生新的计时节点。
	task._action=action
	task.release_cost=maxi(1,cost)
	return task

## 消费一次后释放参数。
func execute() -> void:
	var action: Callable=_action
	_action=Callable()
	if action.is_valid():
		action.call()

func discard() -> void:
	_action=Callable()
