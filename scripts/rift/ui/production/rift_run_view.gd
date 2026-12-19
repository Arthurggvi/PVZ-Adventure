## 正式桌面壳：统一安全画布、顶部状态和当前页面。只展示快照并发出玩家意图。
extends Control
class_name RiftRunView
## [param command] 操作，[param id] 选项，[param args] 用户身份。
signal requested(command: String,id: String,args: Dictionary)
## 更高权威快照中断演出后，控制器只恢复输入，不执行旧成功回调。
signal handoff_interrupted
## 同一设计画布在横屏等比适配。
const DESIGN: Vector2=Vector2(1440,810)
## 桌面镜头里提前读取终局纸件，沿用正式的线程/分帧批次门面。
const SettlementBatch := preload("res://scripts/ui/transitions/resource_load_batch.gd")
const ViewRevision = preload("res://scripts/rift/ui/production/rift_view_revision.gd")
const Presentation = preload("res://scripts/rift/ui/production/rift_presentation_epoch.gd")
## 专属大厅子页只在请求时载入，避免首屏准备图鉴网格。
const ALMANAC_PAGE: String="res://scripts/rift/ui/production/almanac/rift_almanac_page.gd"
## 可见页和公共状态。
var _canvas: Control
var _header: HBoxContainer
var _body: VBoxContainer
var _status: Label
var _footer: HBoxContainer
var _inventory: RiftInventoryView
var _state: RiftRunState
## 一次发布对应一次视觉交接身份，不允许旧动画在新页面上重新生效。
var _presentation_epoch: Presentation
var _lobby: bool=false
## 只有终局持有独立满幅木桌和它的演出。
var _final: RiftFinalView
var _subpage: String=""
var _assembly_shell: RiftAssemblyShell
var _lobby_view: RiftLobbyView
## 覆盖大厅的独立页面。关闭后恢复原桌面，不重建封套。
var _lobby_page: Control
## 离开图鉴后还给原按钮的焦点。
var _lobby_page_focus: Control
## 放弃结算保留空桌，返回后才开始递送新封套。
var _abandon_settlement: bool=false
## 只在照片离桌期间持有的准备结果。
var _settlement_batch: SettlementBatch
## 大厅确认后只交接一次的相纸几何和画稿。
var _lobby_photo: Dictionary={}
## 只初始化共享视觉壳；房间组件按当前状态创建。
func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RiftUiFeedback.attach(self)
	var backdrop:=ColorRect.new()
	backdrop.color=Color("171b15")
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
## 正式游玩壳延迟构建；独立大厅不加载旧桌面/面板/按钮。
func _ensure_run_shell() -> void:
	if is_instance_valid(_canvas): return
	var surface: Dictionary=RiftRunSurface.mount(self,DESIGN)
	_canvas=surface.canvas
	_header=surface.header
	_body=surface.body
	_status=surface.status
	_footer=surface.footer
	_assembly_shell=surface.shell
	_fit()
## 真实视口等比适配；不按设备机型写固定偏移。
func _fit() -> void:
	if not is_instance_valid(_canvas): return
	var design: Vector2=Vector2(1066,600) if _subpage=="inventory" and Global.mobile.touch else DESIGN # 行囊以完整的横屏触控稿布局，其他分页沿用原坐标。
	_canvas.size=design
	var factor: float=minf(size.x/design.x,size.y/design.y)
	_canvas.scale=Vector2.ONE*factor
	_canvas.position=(size-design*factor)*0.5
## [param state] 已提交Run，[param lobby] 是否入口，[param message] 操作反馈，[param checkpoint_kind] 仓库读取状态，
## [param keep_inventory] 装配后保留当前卡片页。返回是否接纳快照；非大厅跨局只能通过重开交接发布。
func render(state: RiftRunState,lobby: bool,message: String="",checkpoint_kind: int=RiftCheckpointRead.Kind.UNAVAILABLE,keep_inventory: bool=false,ledger: Dictionary={}) -> bool:
	var replace_run: bool=lobby or _lobby or _state==null # 大厅及首次进入允许接纳不同的旅程。
	if not _can_render(state,lobby,keep_inventory,replace_run): return false
	var interrupted: bool=_handoff_pending()
	# 同一份通知不应撤销正在播放的真实回执，也不能让控制器永久等待。
	if interrupted and message.is_empty() and lobby==_lobby and ViewRevision.same(_state,state):
		return true
	if not _publish_state(state,replace_run,true): return false
	if interrupted: _reset_interrupted_presentation()
	_render_published(state,lobby,message,checkpoint_kind,keep_inventory,ledger)
	if interrupted: handoff_interrupted.emit()
	return true

## 已经过接纳门的展示；子类不得再次发布同一快照。
func _render_published(state: RiftRunState,lobby: bool,message: String,checkpoint_kind: int,keep_inventory: bool,ledger: Dictionary) -> void:
	_lobby=lobby
	if lobby or state==null:
		_show_lobby(state,checkpoint_kind,ledger,message)
		return
	if not _abandon_settlement:
		_drop_lobby()
	if state.data.phase==RiftRunState.FINISHED:
		_clear_run_surface()
		_present_final(state,message,_abandon_settlement)
		return
	_clear_final()
	_ensure_run_shell()
	_status.text=message
	if keep_inventory and is_instance_valid(_inventory) and state!=null and not lobby and state.data.phase!=RiftRunState.FINISHED and not RiftCommerceFlow.pending(state) and not RiftEventFlow.active(state) and _inventory.update_run(state):
		_render_header()
		return
	_subpage=""
	_assembly_shell.apply(false)
	_fit()
	_render_header()
	_release_inventory()
	RiftUiStyle.clear(_body)
	RiftUiStyle.clear(_footer)
	RiftUiFeedback.reveal(_body)

	_render_active()
	if state.data.phase!=RiftRunState.FINISHED:
		_button(_footer,Global.localization.revision_text("ui.rift.ui.production.rift_run_view.render", "保存并返回"),"exit")
		if RiftRunFlow.can_retire(state):
			_button(_footer,Global.localization.revision_text("ui.rift.ui.production.rift_run_view.render", "结束本局"),"retire")
## 所有页面发布和异步交接共用唯一状态接纳入口。
func _publish_state(state: RiftRunState,replace_run: bool=false,supersede: bool=false) -> bool:
	if not ViewRevision.accepts(_state,state,replace_run) or (_handoff_pending() and not supersede):
		return false
	if _presentation_epoch!=null: _presentation_epoch.revoke()
	_presentation_replaced()
	_state=state
	_presentation_epoch=Presentation.new()
	return true

func _can_render(state: RiftRunState,lobby: bool,keep_inventory: bool,replace_run: bool) -> bool:
	if keep_inventory and not lobby and is_instance_valid(_inventory) and not ViewRevision.accepts(_inventory._state,state):
		return false
	return ViewRevision.accepts(_state,state,replace_run)

## 新成功事务与重读严格分离。大厅启动和已明确授权的重开允许替换旅程身份。
func _begin_handoff(state: RiftRunState,done: Callable,launch: bool=false) -> bool:
	if not launch and not ViewRevision.advances(_state,state): return false
	if not _publish_state(state,launch): return false
	_presentation_epoch.arm(done)
	return true

func _handoff_pending() -> bool:
	return _presentation_epoch!=null and _presentation_epoch.pending()

## 子视图取消上一份发布的资源准备，但不重新接纳状态。
func _presentation_replaced() -> void:
	pass

## 被更新快照打断时，直接按权威状态恢复，不调用旧操作的成功回调。
func _reset_interrupted_presentation() -> void:
	_clear_run_surface()
	_clear_final()
	_drop_lobby()

func _handoff_current(state: RiftRunState,epoch: RefCounted) -> bool:
	return is_inside_tree() and _state==state and _presentation_epoch==epoch and _handoff_pending()

func _claim_handoff(state: RiftRunState,epoch: RefCounted,step: String) -> bool:
	return _handoff_current(state,epoch) and _presentation_epoch.claim(step)

func _finish_handoff(state: RiftRunState,epoch: RefCounted) -> void:
	if not _handoff_current(state,epoch): return
	var done: Callable=_presentation_epoch.consume()
	if done.is_valid(): done.call()

## 某些合法去向不需要实体交接。先消费，再重建，再交还一次控制权。
func _recover_handoff(state: RiftRunState,epoch: RefCounted) -> void:
	if not _handoff_current(state,epoch): return
	var done: Callable=_presentation_epoch.consume()
	_reset_interrupted_presentation()
	render(state,false)
	if done.is_valid(): done.call()

## 在稳定节点树上撤销交互，随后才释放容器。
func _release_inventory() -> void:
	if is_instance_valid(_inventory): _inventory.set_interaction_enabled(false)
	_inventory=null

## 大厅不继承公共壳，按需读取批准版专用资源。
func _show_lobby(state: RiftRunState,checkpoint_kind: int,ledger: Dictionary,message: String) -> void:
	_abandon_settlement=false
	_drop_lobby()
	_clear_final()
	_clear_run_surface()
	_lobby_view=RiftLobbyView.new()
	add_child(_lobby_view)
	_lobby_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby_view.setup(state,checkpoint_kind,ledger,requested.emit,message)

## 释放旧游玩页的画布，移除内容和导航的输入引用。
func _clear_run_surface() -> void:
	_release_inventory()
	if is_instance_valid(_canvas):
		remove_child(_canvas)
		_canvas.queue_free()
	_canvas=null
	_header=null
	_body=null
	_footer=null
	_status=null
	_assembly_shell=null
	theme=null

## [param state] 已落盘终局，[param message] 真实错误反馈，[param from_abandon] 是否由大厅负责叠化。
func _present_final(state: RiftRunState,message: String,from_abandon: bool=false) -> void:
	if is_instance_valid(_final) and _final.matches(state):
		_final.set_notice(message)
		return
	_clear_final()
	var carry: Dictionary=_lobby_photo if from_abandon else RiftRunBattleBridge.take_return_visual(get_tree(),state) # 确认后的原相纸直接延续。
	_lobby_photo={}
	_final=RiftFinalView.new()
	add_child(_final)
	_final.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final.setup(state,requested.emit,from_abandon,carry)
	if not message.is_empty(): _final.set_notice(message)
	if from_abandon: return
	var transition: Node=get_parent().get_node_or_null("SceneTransition") # 只等原有揭幕，不建立新的切场状态。
	if transition!=null and bool(transition.get("busy")):
		transition.revealed.connect(_final.play,CONNECT_ONE_SHOT)
	else:
		_final.play()

## [param state] 控制器的权威旧终局。只返回已完成颁奖且未开始其他交接的结算桌。
func final_for_navigation(state: RiftRunState) -> RiftFinalView:
	if state==null or state.data.phase!=RiftRunState.FINISHED or _handoff_pending():
		return null
	if is_instance_valid(_final) and _final.matches(state) and _final.can_depart():
		return _final
	return null

## [param previous] 仓库重开前的旧终局，[param state] 已原子保存的新旅程，[param done] 交接完成后开启游玩页。
## 重开是明确的跨 Run 发布，不是普通刷新；必须在旧结算收合前接纳新 Run ID。
func complete_final_restart(previous: RiftRunState,state: RiftRunState,done: Callable) -> bool:
	if not ViewRevision.same(_state,previous) or not ViewRevision.restarts(previous,state):
		return false
	var source: RiftFinalView=final_for_navigation(previous) # 捕获旧回执的实体桌，发布后不再用新局身份寻找它。
	if not is_instance_valid(source) or not _begin_handoff(state,done,true):
		return false
	var epoch: RefCounted=_presentation_epoch # 同一轮重开只能交还一次控制权。
	if not source.fold_away(_finish_handoff.bind(state,epoch)):
		_finish_handoff(state,epoch)
	return true

## [param state] 仍为原终局的权威快照。切场失败只撤销匹配的旧回执演出。
func cancel_final_departure(state: RiftRunState) -> void:
	if state!=null and is_instance_valid(_final) and _final.matches(state):
		_final.cancel_departure()

## 换页停止剩余声音、补间和结算热区。
func _clear_final() -> void:
	if is_instance_valid(_final):
		remove_child(_final)
		_final.queue_free()
	_final=null

func _drop_lobby() -> void:
	_drop_lobby_page()
	if is_instance_valid(_lobby_view):
		remove_child(_lobby_view)
		_lobby_view.queue_free()
	_lobby_view=null

## [param snapshot] 来自当前档案的规则和解锁数据。各页只在需要时装载。
func show_almanac(snapshot: Dictionary) -> void:
	if not _lobby or not is_instance_valid(_lobby_view) or is_instance_valid(_lobby_page) or snapshot.is_empty():
		return
	var script: Script=load(ALMANAC_PAGE) as Script # 添加失败时继续保留大厅。
	if script==null or not script.can_instantiate():
		return
	_lobby_page_focus=get_viewport().gui_get_focus_owner()
	_set_lobby_page_covered(true)
	_lobby_page=script.new() as Control
	add_child(_lobby_page)
	_lobby_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby_page.connect("dismissed",requested.emit.bind("close_page","",{}))
	_lobby_page.call("setup",snapshot)
	_lobby_page.call("enter",_lobby_view.hide)

## 返回是否关闭过独立大厅子页，供其他返回操作继续走原页面路由。
func close_lobby_page() -> bool:
	if not is_instance_valid(_lobby_page):
		return false
	_lobby_view.show()
	_lobby_page.call("leave",_finish_lobby_page)
	return true

## 淡接完成后再还给大厅输入；信封不重播入场。
func _finish_lobby_page() -> void:
	var focus: Control=_lobby_page_focus # 保存到清除子页之后，用于键盘和手柄返回。
	_drop_lobby_page()
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()

## [param covered] 子页在前景时切断旧桌面交互，底景和现有时间轴继续绘制。
func _set_lobby_page_covered(covered: bool) -> void:
	_lobby_view.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED if covered else Control.MOUSE_BEHAVIOR_INHERITED
	_lobby_view.focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED if covered else Control.FOCUS_BEHAVIOR_INHERITED

## 每次离开大厅作用域时，释放当前子页及其图鉴纹理。
func _drop_lobby_page() -> void:
	if is_instance_valid(_lobby_page):
		remove_child(_lobby_page)
		_lobby_page.queue_free()
		if is_instance_valid(_lobby_view): _set_lobby_page_covered(false)
	_lobby_page=null
	_lobby_page_focus=null
## 仅在真实持久化成功后调用；不负责开局事务。
func complete_launch(gesture: bool,done: Callable) -> bool:
	if not is_instance_valid(_lobby_view): return false
	_lobby_view.play_committed(gesture,done)
	return true

## [param done] 纸件就绪后在原相纸的位置打开结算。
func play_abandon_departure(done: Callable) -> bool:
	if not is_instance_valid(_lobby_view): return false
	_prepare_settlement(done)
	return true

## [param done] 短资源批次准备完成，原相片在异步读取期间始终留在桌上。
func _prepare_settlement(done: Callable) -> void:
	# 先将确认存档的同一帧交还给桌面。
	await get_tree().process_frame
	if not is_inside_tree(): return
	_settlement_batch=SettlementBatch.new()
	if _settlement_batch.start(RiftFinalView.presentation_paths(),2600)!=OK:
		_settlement_batch=null
	while _settlement_batch!=null and _settlement_batch.poll()==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if not is_inside_tree(): return
	done.call()

## [param state] 已落盘结算，[param opened] 相纸完全收入封套后释放旧入口提交锁。
func show_abandon_settlement(state: RiftRunState,opened: Callable) -> void:
	if not ViewRevision.accepts(_state,state): return
	_abandon_settlement=true
	if is_instance_valid(_lobby_view): _lobby_photo=_lobby_view.take_abandon_photo()
	render(state,false)
	_final.entered.connect(_enable_abandon_settlement.bind(opened),CONNECT_ONE_SHOT)
	await _final.play()
	_settlement_batch=null

## [param opened] 相纸入套完成回调。此时所有旧桌面物体均已换到前景。
func _enable_abandon_settlement(opened: Callable) -> void:
	if is_instance_valid(_lobby_view): _lobby_view.hide()
	opened.call()

## [param ledger] 当前奖励账本，[param done] 新封套落稳后的回调。
## 返回是否接纳本次返回请求，重复请求不能覆盖仍在播放的动效。
func return_from_abandon(ledger: Dictionary,done: Callable) -> bool:
	if not _abandon_settlement or not is_instance_valid(final_for_navigation(_state)):
		return false
	if not _final.fold_away(_reveal_lobby_after_fold.bind(ledger,done)):
		return false
	_abandon_settlement=false
	_lobby=true
	return true

## [param ledger] 已更新的账本，[param done] 新信封落稳后的回调。封口压实后接桌。
func _reveal_lobby_after_fold(ledger: Dictionary,done: Callable) -> void:
	if is_instance_valid(_lobby_view):
		_lobby_view.show()
		_final.pass_sleeve(_lobby_view.fresh_envelope_pose(),_deliver_after_settlement.bind(ledger,done))
	else:
		_show_lobby(_state,RiftCheckpointRead.Kind.FINISHED,ledger,"")
		_lobby_view.play_abandon_delivery(_state,ledger,done)

## [param ledger] 当前奖励账本，[param done] 封套落稳后交还输入。
func _deliver_after_settlement(ledger: Dictionary,done: Callable) -> void:
	_clear_final()
	_lobby_view.play_abandon_delivery(_state,ledger,done,true)

## 顶栏不计算奖励，不展示开发预算。
func _render_header() -> void:
	RiftRunHeader.render(_header,_state,_lobby,_subpage,requested.emit)
## 当前业务阶段只创建一个页面。
func _render_active() -> void:
	match str(_state.data.phase):
		RiftRunState.ROUTE:
			var route:=RiftRouteDesk.new()
			_body.add_child(route)
			route.size_flags_vertical=Control.SIZE_EXPAND_FILL
			route.setup(_state,requested.emit)
		RiftRunState.ROOM:
			_room()
		RiftRunState.BOSS:
			_encounter_intro("boss")
		RiftRunState.LEVEL,RiftRunState.FLOOR,RiftRunState.THEME:
			var growth:=RiftGrowthView.new()
			_body.add_child(growth)
			growth.size_flags_vertical=Control.SIZE_EXPAND_FILL
			growth.setup(_state,requested.emit)
## 房间类型与页面的唯一注册入口；业务仍在原状态机。
func _room() -> void:
	var kind: String=str(_state.room_definition().kind)
	if RiftRunRules.is_combat(kind):
		_encounter_intro(kind)
		return
	var factories: Dictionary={"shop":RiftShopRoom,"blacksmith":RiftForgeRoom,"event":RiftEventRoom} # 稳定类型注册。
	if not factories.has(kind):
		RiftUiStyle.label(_body,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._room", "此房间暂时不可用。"))
		return
	var panel: RiftRoomView=factories[kind].new()
	_body.add_child(panel)
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.requested.connect(func(action: String,args: Dictionary): requested.emit("action",action,args))
	panel.setup(_state)
	if kind!="event":
		_button(_footer,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._room", "离开房间"),"leave","",not RiftCommerceFlow.pending(_state))
## 只创建当前遭遇的静态入口。
func _encounter_intro(kind: String) -> void:
	if RiftEventJourney.pending_rewind(_state):
		RiftUiStyle.label(_body,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._encounter_intro", "战败待确认 · 回溯剩余 %d 次")%int(_state.data.event_perks.rewinds))
		_button(_body,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._encounter_intro", "使用回溯"),"rewind","use")
		_button(_body,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._encounter_intro", "接受失败"),"rewind","accept")
		return
	var intro:=RiftEncounterIntroView.new()
	_body.add_child(intro)
	intro.size_flags_vertical=Control.SIZE_EXPAND_FILL
	intro.setup(kind,str(_state.room_definition().label),requested.emit.bind("battle","",{}))
## 当前只读背包页；返回恢复原房间，装配仍走原事务。
func show_inventory() -> void:
	if _state==null or _lobby or _state.data.phase==RiftRunState.FINISHED or RiftCommerceFlow.pending(_state) or RiftEventFlow.active(_state):
		return
	_open_page("inventory")
	_inventory=RiftInventoryView.new()
	_body.add_child(_inventory)
	_inventory.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_inventory.equip_requested.connect(func(uid: String,slot: int,projectile: String): requested.emit("equip",uid,{"slot":slot,"projectile":projectile}))
	_inventory.close_requested.connect(func(): requested.emit("close_page","",{}))
	_inventory.setup_run(_state,Global.mobile.touch)
## 显示当前签署的契约；不拥有试炼规则。
func show_contracts() -> void:
	if _state==null or _lobby or _state.data.phase==RiftRunState.FINISHED:
		return
	_open_page("contracts")
	var contracts:=RiftContractsView.new()
	_body.add_child(contracts)
	contracts.size_flags_vertical=Control.SIZE_EXPAND_FILL
	contracts.setup(_state)
## [param fetch] 只读历史分页；从大厅/终局进入，不改变Run阶段。
func show_history(fetch: Callable) -> void:
	if not _lobby and _state!=null and _state.data.phase!=RiftRunState.FINISHED:
		return
	if is_instance_valid(_lobby_page):
		return
	var desk: Control=_lobby_view if is_instance_valid(_lobby_view) else (_final if is_instance_valid(_final) else _canvas) # 保留当前可见桌面和原封套。
	var trigger: Control=_lobby_view._chrome._journal if is_instance_valid(_lobby_view) else get_viewport().gui_get_focus_owner() # 鼠标、触摸、键盘共用原入口。
	var chrome: Control=_lobby_view._chrome if is_instance_valid(_lobby_view) else _header # 收册后还给同一组按钮。
	RiftHistoryView.show_on(self,desk,fetch,trigger,chrome)
## 子页统一清空旧操作，防止背包上出现离开房间等误触按钮。
func _open_page(page: String) -> void:
	if not _abandon_settlement:
		_drop_lobby()
	_ensure_run_shell()
	_subpage=page
	_release_inventory()
	RiftUiStyle.clear(_body)
	RiftUiStyle.clear(_footer)
	_render_header()
	RiftUiFeedback.reveal(_body)
	RiftUiFeedback.cue(self,"page")
	_button(_footer,Global.localization.revision_text("ui.rift.ui.production.rift_run_view._open_page", "返回"),"close_page")
	_assembly_shell.apply(page=="inventory")
	_fit()
## [param parent] 宿主，[param title] 文案，[param command] 意图，[param id] 选项，[param enabled] 可用性。
func _button(parent: Node,title: String,command: String,id: String="",enabled: bool=true) -> Button:
	return RiftUiStyle.button(parent,title,requested.emit.bind(command,id,{}),enabled)
