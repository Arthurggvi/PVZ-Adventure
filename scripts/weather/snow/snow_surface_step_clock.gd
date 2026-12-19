## 雪面固定时间步的唯一调度器：将一次完整像素计算分摊到相邻渲染帧。
extends RefCounted
class_name SnowSurfaceStepClock

## 固定步长秒数，决定天气模拟速度，不受帧率影响。
var _interval: float = 0.2
## 尚未派发的游戏时间，上限为两个完整固定步。
var _pending: float = 0.0
## 唯一雪面状态拥有者，跨帧计算期间暂存热源的局部写入。
var _state: SnowSurfaceState
## 由实际场景能力决定是否允许纯CPU投机任务；直接状态调用仍走同步合同。
var _background_steps: bool = false

## 同场初始化一次，[param state] 只属于当前战局。
## [param background_steps] 是否允许后台纯CPU准备，不改变固定步时序。
func configure(state: SnowSurfaceState, background_steps: bool = false) -> void:
	_state = state
	_background_steps = background_steps

## 更改 [param seconds] 固定模拟步长，先完成旧步再允许新画质重采样。
func set_interval(seconds: float) -> void:
	if _state != null and _state.has_pending_step():
		_state.complete_pending_step()
	_interval = seconds
	_pending = minf(_pending, _interval)

## [param delta] 为本帧游戏秒；[param snow]、[param wind] 与正式输入完全相同。
## 每帧只消费一批雪地像素，渲染纹理在整步完成后原子替换。
func advance(delta: float, snow: float, wind: float) -> void:
	if _state == null or _interval <= 0.0:
		return
	var seconds: float = maxf(0.0, delta) # 禁止负数导致累积状态倒退。
	_pending = minf(_interval * 2.0, _pending + seconds)
	var budget: int = maxi(1024, ceili(float(_state.eligible_count()) *
		maxf(seconds, 1.0 / 120.0) / _interval)) # 由帧间隔决定本帧最多处理的雪地像素。
	if _state.has_pending_step():
		var used: int = mini(budget, _state.remaining_step_cells()) # 只扣实际更新的像素。
		_state.finish_step(used)
		budget -= used
	while budget > 0 and not _state.has_pending_step() and _pending >= _interval:
		_pending -= _interval
		# 仅预计跨越当前显示帧的任务值得投机；立即发布的步骤保持原生增量计算。
		var prepare: bool = _background_steps and _state.eligible_count() > budget
		if not _state.begin_step(_interval, clampf(snow, 0.0, 1.0), clampf(wind, 0.0, 1.0), prepare):
			break
		var used: int = mini(budget, _state.remaining_step_cells()) # 上一笔剩余预算归还后可进入下一笔。
		_state.finish_step(used)
		budget -= used
