## 原生独立模式共用有效战斗时钟。主线倍速不参与；暂停与应用后台不计时。
extends Node
class_name NativeModeBattleClock

## 时间推进通知，单位为有效战斗秒。
signal advanced(seconds: float)
## 有效战斗累积秒数；冻结后不再增加。
var elapsed_seconds: float = 0.0
## 是否已正式开战并仍未锁定胜负。
var _running: bool = false
## 应用是否处于后台。
var _suspended: bool = false

## 默认不进行计时，场景加载和选卡不计入。
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_physics_process(false)

## 正式开启本场计时。
func start() -> void:
	_running = true
	set_physics_process(not _suspended)

## 锁定时间；结果和演出不得继续计时。
func freeze() -> int:
	_running = false
	set_physics_process(false)
	return elapsed_ms()

## 返回已累计有效毫秒。
func elapsed_ms() -> int:
	return maxi(0, roundi(elapsed_seconds * 1000.0))

## [param delta] 为本次有效物理时间；倍速由模式策略禁用。
func _physics_process(delta: float) -> void:
	if not _running or _suspended:
		return
	elapsed_seconds += delta
	advanced.emit(elapsed_seconds)

## [param what] 为原生应用后台通知；不使用系统日期计算成绩。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_suspended = true
		set_physics_process(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_suspended = false
		set_physics_process(_running)
