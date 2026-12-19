## 商店候选事务；报价与实际商品使用同一投影。失败由Run仓库丢弃候选。
extends RefCounted
class_name RiftShopTransactions

## 单货位一次购买上限，避免极端余额导致无界发卡。
const MAX_PURCHASE: int=99

## [param state] 已提交快照，[param offer] 本代权威货架商品；余额不足或售出时为0。
static func max_quantity(state: RiftRunState,offer: Dictionary) -> int:
	if offer.is_empty() or bool(offer.get("sold",true)): return 0
	var price: int=int(offer.get("price",0)) # 规则要求正整数单价。
	if price<=0: return 0
	return mini(MAX_PURCHASE,floori(float(state.data.sun)/float(price)))

## [param state] 候选，[param action] 交易，[param args] 货架/库存身份。
static func apply(state: RiftRunState,action: String,args: Dictionary) -> bool:
	var plan: Dictionary=quote(state,action,args)
	if plan.is_empty():
		return false
	var ledger: Dictionary=state.data.commerce
	match action:
		"buy":
			var offer: Dictionary=plan.offer # 本次购买的冻结商品，所有副本属性一致。
			for _copy: int in int(plan.quantity): # 每份卡独立分配UID，书独立复制。
				if offer.kind=="card":
					if RiftCommerceInventory.grant(state.build,offer.record).is_empty():
						return false # Run仓库丢弃整个候选，不会部分成交。
				else:
					state.data.books.append(offer.record.duplicate(true))
			ledger.sold[str(offer.slot)]=int(ledger.refresh) # 同一货位仅能结账一次。
		"refresh":
			ledger.refresh=int(ledger.refresh)+1 # 已售货架保留旧代次。
			var context: int=RiftBookRollPool.context(state.build)
			var shelf: Dictionary=RiftShopStock.freeze_generation(state,int(ledger.refresh),context)
			if shelf.is_empty():
				return false
			ledger.book_context[str(ledger.refresh)]=context
			ledger.stock[str(ledger.refresh)]=shelf
		"order":
			ledger.order=plan.order
			ledger.stock[str(ledger.order.generation)].offers[int(ledger.order.slot)]=plan.ordered_offer
		"sell_card":
			if not RiftCommerceInventory.consume(state.build,str(args.target)):
				return false
		"sell_book":
			state.data.books.remove_at(int(args.book))
		_:
			return false
	state.data.sun=int(state.data.sun)+int(plan.delta)
	return true

## [param state] 当前商店，[param action] 交易，[param args] 目标。返回净货币变化及纯数据计划。
static func quote(state: RiftRunState,action: String,args: Dictionary={}) -> Dictionary:
	var ledger: Dictionary=state.data.commerce
	var policy: RiftCommerceProfile=state.rules.commerce
	var floor_index: int=int(state.data.floor)
	var slots: Array[String]=policy.slots(floor_index)
	var result: Dictionary={}
	var cost: int=0
	match action:
		"buy":
			if not PlantCardInstance.is_nonnegative_integer(args.get("slot")) or int(args.slot)>=slots.size():
				return {}
			var offer: Dictionary=RiftShopStock.item(state,int(args.slot))
			if offer.is_empty() or offer.sold:
				return {}
			var quantity: Variant=args.get("quantity",1) # 旧调用默认单件，不改变既有接口。
			if not PlantCardInstance.is_positive_integer(quantity) or int(quantity)>max_quantity(state,offer):
				return {}
			cost=int(offer.price)*int(quantity)
			result["offer"]=offer
			result["quantity"]=int(quantity)
		"refresh":
			if int(ledger.refresh)>=policy.refresh_limit(floor_index) or ledger.sold.size()>=slots.size():
				return {}
			cost=policy.refresh_prices[int(ledger.refresh)]
		"order":
			if floor_index<policy.late_floor or not ledger.order.is_empty() or not PlantCardInstance.is_nonnegative_integer(args.get("slot")) or not args.get("target") is String:
				return {}
			var slot: int=int(args.slot)
			var card: Dictionary=state.build.inventory.card(args.target)
			if slot>=slots.size() or ledger.sold.has(str(slot)) or not slots[slot].begins_with("base") or card.get("kind")!="base":
				return {}
			var offer: Dictionary=RiftShopStock.draw(state,slots[slot],slot,int(ledger.refresh),str(card.definition))
			if offer.is_empty():
				return {}
			cost=policy.order_fee # 订购费独立，购买货物另付实际售价。
			result["order"]={"slot":slot,"generation":int(ledger.refresh),"definition":card.definition,"version":preload("res://scripts/rift/run/rift_draw_archive.gd").CURRENT}
			result["ordered_offer"]=offer
		"sell_card":
			var card: Dictionary=state.build.inventory.card(str(args.get("target","")))
			if card.is_empty() or RiftEventMirrors.locked(state.build.inventory,str(args.get("target",""))):
				return {}
			cost=-policy.resale(state.rules.economy.item_price("card",RiftRarity.tier(int(card.score))))
		"sell_book":
			if not RiftCommerceInventory.book_index(state,args.get("book")):
				return {}
			var book: Dictionary=state.data.books[int(args.book)]
			cost=-policy.resale(state.rules.economy.item_price("book",RiftCommerceInventory.book_tier(state,book)))
		_:
			return {}
	if int(state.data.sun)<cost or int(state.data.sun)-cost>PlantCardInstance.MAX_JSON_INTEGER:
		return {}
	result["delta"]=-cost
	return result
