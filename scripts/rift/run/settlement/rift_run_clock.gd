## 局内前台单调时钟；无帧回调、无周期存档。仅在已有事务或正常离开时合并时长。
extends Node
class_name RiftRunClock

## 是否处于实际未结束Run。
var _active: bool=false
## 应用后台或正常窗口退出时请求一次现有事务保存。
signal checkpoint_requested
## 前台/应用暂停门禁。
var _focused: bool=true
var _paused: bool=false
## 未提交毫秒和当前前台开始时间；-1表示暂停。
var _held: int=0
var _started: int=-1

## [param enabled] 当前场景是否属于未结束Run。
func set_active(enabled: bool) -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_hold()
	_active=enabled
	_resume()

## 单次读取尚未提交的毫秒，不改变时钟。
func elapsed() -> int:
	return _held+(maxi(0,Time.get_ticks_msec()-_started) if _started>=0 else 0)

## [param amount] 已由成功事务保存的毫秒；保存失败不调用。
func acknowledge(amount: int) -> void:
	_hold()
	_held=maxi(0,_held-amount)
	_resume()

## [param what] 原生应用焦点与后台通知；游戏内暂停仍计真实前台耗时。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_hold()
			_focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused=true
			_resume()
		NOTIFICATION_APPLICATION_PAUSED:
			_hold()
			_paused=true
			if _active:
				checkpoint_requested.emit()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_hold()
			if _active:
				checkpoint_requested.emit()
		NOTIFICATION_APPLICATION_RESUMED:
			_paused=false
			_resume()

## 收回当前前台段，不再递增。
func _hold() -> void:
	if _started>=0:
		_held+=maxi(0,Time.get_ticks_msec()-_started)
		_started=-1

## 仅在前台且确有未结束Run时开启下一段。
func _resume() -> void:
	if _active and _focused and not _paused and _started<0:
		_started=Time.get_ticks_msec()

## 当前是否持有本局前台计时所有权；用于场景交接。
func is_active() -> bool:
	return _active
