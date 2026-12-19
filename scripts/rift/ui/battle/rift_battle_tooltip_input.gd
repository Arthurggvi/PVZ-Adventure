## 单个浮签的阅读手势。鼠标与触屏独立计时，只有签内主动滚动消费输入。
extends RefCounted
class_name RiftBattleTooltipInput
## 最近使用触屏时，长签允许抬手后继续阅读。
var touch_reading: bool=false
## 当前滚动触点；-1表示浮签未拥有任何手指。
var _finger: int=-1
## 上一个触点在滚动正文中的局部坐标。
var _at: Vector2=Vector2.ZERO
## [param tip] 本场浮签，[param event] 原生输入；不合成点击或改变战场构筑。
func handle(tip: RiftBattleTooltip,event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_reading=true
			tip.set_process(false)
			if not tip.is_visible_in_tree(): return
			if not _inside(tip,event.position): tip.dismiss(); return
			if tip._long and _finger<0 and _inside(tip._scroll,event.position):
				_finger=event.index
				_at=tip._scroll.get_global_transform_with_canvas().affine_inverse()*event.position
				tip.get_viewport().set_input_as_handled()
		elif event.index==_finger:
			cancel()
			tip.get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag and event.index==_finger:
		if tip.is_visible_in_tree() and tip._long:
			var point: Vector2=tip._scroll.get_global_transform_with_canvas().affine_inverse()*event.position # 视口缩放后仍以正文像素滚动。
			tip._scroll.scroll_vertical+=roundi(_at.y-point.y)
			_at=point
			tip.get_viewport().set_input_as_handled()
		else: cancel()
		return
	if (event is InputEventMouseMotion or event is InputEventMouseButton) and event.device<0 and _finger>=0:
		tip.get_viewport().set_input_as_handled() # 本触点已滚动，不再接纳合成鼠标的第二份位移。
		return
	if (event is InputEventMouseMotion or event is InputEventMouseButton) and event.device>=0 and touch_reading and _finger<0:
		touch_reading=false # 真实鼠标重新接管，触屏合成事件不切换阅读方式。
		if tip.is_visible_in_tree() and tip._long: tip.request_dismiss()
	if not tip.is_visible_in_tree(): return
	if event.is_action_pressed("ui_cancel"):
		tip.dismiss()
		if Global.mobile.enabled:
			tip.get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not _inside(tip,event.position): tip.dismiss()
## [param target] 浮签或正文，[param point] 视口坐标；热区与真正绘制区域一致。
func _inside(target: Control,point: Vector2) -> bool:
	return target.is_visible_in_tree() and Rect2(Vector2.ZERO,target.size).has_point(target.get_global_transform_with_canvas().affine_inverse()*point)
## 无参数。显式取消丢弃旧触点，但保留最近阅读设备，允许新长按再次打开。
func cancel() -> void:
	_finger=-1
