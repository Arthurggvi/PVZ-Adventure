## 旧内容版本的固定房间动作面板；新商店、铁匠和事件不经过此面板。
extends RiftCommercePanel
class_name RiftLegacyRoomPanel

## 独立目标选择器，仅旧固定加工事务使用。
var _target: OptionButton
var _material: OptionButton
var _book: OptionButton
var _affix: OptionButton

## [param source] 已提交旧内容房间。
func setup(source: RiftRunState) -> void:
	state=source
	var room: Dictionary=state.room_definition() # 权威旧动作目录。
	if str(room.kind) in ["shop","blacksmith"]:
		_target=selector("目标卡","")
		cards(_target)
		_material=selector("融合材料","")
		cards(_material,true)
		_book=selector("附魔书",-1)
		books(_book)
		_affix=selector("洗炼词条",-1)
		_target.item_selected.connect(_refresh_affixes)
	for id: String in room.actions: # 仍由旧价格入口查询。
		var button: Button=action_button("",id,_args)
		RiftShopQuote.refresh(button,state,id,str(_selected(_target,"")))
		if is_instance_valid(_target) and state.rules.actions[id].get("pricing")=="star":
			_target.item_selected.connect(func(_index: int): RiftShopQuote.refresh(button,state,id,str(_selected(_target,""))))

## [param _index] 目标变化，显示真实已装词条。
func _refresh_affixes(_index: int) -> void:
	_affix.clear()
	add_choice(_affix,"未选择",-1)
	var card: Dictionary=state.build.inventory.card(str(_selected(_target,"")))
	var records: Array=card.get("affixes",[])
	for index: int in records.size():
		add_choice(_affix,book_label(records[index]),index)

## 原固定房间只提交目标身份。
func _args() -> Dictionary:
	return {"target":_selected(_target,""),"material":_selected(_material,""),"book":_selected(_book,-1),"affix":_selected(_affix,-1)}

## [param node] 可选下拉框，[param fallback] 无选择的默认身份。
func _selected(node: OptionButton,fallback: Variant) -> Variant:
	return value(node) if is_instance_valid(node) and node.selected>=0 else fallback
