## 单件原生按钮。短按、拖动与原地长按独占同一次手势。
extends Button
class_name RiftBattleToken
## 原始触点桥不依赖全局类缓存。
const TouchInput = preload("res://scripts/rift/ui/battle/rift_battle_token_touch.gd")
## [param data] 为当前原生拖放的真实物件。
signal drag_began(data: Dictionary)
## [param success] 由视口报告最终投放结果。
signal drag_finished(success: bool)
## [param data] 给出只读内容，[param rect] 为视口像素锚点。
signal inspected(data: Dictionary, rect: Rect2)
## 当前对象放弃查看所有权，宿主收起浮签。
signal inspection_ended
## 当前实例的只读展示事实。
var data: Dictionary = {}
var _scope: int = 0 ## 限定本场拖放。
var _timer: Timer = Timer.new() ## 悬停和原地长按共享单次计时器。
var _holding: bool = false ## 本次按下仍未释放。
var _inspecting: bool = false ## 当前说明由本件拥有。
var _consumed: bool = false ## 长按后吞掉本次释放。
var _dragging: bool = false ## 本件是原生拖拽源。
var _locked: bool = false ## 外部输入锁独立于事实中的禁用状态。
var _start: Vector2 = Vector2.ZERO ## 防抖起点，局部坐标。
var _touch: int = -1 ## 原始触点编号，排除第二根手指。
var _pressed_at: int = 0 ## 真实按下时间，释放时补检低帧长按。
var _mouse_emulation: bool = true ## 系统鼠标模拟交给原生控件处理。
var touch_session: RiftBattleTokenTouch
var _raw_drag: bool = false
var _raw_moved: bool = false
## 无参数。只初始化一次，重复绑定不会叠加事件。
func _ready() -> void:
	flat = true
	var empty: StyleBoxEmpty = StyleBoxEmpty.new() # 共用透明样式，绘制交给物件皮肤。
	for key: String in ["normal","hover","pressed","disabled","focus","hover_pressed"]: # 去除原生背景，所有状态由卡牌皮肤统一绘制。
		add_theme_stylebox_override(key,empty)
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_timer.one_shot = true
	_timer.ignore_time_scale = true
	add_child(_timer)
	_timer.timeout.connect(_timeout)
	mouse_entered.connect(_hover)
	mouse_exited.connect(_leave)
	button_down.connect(_down)
	button_up.connect(_button_up)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	visibility_changed.connect(_visibility)
	set_process_input(false)
## [param facts] 单件事实，[param scope] 当前宿主身份，按实例保留手势。
func configure(facts: Dictionary, scope: int) -> void:
	if data==facts and _scope==scope: return
	if not _dragging and not data.is_empty() and data.get("uid") != facts.get("uid"): _reset()
	var changed: bool = _inspecting and (facts.get("title")!=data.get("title") or facts.get("body")!=data.get("body") or facts.get("detail")!=data.get("detail")) # 同一目标的装备变化也更新浮签。
	data = facts.duplicate()
	_scope = scope
	disabled = _consumed or _dragging or _locked or bool(data.get("disabled",false))
	accessibility_name = str(data.get("title",""))
	accessibility_description = str(data.get("body",""))
	if changed: inspected.emit(data,get_global_transform_with_canvas()*Rect2(Vector2.ZERO,size))
	queue_redraw()
## [param value] 暂停点击和原生拖拽；事实禁用的物件仍可提供只读说明。
func lock_input(value: bool) -> void:
	_locked = value
	mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	if value and not _dragging: _reset()
	disabled = _locked or bool(data.get("disabled",false))
	queue_redraw()
## 无参数。绘制保持在按钮原始命中区域。
func _draw() -> void:
	RiftBattleSkin.token(self,data,(is_hovered() or has_focus()) and not _locked,is_pressed())
## 无参数。启用一次短延迟悬停，不争抢拖拽期间的焦点。
func _hover() -> void:
	queue_redraw()
	if not _locked and not _holding and not _dragging and not get_viewport().gui_is_dragging():
		_timer.start(.22)
## 无参数。鼠标滑出停止鼠标悬停；原始触点由自己的拖动和释放结束。
func _leave() -> void:
	if not _consumed and (_touch<0 or _mouse_emulation):
		_timer.stop()
		_end_inspection()
	queue_redraw()
## 无参数。记录按下瞬间，释放前不将触点交给后补卡。
func _down() -> void:
	if _locked or _holding: return
	_holding = true
	_pressed_at = Time.get_ticks_msec()
	_end_inspection()
	_start = get_local_mouse_position()
	_timer.start(.38)
	set_process_input(true)
	queue_redraw()
## 无参数。键盘激活也能结束按钮持有。
func _button_up() -> void:
	if not _consumed and not _dragging: _release.call_deferred()
## [param event] GUI 局部触点负责按住、短按和拖动阈值。
func _gui_input(event: InputEvent) -> void:
	preload("res://scripts/rift/ui/battle/rift_battle_token_input.gd").gui(self,event)

func _input(event: InputEvent) -> void:
	preload("res://scripts/rift/ui/battle/rift_battle_token_input.gd").input(self,event)

func finish_raw_drag(success: bool) -> void:
	if not _raw_drag:
		return
	_raw_drag = false
	_dragging = false
	_release()
	drag_finished.emit(success)

func cancel_raw_press() -> void:
	_consumed = true
	_release()
	button_up.emit()

## 无参数。结束当前按住；未结束的原生拖拽留给拖拽通知。
func _release() -> void:
	if _dragging: return
	var restore: bool = _consumed # 仅撤销本次手势设置的临时禁用。
	_reset()
	if restore: disabled = _locked or bool(data.get("disabled",false))
	queue_redraw()
## 无参数。显示只读信息；长按禁用原生 release 激活。
func _timeout() -> void:
	if _dragging or _locked or get_viewport().gui_is_dragging(): return
	if _holding:
		_consumed = true
		disabled = true
	_inspecting = true
	var facts: Dictionary = data # 普通悬停只给快读；原地按住才展开效果。
	if _holding and str(data.get("kind", "")) in ["ammo", "slot", "roster"]:
		facts = data.merged({"held_inspection": true}, true)
	inspected.emit(facts, get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size))
## 无参数。仅隐藏当前物件的在场说明。
func _end_inspection() -> void:
	if _inspecting:
		_inspecting = false
		inspection_ended.emit()
## 无参数。检查明确标为可拖的交互物件。
func _can_drag() -> bool:
	return not disabled and not _consumed and bool(data.get("draggable",data.get("kind") in ["base","ash","ammo","roster","slot"])) and not str(data.get("uid","")).is_empty()
## 无参数。拖放不传玩法对象。
func _payload() -> Dictionary:
	return {"rift_scope":_scope,"kind":data.get("kind",""),"uid":data.get("uid",""),"owner":data.get("owner",""),"slot":data.get("slot",-1)}
## 无参数。掉帧时释放先于 Timer.timeout 也必须消费长按，移动已停止的计时不计入。
func _guard_hold() -> void:
	if _holding and not _consumed and not _timer.is_stopped() and Time.get_ticks_msec()-_pressed_at>=380:
		_timer.stop()
		_timeout()
## [param _at_position] 引擎提供的局部起拖点。
func _get_drag_data(_at_position: Vector2) -> Variant:
	_guard_hold()
	if not _can_drag(): return null
	set_drag_preview(_drag_preview())
	_begin_drag()
	return _payload()

## 缩小弹药和圆槽的拖影；部署植物保留原来尺寸。
func _drag_preview() -> Control:
	return TouchInput.preview(data.get("icon"),_drag_edge())

func _drag_edge() -> float:
	return 32.0 if str(data.get("kind","")) in ["ammo","slot"] else 48.0
## 无参数。原生拖拽接管本次手势。
func _begin_drag() -> void:
	_dragging = true
	_consumed = true
	disabled = true
	_timer.stop()
	_end_inspection()
	drag_began.emit(data)
## [param what] 所有控件收到拖拽通知，只有源物件报告完成。
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and is_instance_valid(_timer):
		_timer.stop()
		_end_inspection()
	elif what == NOTIFICATION_DRAG_END and _dragging and not _raw_drag:
		_dragging = false
		var success: bool = get_viewport().gui_is_drag_successful() # 引擎真实投放结果。
		_release.call_deferred()
		drag_finished.emit(success)
## 无参数。退场时清理计时和输入订阅。
func _visibility() -> void:
	if not is_visible_in_tree():
		if _raw_drag and touch_session!=null: touch_session.cancel()
		_release()

func _exit_tree() -> void:
	if touch_session!=null: touch_session.abandon(self)
## 无参数。共同回收触点、计时和说明所有权。
func _reset() -> void:
	if touch_session!=null: touch_session.release_press(self)
	_holding = false
	_consumed = false
	_raw_moved = false
	_touch = -1
	_timer.stop()
	set_process_input(false)
	_end_inspection()
