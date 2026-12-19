## 按 UID 保留实物位置的短轨。翻页、更新和拖放共同使用同一组按钮。
extends Control
class_name RiftBattleRibbon
signal activated(data: Dictionary)
signal drag_began(data: Dictionary)
signal drag_finished(success: bool)
signal inspected(data: Dictionary, rect: Rect2)
signal inspection_ended
var item_size: Vector2 = Vector2(52,60) ## 横轨上的单件外形。
var gap: float = 6.0 ## 衬面间距。
## 备战牌轨可在可见段背后铺一条嵌入式底托。
var rack_skin: StyleBox
var _scope: int = 0 ## 本场拖放命名空间。
var _touch_session: RiftBattleTokenTouch
var _track: Control = Control.new() ## 裁剪可见轨道，不裁掉翻页耳。
var _left: Button = Button.new() ## 上一段短轨。
var _right: Button = Button.new() ## 下一段短轨。
var _nodes: Dictionary = {} ## UID 到稳定按钮的映射。
var _order: Array[String] = [] ## 权威展示顺序。
var _motions: Dictionary = {} ## 每件最多一个位移动画。
var _offset: float = 0.0 ## 已滚动距离。
var _locked: bool = false ## 外部手势锁。
var _holder: RiftBattleToken ## 原始触点仅由本次按下的物件释放。
var _held: bool = false ## 按钮已接受按下，等待物理释放。
var _waiting: bool = false ## 有延后提交的最新快照，包括空数组。
var _pending: Array[Dictionary] = [] ## 按住时只保留最新状态。
var _animate_pending: bool = true ## 延后提交是否平滑移动。
var _selected: String = "" ## 显式选择的身份；永不推导邻卡选择。
var _selection_override: bool = false ## 未显式调用时保留传入的 selected 事实。
## 无参数。一次建立轨道与翻页耳。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_track.clip_contents = true
	_track.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_track)
	for ear: Button in [_left,_right]:
		var step: int = -1 if ear==_left else 1 # 两端翻页耳。
		RiftBattleSkin.navigation_ear(ear,step)
		add_child(ear)
		ear.pressed.connect(_scroll.bind(step))
	resized.connect(_layout.bind(false))
	set_process_input(false)
	_layout(false)
## [param scope] 所有子件共享的本场身份。
func setup(scope: int,touch_session: RiftBattleTokenTouch=null) -> void:
	_scope = scope
	_touch_session = touch_session
	for token: RiftBattleToken in _nodes.values():
		token.touch_session = _touch_session
		token.configure(token.data,scope)
## [param items] 新的有序实例，[param animated] 是否执行补位。释放事件分发完毕后刷新。
func set_items(items: Array[Dictionary], animated: bool = true) -> void:
	var busy: bool = _held or _locked or (is_inside_tree() and (get_viewport().gui_is_dragging() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))) # 手势优先保留实物。
	if busy or (animated and not _order.is_empty() and is_inside_tree()):
		_pending = items.duplicate(true)
		_animate_pending = animated
		_waiting = true
		set_process_input(true)
		if not busy: _finish.call_deferred()
		return
	_waiting = false
	_pending.clear()
	_apply(items,animated)
## 在所属界面永久退场后丢弃所有牌件、动画与延后快照。
## 不等待释放事件；退场动画完成后调用，原生拖放已经由宿主取消。
func release_contents() -> void:
	_waiting = false
	_pending.clear()
	_holder = null
	_held = false
	_locked = false
	_selected = ""
	_offset = 0.0
	set_process_input(false)
	_apply([], false)

## [param uid] 玩家主动选择的 UID，空字串清除。
func set_selected(uid: String) -> void:
	_selected = uid
	_selection_override = true
	for token: RiftBattleToken in _nodes.values():
		token.data["selected"] = str(token.data.get("uid",""))==uid
		token.queue_redraw()
## [param uid] 查找在栏内保持身份的按钮。
func token_for(uid: String) -> RiftBattleToken:
	return _nodes.get(uid) as RiftBattleToken
## [param uid] 视口坐标中的可见锚点；离屏时取相应轨端。
func anchor(uid: String) -> Vector2:
	var token: RiftBattleToken = token_for(uid) # 已离场时取栏中心。
	if token == null: return get_global_transform_with_canvas() * (size*.5)
	var point: Vector2 = token.position+token.size*.5 # 轨道裁剪前的位置。
	return _track.get_global_transform_with_canvas()*Vector2(clampf(point.x,0,_track.size.x),point.y)
## [param locked] 交给暂停或外部长手势锁，解锁后采用最新快照。
func set_input_locked(locked: bool) -> void:
	if _locked == locked: return
	_locked = locked
	for token: RiftBattleToken in _nodes.values(): token.lock_input(locked)
	if locked: _layout(true)
	else: _finish.call_deferred()
## [param items] 已可提交的事实，[param animated] 是否给保留的原件补位。
func _apply(items: Array[Dictionary], animated: bool) -> void:
	var next: Array[String] = [] # 按权威顺序逐个就位。
	var present: Dictionary = {} # 重复物种允许；同一实例只出现一次。
	for facts: Dictionary in items:
		var uid: String = str(facts.get("uid","")) # 卡片真实身份。
		if uid.is_empty() or present.has(uid): continue
		present[uid] = true
		next.append(uid)
		var token: RiftBattleToken = token_for(uid) # 已有节点不会搬家或重复连信号。
		if token == null:
			token = RiftBattleToken.new()
			token.touch_session = _touch_session
			_track.add_child(token)
			_nodes[uid] = token
			if rack_skin != null:
				token.item_rect_changed.connect(queue_redraw)
			token.set_meta(&"new_token",true)
			token.pressed.connect(func():
				if not _locked: activated.emit(token.data))
			token.button_down.connect(_hold.bind(token))
			token.button_up.connect(_finish,CONNECT_DEFERRED)
			token.drag_began.connect(drag_began.emit)
			token.drag_finished.connect(_token_drag_finished)
			token.inspected.connect(inspected.emit)
			token.inspection_ended.connect(inspection_ended.emit)
		var shown: Dictionary = facts # 仅在外部明确选择时复制事实。
		if _selection_override and bool(facts.get("selected",false))!=(uid==_selected):
			shown = facts.duplicate()
			shown["selected"] = uid==_selected
		if token.data != shown: token.configure(shown,_scope)
	for uid: String in _order:
		if present.has(uid): continue
		_stop(uid)
		var gone: RiftBattleToken = token_for(uid) # 离开显示树即不再接受输入。
		_nodes.erase(uid)
		gone.hide()
		gone.queue_free()
	_order = next
	_layout(animated)
## [param animated] 新节点直接落位，旧节点在 0.24 秒内滑到新位置。
func _layout(animated: bool) -> void:
	if not _track.is_inside_tree(): return
	queue_redraw()
	if _held or _locked or get_viewport().gui_is_dragging():
		for movement: Tween in _motions.values(): movement.pause()
		for ear: Button in [_left,_right]:
			ear.disabled=true
			ear.mouse_filter=Control.MOUSE_FILTER_IGNORE
		return
	custom_minimum_size.y = item_size.y
	var length: float = maxf(0,_order.size()*(item_size.x+gap)-gap) # 全部物件的实际长度。
	var ear: float = minf(24.0,size.x*.19) if length>size.x else 0.0 # 溢出时才占用边缘。
	_track.position = Vector2(ear,0)
	_track.size = Vector2(maxf(0,size.x-ear*2),size.y)
	_offset = clampf(_offset,0,maxf(0,length-_track.size.x))
	for arrow: Button in [_left,_right]:
		arrow.visible = ear>0
		arrow.mouse_filter = Control.MOUSE_FILTER_STOP
		arrow.size = Vector2(ear,size.y)
	_right.position.x = size.x-ear
	_left.disabled = _offset<=.1
	_right.disabled = _locked or _offset>=length-_track.size.x-.1
	for index: int in _order.size():
		var uid: String = _order[index] # 移动原件本身。
		var token: RiftBattleToken = token_for(uid) # 切换可见段不会新建。
		var pos: Vector2 = Vector2(index*(item_size.x+gap)-_offset,maxf(0,(size.y-item_size.y)*.5))
		token.size = item_size
		if animated and not token.has_meta(&"new_token") and token.position.distance_to(pos)>.1:
			if token.get_meta(&"destination",Vector2.INF)==pos and _motions.has(uid):
				_motions[uid].play()
				continue
			_stop(uid)
			var move: Tween = token.create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_motions[uid] = move
			token.set_meta(&"destination",pos)
			move.tween_property(token,"position",pos,.24)
			move.tween_callback(func(): _motions.erase(uid))
		else:
			_stop(uid)
			token.position = pos
		if token.has_meta(&"new_token"): token.remove_meta(&"new_token")
## 底托只垫住实际已显示的牌和翻页耳，空栏不留边框。
func _draw() -> void:
	if rack_skin == null or _order.is_empty() or size.x <= 0.0:
		return
	var trailing: RiftBattleToken = token_for(_order.back()) # 底托跟随末张原件的补位缓动。
	var extent: float = size.x if _right.visible else minf(size.x, trailing.position.x + trailing.size.x) # 有翻页时托住两端。
	draw_style_box(rack_skin, Rect2(-5.0, 6.0, extent + 10.0, maxf(1.0, size.y - 12.0)))

## [param uid] 替换尚未完成的插值，直接从当前姿势接续。
func _stop(uid: String) -> void:
	var motion: Tween = _motions.get(uid) as Tween # 仅占用运动中的实例。
	if motion: motion.kill()
	_motions.erase(uid)
## [param direction] 每次移动一个可视段，保留一格上下文。
func _scroll(direction: int) -> void:
	if _locked or _held or get_viewport().gui_is_dragging(): return
	_offset += direction*maxf(item_size.x+gap,_track.size.x-item_size.x-gap)
	_layout(false)
## [param event] 滚轮也可直接移动短轨。
func _gui_input(event: InputEvent) -> void:
	if _left.visible and event is InputEventMouseButton and event.pressed and event.button_index in [4,5,6,7]:
		_scroll(-1 if event.button_index in [4,6] else 1)
		accept_event()
## [param token] 冻结当前插值姿态，并保存原始触点的拥有者。
func _hold(token: RiftBattleToken) -> void:
	_holder = token
	_held = true
	_layout(true)
	set_process_input(true)
## 鼠标及原始触屏回执都直接解除短轨持有，不能依赖其他控件是否消费释放事件。
func _token_drag_finished(success: bool) -> void:
	_finish.call_deferred()
	drag_finished.emit(success)

## [param event] 游戏区域释放同样结束本栏持有。
func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and not event.pressed: _finish.call_deferred()
## [param what] 外部拖到本栏时也等待原生拖拽结束。
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN: _layout(true)
	elif what == NOTIFICATION_DRAG_END: _finish.call_deferred()
## 无参数。等触发提交的 release 完全退出输入栈。
func _finish() -> void:
	if not is_inside_tree() or _locked or get_viewport().gui_is_dragging() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	if is_instance_valid(_holder) and _holder._touch>=0: return
	_holder = null
	_held = false
	set_process_input(false)
	if _waiting:
		_waiting = false
		_apply(_pending,_animate_pending or not _motions.is_empty())
		_pending.clear()
	else: _layout(true)
