## 一次地图运镜的中心、倍率意图与就绪交接；完整视野接纳后才提交。
extends RefCounted

## 最终目标与等待状态；手势可不断替换目的地，不建立排队的旧请求。
var goal := Vector2.ZERO
## 目标绝对倍率，与目标中心共同接纳。
var goal_zoom := 1.0
var pending := false
## 仅正式定位意图有完成回调；普通拖动没有额外业务动作。
var _arrival: Callable
## 定位权限随档案和目标实时复核；普通拖动无需业务许可。
var _guard: Callable
## 由镜头和驻留器拥有的同步纯坐标接纳、撤销接口。
var _admit: Callable
var _cancel_admission: Callable
## 绝不留下永久未完成的定位；超时回到当前已准备画面。
var _deadline := 0
const TIMEOUT_MSEC := 45_000

## [param admit] 返回下一可显示的中心与倍率，[param cancel_admission] 释放待接纳目标。
func configure(admit: Callable, cancel_admission: Callable) -> void:
	_admit = admit
	_cancel_admission = cancel_admission

## [param point] 与 [param target_zoom] 为已钳制的目标视野，[param arrival] 在正式定位完成时执行。
func request(point: Vector2, target_zoom: float, arrival: Callable = Callable(), guard: Callable = Callable()) -> void:
	if not pending or _arrival != arrival:
		_deadline = Time.get_ticks_msec()+TIMEOUT_MSEC
	goal = point
	goal_zoom = target_zoom
	pending = true
	_arrival = arrival
	_guard = guard

## [param current] 的 xy 为真实中心，z 为真实绝对倍率；只提交完整驻留视野。
func next_pose(current: Vector3) -> Vector3:
	if not pending:
		return current
	if not _guard.is_null() and (not _guard.is_valid() or not _guard.call()):
		cancel()
		return current
	if Time.get_ticks_msec()>=_deadline:
		cancel()
		push_warning("Wonderland camera admission timed out")
		return current
	return _admit.call(goal, goal_zoom) if _admit.is_valid() else Vector3(goal.x, goal.y, goal_zoom)

## [param center] 和 [param actual_zoom] 已实际提交；仅完整抵达目标才执行回调。
func finish(center: Vector2, actual_zoom: float) -> void:
	if not pending or not center.is_equal_approx(goal) or not is_equal_approx(actual_zoom, goal_zoom):
		return
	var arrival: Callable = _arrival
	pending = false
	_arrival = Callable()
	_guard = Callable()
	if _cancel_admission.is_valid():
		_cancel_admission.call()
	if arrival.is_valid():
		arrival.call()

## 放弃待提交意图；不移动镜头，不调用抵达回调。
func cancel() -> void:
	if pending and _cancel_admission.is_valid():
		_cancel_admission.call()
	pending = false
	_arrival = Callable()
	_guard = Callable()

## 正式定位优先于鼠标边缘自动移动。
func is_focusing() -> bool:
	return pending and _arrival.is_valid()
