## 开发经济房间共用只读控件；所有身份选择和价格查询交给实际事务。
extends VBoxContainer
class_name RiftCommercePanel

## [param action] 稳定操作，[param args] 目标身份。不携带费用或任意奖励。
signal requested(action: String,args: Dictionary)
## 当前已提交快照。
var state: RiftRunState

## [param source] 真实已提交快照；子类构建实际功能区。
func setup(source: RiftRunState) -> void:
	state=source

## [param message] 原生自动换行文本。
func label(message: String) -> void:
	var node:=Label.new() # 不持有任何实际经济状态。
	node.text=message
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(node)

## [param caption] 选择器标题，[param empty] 未选择的身份。
func selector(caption: String,empty: Variant) -> OptionButton:
	label(caption)
	var node:=OptionButton.new()
	add_child(node)
	add_choice(node,"未选择",empty)
	return node

## [param node] 选择器，[param title] 可读标题，[param identity] 原生稳定身份。
func add_choice(node: OptionButton,title: String,identity: Variant) -> void:
	node.add_item(title)
	node.set_item_metadata(node.item_count-1,identity)

## [param node] 选择器；取得真实身份。
func value(node: OptionButton) -> Variant:
	return node.get_item_metadata(node.selected)

## [param caption] 可读操作，[param action] 稳定身份，[param arguments] 只读目标提供器。
func action_button(caption: String,action: String,arguments: Callable) -> Button:
	var node:=Button.new()
	node.text=caption
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.pressed.connect(func(): requested.emit(action,arguments.call()))
	add_child(node)
	return node

## [param card] 实际卡记录（已发放或冻结货架）；完整显示实例属性。
func card_label(card: Dictionary) -> String:
	var table: Dictionary=state.rules.build_catalog.bases if card.kind=="base" else state.rules.build_catalog.projectiles
	var result: String="%s · %s · 附魔上限%d"%[table[card.definition].name,RiftRarity.label(int(card.score)),int(card.affix_limit)]
	if card.kind=="base":
		result+=" · %d星 · %d槽"%[int(card.stars),int(card.slot_count)]
		if int(card.slot_count)>0:
			result+=" · "+RiftFireStrategy.label(str(card.fire_strategy))
	return result

## [param book] 真实书；由权威目录显示名称、品质和稀有度。
func book_label(book: Dictionary) -> String:
	return state.rules.build_catalog.affix_catalog.book_label(book)

## [param node] 选择器，[param bases_only] 只允许基座。
func cards(node: OptionButton,bases_only: bool=false) -> void:
	for kind: String in ["base","projectile"]:
		if bases_only and kind!="base":
			continue
		for uid: String in state.build.inventory.ids(kind):
			add_choice(node,uid+" · "+card_label(state.build.inventory.card(uid)),uid)

## [param node] 选择器；每本独立书使用实际索引。
func books(node: OptionButton) -> void:
	for index: int in state.data.books.size():
		add_choice(node,"%d · %s"%[index+1,book_label(state.data.books[index])],index)
