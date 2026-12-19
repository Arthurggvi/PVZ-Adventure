## 单目标事件操作的纯计划：复用库存、原品质门槛、星级及价格协议。
extends RefCounted
class_name RiftEventTarget

## [param state] 当前房间，[param target] 目标类别，[param args] 用户选择；拒绝不存在或不适配的目标。
static func valid(state: RiftRunState,target: String,args: Dictionary) -> bool:
	if RiftEventSelection.supports(target):
		return RiftEventSelection.valid(state,target,args)
	if target=="":
		return true
	if target=="trial":
		return PlantCardInstance.is_nonnegative_integer(args.get("trial")) and int(args.trial)<state.data.get("trials",[]).size() and not RiftEventContracts.suspended(state,int(args.trial))
	if target=="book":
		return RiftCommerceInventory.book_index(state,args.get("book"))
	var uid: String=str(args.get("target","")) # 原实例身份。
	var card: Dictionary=state.build.inventory.card(uid)
	if card.is_empty():
		return false
	match target:
		"card": return true
		"base": return card.kind=="base"
		"bare_projectile": return card.kind=="projectile" and card.affixes.is_empty()
		"fresh_base": return card.kind=="base" and int(card.stars)==0 and card.affixes.is_empty()
		"strategy": return card.kind=="base" and int(card.get("slot_count",0))>0 and RiftFireStrategy.is_valid(args.get("strategy")) and card.fire_strategy!=args.strategy and state.rules.build_catalog.affix_catalog.resolve(card.affixes,"base",int(card.slot_count),str(args.strategy))!=null
		"star": return card.kind=="base" and int(card.stars)<PlantCardInstance.MAX_STARS
		"affix": return RiftForgePlan.affix_index(card,args.get("affix"))
	return false

## [param state] 候选，[param effect] 配置，[param args] 目标，[param scope] 确定用途。只生成冻结计划。
static func prepare(state: RiftRunState,effect: Dictionary,args: Dictionary,scope: String) -> Dictionary:
	var uid: String=str(args.get("target","")) # 目标UID。
	var card: Dictionary=state.build.inventory.card(uid)
	match str(effect.op):
		"consume","sell":
			var value: int=0 # 消耗本身无现金。
			if effect.op=="sell":
				value=RiftCommerceProfile.round_up_five(state.rules.economy.item_price("card",RiftRarity.tier(int(card.score)))*float(effect.percent)/100.0)
			return {"op":"consume","uid":uid,"cash":value,"name":RiftEventDraw.describe_card(state,card)}
		"clone":
			card.stars=0
			card.affixes=[]
			card.progress={}
			return {"op":"grant_cards","items":[card]}
		"replace":
			var definition: String=str(card.definition) if bool(effect.get("same",false)) else ""
			var items: Array=RiftEventDraw.cards(state,scope,str(effect.kind),1,bool(effect.enchant),definition)
			return {"op":"replace","uid":uid,"items":items,"name":RiftEventDraw.describe_card(state,card)} if items.size()==1 else {}
		"star":
			var price: int=state.rules.economy.star_price(int(card.stars))
			if price<0:
				return {}
			return {"op":"star","uid":uid,"stars":int(card.stars)+1,"cash":-RiftCommerceProfile.round_up_five(price*float(effect.percent)/100.0)}
		"strategy":
			return {"op":"strategy","uid":uid,"strategy":str(args.strategy)}
		"quality":
			var mode: String="upgrade_affix" if effect.installed else "upgrade_book"
			var plan: Dictionary=RiftForgePlan.quality_plan(state,mode,uid,card,{"book":args.get("book",-1),"affix":args.get("affix",-1),"donor_book":-1})
			if plan.is_empty():
				return {}
			plan["op"]="quality"
			plan["cash"]=-RiftCommerceProfile.round_up_five(float(plan.cost)*float(effect.percent)/100.0)
			return plan
		"extract":
			var plan: Dictionary=RiftForgePlan.affix_plan(state,"extract",uid,card,args)
			if plan.is_empty():
				return {}
			plan["op"]="extract"
			return plan
	return {}

## [param state] Run候选，[param plan] 已冻结目标操作，[param receipt] 真实结果说明。
static func execute(state: RiftRunState,plan: Dictionary,receipt: Array) -> bool:
	match str(plan.op):
		"consume","replace":
			if not RiftCommerceInventory.consume(state.build,str(plan.uid)):
				return false
			receipt.append("失去："+str(plan.name))
			if plan.op=="replace":
				return RiftEventDraw.grant_cards(state,plan.items,receipt)
		"star":
			if not state.build.inventory.set_stars(str(plan.uid),int(plan.stars)):
				return false
			receipt.append("%s 升至%d星"%[state.build.inventory.definition(str(plan.uid)).name,int(plan.stars)])
		"strategy":
			if not state.build.inventory.set_strategy(str(plan.uid),str(plan.strategy)):
				return false
			receipt.append("发射策略："+RiftFireStrategy.label(str(plan.strategy)))
		"quality":
			var result: Dictionary={} # 真正升级后的书。
			if plan.has("book_index"):
				state.data.books[int(plan.book_index)]=plan.book
				result=plan.book
			else:
				if not state.build.inventory.replace_affixes(str(plan.target),plan.records):
					return false
				receipt.append("已安装词条提升一级品质。")
			if not result.is_empty():
				receipt.append(state.rules.build_catalog.affix_catalog.book_label(result))
		"extract":
			if not state.build.inventory.replace_affixes(str(plan.target),plan.records):
				return false
			state.data.books.append(plan.return_book)
			receipt.append("提取："+state.rules.build_catalog.affix_catalog.book_label(plan.return_book))
		_:
			return false
	return true
