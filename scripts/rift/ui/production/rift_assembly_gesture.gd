## 单个装配视图的临时拖拽身份。无全局状态、无存档字段。
extends RefCounted

var _token: RefCounted
var _uid: String = ""
var enabled: bool = true

func active_uid() -> String:
	return _uid

func begin(uid: String) -> void:
	if not enabled: return
	_token = RefCounted.new()
	_uid = uid

func finish() -> void:
	_token = null
	_uid = ""

func payload() -> Dictionary:
	return {} if _token == null else {"rift_ammo": _uid, "gesture": _token}

## 已撤销、其他视图、上一轮同一弹药的拖拽均不可命中。
func accepts(data: Variant) -> bool:
	return enabled and _token != null and data is Dictionary and data.get("gesture") == _token and data.get("rift_ammo") == _uid


## 仅撤销本次原生拖拽，不能取消同视口后来的其他手势。
static func cancel_native(viewport: Viewport, previous: Dictionary) -> void:
	if not is_instance_valid(viewport) or previous.is_empty() or not viewport.gui_is_dragging():
		return
	var live: Variant = viewport.gui_get_drag_data()
	if live is Dictionary and live.get("gesture") == previous.get("gesture"):
		viewport.gui_cancel_drag()
