## 兑现已冻结事件计划并生成真实结果；仅在Run候选事务中运行，不读取界面价格或效果。
extends RefCounted
class_name RiftEventExecution

## [param state] 候选，[param plan] 实际选中计划。先保存叙事，再按顺序产生确切结果。
static func apply(state: RiftRunState,plan: Dictionary) -> bool:
	var event: Dictionary=state.data.event
	event.receipt=[str(plan.text)]
	event.pending={}
	for action: Dictionary in plan.actions:
		var delta: int=int(action.get("cash",0))
		state.data.sun=int(state.data.sun)+delta
		if delta!=0:
			event.receipt.append("阳光 %s%d"%["+" if delta>0 else "",delta])
		if not _apply(state,action,event.receipt):
			return false
	event.stage="result" if event.pending.is_empty() else "followup"
	return true

## [param state] 候选，[param plan] 单个已验证动作，[param receipt] 揭晓文案。
static func _apply(state: RiftRunState,plan: Dictionary,receipt: Array) -> bool:
	var ledger: Dictionary=state.data.event_contracts
	if plan.op=="compound":
		state.data.event.pending={"kind":"compound","count":int(plan.count),"picked":[]}
		receipt.append("选择%d本相容的附魔书。"%int(plan.count))
		return true
	if plan.op=="event_mutation":
		return RiftEventMutations.execute(state,plan,receipt)
	match str(plan.op):
		"cash":
			pass
		"grant_cards":
			return RiftEventDraw.grant_cards(state,plan.items,receipt)
		"grant_books":
			RiftEventDraw.grant_books(state,plan.items,receipt)
		"pick_books":
			if int(plan.donor_index)>=0:
				state.data.books.remove_at(int(plan.donor_index))
				receipt.append("交出："+state.rules.build_catalog.affix_catalog.book_label(plan.donor))
			state.data.event.pending={"kind":"books","items":plan.items,"take":plan.take,"picked":[],"scope":plan.scope,"donor":plan.donor,"draws":plan.draws}
		"pick_stars":
			state.data.event.pending={"kind":"stars","left":plan.count}
		"capacity":
			state.build.capacity_limit+=int(plan.amount)
			receipt.append("永久容量 +%d"%int(plan.amount))
		"restore":
			state.data.lives=int(state.data.lives)+int(plan.amount)
			ledger.restored=int(ledger.restored)+int(plan.amount)
			receipt.append("容错 +%d"%int(plan.amount))
		"sacrifice":
			state.data.lives=int(state.data.lives)-int(plan.amount)
			ledger.spent=int(ledger.spent)+int(plan.amount)
			receipt.append("容错 -%d"%int(plan.amount))
		"income":
			ledger.income.append({"amount":plan.amount,"left":plan.left})
			receipt.append("接下来%d次胜利各额外获得%d阳光。"%[int(plan.left),int(plan.amount)])
		"loan":
			ledger.loan={"amount":plan.amount,"left":plan.left}
			receipt.append("接下来%d次胜利各偿还%d阳光。"%[int(plan.left),int(plan.amount)])
		"suspend":
			ledger.suspended.append({"index":plan.index,"left":plan.left})
			receipt.append("指定试炼在接下来%d场非Boss战中暂停。"%int(plan.left))
		"wrong":
			receipt.clear()
			receipt.append("你没有找到正确的答案。什么也没有发生。")
		"correct":
			receipt.append("你找到了正确的门。")
		"puzzle_rewards":
			receipt.append("箱里果然藏着东西。")
			if not RiftEventDraw.grant_cards(state,plan.cards,receipt):
				return false
			RiftEventDraw.grant_books(state,plan.books,receipt)
		_:
			return RiftEventTarget.execute(state,plan,receipt)
	return true
