## 单独推进城镇动作与日周期。宿主或窗口由调用方提供，生命周期不跨越当前城镇。
extends RefCounted

## 通知建筑牌匾同步停止或恢复呼吸，避免后台继续更新港口引导。
signal drawable_changed(enabled: bool)

## 窗口恢复及调钟的显式失效原因。
const Cause = preload("res://scripts/ui/start_menu/coastal/render_schedule.gd").Cause
## 时态只由本地或手动的显示时钟决定。
var clock := preload("res://scripts/ui/start_menu/coastal/menu_clock.gd").new()
## 风、水、船和灯光调制使用的累计动作秒数。
var elapsed := 0.0
## 制作录制可冻结动作并自行指定相位。
var motion_paused := false
## Android 等平台可暂停应用而不更改 SceneTree 暂停因素。
var application_paused := false
## 是否应调度城镇合成。
var drawable := true
## 上一次可用窗口的单调微秒。
var _last_ticks := 0

## [param host] 提供城镇视口，[param window] 为根窗口，[param showing] 包含被首帧遮幕盖住的首次合成。
func start(host: Node, window: Window, showing: bool) -> void:
	_last_ticks = Time.get_ticks_usec()
	sync_window(host, window, showing, _last_ticks)

## [param host] 接收时态和动作，[param window] 与 [param showing] 决定本帧可见性。
func advance(host: Node, window: Window, showing: bool) -> void:
	var now := Time.get_ticks_usec() # 采样不会随操作系统日期跳变。
	sync_window(host, window, showing, now)
	if not drawable:
		return
	var real_seconds := float(now - _last_ticks) / 1000000.0 # 用于本地时态轮询与渐变。
	var step := clampf(real_seconds, 0.0, 0.10) # 恢复窗口时风、船和交互不会跳相位。
	_last_ticks = now
	if not motion_paused:
		elapsed += step
		host.set_elapsed(elapsed)
	var prior := clock.values # 稳定时沿用同一份已经提交的时态。
	clock.advance(real_seconds)
	if not is_same(prior, clock.values):
		apply_time(host)
	if clock.jumped:
		host.invalidate_time(Cause.CLOCK_JUMP)
	host.advance_entry_hover(step)

## [param host] 提交时态；[param window]、[param showing] 与单调微秒 [param now] 用于识别停渲染和恢复。
func sync_window(host: Node, window: Window, showing: bool, now: int) -> void:
	var active := DisplayServer.get_name() == "headless" or (
		not application_paused and window.visible and window.can_draw()
		and window.mode != Window.MODE_MINIMIZED and showing) # 本地窗口可见且具备绘制条件。
	if drawable == active:
		return
	drawable = active
	_last_ticks = now
	if active:
		clock.resync(true)
		apply_time(host)
	host.set_rendering_active(active)
	drawable_changed.emit(active)

## [param host] 随 [param window] 重新获得焦点；[param showing] 保持正常的可见性门槛。
func focus(host: Node, window: Window, showing: bool) -> void:
	var now := Time.get_ticks_usec() # 防止失焦间隔快进动作。
	sync_window(host, window, showing, now)
	clock.resync(false)
	host.invalidate_time(Cause.RESUME)
	_last_ticks = now

## 将本地或制作时刻的当前值提交给 [param host]。
func apply_time(host: Node) -> void:
	host.apply_uniforms(clock.values, float(clock.values.get("water_time_gain", 1.0)))

## [param hour] 设置制作预览时态，由 [param host] 在下一绘制帧合成。
func preview(host: Node, hour: float) -> void:
	clock.set_manual_hour(hour)
	apply_time(host)
	host.invalidate_time(Cause.PREVIEW)

## [param host] 恢复实际本地时间，保留原有时态渐变。
func use_local_time(host: Node) -> void:
	clock.use_local()
	host.invalidate_time(Cause.PREVIEW)
