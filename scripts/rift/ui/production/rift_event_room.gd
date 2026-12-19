## 正式事件仅消费净化公开视图；选择前无结果、概率、金额或候选。
extends RiftRoomView
class_name RiftEventRoom

## 本地化仅用于展示，不改写原始身份及规则。
const EventText = preload("res://scripts/localization/rift_event_text.gd")

## 事件所得的附魔书沿用库存的效果和适用范围。
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")
const EventPicker = preload("res://scripts/rift/ui/production/event/rift_event_picker_v2.gd")

## 根据已保存事件阶段显示行动或揭晓。
func render_room() -> void:
	var view: Dictionary=EventText.view(state)
	if view.stage=="choice":
		_render_choice(view)
		return
	var heading:=HBoxContainer.new()
	body.add_child(heading)
	RiftUiArt.picture(heading,"event",Vector2(54,54))
	RiftUiStyle.label(heading,str(view.name),40,RiftUiStyle.GOLD)
	var receipts: VBoxContainer=RiftUiStyle.scroll(body) # 只展示已揭晓结果。
	for index: int in view.receipt.size():
		var line: String = str(view.receipt[index])
		RiftUiStyle.label(receipts,EventText.receipt_story(str(state.data.event.id), line) if index==0 else line,27)
	if view.stage=="result":
		RiftUiStyle.button(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "继续前进"),func(): submit("continue"))
		return
	var pending: Dictionary=view.pending
	if pending.kind=="books":
		RiftUiStyle.label(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "还可选择 %d 本")%(int(pending.take)-pending.picked.size()),28)
		var row:=HBoxContainer.new() # 事件奖励仍按独立书目选择。
		body.add_child(row)
		RiftAssemblyHover.attach(row)
		for index: int in pending.items.size():
			var book: Dictionary=pending.items[index]
			var card: RiftUiCard=RiftUiCard.create(row,RiftCardText.display_book_name(state,book),"",RiftCardText.book_accent(state,book),Vector2(0,130),submit.bind("pick_book",{"index":index}),not index in pending.picked,"","book") # 沿用原发放操作。
			card.set_item_details(ReadoutData.book(state.rules.build_catalog.affix_catalog,book))
	elif pending.kind=="compound":
		RiftUiStyle.label(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "合并 %d / %d 本")%[pending.picked.size(),int(pending.count)],28)
		for item: Dictionary in EventPicker.compound(state):
			RiftUiStyle.button(body,str(item.title),submit.bind("compound_pick",{"index":item.value}))
	elif pending.kind=="socket_marks":
		RiftUiStyle.label(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "剩余 %d 个刻印槽")%int(pending.left),28)
		var steps: Array=[RiftTargetChoices.step("socket",Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择物理槽"),func(_args: Dictionary): return EventPicker.sockets(state))]
		RiftUiStyle.button(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择弹槽"),func(): choose("pick_socket",steps,func(_args: Dictionary): return {"enabled":true,"text":Global.localization.revision_text("ui.rift.rift_event_room.render_room", "确认刻印。")},Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择弹槽")))
	else:
		RiftUiStyle.label(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "剩余 %d 次强化机会")%int(pending.left))
		var steps: Array=[RiftTargetChoices.step("target",Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择强化对象"),func(_args: Dictionary): return RiftTargetChoices.cards(state,"star"))]
		RiftUiStyle.button(body,Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择植物"),func(): choose("pick_star",steps,func(_args: Dictionary): return {"enabled":true,"text":Global.localization.revision_text("ui.rift.rift_event_room.render_room", "确认培养对象。")},Global.localization.revision_text("ui.rift.rift_event_room.render_room", "选择植物")))

## 事件叙事与选择分离于未来结果，正文超高时只滚动一次。
func _render_choice(view: Dictionary) -> void:
	var row:=HBoxContainer.new()
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",28)
	body.add_child(row)
	var art:=RiftRoomEmblem.new()
	art.custom_minimum_size.x=300
	row.add_child(art)
	art.setup("event",RiftUiStyle.GOLD,260.0)
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(panel)
	var content:=RiftUiStyle.scroll(panel)
	content.alignment=BoxContainer.ALIGNMENT_CENTER
	RiftUiStyle.label(content,str(view.name),40,RiftUiStyle.GOLD)
	RiftUiStyle.label(content,str(view.story).replace("\\n","\n"),29)
	if not str(view.clue).is_empty():
		RiftUiStyle.label(content,str(view.clue),24,Color("c4b08c"))
	for option: Dictionary in view.choices:
		var enabled: bool=not str(option.target).is_empty() or RiftEventFlow.available(state,str(option.id),{})
		var choice:=RiftUiStyle.button(content,str(option.label),_begin.bind(option),enabled)
		choice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

## [param option] 公开行为，目标为空直接提交。
func _begin(option: Dictionary) -> void:
	var action: String=str(option.id)
	var kind: String=str(option.target)
	if kind.is_empty():
		submit(action)
		return
	var steps: Array=[] # 不从事件分支推导任何奖励。
	if RiftEventSelection.supports(kind):
		for key: String in RiftEventSelection.FIELDS[kind]:
			steps.append(RiftTargetChoices.step(key,EventText.selection_title(key),EventPicker.rows.bind(state,kind,key)))
	elif kind=="book":
		steps.append(RiftTargetChoices.step("book",Global.localization.revision_text("ui.rift.rift_event_room._begin", "选择一本书"),func(_args: Dictionary): return RiftTargetChoices.books(state)))
	elif kind=="trial":
		steps.append(RiftTargetChoices.step("trial",Global.localization.revision_text("ui.rift.rift_event_room._begin", "选择一项契约"),_trials))
	else:
		steps.append(RiftTargetChoices.step("target",Global.localization.revision_text("ui.rift.rift_event_room._begin", "选择目标"),func(_args: Dictionary): return RiftTargetChoices.cards(state,kind)))
		if kind=="affix":
			steps.append(RiftTargetChoices.step("affix",Global.localization.revision_text("ui.rift.rift_event_room._begin", "选择刻痕"),func(args: Dictionary): return RiftTargetChoices.affixes(state,str(args.target))))
		if kind=="strategy":
			steps.append(RiftTargetChoices.step("strategy",Global.localization.revision_text("ui.rift.rift_event_room._begin", "选择指针方向"),_strategies))
	choose(action,steps,func(args: Dictionary): return {"enabled":RiftEventFlow.available(state,action,args),"text":str(option.label)},str(option.label))

## [param _args] 无前置目标；只列真实可选历史。
func _trials(_args: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for index: int in state.data.trials.size():
		if RiftEventContracts.suspended(state,index):
			continue
		var trial: Dictionary=state.data.trials[index]
		result.append(RiftTargetChoices.item(index,str(state.rules.cycle.trial_definition(trial.id,int(trial.floor)).label),Global.localization.revision_text("ui.rift.rift_event_room._trials", "第%d层")%int(trial.floor)))
	return result

## [param _args] 已选基座；合法策略最终由原资格判断。
func _strategies(_args: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for id: String in RiftFireStrategy.IDS:
		result.append(RiftTargetChoices.item(id,EventText.strategy_name(id),""))
	return result
