## 交互与边界攻击：直接读取生产 UI 的实际节点、权威身份、旧快照和拖拽状态。
extends RefCounted
const Interior=preload("res://scripts/rift/ui/production/rift_satchel_inventory.gd")

static func _clone(state: RiftRunState)->RiftRunState:
	return RiftRunState.decode(state.rules,JSON.parse_string(JSON.stringify(state.to_dict())))

static func _rows(view: RiftInventoryView,kind: String)->Array:
	var result: Array=[]
	for row: Node in view._collection._list.get_children():
		var model: Dictionary=row.get_meta("assembly_detail",{})
		if model.get("kind")==kind: result.append(model.index if kind=="book" else model.uid)
	return result

static func _page_matrix(suite: Node,view: RiftInventoryView,state: RiftRunState,kind: String)->void:
	view._switch(kind)
	var list: RiftAssemblyCollection=view._collection
	var expected: Array=range(state.data.books.size()) if kind=="book" else state.build.inventory.ids(kind)
	for mode: int in [0,1,2,3]:
		list._sort_button.select(mode)
		list._sort_button.item_selected.emit(mode)
		var seen: Dictionary={}
		var order_identity: Array=list._index.ids
		var reused: bool=true
		var exact: bool=true
		var started: int=Time.get_ticks_usec()
		for _page: int in range(expected.size()+1):
			for id: Variant in _rows(view,kind):
				if seen.has(id) or not expected.has(id): exact=false
				seen[id]=true
			if list._next.disabled: break
			list._move(1)
			reused=reused and is_same(order_identity,list._index.ids)
			# 每页均完成实际布局，避免只核对还未进入树的临时节点。
			await suite.get_tree().process_frame
		suite.check(exact and seen.size()==expected.size(),"full UI pages "+kind+" mode="+str(mode)+" count="+str(expected.size()))
		suite.check(reused,"page turn reuses sorted identity array "+kind+" mode="+str(mode))
		suite.check(list._pager.text.begins_with(str(expected.size())+" · "),"true total "+kind)
		print("PAGE_MATRIX compact=",list._compact," kind=",kind," sort=",mode," pages=",list._page+1," ms=",float(Time.get_ticks_usec()-started)/1000.0)
	list._sort_button.select(0)
	list._sort_button.item_selected.emit(0)

static func _edges(suite: Node,view: RiftInventoryView,original: RiftRunState)->void:
	var list: RiftAssemblyCollection=view._collection
	# 末页大量消耗/空分类必须夹紧页码、清掉幽灵条目。
	view._switch("book")
	list._move(99999)
	var state: RiftRunState=_clone(original)
	state.data.books=state.data.books.slice(0,1)
	state.data.revision+=1
	suite.check(view.update_run(state),"shrink book snapshot")
	suite.check(list._page==0 and _rows(view,"book")==[0] and view._detail._model.index==0,"last page clamp")
	var empty: RiftRunState=_clone(state)
	empty.data.books.clear()
	empty.data.revision+=1
	suite.check(view.update_run(empty) and _rows(view,"book").is_empty() and view._detail._model.is_empty(),"empty books no ghosts")
	# 故意构造相同版本但冲突的快照，测试 UI 的版本合同，不是正常仓库产物。
	var conflict: RiftRunState=_clone(empty)
	conflict.data.books.append(original.data.books[0].duplicate(true))
	var accepted: bool=view.update_run(conflict)
	suite.check(not accepted and view._state==empty,"reject conflicting same-revision snapshot")
	# 还原成权威更高版本，测试正在拖拽的旧弹药消失。
	var drag_state: RiftRunState=_clone(empty)
	drag_state.data.revision+=2
	view.update_run(drag_state)
	view._switch("projectile")
	var ammo: String=drag_state.build.projectile_ids().back()
	view._drag_start(ammo)
	var removed: RiftRunState=_clone(drag_state)
	RiftCommerceInventory.consume(removed.build,ammo)
	removed.data.revision+=1
	suite.check(view.update_run(removed),"accept consumed ammo snapshot")
	suite.check(view._drag_ammo.is_empty() and not view._hover_service._blocked,"cancel stale drag after source removal")
	view._drag_end()
	# 当前基座全部被出售/消耗时，立绘检视不得保留上一张卡的数据。
	view._switch("base")
	var no_bases: RiftRunState=_clone(removed)
	for uid: String in no_bases.build.base_ids(): RiftCommerceInventory.consume(no_bases.build,uid)
	no_bases.data.revision+=1
	suite.check(view.update_run(no_bases) and _rows(view,"base").is_empty() and view._detail._model.is_empty(),"no bases no rows")
	suite.check(view._stage._portrait.get_meta("assembly_detail",{}).is_empty(),"empty portrait removes previous hover model")
	# 同帧快速切页、排序、分类：旧节点应立即退出输入树，迟到动画不得带回旧行。
	var rebuilt: RiftRunState=_clone(original)
	rebuilt.data.revision=int(no_bases.data.revision)+1
	view.update_run(rebuilt)
	var count: int=rebuilt.data.books.size()
	var start: int=Time.get_ticks_usec()
	for index: int in range(24):
		view._switch(["base","projectile","book"][index%3])
		list._sort_button.item_selected.emit(index%4)
		list._move(index%2)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite.check(list._source==view._source and view._state==rebuilt and rebuilt.data.books.size()==count,"rapid UI changes do not change assets")
	suite.check(is_instance_valid(view._return_strip) and view._return_strip==list._return_zone and view._return_strip.get_parent()==list,"single return strip survives churn")
	print("CHURN compact=",list._compact," elapsed_ms=",float(Time.get_ticks_usec()-start)/1000.0)

## 旧令牌、跨视图令牌、原生取消及迟到点击全部必须失效。
static func _gesture_edges(suite: Node,view: RiftInventoryView) -> void:
	var state: RiftRunState=view._state
	var duplicate: RiftRunState=_clone(state)
	suite.check(view.update_run(duplicate) and view._state==duplicate,"equal revision identical reload accepted")
	view._switch("base")
	var base: String=""
	for uid: String in view._build.base_ids():
		if not view._build.sockets(uid).is_empty():
			base=uid
			break
	if not suite.check(not base.is_empty(),"drag fixture has slots"): return
	view._choose_card(base)
	view._switch("projectile")
	var ammo: String=""
	for uid: String in view._build.projectile_ids():
		if uid!=view._build.sockets(base)[0] and view._can_equip(0,uid):
			ammo=uid
			break
	if not suite.check(not ammo.is_empty(),"drag fixture has legal ammo"): return
	var target: RiftAssemblyDrag=view._stage._slots[0]
	view._drag_start(ammo)
	var stale: Dictionary=view._gesture.payload()
	suite.check(target._can_drop_data(Vector2.ZERO,stale),"live gesture accepted")
	view._collection._move(1)
	suite.check(not view._gesture.accepts(stale) and not target._can_drop_data(Vector2.ZERO,stale) and target._hover_uid.is_empty(),"page change revokes gesture and clears ring")
	view._drag_start(ammo)
	var live: Dictionary=view._gesture.payload()
	suite.check(not target._can_drop_data(Vector2.ZERO,stale) and target._can_drop_data(Vector2.ZERO,live),"same UID new gesture rejects old token")
	var foreign=preload("res://scripts/rift/ui/production/rift_assembly_gesture.gd").new()
	foreign.begin(ammo)
	suite.check(not target._can_drop_data(Vector2.ZERO,foreign.payload()),"other view gesture rejected")
	var row: Control=view._collection._list.get_child(0)
	row.force_drag(live,Control.new())
	suite.check(view.get_viewport().gui_is_dragging(),"native viewport drag started")
	view._collection._sort_button.item_selected.emit(2)
	suite.check(not view.get_viewport().gui_is_dragging() and not view._gesture.accepts(live) and not view._hover_service._blocked,"native drag cancelled by sort")
	# 迟到的上一页附魔书按键不得把索引重新选到另一项上。
	view._switch("book")
	var old_row: Button=view._collection._list.get_child(0)
	view._collection._move(1)
	var selected: int=view._book
	old_row.pressed.emit()
	suite.check(view._book==selected and not old_row.is_inside_tree(),"detached row cannot select stale index")
	await suite.get_tree().process_frame

static func run(suite: Node,state: RiftRunState)->void:
	for compact: bool in [false,true]:
		var view:=Interior.new()
		view.size=Vector2(1336,752)
		suite.add_child(view)
		view.setup_run(_clone(state),compact)
		view.fit_satchel()
		await suite.get_tree().process_frame
		# 最大批量样本较大，完整分页在两个布局均执行。
		for kind: String in ["base","projectile","book"]:
			await _page_matrix(suite,view,view._state,kind)
		await _edges(suite,view,view._state)
		await _gesture_edges(suite,view)
		# 真实场景离开：立即解绑、后续 deferred 刷新不得触碰已移出的节点。
		view._switch("projectile")
		suite.remove_child(view)
		view.queue_free()
		await suite.get_tree().process_frame
	# 真实父视图保留式刷新；直接注入旧版本检查上层是否真的尊重拒绝。
	for production: bool in [false,true]:
		var host: RiftRunView=RiftProgressView.new() if production else RiftRunView.new()
		suite.add_child(host)
		host.setup()
		host.render(state,false)
		host.show_inventory()
		if not suite.check(is_instance_valid(host._inventory),"host opens for stale probe"):
			host.queue_free()
			continue
		var newer: RiftRunState=_clone(state)
		newer.data.revision+=1
		newer.data.books.append(state.data.books[0].duplicate(true))
		host.render(newer,false,"",RiftCheckpointRead.Kind.UNAVAILABLE,true)
		host.render(state,false,"",RiftCheckpointRead.Kind.UNAVAILABLE,true)
		suite.check(host._state==newer and is_instance_valid(host._inventory) and host._inventory._state==newer,"host rejects out-of-order view update "+str(production))
		host.render(state,false)
		suite.check(host._state==newer,"host rejects stale non-retained render "+str(production))
		var conflict: RiftRunState=_clone(newer)
		conflict.data.books.pop_back()
		host.render(conflict,false,"",RiftCheckpointRead.Kind.UNAVAILABLE,true)
		suite.check(host._state==newer and host._inventory._state==newer,"host rejects conflicting same-revision render "+str(production))
		host.queue_free()
		await suite.get_tree().process_frame
