## 商店开发面板；商品完整属性来自确定货架，交易仍由Run候选提交。
extends RiftCommercePanel
class_name RiftShopPanel

## 实际订单与回收选择器。
var _order_slot: OptionButton
var _order_card: OptionButton
var _sell_card: OptionButton
var _sell_book: OptionButton
## 依目标变化的报价按钮。
var _order_button: Button
var _sell_card_button: Button
var _sell_book_button: Button

## [param source] 当前已提交商店。
func setup(source: RiftRunState) -> void:
	state=source
	var policy: RiftCommerceProfile=state.rules.commerce
	var slots: Array[String]=policy.slots(int(state.data.floor))
	label("货架 · %d件 · 已刷新%d/%d次"%[slots.size(),int(state.data.commerce.refresh),policy.refresh_limit(int(state.data.floor))])
	for slot: int in slots.size():
		var item: Dictionary=RiftShopStock.item(state,slot)
		if item.is_empty():
			label("货架%d不可用"%(slot+1))
			continue
		var detail: String=card_label(item.record) if item.kind=="card" else book_label(item.record)
		var note: String="（可附魔）" if str(item.slot_kind).ends_with("_enchant") else ("（固定普通书）" if item.slot_kind=="book_common" else "")
		var button: Button=action_button("%02d · %s%s · %d阳光%s"%[slot+1,detail,note,int(item.price)," · 已售" if item.sold else ""],"buy",func(): return {"slot":slot})
		button.disabled=bool(item.sold) or int(state.data.sun)<int(item.price)
	var refresh: Dictionary=RiftShopTransactions.quote(state,"refresh")
	var refresh_button: Button=action_button("刷新未售货架 · %d阳光"%policy.refresh_prices[mini(int(state.data.commerce.refresh),policy.refresh_prices.size()-1)],"refresh",func(): return {})
	refresh_button.disabled=refresh.is_empty()
	if int(state.data.floor)>=policy.late_floor and state.data.commerce.order.is_empty():
		label("定向订购 · 先支付%d阳光订购费；实际随机商品另行购买，不可退款。"%policy.order_fee)
		_order_slot=selector("选择未售基座货架",-1)
		for slot: int in slots.size():
			if slots[slot].begins_with("base") and not state.data.commerce.sold.has(str(slot)):
				add_choice(_order_slot,"货架%d"%(slot+1),slot)
		_order_card=selector("选择已持有基座品种","")
		var seen: Dictionary={} # 同物种只展示一个实际已有UID。
		for uid: String in state.build.base_ids():
			var card: Dictionary=state.build.inventory.card(uid)
			if not seen.has(card.definition):
				add_choice(_order_card,str(state.build.inventory.definition(uid).name),uid)
				seen[card.definition]=true
		_order_button=action_button("订购","order",_order_args)
		_order_slot.item_selected.connect(_update)
		_order_card.item_selected.connect(_update)
	_sell_card=selector("回收卡牌（装备解绑；基座附魔不返还）","")
	cards(_sell_card)
	_sell_card_button=action_button("出售卡牌","sell_card",_card_args)
	_sell_book=selector("回收附魔书",-1)
	books(_sell_book)
	_sell_book_button=action_button("出售附魔书","sell_book",_book_args)
	_sell_card.item_selected.connect(_update)
	_sell_book.item_selected.connect(_update)
	_update(0)

## 当前订购身份。
func _order_args() -> Dictionary:
	return {"slot":value(_order_slot),"target":value(_order_card)}

## 当前回收卡身份。
func _card_args() -> Dictionary:
	return {"target":value(_sell_card)}

## 当前回收书身份。
func _book_args() -> Dictionary:
	return {"book":value(_sell_book)}

## [param _index] 选择变化；显示事务实际报价。
func _update(_index: int) -> void:
	if is_instance_valid(_order_button):
		var order: Dictionary=RiftShopTransactions.quote(state,"order",_order_args())
		_order_button.disabled=order.is_empty()
		_order_button.text="订购 · %d阳光"%state.rules.commerce.order_fee
	_update_sale(_sell_card_button,"sell_card",_card_args(),"出售卡牌")
	_update_sale(_sell_book_button,"sell_book",_book_args(),"出售附魔书")

## [param button] 真实按钮，[param action] 回收操作，[param args] 选择，[param caption] 说明。
func _update_sale(button: Button,action: String,args: Dictionary,caption: String) -> void:
	var plan: Dictionary=RiftShopTransactions.quote(state,action,args)
	button.disabled=plan.is_empty()
	button.text=caption if plan.is_empty() else "%s · 获得%d阳光"%[caption,int(plan.delta)]
