## 单次视觉交接的权限。与库存、存档修订无关；完成或撤销后不可再次使用。
extends RefCounted

var _pending: bool=false
var _completion: Callable
var _steps: Dictionary={}

func arm(done: Callable) -> void:
	assert(not _pending and _steps.is_empty())
	_completion=done
	_pending=true

func pending() -> bool:
	return _pending

## 中间交接也只能消费一次，不能重复启动下一段镜头。
func claim(step: String) -> bool:
	if not _pending or _steps.has(step): return false
	_steps[step]=true
	return true

## 在执行外部回调之前清除权限，允许回调安全进入下一次发布。
func consume() -> Callable:
	if not _pending: return Callable()
	var done: Callable=_completion
	revoke()
	return done

func revoke() -> void:
	_pending=false
	_completion=Callable()
	_steps.clear()
