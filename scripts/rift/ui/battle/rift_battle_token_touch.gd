## 原始触屏拖放会话。唯一所有者是本场 HUD；不模拟鼠标、不向 Viewport 重新派发事件。
extends RefCounted
class_name RiftBattleTokenTouch

var _host: Control
var _route: Callable
var _source: WeakRef
## 按下即占有本场原始触点，避免第二指在起拖前抢占。
var _press: WeakRef
var _payload: Dictionary = {}
var _ghost: Control

func setup(host: Control,route: Callable) -> void:
	_host = host
	_route = route

func active() -> bool:
	return _source != null and is_instance_valid(_source.get_ref())

func owns_press(source: Control) -> bool:
	return _press!=null and is_instance_valid(source) and _press.get_ref()==source

func blocked_for(source: Control) -> bool:
	return _press!=null and is_instance_valid(_press.get_ref()) and not owns_press(source)

func claim(source: Control) -> bool:
	if blocked_for(source) or active():
		return false
	_press = weakref(source)
	return true

func release_press(source: Control) -> void:
	if _press!=null and _press.get_ref()==source:
		_press=null

## 棋盘上的直接触屏移位也使用同一个落点解析器。
func route_pressed(source: Control,point: Vector2,payload: Dictionary,commit: bool) -> bool:
	return _press!=null and _press.get_ref()==source and _route.is_valid() and bool(_route.call(point,payload,commit))

## 原生鼠标拖影与原始触屏共享同一静态美术。
static func preview(texture: Texture2D, edge: float = 48.0) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := TextureRect.new()
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.size = Vector2.ONE * edge
	art.position = Vector2(-edge * 0.5, -edge - 4.0)
	root.add_child(art)
	return root

## 冻结源控件与纯数据载荷；后续改变卡面数据不会改变本次拖放身份。
func begin(source: Control,payload: Dictionary,texture: Texture2D,edge: float) -> bool:
	if active() or blocked_for(source) or not is_instance_valid(_host) or not _host.is_visible_in_tree() or not _route.is_valid() or _host.get_viewport().gui_is_dragging():
		return false
	_source = weakref(source)
	_payload = payload.duplicate(true)
	_ghost = preview(texture,edge)
	_ghost.z_index = 200
	_host.add_child(_ghost)
	return true

## [param at] 真实视口坐标；仅投影目标与容量，无鼠标事件合成。
func motion(source: Control,at: Vector2) -> void:
	if not active() or _source.get_ref()!=source or not is_instance_valid(_ghost):
		return
	_ghost.position = _host.get_global_transform_with_canvas().affine_inverse()*at
	_route.call(at,_payload,false)

## 先收回会话所有权，再同步提交一次；任何重入或取消均不能二次投放。
func finish(source: Control,at: Vector2,canceled: bool) -> bool:
	if not active() or _source.get_ref()!=source:
		return false
	var payload: Dictionary = _payload
	_clear()
	release_press(source)
	var success: bool = not canceled and is_instance_valid(_host) and _host.is_visible_in_tree() and _route.is_valid() and bool(_route.call(at,payload,true))
	if is_instance_valid(source):
		source.call("finish_raw_drag",success)
	return success

func cancel() -> void:
	var source: Variant = _source.get_ref() if _source!=null else null
	var pressed: Variant = _press.get_ref() if _press!=null else null
	_clear()
	_press = null
	if is_instance_valid(source):
		source.call("finish_raw_drag",false)
	elif is_instance_valid(pressed) and pressed.has_method("cancel_raw_press"):
		pressed.call("cancel_raw_press")

## 源控件离场时只回收自身，不向正在析构的界面派发信号。
func abandon(source: Control) -> void:
	release_press(source)
	if _source!=null and _source.get_ref()==source:
		_clear()

func _clear() -> void:
	_source = null
	_payload = {}
	if is_instance_valid(_ghost):
		_ghost.hide()
		_ghost.queue_free()
	_ghost = null
