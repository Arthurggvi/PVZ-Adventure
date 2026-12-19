## 铁匠执行层；只兑现已校验计划，支付后洗炼候选单独持久化。
extends RefCounted
class_name RiftForgeTransactions

## [param state] Run候选，[param action] 已登记操作，[param args] 用户选择。
static func apply(state: RiftRunState,action: String,args: Dictionary) -> bool:
	var ledger: Dictionary=state.data.commerce
	if not ledger.pending.is_empty():
		return _decide(state,action) # 必须先解决已付款候选。
	var plan: Dictionary=RiftForgePlan.quote(state,action,args)
	if plan.is_empty() or int(state.data.sun)<int(plan.cost):
		return false
	match action:
		"upgrade","fusion":
			if not state.build.inventory.set_stars(plan.target,int(plan.stars)):
				return false
			if not str(plan.donor).is_empty() and not state.build.consume_base(plan.donor):
				return false
			ledger.stars=int(ledger.stars)+1
		"enchant","extract","upgrade_affix":
			if not state.build.inventory.replace_affixes(plan.target,plan.records):
				return false
			if plan.has("return_book"):
				state.data.books.append(plan.return_book)
		"upgrade_book":
			state.data.books[int(plan.book_index)]=plan.book
		"reroll":
			ledger.rerolls=int(ledger.rerolls)+1
			ledger.pending=plan.pending
		_:
			return false
	if int(plan.get("consume_book",-1))>=0:
		state.data.books.remove_at(int(plan.consume_book)) # 先修改目标书，之后删除材料，避免索引错位。
	ledger.used=int(ledger.used)+1
	state.data.sun=int(state.data.sun)-int(plan.cost)
	return true

## [param state] 已付款候选，[param action] 接受或保留；二者都不返还费用或次数。
static func _decide(state: RiftRunState,action: String) -> bool:
	if not action in ["accept_reroll","keep_affix"]:
		return false
	var pending: Dictionary=state.data.commerce.pending
	if action=="accept_reroll":
		var card: Dictionary=state.build.inventory.card(str(pending.target))
		if not RiftForgePlan.affix_index(card,pending.index) or card.affixes[int(pending.index)]!=pending.before:
			return false
		var records: Array=card.affixes.duplicate(true)
		records[int(pending.index)]=pending.after
		if not state.build.inventory.replace_affixes(str(pending.target),records):
			return false
	state.data.commerce.pending={}
	return true
