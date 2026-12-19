## 正式战斗HUD门面。只发出明确意图，真实部署、胜负与持久化由运行时所有。
extends RiftBattleView
class_name RiftBattleHud
## 本场真实构筑。
var _build: RiftBuildState
## 运行时窄接口。
var _port: RiftBattleUiPort
## 所有UI的场景内宿主。
var _surface: Control
## 顶部轻量工具区。
var _header: RiftBattleHeader
## 同屏快装工具。
var _quick: RiftBattleQuickEquip
## 棋盘交互层。
var _pointer: RiftBattlePointer
## 本场唯一原始触屏拖放会话。
var _touch_session := RiftBattleTokenTouch.new()
## 在原生 GUI 之前截获本场触点，不改变全局 Input 设置。
var _touch_dispatch: Node
## 单一浮签、动效及结算层。
var _tip: RiftBattleTooltip
var _fx: RiftBattleEffects
var _result: RiftBattleResult
## 结算失败/手动提前返回入口。
var _retry: RiftBattleAction
## 显式手持和最后检查本体。
var _uid: String=""
var _focused: String=""
## 权威阶段与消息，不把消息作为玩法依据。
var _fighting: bool=false
var _finished: bool=false
var _message: String=""
## 低频状态采样。
var _sample: float=0.0
## [param build] 构筑，[param _battle_controls] 旧协议，[param _initial_uid]、[param _initial_slot] 旧选择；新UI不默认拿起卡。
func setup(build: RiftBuildState,_battle_controls: bool=true,_initial_uid: String="",_initial_slot: int=0) -> void:
	_build=build
	process_mode=Node.PROCESS_MODE_ALWAYS
	theme=RiftBattleSkin.theme()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RiftUiFeedback.attach(self)
	_surface=Control.new()
	_surface.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_session.setup(_surface,_route_touch)
	_header=RiftBattleHeader.new()
	_surface.add_child(_header)
	_header.setup(build,get_instance_id(),_touch_session)
	_header.activated.connect(_select_card)
	_header.open_quick.connect(_open_quick)
	_header.start_requested.connect(func(): _cancel(); _quick.dismiss(); start_requested.emit())
	_header.recall_requested.connect(func(uid: String): _port.recall(uid) if _port!=null else false)
	_wire(_header)
	_quick=RiftBattleQuickEquip.new()
	_surface.add_child(_quick)
	_quick.setup(build,get_instance_id(),_touch_session)
	_quick.equip_intent.connect(RiftBattleHudPhase.equip.bind(self))
	_quick.leave_requested.connect(exit_requested.emit)
	_wire(_quick)
	_tip=RiftBattleTooltip.new()
	_surface.add_child(_tip)
	_tip.hide()
	_fx=RiftBattleEffects.new()
	_surface.add_child(_fx)
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RiftBattleHudReceipt.mount(self)
	_retry=RiftBattleAction.new()
	_retry.touch_session=_touch_session
	_surface.add_child(_retry)
	_retry.setup("back",exit_requested.emit)
	_retry.inspected.connect(func(data: Dictionary,rect: Rect2): _tip.show_content(str(data.get("title","")),str(data.get("body","")),rect))
	_retry.inspection_ended.connect(_dismiss_tip)
	_retry.hide()
	if Global.mobile.enabled:
		Global.mobile.layout_changed.connect(_layout)
	resized.connect(_layout)
	_layout()
## [param source] 同一套hover/原生拖放，避免全屏装配弹层。
func _wire(source: Node) -> void:
	source.connect("inspected",_inspect)
	source.connect("inspection_ended",_dismiss_tip)
	source.connect("drag_began",_drag_begin)
	source.connect("drag_finished",_drag_end)
## 普通离开为长签保留移入宽限；显式取消和拖放仍立即关闭。
func _dismiss_tip() -> void:
	if _tip!=null: _tip.request_dismiss()
## [param port] 本场初始化结束后绑定；格子只由此交互层提交。
func bind_battle(port: RiftBattleUiPort) -> void:
	_port=port
	RiftBattleNativeSkin.apply(port.game)
	_pointer=RiftBattlePointer.new()
	_surface.add_child(_pointer)
	_surface.move_child(_pointer,0)
	_pointer.setup(port,get_instance_id())
	_pointer.touch_session=_touch_session
	_touch_dispatch=preload("res://scripts/rift/ui/battle/rift_battle_touch_dispatch.gd").new()
	add_child(_touch_dispatch)
	_touch_dispatch.setup(self)
	_pointer.focus_requested.connect(_focus)
	_pointer.cancel_requested.connect(_cancel)
	_wire(_pointer)
	RiftBattleHudPhase.bind_inspection(self)
	RiftTutorialBattle.prepare.call_deferred(self)
## [param message] 权威回执，[param fighting]、[param finished] 阶段。
func refresh(message: String,fighting: bool,finished: bool=false) -> void:
	var entering: bool=fighting and not _fighting
	if entering:
		_cancel_touch()
		RiftBattleHudPhase.engage(self)
	_message=message
	_fighting=fighting
	_finished=finished
	if _header==null: return
	_header.refresh(fighting,finished)
	if _quick.visible and not _quick._closing: _quick.refresh()
	RiftBattleHudGuard.receipt(self,_message,finished)
	if entering: RiftTutorialBattle.started(self)
	if finished: _cancel_touch(); _cancel(); _quick.retire(); RiftTutorialCue.clear(_surface)
	if _pointer!=null and not _uid.is_empty(): _pointer.hold(_uid)
## [param _amount] 旧协议回调；显示统一从原账本快照读取。
func set_pending_sun(_amount: int) -> void:
	pass
## [param detail] 冻结遭遇情报。
func set_enemy_preview(detail: String) -> void:
	pass # 正式预览直接读取冻结记录，并在棋盘展示。
## 返回显式手持，不自动选择新卡。
func selected_base() -> String:
	return _uid
## [param data] 卡片点击意图；再点当前卡取消。
func _select_card(data: Dictionary) -> void:
	if _finished or (_fighting and str(data.kind)!="ash"): return
	if str(data.kind)=="roster": _focus(str(data.uid)); return
	_quick.dismiss()
	_uid="" if _uid==str(data.uid) else str(data.uid)
	_header.select(_uid)
	if _pointer!=null: _pointer.hold(_uid)
## [param uid] 场上本体或临时体；永久本体直接快装。
func _focus(uid: String) -> void:
	if _finished or _fighting: return
	if not _build.inventory.has_card(uid,"base"):
		_inspect(RiftBattlePlantInfo.for_uid(_port,uid),Rect2(get_global_mouse_position(),Vector2(16,16)))
		return
	if _focused==uid and _quick.visible and not _quick._closing: return
	_focused=uid
	_cancel()
	_quick.select_base(uid)
	_layout()
	RiftTutorialBattle.quick.call_deferred(self)
## 打开最后检查对象；第一次使用库存首株，不改变手持/部署。
func _open_quick() -> void:
	if _fighting or _finished: return
	if _quick.visible and not _quick._closing: _quick.dismiss(); return
	if _focused.is_empty() and not _build.base_ids().is_empty(): _focused=_build.base_ids()[0]
	if not _focused.is_empty(): _focus(_focused)
## [param data] 只读浮签，[param rect] 画布锚点；拖放时只保留目标反馈。
func _inspect(data: Dictionary,rect: Rect2) -> void:
	if _tip==null or _finished or get_viewport().gui_is_dragging() or _touch_session.active(): return
	_tip.show_content(str(data.get("title","")),str(data.get("body","")),rect,data.get("detail",{}))
## [param data] 开始原生拖放，冻结卡列补位。
func _drag_begin(data: Dictionary) -> void:
	_tip.dismiss()
	_header.lock_input(true)
	if str(data.get("kind","")) in ["base","ash"] and _pointer!=null: _pointer.hold(str(data.uid))
## [param _success] 松手后解除冻结；无论取消或成功均不自动选下一卡。
func _drag_end(_success: bool) -> void:
	_header.lock_input(false)
	_cancel()
## 取消手持与浮签，不改变真实构筑。
func _cancel() -> void:
	_uid=""
	_header.select("")
	if _pointer!=null: _pointer.hold("")
	if _tip!=null: _tip.dismiss()
## 只在同步事务中清除已消费的手持，不刷新或移除输入源。
func deployment_accepted() -> void:
	_cancel()

## 已退出输入栈；牌列由端口统一刷新，这里只消费实际成功回执。
func deployment_feedback(_uid: String,_from_cell: StringName,to_cell: StringName,accepted: bool) -> void:
	if not accepted: return
	if not to_cell.is_empty() and _port!=null: _fx.pulse(Rect2(_port.cell_center(to_cell)-Vector2(24,18),Vector2(48,36)),RiftBattleSkin.POSITIVE)
	RiftTutorialBattle.deployed(self,to_cell)

## [param uid] 场景回收动效使用真实卡列锚点。
func card_anchor(uid: String) -> Vector2:
	return _header.card_anchor(uid) if _header!=null else Vector2.INF
## [param victory] 旧协议展示；正式战场使用结构化奖励回执。
func show_committed_result(victory: bool) -> void:
	_result.play(victory,_message)
## [param receipt] 已成功保存的本场具体物件和数值，停留到主动继续。
func show_battle_receipt(receipt: Dictionary) -> void:
	RiftBattleHudReceipt.present(self,receipt)
## 根据视口分配上部安全区和按需工具浮层。
func _layout() -> void:
	if _header==null: return
	if not Global.mobile.enabled:
		_header.size=size
	_quick.layout_for(size)
	_retry.position=Vector2(size.x-160,18)
	_retry.size=Vector2(40,42)
	if Global.mobile.enabled:
		# 屏幕上方只移动工具，保留铺满棋盘的拖放层及其原有坐标。
		var bounds: Rect2 = _surface.get_global_transform_with_canvas().affine_inverse() * Global.mobile.safe_rect() # 扣除非对称挖孔。
		var available := bounds.intersection(Rect2(Vector2.ZERO,size)) # 父画布可能正在入场。
		if available.has_area():
			_header.position = available.position
			_header.size = available.size
			_retry.position = Vector2(available.end.x - 181, available.position.y + 13)
			_retry.size = Vector2(56,54)
## [param delta] 每秒五次刷新轻量数字，UI静止时无节点重建。
func _process(delta: float) -> void:
	if _port==null or _header==null or RiftBattleHudGuard.synchronize(self): return
	_sample+=delta
	if _sample<0.2: return
	_sample=0
	_header.update_status(_port.snapshot())
## [param event] 统一取消只在当前HUD有手持/展开时消费。
func _unhandled_input(event: InputEvent) -> void:
	if _port==null or _port.modal_open(): return
	if event.is_action_pressed("ui_cancel") and (not _uid.is_empty() or _quick.visible or get_viewport().gui_is_dragging() or _touch_session.active()):
		_cancel_touch()
		_cancel()
		if _pointer!=null: _pointer.cancel_gesture()
		_quick.dismiss()
		get_viewport().set_input_as_handled()
## [param what] 失焦时放下物件，返回窗口不会遗留半次点击。
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_instance_valid(_pointer):
		_cancel_touch()
		_cancel()
		_pointer.cancel_gesture()

## 触屏使用原生落点和现有业务事务，不向视口注入伪鼠标事件。
func _route_touch(point: Vector2,payload: Dictionary,commit: bool) -> bool:
	return preload("res://scripts/rift/ui/battle/rift_battle_touch_router.gd").route(self,point,payload,commit)

## 两层所有权同时撤销；迟到的释放由分发器消费。
func _cancel_touch() -> void:
	if is_instance_valid(_touch_dispatch): _touch_dispatch.cancel()
	_touch_session.cancel()

func _exit_tree() -> void:
	_cancel_touch()
