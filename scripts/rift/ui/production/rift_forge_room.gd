## 单一实体工台连接权威仓储。只在收到成功回执后演出，读档直接还原纸样。
extends RiftRoomView
class_name RiftForgeRoom
## 宿主先于房间建立的三维视口。
var physical: RiftPhysicalStage
## 独立物料选择，不拥有账本。
var selection:=RiftForgeSelection.new()
## 固定手柄、铭牌及候选对照。
var bench: RiftForgeBench
## 靠工作台前沿的实际加工压柄。
var press := preload("res://scripts/rift/ui/commerce/forge/rift_forge_lever.gd").new()
## 自由检视空间与可中断的床托让位。
var inspection:=RiftForgeInspection.new()
## 砧边真实材料匣。
var drawer: RiftForgeDrawer
## 铸件、卡床及工具机构。
var rig:=RiftForgeRig.new()
## 权威回执后的工具时间线。
var cycle:=RiftForgeCycle.new()
## 卡上已装的真实镶片，不视为背包书。
var inlays:=RiftForgeInlays.new()
## 卡床运动时暂时锁住工件及物料。
var machining: bool=false
## 等待仓库回执的命令。
var waiting: String=""
## 提交瞬间的业务参数。
var sent_args: Dictionary={}
## 被消耗的旧物料在提交时截取准确展示资料。
var stock_facts: Dictionary={}
## 上次装在床上的工件身份，翻匣时保护手上的角度。
var mounted: String=""
## 最近一次工具盘的选择。过时的分帧装台不能再改当前工位。
var _tool_revision: int = 0
## 切料和工具改选共用的装配顺序；过时的后台印版不会重新摆上砧台。
var _layout_revision: int = 0
## 当前工件和副料正在等印版，完成前报价对应不了已装台的实体。
var _arranging: bool = false
## 已成功离开仓库状态，不再接收来晚的物料准备和观察镜头。
var _departing: bool = false
## 当前工序的物料还在从旧机头向新机头交接。
var _mounting_tool: bool = false
## 点了当前报价，等真实工件就位再按同一工序提交一次。
var _strike_on_mount: bool = false
## 画外样书释放后仅持有静态几何，首本工件装台后由现场实例接管。
var _entry_book_molds: Array[Mesh]=[]
## 制造局部实体机床并还原当下工件或此前付费的纸样。
func render_room() -> void:
	selection.state=state
	await rig.build(physical,stagger_entry)
	if not is_inside_tree(): return
	if stagger_entry:
		await physical.prime_viewport(physical.viewport) # 固定抽屉和金属先画小帧，避免和卡面一起冷编译。
		if not is_inside_tree(): return
		await get_tree().process_frame
		if not is_inside_tree(): return
	cycle.build(rig)
	tree_exiting.connect(cycle.finish_now)
	tree_exiting.connect(inspection.stop)
	inlays.rig=rig
	bench=RiftForgeBench.new()
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	body.add_child(bench)
	bench.build()
	press.build(rig,bench.handle)
	bench.tool_selected.connect(_tool)
	bench.tool_aimed.connect(rig.preview_tool)
	bench.strike.connect(_strike)
	bench.socket_selected.connect(_field)
	bench.decision.connect(_decide)
	bench.flip.connect(physical.flip)
	bench.open_book.connect(physical.open_book)
	physical.held.connect(_held)
	drawer=RiftForgeDrawer.new()
	bench.add_child(drawer)
	drawer.physical=physical
	drawer.inlays=inlays
	drawer.blocked=func() -> bool: return _departing or _mounting_tool or _arranging or machining or is_busy() or not state.data.commerce.pending.is_empty()
	physical.connect("tapped",bench.tap.bind(physical,selection,drawer.blocked))
	RiftForgeBench.place(drawer,Vector2(1108,145),Vector2(276,550))
	drawer.build()
	drawer.item_selected.connect(_select)
	drawer.quality_selected.connect(_tool)
	await _sync(stagger_entry)
	if not is_inside_tree(): return
	# 入房只以小画幅预热近景，预热结束立即归还独立渲染目标。
	if stagger_entry:
		var preview: SubViewport=physical.closeup.prepare_warmup() # 已被真实检视接管时不再抢占其视口。
		if preview==null: return
		var book: RiftPhysicalObject=await _entry_book() # 没有锻星工件时，真实库存书提供首次印面绘制。
		if not is_inside_tree(): return
		if book!=null:
			await physical.prime_viewport(physical.viewport)
			if not is_inside_tree(): return
		await physical.prime_viewport(preview) # 卡面和近景灯影先以小画幅建立。
		if not is_inside_tree(): return
		physical.closeup.blend(.57) # 单独让接影台首次取用木纹和有序覆盖。
		await physical.prime_viewport(preview)
		if not is_inside_tree(): return
		physical.closeup.blend(0.0)
		physical.closeup.finish_warmup(preview.get_instance_id())
		if book!=null:
			for part: MeshInstance3D in book.find_children("*","MeshInstance3D",true,false): # 材质、节点和墨版随样书回收。
				if part.mesh is ArrayMesh and not _entry_book_molds.has(part.mesh):
					_entry_book_molds.append(part.mesh)
			book.hide()
			book.queue_free()
	elif DisplayServer.get_name()!="headless":
		var preview: SubViewport=physical.closeup.prepare_warmup() # 读档直达仍提前编译一次，不保留全尺寸缓冲。
		if preview!=null:
			RenderingServer.frame_post_draw.connect(physical.closeup.finish_warmup.bind(preview.get_instance_id()),CONNECT_ONE_SHOT)
			preview.render_target_update_mode=SubViewport.UPDATE_ONCE

## 默认卡床为空时，遮挡入场期间用一本确有库存的书走过真实的印墨、字形与接影绘制。
## 样书只挂在画外装配的世界内，两个视口预热后释放，不进入可操作工件簿。
func _entry_book() -> RiftPhysicalObject:
	if physical.get_object("forge_main")!=null or state.data.books.is_empty(): return null
	var facts:=RiftPhysicalDescriptor.from_record(state,state.data.books[0],true) # 只准备一本正式库存中的书。
	var current := func() -> bool: return is_inside_tree() and not _departing # 离场时丢弃后台读出的印版。
	var _resources:=await physical.prepare_display(facts,false,current) # 合拢页的纹理保留至装好预热品。
	if not current.call(): return null
	var book:=RiftPhysicalObject.new() # 不注册选物键，正式装台仍由玩家选料决定。
	physical.world.add_child(book)
	book.position=physical.point(Vector2(661,358),2.6)
	book.scale=Vector3.ONE*(260.0/336.0)
	book.configure(facts)
	book.prepare_reading()
	return book

## 返回是否正等待仓储确认；已保存的演出可以安全退出。
func is_busy() -> bool:
	return not waiting.is_empty()
## 已提交离场，停下未装上的选物并保留露在镜头里的最后一帧工位。
func prepare_departure() -> void:
	_departing=true
	_layout_revision+=1
	_tool_revision+=1
	drawer.cancel_refresh()
	inspection.stop()
	cycle.stop_motion()

## [param source] 最新快照，[param accepted] 提交结果，[param message] 错误说明；失败不触发做功。
func receive_state(source: RiftRunState,accepted: bool,message: String="") -> void:
	var action: String=waiting # 正在处理的唯一命令。
	waiting=""
	state=source
	selection.state=source
	if machining and action.is_empty(): return
	if accepted and action in RiftForgeSelection.NAMES:
		if sent_args.has("target"): selection.finished_target=str(sent_args.target)
		if action=="upgrade_book" and int(sent_args.get("donor_book",-1))>=0 and int(sent_args.donor_book)<int(sent_args.book):
			selection.args.book=int(sent_args.book)-1
		if action in ["upgrade_book","upgrade_affix","enchant"]: selection.args.erase("donor_book")
		if action=="enchant": selection.args.erase("book")
		if action=="extract": stock_facts.output=RiftPhysicalDescriptor.from_record(state,state.data.books.back(),true,state.data.books.size()-1)
		if action=="reroll": stock_facts.output=RiftPhysicalDescriptor.from_record(state,state.data.commerce.pending.after,true,"proof")
		_lock()
		cycle.start(action,stock_facts,_data(str(selection.fields()[0])),_finish.bind(RiftForgeReturnNotice.receipt(action,stock_facts,state)))
		return
	if accepted and action in ["accept_reroll","keep_affix"] and is_instance_valid(cycle.stock.plate):
		_lock()
		var main:=physical.get_object("forge_main") # 新样只在真实换上回执后压入镶片。
		var goal: Vector3=main.to_global(main.anchor("affix",int(selection.args.affix))) if action=="accept_reroll" and main!=null else cycle.stock.mouth # 保留则退回收纸口。
		var move:=rig.create_tween() # 场景关闭时随机床销毁。
		physical.wake(.46)
		move.tween_property(cycle.stock.plate,"position",goal,.33).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		move.tween_callback(_finish)
		return
	_sync(true)
	if not accepted and not message.is_empty(): bench.show_status(message)
## 开工瞬间解除检视手势，持久化中的按钮不再提交另一笔。
func _lock() -> void:
	inspection.stop()
	machining=true
	physical.stop_inspect()
	bench.set_locked(true)
	press.release()
	var hints:=RiftAssemblyHover.find_for(self) # 做功时悬停说明不能遮住卡床。
	if hints!=null: hints.suspend(true)
## [param received] 此笔工序实际入库清单。卡离开夹具前保持原输入锁。
func _finish(received:Array[Dictionary]=[]) -> void:
	if _departing: return
	inspection.release_workpiece(rig, _resume_preview.bind(received))

## [param received] 回收件已就位，恢复检视、抽屉及下一笔报价。
func _resume_preview(received: Array[Dictionary]) -> void:
	if _departing: return
	machining=false
	var hints:=RiftAssemblyHover.find_for(self) # 恢复桌面和触摸详情。
	if hints!=null: hints.suspend(false)
	await _sync(true)
	if _departing or not is_inside_tree(): return
	drawer.notice.flash(received)
## [param key] 为界面物料字段，将其真实记录转换为实体资料。
func _data(key: String) -> Dictionary:
	return RiftPhysicalDescriptor.from_record(state,selection.record(key),not key in ["target","material"],selection.args.get(key,""))
## [param stagger] 允许物料匣分帧，[param revision] 在轨道改选后装台的版本，-1 表示权威状态直接接管。
## [param focus_pick] 点选实际物料时，等新工件装台后再接观察机位。
func _sync(stagger: bool=false, revision: int=-1, focus_pick: bool=false) -> void:
	if _departing: return
	_layout_revision+=1
	var layout: int=_layout_revision # 背景图解码期间只交付仍被显示的这一轮。
	var current := func() -> bool: return is_inside_tree() and layout==_layout_revision # 过时的物料批次也停止排队。
	_arranging=stagger
	if revision < 0 and _mounting_tool:
		_tool_revision += 1
		_mounting_tool = false
		_strike_on_mount = false
	var pending: Dictionary=state.data.commerce.pending # 只能从仓储取得付费候选。
	if not pending.is_empty():
		selection.action="reroll"
		selection.args={"target":pending.target,"affix":pending.index}
	selection.normalize()
	var fields: Array[String]=selection.fields() # 同一轮装配和读数复用已校准的实际槽位。
	var key: String=fields[0] # 当前主卡或书。
	var data: Dictionary=_data(key) # 含当前所有真实星级、插槽和词条。
	var identity: String=key+str(selection.args.get(key,"")) # 工件切换时才重设展示角。
	var main: RiftPhysicalObject = physical.get_object("forge_main") # 主台上实际仍由玩家看到的物件。
	var remount: bool = identity != mounted or main == null # 新工件才设回入台角度。
	var patch: bool = remount or main.data.get("signature") != data.get("signature") # 同版不重复合成、换料或提交纹理。
	var resources: RiftPhysicalStage.DisplayBatch # 占住已读取的背版与纸纹，直到真正的工件接管。
	var plate: Texture2D # 与在用印面共享；冷纸版在后台准备。
	if stagger and patch and not data.is_empty():
		resources=await physical.prepare_display(data,false,current)
		if not current.call(): return
		if data.kind!="book":
			plate=await physical.prepare_print_background(data)
			if not current.call(): return
	rig.use_book(data.get("kind","")=="book",260.0/336.0)
	if data.is_empty(): physical.remove_object("forge_main")
	else:
		if remount: physical.stop_inspect()
		if patch: main = physical.set_object("forge_main", data, Vector2(661,358), 260, plate)
		if main.is_book and not _entry_book_molds.is_empty(): _entry_book_molds.clear()
		if remount: inspection.place(rig, main)
		if pending.is_empty(): physical.inspect("forge_main", inspection.hit_region(rig, main))
	resources=null # 场上实体已接手它真正使用的材质。
	mounted=identity
	rig.choose(_head_index(),rig.selected<0)
	if (focus_pick or (revision>=0 and remount)) and main!=null: inspection.focus(rig)
	var details: Array[Dictionary]=[] # 副料的现有详情交给铜签和实体同一个悬停入口。
	for i: int in 2: # 仅展示会装入机器的实体副料；卡上的镶片仍归主卡。
		var id: String="forge_material_%d"%i # 固定物料卡位。
		var field: String=fields[i+1] if i+1<fields.size() else "" # 当前工序使用的固定入料口。
		var facts: Dictionary=_data(field) if not field.is_empty() and pending.is_empty() else {} # 空槽没有虚构书本。
		details.append(facts.get("hover",{}))
		if field=="affix" and not facts.is_empty(): inlays.put(id,Vector2(242+i*167,431),facts,true)
		else: inlays.drop(id)
		if facts.is_empty() or field=="affix": physical.remove_object(id)
		else:
			var inserts: RiftPhysicalStage.DisplayBatch # 侧槽自己的工艺资源持有到实体装上。
			var prepared: Texture2D # 纸卡调用和材料匣相同的房间印版。
			var material: RiftPhysicalObject=physical.get_object(id) # 已摆好的同一份材料不重复准备印版。
			if stagger and (material==null or material.data.get("signature")!=facts.get("signature")):
				await get_tree().process_frame
				if not current.call(): return
				inserts=await physical.prepare_display(facts,false,current)
				if not current.call(): return
				if facts.kind!="book":
					prepared=await physical.prepare_print_background(facts)
					if not current.call(): return
			var center:=Vector2(242+i*167,431) # 炉边入料台面。
			var obj:=physical.set_object(id,facts,center,123,prepared) # 复位上道工序的活动副料。
			if inserts!=null: inserts=null # 副料装台后释放本轮加载引用。
			obj.position=physical.point(center,.13)
			obj.rotation=Vector3(-.31,-.20,-.09)
			obj.set_opening_silent(0)
			obj.show()
	if pending.is_empty(): cycle.stock.clear()
	if not pending.is_empty():
		physical.stop_inspect()
		cycle.stock.restore(RiftPhysicalDescriptor.from_record(state,pending.after,true,"proof"))
	rig.drawer(pending.is_empty(),selection.action in ["upgrade_book","upgrade_affix"])
	bench.refresh(selection)
	press.light()
	if not data.is_empty(): RiftForgeSkin.info(bench.holders[0],data.hover)
	for i: int in details.size(): # 已知实物直接复用背包原本的属性及触发详情。
		var detail: Dictionary=details[i] # 本格词条或素材；空格保留选料提示。
		if not detail.is_empty():
			RiftForgeSkin.info(bench.holders[i+1],detail)
	_arranging=false
	if revision >= 0:
		_mounting_tool = false
		if _strike_on_mount:
			_strike_on_mount = false
			_strike.call_deferred(revision)
	await drawer.refresh(selection,stagger)
	if not current.call(): return
	physical.wake(.12)

## 书本和镶片共用同一淬质机头。
func _head_index() -> int:
	return RiftForgeBench.IDS.find("upgrade_book" if selection.action == "upgrade_affix" else selection.action)

## [param action] 换头时保持合法的同类工件。
func _tool(action: String) -> void:
	if _departing or machining or is_busy() or not state.data.commerce.pending.is_empty() or action==selection.action: return
	physical.director.cancel_tail()
	_layout_revision+=1
	drawer.cancel_refresh()
	_tool_revision += 1
	var revision: int = _tool_revision # 连续经过多把工具时，只为最后一把装台。
	_mounting_tool = true
	_strike_on_mount = false
	selection.action=action
	selection.finished_target=""
	selection.field=str(selection.fields()[0])
	selection.args.erase("donor_book")
	selection.normalize()
	bench.refresh(selection)
	press.light()
	rig.choose(_head_index())
	if not physical.director.is_close: inspection.focus(rig)
	physical.stop_inspect()
	await get_tree().create_timer(.072).timeout # 解扣和点按先到屏幕，迅速改选时不重造中途用不到的工件。
	if not is_inside_tree() or revision != _tool_revision: return
	_sync(true, revision)
## [param key] 工件或料夹，[param index] 实体上直接点中的镶片。只是开匣时保持砧台和纸面不动。
func _field(key: String,index: Variant) -> void:
	if _arranging or _mounting_tool or machining or is_busy() or not state.data.commerce.pending.is_empty() or not key in selection.fields(): return
	var changed: bool=index!=null and index!=selection.args.get(key) # 同一镶片可直接打开其材料候选。
	if selection.field==key and not changed: return
	selection.field=key
	if changed:
		selection.args[key]=index
		_sync(true)
	else:
		bench.focus_field(key)
		drawer.refresh(selection,true)
## [param value] 点击当前物料匣中的真实身份。
func _select(value: Variant) -> void:
	if _arranging or _mounting_tool or machining or is_busy() or not state.data.commerce.pending.is_empty(): return
	if not selection.options(selection.field).any(func(row: Dictionary) -> bool: return row.value==value): return
	if selection.args.get(selection.field)==value: return
	physical.director.cancel_tail()
	selection.args[selection.field]=value
	_sync(true,-1,true)

## [param key] 检视区长按只固定详情，不触发加工。
func _held(key: String) -> void:
	if key=="forge_main" and not machining:
		var hints:=RiftAssemblyHover.find_for(self) # 复用工件铭牌的真实详情。
		if hints!=null: hints.pin(bench.holders[0])

## [param revision] 已预约的工序版本，-1 为实际点击。只投递当前准确报价与已装台的真实材料。
func _strike(revision: int=-1) -> void:
	if _departing or (revision>=0 and revision!=_tool_revision) or (_arranging and not _mounting_tool): return
	if physical.is_grabbing() or machining or is_busy() or not state.data.commerce.pending.is_empty() or not selection.offer().enabled: return
	if revision < 0 and not _strike_on_mount:
		preload("res://scripts/rift/ui/production/rift_commerce_sound.gd").contact(rig.foley, "button", .9)
	if _mounting_tool:
		_strike_on_mount = true
		return
	waiting=selection.action
	sent_args={}
	for key: String in selection.fields(): sent_args[key]=selection.args[key] # 只提交该操作用到的字段。
	stock_facts={"affix":sent_args.get("affix",-1),"returns":[],"donor_slot":1 if waiting=="upgrade_affix" else 0}
	if waiting=="enchant": stock_facts.inlay=_data("book")
	if waiting=="extract": stock_facts.inlay=_data("affix")
	if waiting=="fusion":
		var slots:=state.build.sockets(str(sent_args.material)) # 保留每枚真实待解绑弹药的独立身份和插槽。
		for i: int in slots.size(): # 空插槽不会产生返还实体。
			if not slots[i].is_empty():
				stock_facts.returns.append({"slot":i,"data":RiftPhysicalDescriptor.from_record(state,state.build.inventory.card(slots[i]),false,slots[i])})
	submit(waiting,sent_args.duplicate())
## [param accept] 换上已付费的纸样或保持旧条目，两条路径都不再次收费。
func _decide(accept: bool) -> void:
	if machining or is_busy() or state.data.commerce.pending.is_empty(): return
	waiting="accept_reroll" if accept else "keep_affix"
	submit(waiting)
