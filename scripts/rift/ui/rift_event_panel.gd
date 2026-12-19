## 玩家事件展示；提交前仅叙事、行为和必要身份，不显示分支、概率、费用或奖励。
extends RiftCommercePanel
class_name RiftEventPanel

## 本地化仅用于展示，不改写原始身份及规则。
const EventText = preload("res://scripts/localization/rift_event_text.gd")

## 选项局部目标选择器及按钮。
var _controls: Array[Dictionary]=[]

## [param source] 已提交Run快照。
func setup(source: RiftRunState) -> void:
	state=source
	var event: Dictionary=EventText.view(state) # UI只持有净化后的公开视图。
	label(str(event.name))
	if event.stage=="choice":
		label(str(event.story).replace("\\n","\n"))
		if not str(event.clue).is_empty():
			label(str(event.clue))
		for choice: Dictionary in event.choices:
			_add_option(choice)
		_refresh(0)
		return
	for line: String in event.receipt:
		label(line)
	if event.stage=="result":
		action_button("继续前进","continue",func(): return {})
		return
	var pending: Dictionary=event.pending
	if pending.kind=="books":
		label("还可以带走%d本书。"%(int(pending.take)-pending.picked.size()))
		for index: int in pending.items.size():
			var button: Button=action_button(book_label(pending.items[index]),"pick_book",func(): return {"index":index})
			button.disabled=index in pending.picked
	else:
		label("剩余%d次强化机会。"%int(pending.left))
		for uid: String in state.build.base_ids():
			if RiftEventTarget.valid(state,"star",{"target":uid}):
				action_button(uid+" · "+card_label(state.build.inventory.card(uid)),"pick_star",func(): return {"target":uid})

## [param choice] 公开动作及目标类别。
func _add_option(choice: Dictionary) -> void:
	var controls: Dictionary={}
	var target: String=str(choice.target)
	if target=="book":
		controls["book"]=selector("选择一本书",-1)
		books(controls.book)
	elif target=="trial":
		controls["trial"]=selector("选择一项契约",-1)
		for index: int in state.data.trials.size():
			if RiftEventContracts.suspended(state,index):
				continue
			var record: Dictionary=state.data.trials[index]
			add_choice(controls.trial,"第%d层 · %s"%[int(record.floor),state.rules.cycle.trial_definition(record.id,int(record.floor)).label],index)
	elif not target.is_empty():
		controls["target"]=selector("选择目标","")
		for kind: String in ["base","projectile"]:
			for uid: String in state.build.inventory.ids(kind):
				var card: Dictionary=state.build.inventory.card(uid)
				if target in ["base","star","fresh_base","strategy"] and kind!="base":
					continue
				if target=="bare_projectile" and kind!="projectile":
					continue
				add_choice(controls.target,uid+" · "+card_label(card),uid)
		if target=="affix":
			controls["affix"]=selector("选择一项刻痕",-1)
			controls.target.item_selected.connect(func(_index: int): _affixes(controls))
		if target=="strategy":
			controls["strategy"]=selector("选择指针方向","")
			for id: String in RiftFireStrategy.IDS:
				add_choice(controls.strategy,RiftFireStrategy.label(id),id)
	var button: Button=action_button(str(choice.label),str(choice.id),func(): return _args(controls))
	_controls.append({"id":choice.id,"button":button,"fields":controls})
	for node: OptionButton in controls.values():
		node.item_selected.connect(_refresh)

## [param controls] 真实目标及已装词条。
func _affixes(controls: Dictionary) -> void:
	var node: OptionButton=controls.affix
	node.clear()
	add_choice(node,"未选择",-1)
	var card: Dictionary=state.build.inventory.card(str(value(controls.target)))
	for index: int in card.get("affixes",[]).size():
		add_choice(node,book_label(card.affixes[index]),index)
	node.select(0)
	_refresh(0)

## [param controls] 本选择器组合；只传递身份。
func _args(controls: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for key: String in controls:
		result[key]=value(controls[key])
	return result

## [param _index] 任意目标变化；不可用只禁用，不披露具体隐藏结果。
func _refresh(_index: int) -> void:
	for record: Dictionary in _controls:
		record.button.disabled=not RiftEventFlow.available(state,str(record.id),_args(record.fields))
