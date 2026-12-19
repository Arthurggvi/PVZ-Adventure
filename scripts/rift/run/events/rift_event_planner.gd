## 隐藏选择到实际执行计划；纯预检所有可能分支，避免可支付性依赖秘密随机结果。
extends RefCounted
class_name RiftEventPlanner

## [param state] 当前事件，[param choice] 权威选项，[param args] 所需目标；不会修改Run。
static func eligible(state: RiftRunState,choice: Dictionary,args: Dictionary) -> bool:
	return not prepare_choice(state,choice,args).is_empty()

## [param state] 当前事件，[param choice] 正式行动，[param args] 目标。一次校验所有分支并保留同一事务内已编译的结果。
static func prepare_choice(state: RiftRunState,choice: Dictionary,args: Dictionary) -> Array[Dictionary]:
	var floor_index: int=int(state.data.floor)
	if floor_index<int(choice.min_floor) or (int(choice.max_floor)>0 and floor_index>int(choice.max_floor)) or not RiftEventTarget.valid(state,str(choice.target),args):
		return []
	var plans: Array[Dictionary]=[] # 顺序与本次权威分支下标一致，未确认时仅供可用性判断。
	for index: int in choice.branches.size(): # 最坏分支也必须合法且可支付。
		for effect: Dictionary in choice.branches[index].ops:
			if effect.op=="discount_card" and int(state.data.sun)<_discount_reserve(state,int(effect.percent)):
				return [] # 不通过按钮可用性泄漏本次未知商品的实际品阶。
		var plan: Dictionary=_prepare(state,choice,index,args) # 已检查的冻结计划不用在保存时重新抽取。
		if plan.is_empty():
			return []
		plans.append(plan)
	return plans

## [param state] 当前事件，[param choice] 行动，[param branch_index] 分支，[param args] 目标。
## 计划包含真实冻结奖励；只由事务消费，禁止作为选择前视图返回。
static func _prepare(state: RiftRunState,choice: Dictionary,branch_index: int,args: Dictionary) -> Dictionary:
	var branch: Dictionary=choice.branches[branch_index]
	var actions: Array[Dictionary]=[] # 已编译操作，按照声明顺序结算。
	var balance: int=int(state.data.sun)
	var scope: String=RiftRunFlow.action_scope(state,"event:%s:%s:%d"%[state.data.event.id,choice.id,branch_index])
	for index: int in branch.ops.size():
		var plan: Dictionary=_effect(state,branch.ops[index],args,scope+":"+str(index),str(choice.id))
		if plan.is_empty():
			return {}
		balance+=int(plan.get("cash",0))
		if balance<0 or balance>PlantCardInstance.MAX_JSON_INTEGER:
			return {}
		actions.append(plan)
	return {"actions":actions,"text":branch.text,"branch":branch_index}

## [param state] 房间，[param effect] 机制，[param args] 目标，[param scope] 独立用途，[param choice] 行动身份。
static func _effect(state: RiftRunState,effect: Dictionary,args: Dictionary,scope: String,choice: String) -> Dictionary:
	var floor_index: int=int(state.data.floor)
	var catalog: RiftEventCatalog=state.rules.events
	var ledger: Dictionary=state.data.event_contracts
	if effect.op=="compound":
		return {"op":"compound","count":int(effect.count)} if RiftEventComposite.can_complete(state.rules.build_catalog.affix_catalog,state.data.books,[],int(effect.count)) else {}
	if RiftEventMutations.OPS.has(str(effect.op)):
		return RiftEventMutations.prepare(state,effect,args,choice)
	match str(effect.op):
		"sun":
			return {"op":"cash","cash":catalog.cash(floor_index,int(effect.percent))}
		"cards","discount_card":
			var count: int=int(effect.get("count",1))
			var items: Array=RiftEventDraw.cards(state,scope,str(effect.get("kind","")),count)
			if items.size()!=count:
				return {}
			var price: int=0
			if effect.op=="discount_card":
				price=RiftCommerceProfile.round_up_five(state.rules.economy.item_price("card",RiftRarity.tier(int(items[0].score)))*float(effect.percent)/100.0)
			return {"op":"grant_cards","items":items,"cash":-price}
		"books","pick_books","exchange_books":
			var donor: Dictionary=state.data.books[int(args.book)] if effect.op=="exchange_books" else {}
			var batch: Dictionary=preload("res://scripts/rift/run/events/rift_event_book_batch.gd").generate(state,scope,int(effect.count),donor,preload("res://scripts/rift/run/rift_draw_archive.gd").CURRENT,effect.op!="books")
			var items: Array=batch.get("items",[])
			if items.size()!=int(effect.count):
				return {}
			if effect.op=="books":
				return {"op":"grant_books","items":items}
			return {"op":"pick_books","items":items,"take":int(effect.take),"donor_index":int(args.book) if not donor.is_empty() else -1,"donor":donor,"scope":scope,"draws":batch.draws}
		"pick_stars":
			var count: int=0 # 可获得的真实剩余星级。
			for uid: String in state.build.base_ids():
				count+=PlantCardInstance.MAX_STARS-int(state.build.inventory.card(uid).stars)
			return {"op":"pick_stars","count":int(effect.count)} if count>=int(effect.count) else {}
		"capacity":
			return {"op":"capacity","amount":int(effect.amount)} if state.build.capacity_limit<=PlantCardInstance.MAX_JSON_INTEGER-int(effect.amount) else {}
		"restore":
			var count: int=mini(int(effect.amount),RiftRunRules.INITIAL_LIVES-int(state.data.lives))
			return {"op":"restore","amount":count} if count>0 else {}
		"sacrifice":
			return {"op":"sacrifice","amount":int(effect.amount)} if int(state.data.lives)>int(effect.amount) else {}
		"income":
			return {"op":"income","amount":catalog.cash(floor_index,int(effect.percent)),"left":int(effect.count)}
		"loan":
			if not ledger.loan.is_empty():
				return {}
			return {"op":"loan","cash":catalog.cash(floor_index,int(effect.percent)),"amount":catalog.cash(floor_index,int(effect.payment)),"left":int(effect.count)}
		"suspend":
			return {"op":"suspend","index":int(args.trial),"left":int(effect.count)}
		"puzzle":
			if not RiftEventPuzzle.correct(state,choice):
				return {"op":"wrong"}
			if effect.has("percent"):
				return {"op":"correct","cash":catalog.cash(floor_index,int(effect.percent))}
			var cards: Array=RiftEventDraw.cards(state,scope,"",int(effect.cards))
			var books: Array=RiftEventDraw.books(state,scope,int(effect.books))
			return {"op":"puzzle_rewards","cards":cards,"books":books} if cards.size()==int(effect.cards) and books.size()==int(effect.books) else {}
	return RiftEventTarget.prepare(state,effect,args,scope)

## [param state] 当前进度，[param percent] 折扣比例。按已开放品阶最高可能费用预留，不读取实际隐藏抽取。
static func _discount_reserve(state: RiftRunState,percent: int) -> int:
	var loot: RiftLootProfile=state.progression_profile("event").loot_for(state.rules.build_catalog)
	var maximum: int=0
	for tier: int in loot.rarity_weights.size():
		if loot.rarity_weights[tier]>0:
			maximum=maxi(maximum,state.rules.economy.item_price("card",tier))
	return RiftCommerceProfile.round_up_five(float(maximum)*percent/100.0)
