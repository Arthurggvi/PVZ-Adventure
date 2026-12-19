## 装配台控制器：真实构筑事务、物品选择及只读候选预览。
extends VBoxContainer
class_name RiftInventoryView

signal equip_requested(uid: String,slot: int,projectile: String)
signal close_requested
const Source = preload("res://scripts/rift/ui/production/rift_assembly_source.gd")
const Tutorial = preload("res://scripts/rift/ui/production/rift_assembly_tutorial.gd")
const Revision = preload("res://scripts/rift/ui/production/rift_view_revision.gd")
const Gesture = preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd")
var _source: Source
var _build: RiftBuildState:
	get: return _source.build_state() if _source!=null else null
var _state: RiftRunState:
	get: return _source.run_state() if _source!=null else null
var _uid: String=""
var _slot: int=-1
var _ammo: String=""
var _book: int=-1
var _kind: String="base"
var _armed: bool=false
var _collection: RiftAssemblyCollection
var _stage: RiftAssemblyStage
var _detail: RiftAssemblyInspector
var _capacity: Label
var _owners: Dictionary={}
var _gesture := Gesture.new()
var _drag_ammo: String:
	get: return _gesture.active_uid()
var _hover_service: RiftAssemblyHover
## 旅程与战场使用显式入口，不允许调用方拼接两个快照。
func setup_run(state: RiftRunState,compact: bool=false) -> void:
	_setup(Source.new(state),"",compact)

func setup_battle(build: RiftBuildState,initial_uid: String) -> void:
	_setup(Source.new(build),initial_uid,true)

## 在首个控件测量文字之前确定整套字体，避免重排仍在引用已释放的字体资源。
func _apply_assembly_theme() -> void:
	theme = RiftAssemblyTheme.create()

## 用 [param source] 的库存创建装配面板，选中 [param initial_uid] 并按 [param compact] 决定行距。
func _setup(source: Source,initial_uid: String,compact: bool) -> void:
	_source=source
	_apply_assembly_theme()
	_hover_service=RiftAssemblyHover.attach(self)
	_uid=_source.resolve_base(initial_uid)
	var panes: Dictionary=RiftAssemblyChrome.panes(self,compact,close_requested.emit)
	_capacity=panes.capacity
	_collection=panes.collection
	_collection.setup(_gesture,compact,_state!=null)
	_collection.rows_replacing.connect(_cancel_drag)
	_collection.category_changed.connect(_switch)
	_collection.selected.connect(_select_item)
	_collection.returned_ammo.connect(_return_ammo)
	_collection.drag_candidate.connect(_drag_start)
	_collection.drag_finished.connect(_drag_end)
	if _state != null:
		_collection.rows_changed.connect(func():
			if is_inside_tree() and is_instance_valid(_stage):
				Tutorial.refresh(_stage,_collection,_build,_uid,_kind,_can_equip,is_visible_in_tree,
					func(): return is_visible_in_tree() and _kind=="projectile"), CONNECT_DEFERRED)
	_stage=panes.stage
	_stage.setup(_gesture,compact)
	_stage.slot_selected.connect(_choose_slot)
	_stage.base_selected.connect(func(): _switch("base"))
	_stage.dropped.connect(_commit_equip)
	_stage.drag_candidate.connect(_drag_start)
	_stage.drag_finished.connect(_drag_end)
	_stage.target_hover.connect(_hover)
	RiftAssemblyChrome.base_navigation(_stage.get_parent(),compact,_change_base)
	_detail=panes.detail
	_detail.setup(compact)
	refresh()
## 只接纳同一旅程的完整快照。书籍没有稳定 UID，库存变化时重置旧索引。
func update_run(state: RiftRunState) -> bool:
	if _state==null or state==null or not Revision.accepts(_state,state):
		return false
	_cancel_drag()
	var books_changed: bool=_state.data.books!=state.data.books
	_source=Source.new(state)
	if books_changed:
		_book=state.data.books.size()-1 if _kind=="book" else -1
	_uid=_source.resolve_base(_uid)
	if not _build.inventory.has_card(_ammo,"projectile"):
		_ammo=""
		_armed=false
	refresh()
	return true
func refresh(locate: bool=false) -> void:
	_cancel_drag()
	_hover_service.dismiss()
	_owners=RiftAssemblyModel.owner_map(_build)
	var slots: Array[String]=_build.sockets(_uid)
	_slot=clampi(_slot,0,slots.size()-1) if not slots.is_empty() else -1
	var value: Variant=_uid if _kind=="base" else (_ammo if _kind=="projectile" else _book)
	_collection.update(_source,_kind,value,_owners,locate)
	_stage.update(_build,_uid,_slot,_can_equip,_owners)
	var model: Dictionary=RiftAssemblyModel.book(_state,_book) if _kind=="book" else RiftAssemblyModel.card(_build,_ammo if _kind=="projectile" else _uid,_owners)
	_detail.show_object(model,_submit_bound.bind(_source,_uid),_quote(_slot,_ammo) if _kind=="projectile" and _armed else {})
	_capacity.text=str(_build.effective_capacity()) if _state!=null else "%d / %d"%[_build.used_capacity(),_build.effective_capacity()]
	_stage.mark_targets(_ammo if _armed else "",_can_equip)
func _switch(kind: String) -> void:
	if not _gesture.enabled or kind==_kind or not _collection._tabs.has(kind): return
	_kind=kind
	_armed=false
	if kind=="projectile":
		var sockets: Array[String]=_build.sockets(_uid)
		_ammo=sockets[_slot] if _slot>=0 and _slot<sockets.size() else ""
	elif kind=="book" and _state!=null and _book<0: _book=_state.data.books.size()-1
	refresh()
	if kind=="projectile": RiftTutorialCue.complete(_stage,"rift_inventory")
	RiftUiFeedback.reveal(_collection,0.12)
func _select_item(value: Variant) -> void:
	if not _gesture.enabled or not _collection._order.has(value): return
	if _kind=="book": _book=int(value); refresh()
	else: _choose_card(str(value))
func _choose_card(uid: String,locate: bool=false) -> void:
	if not _gesture.enabled or not _build.inventory.has_card(uid,_kind): return
	if _kind=="base":
		_uid=uid
		_slot=0
		_ammo=""
		_armed=false
	else:
		_ammo=uid
		_armed=true
	refresh(locate)
func _change_base(delta: int) -> void:
	var ids: Array[String]=_build.base_ids()
	if not _gesture.enabled or ids.is_empty(): return
	_kind="base"
	_choose_card(ids[posmod(ids.find(_uid)+delta,ids.size())],true)
func _choose_slot(index: int) -> void:
	var sockets: Array[String]=_build.sockets(_uid)
	if not _gesture.enabled or index<0 or index>=sockets.size(): return
	var previous: int=_slot
	_slot=index
	if _kind=="projectile" and _armed and not _ammo.is_empty() and sockets[index]!=_ammo:
		if previous!=index:
			refresh()
			return
		_commit_equip(index,_ammo)
		return
	_kind="projectile"
	_ammo=sockets[index]
	_armed=false
	refresh()
func _can_equip(index: int,projectile: String) -> bool:
	return _build.can_equip(_uid,index,projectile)
func _quote(index: int,ammo: String) -> Dictionary:
	return RiftAssemblyPreview.describe(_build,_uid,index,ammo,_owners,_state==null)
func _drag_start(ammo: String) -> void:
	if not _gesture.enabled or not _build.inventory.has_card(ammo,"projectile"): return
	_gesture.begin(ammo)
	_hover_service.suspend(true)
	_collection.show_return(_owners.has(ammo))
	_stage.mark_targets(ammo,_can_equip)
	_detail.show_preview(_quote(_slot,ammo),true)
func _hover(index: int,_ammo_uid: String,active: bool) -> void:
	if not _drag_ammo.is_empty():
		_detail.show_preview(_quote(index if active else _slot,_drag_ammo),true)
func _drag_end() -> void:
	_gesture.finish()
	_hover_service.suspend(not _gesture.enabled)
	_collection.show_return(false)
	_stage.clear_drop_previews()
	_stage.mark_targets(_ammo if _armed else "",_can_equip)
	_detail.show_preview(_quote(_slot,_ammo) if _kind=="projectile" and _armed else {})
## 开合、切场前同步撤销权限；原生取消只在节点树稳定时执行。
func set_interaction_enabled(enabled: bool) -> void:
	_gesture.enabled=enabled
	if not enabled: _cancel_drag()
	_hover_service.suspend(not enabled)
	mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_INHERITED if enabled else Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive=Control.FOCUS_BEHAVIOR_INHERITED if enabled else Control.FOCUS_BEHAVIOR_DISABLED

func _cancel_drag() -> void:
	if _drag_ammo.is_empty(): return
	var previous: Dictionary=_gesture.payload()
	_drag_end()
	if is_inside_tree(): Gesture.cancel_native(get_viewport(),previous)

## 强制移除节点不是正常收合。立即撤销令牌，原生清理必须等节点树退出拆除阶段。
func _exit_tree() -> void:
	var previous: Dictionary=_gesture.payload()
	_gesture.enabled=false
	_gesture.finish()
	if not previous.is_empty(): Gesture.cancel_native.call_deferred(get_viewport(),previous)

func _return_ammo(projectile: String) -> void:
	var owner: Dictionary=_owners.get(projectile,{})
	if not _gesture.enabled or projectile!=_drag_ammo or owner.is_empty(): return
	_submit_equip(str(owner.base),int(owner.slot),"")

## 右栏报价冻结数据来源与基座；不能以新的选中对象替代旧报价。
func _submit_bound(index: int,projectile: String,source: Source,base: String) -> void:
	if source==_source and base==_uid:
		_submit_equip(base,index,projectile)

## 同一入口处理点按、列表拖入、槽间转移、拖回卸下。
func _commit_equip(index: int,projectile: String) -> void:
	_submit_equip(_uid,index,projectile)

func _submit_equip(base: String,index: int,projectile: String) -> void:
	if not _gesture.enabled or not is_inside_tree(): return
	var sockets: Array[String]=_build.sockets(base)
	if index<0 or index>=sockets.size() or sockets[index]==projectile: return
	if not _build.can_equip(base,index,projectile):
		_stage.flash("装配失败 · 容量或槽位限制",false,index)
		RiftUiFeedback.cue(self,"error")
		return
	_armed=false
	_drag_end()
	_uid=base
	_slot=index
	_kind="projectile"
	_ammo=projectile if not projectile.is_empty() else sockets[index]
	equip_requested.emit(base,index,projectile)
	if not is_inside_tree(): return
	var after: Array[String]=_build.sockets(base)
	var ok: bool=index<after.size() and after[index]==projectile
	if ok: RiftTutorialCue.complete(_stage,"rift_equip")
	_stage.flash(("已卸下弹药" if projectile.is_empty() else "装配完成") if ok else "未能保存装配",ok,index)
