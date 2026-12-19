## 战斗僵尸的韧性账本。按物理步对真实硬控并集计时，独立预订和归还位移。
## 普通与特殊减速合成一次，硬控与击退各使用独立额度。
extends Node

## 共享硬控额度耗尽后的自主行动保护期（战斗秒）。
const GUARD_SECONDS: float = 1.0
## 原始复合减速的最大幅度为90%。
const RAW_SLOW_CAP: float = 0.9
## 巨人位移容量与恢复率额外乘数。
const GIANT_PUSH_FACTOR: float = 0.75
## 仅用于消除浮点累计残差，不作为额外数值门槛。
const EPSILON: float = 0.00001

## 基础韧性（0至0.4）。
var resistance: float = 0.0
## 单次硬控时长、位移的静态保留比例。
var static_factor: float = 1.0
## 初始硬控额度，单位战斗秒。
var hard_capacity: float = 0.0
## 当前硬控额度，多个状态重叠只扣一次。
var hard_left: float = 0.0
## 每自主行动一秒恢复的硬控秒数，由长期覆盖率换算。
var hard_recovery: float = 0.0
## 剩余保护时间；持续控制期间不倒计时。
var guard_left: float = 0.0
## 新接纳的短时控制至少占用一次物理步，避免计时器先到期导致漏扣。
var _started: bool = false
## 初次控制击退时按地块宽度换算的容量（格）。
var push_cells: float = 0.0
## 实际前进每一世界像素恢复的位移像素数。
var push_recovery: float = 0.0
## 已冻结的位移容量（世界像素）；零表示未发生位移控制。
var push_capacity: float = 0.0
## 剩余可用位移容量；已入轨的位移在接纳时预订。
var push_left: float = 0.0
## 宿主的原生控制状态查询，无需扫描场景树或创建第二套状态。
var _hard_query: Callable
## 当前是否仍是存活的敌对普通僵尸。
var _eligible: Callable

## [param profile] 读取权威等阶字段；[param giant] 为巨人专属位移修正。
## [param hard_query] 与 [param eligible] 由宿主提供，节点不依赖物种脚本。
func configure(profile: Dictionary, giant: bool, hard_query: Callable, eligible: Callable) -> void:
	resistance = float(profile.resilience)
	static_factor = 1.0 - resistance * 0.5
	hard_capacity = float(profile.hard_capacity)
	hard_left = hard_capacity
	var coverage: float = float(profile.hard_coverage) # 饱和覆盖率H对应恢复H/(1-H)。
	hard_recovery = coverage / (1.0 - coverage)
	var factor: float = GIANT_PUSH_FACTOR if giant else 1.0 # 巨人只额外抵抗位移。
	push_cells = float(profile.push_cells) * factor
	push_recovery = float(profile.push_recovery) * factor
	_hard_query = hard_query
	_eligible = eligible

## 初始只保留账本；受硬控后才开启物理时钟。
func _ready() -> void:
	process_physics_priority = -20 # 先结算上一物理步的实际控制，再推进各原生到期计时。
	set_physics_process(false)

## [param raw_rate] 为同类去重、异类合成的原始速度保留比例。
## 不处理加速或物种自有停止。返回韧性结算后的速度比例。
func slow_rate(raw_rate: float) -> float:
	if raw_rate >= 1.0:
		return raw_rate
	return 1.0 - minf(RAW_SLOW_CAP, maxf(0.0, 1.0 - raw_rate)) * (1.0 - resistance)

## [param deadline] 为已折算并合并的剩余秒数。只限制共享上界，不重复施加静态韧性。
func limit_deadline(deadline: float) -> float:
	if deadline <= 0.0 or not is_finite(deadline) or guard_left > EPSILON or hard_left <= EPSILON:
		return 0.0
	return minf(deadline, hard_left)

## 只有实际写入控制时启动计时。多个来源同一物理步只记一次，不保存可能提前取消的截止时间。
func track_hard() -> void:
	_started = true
	set_physics_process(true)

## [param delta] 为物理游戏秒。只在实际硬控时扣减；自主行动期间回充。
func _physics_process(delta: float) -> void:
	var actor := get_parent() as Character000Base # 迷雾期间角色时钟与账本同时暂停。
	if is_instance_valid(actor) and not actor.phase_allows_hit():
		return # 不消费或恢复迷雾期间的既有韧性预算。
	if not _eligible.is_valid() or not bool(_eligible.call()):
		_started = false
		set_physics_process(false)
		return
	var active: bool = bool(_hard_query.call()) # 提前净化、轨迹取消和多个状态重叠都以宿主为准。
	if active or _started:
		_started = false
		hard_left = maxf(0.0, hard_left - delta)
		if hard_left <= EPSILON:
			hard_left = 0.0
			guard_left = GUARD_SECONDS
		return
	guard_left = maxf(0.0, guard_left - delta)
	hard_left = minf(hard_capacity, hard_left + delta * hard_recovery)
	if hard_left >= hard_capacity - EPSILON and guard_left <= EPSILON:
		hard_left = hard_capacity
		guard_left = 0.0
		set_physics_process(false)

## [param distance] 是通过资格、方向及轨迹合并检查的后退世界像素，[param pitch] 是首击格宽。
## [param replacing] 为准备替换的轨迹余程。仅接纳时一起提交退款和新预订，拒绝则旧轨迹照常兑现。
## 返回实际接纳的世界像素。即时位移直接消费，缓动位移由轨迹持有未兑现的预订量。
func reserve_push(distance: float, pitch: float, replacing: float = 0.0) -> float:
	if not is_finite(distance) or distance <= 0.0:
		return 0.0
	if push_capacity <= 0.0:
		push_capacity = push_cells * maxf(1.0, pitch)
		push_left = push_capacity
	var available: float = minf(push_capacity, push_left + replacing) # 不提前释放仍在移动的旧轨迹。
	var allowed: float = minf(available, distance * static_factor * available / push_capacity) # 按当前剩余额度连续递减。
	if allowed <= EPSILON:
		return 0.0
	push_left = available - allowed
	return allowed

## [param distance] 为轨迹取消时尚未发生的预订位移。
func refund_push(distance: float) -> void:
	push_left = minf(push_capacity, push_left + maxf(0.0, distance))

## [param distance] 为真实自主前进距离（世界像素），被控制、恐惧或位移不调用。
func recover_push(distance: float) -> void:
	if push_capacity > 0.0 and distance > 0.0:
		push_left = minf(push_capacity, push_left + distance * push_recovery)
