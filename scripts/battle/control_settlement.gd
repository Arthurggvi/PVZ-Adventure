## 目标侧控制结算。调用方只提交本次原始秒数，返回本次实际写入的剩余秒数，零表示未改变状态。
## 同一目标只有一份硬控时间额度。位移另按世界像素结算，水平推移不申请硬控时间。
extends RefCounted

## 同类计时器的合并策略。旧时长已经结算，只有新请求参与静态韧性折算。
enum Stack {
	REFRESH, ## 截止时间取较晚者。
	EXTEND, ## 在允许继承的余量上增加本次时长。
	REPLACE, ## 明确以新期限替换旧期限。
	RESTORE, ## 快照秒数已经折算，仍受当前保护期及剩余额度约束。
}

## [param target] 的原生控制资格。阵营、命中层和具体物种能力由效果入口另行核验。
static func eligible(target: Character000Base) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion() \
		and not target.is_death and target.character_init_type == Character000Base.E_CharacterInitType.IsNorm \
		and target.can_receive_control_effects()

## [param target] 的限时减速或沉默只刷新更迟的期限，减速强度由角色合成时统一折算。
## [param seconds] 为本次请求秒数，[param previous] 为已有余量。返回实际延长后的期限或零。
static func soft(target: Character000Base, seconds: float, previous: float = 0.0) -> float:
	if not eligible(target) or not is_finite(seconds) or not is_finite(previous) or previous < 0.0:
		return 0.0
	return seconds if seconds > previous else 0.0

## [param target] 已有 [param previous] 秒硬控，本次请求 [param seconds] 原始秒数。
## [param stack] 决定合并方式，[param ceiling] 限制本次可写入的总秒数，不截短其他来源。
## [param carry_limit] 只允许同一组合继承对应份额，默认可继承全部剩余时长。
## 返回需要提交的最终期限。只有调用方确认可以立即写入时才调用，不预扣整段时间。
static func hard(target: Character000Base, seconds: float, previous: float = 0.0,
		stack: Stack = Stack.REFRESH, ceiling: float = INF, carry_limit: float = INF) -> float:
	if not eligible(target) or not is_finite(seconds) or seconds <= 0.0 \
			or not is_finite(previous) or previous < 0.0 or is_nan(ceiling) or ceiling <= 0.0 \
			or is_nan(carry_limit) or carry_limit < 0.0:
		return 0.0
	var carry: float = minf(previous, carry_limit) if stack == Stack.EXTEND else 0.0 # 已兑现的旧时长只参与合并。
	var ledger := target.control_resilience if target.has_control_resilience() else null # 植物及友军保留原始时长。
	var addition: float = seconds # 恢复已生效的状态不重新乘静态抗性。
	if ledger != null and stack != Stack.RESTORE:
		addition *= ledger.static_factor
	var deadline: float = carry + addition # 先合成期限，再限制共享上界。
	if ledger != null:
		deadline = ledger.limit_deadline(deadline)
	deadline = minf(deadline, ceiling)
	if deadline <= 0.0 or (stack != Stack.REPLACE and deadline <= previous):
		return 0.0
	if ledger != null:
		ledger.track_hard()
	return deadline

## 对 [param target] 的 [param kind] 原生时钟提交 [param seconds] 秒硬控。
## [param finish] 仅在首次创建时接入。按 [param stack]、[param ceiling] 和 [param carry_limit]
## 结算后才启动计时；免疫、保护期及不延长的刷新均不分配节点或触发状态回调。
static func timed(target: Character000Base, kind: Character000Base.E_TimerType, seconds: float,
		finish: Callable, stack: Stack = Stack.REFRESH, ceiling: float = INF, carry_limit: float = INF) -> float:
	var timer: Timer = target.all_timer[kind] # 角色持有生命周期，迷雾只暂停原有时钟。
	var previous: float = timer.time_left if is_instance_valid(timer) else 0.0 # 已受韧性影响的剩余秒数。
	var deadline: float = hard(target, seconds, previous, stack, ceiling, carry_limit) # 唯一一次硬控时间结算。
	if deadline <= 0.0:
		return 0.0
	if not is_instance_valid(timer):
		timer = GlobalUtils.create_new_timer_once(target, finish)
		timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
		target.all_timer[kind] = timer
	timer.start(deadline)
	return deadline
