## 铁匠纯报价与加工计划；资格、材料、成本、词条候选在实际扣费之前统一确定。
extends RefCounted
class_name RiftForgePlan

## [param state] 当前局，[param action] 加工身份，[param args] 用户选择的库存身份。
## 返回实际费用与修改计划；非法、无材料或超限返回空，不改变库存。
static func quote(state: RiftRunState,action: String,args: Dictionary) -> Dictionary:
	var ledger: Dictionary=state.data.commerce
	var policy: RiftCommerceProfile=state.rules.commerce
	var limits: Vector2i=policy.forge_limits(int(state.data.floor))
	if not ledger.pending.is_empty() or int(ledger.used)>=limits.x:
		return {}
	var target: String=str(args.get("target",""))
	var card: Dictionary=state.build.inventory.card(target)
	var plan: Dictionary={}
	match action:
		"upgrade","fusion":
			if int(ledger.stars)>=limits.y:
				return {}
			plan=star_plan(state,action,target,card,args)
		"enchant","extract":
			plan=affix_plan(state,action,target,card,args)
		"upgrade_book","upgrade_affix":
			plan=quality_plan(state,action,target,card,args)
		"reroll":
			if not affix_index(card,args.get("affix")):
				return {}
			var index: int=int(args.affix)
			var price: int=policy.reroll_price(RiftCommerceInventory.book_tier(state,card.affixes[index]),int(ledger.rerolls))
			if price<0:
				return {}
			var draw: Dictionary=preload("res://scripts/rift/run/rift_forge_draw.gd").freeze(state,target,index)
			var candidate: Dictionary=preload("res://scripts/rift/run/rift_forge_draw.gd").replay(state,target,index,int(ledger.rerolls),draw)
			if candidate.is_empty():
				return {}
			plan={"cost":price,"pending":{"target":target,"index":index,"before":card.affixes[index].duplicate(true),"after":candidate,"draw":draw}}
		_:
			return {}
	if plan.is_empty() or int(plan.cost)<0:
		return {}
	return plan

## [param state] 当前局，[param action] 升星或融合，[param target] 主卡，[param card] 主卡记录，[param args] 材料选择。
static func star_plan(state: RiftRunState,action: String,target: String,card: Dictionary,args: Dictionary) -> Dictionary:
	if card.get("kind")!="base":
		return {}
	var stars: int=int(card.stars)
	var price: int=state.rules.economy.star_price(stars)
	if price<0:
		return {}
	var donor: String=""
	if action=="fusion":
		donor=str(args.get("material",""))
		var material: Dictionary=state.build.inventory.card(donor)
		if donor==target or RiftEventMirrors.locked(state.build.inventory,donor) or material.get("kind")!="base" or material.definition!=card.definition or int(material.stars)>stars:
			return {}
		price=state.rules.commerce.fusion_price(price,stars,int(material.stars))
	return {"cost":price,"target":target,"stars":stars+1,"donor":donor}

## [param state] 当前局，[param action] 安装/提取，[param target] 卡，[param card] 记录，[param args] 书及词条位置。
static func affix_plan(state: RiftRunState,action: String,target: String,card: Dictionary,args: Dictionary) -> Dictionary:
	if card.is_empty():
		return {}
	var policy: RiftCommerceProfile=state.rules.commerce
	var raw_index: Variant=args.get("affix",-1)
	if action=="extract":
		if not affix_index(card,raw_index):
			return {}
		var records: Array=card.affixes.duplicate(true) # 让交易只交付修改后的独立记录。
		var book: Dictionary=records.pop_at(int(raw_index)) # 实际移出的那一本。
		if not legal_records(state,card,records,target):
			return {}
		return {"cost":policy.extract_prices[RiftCommerceInventory.book_tier(state,book)],"target":target,"records":records,"return_book":book}
	if not RiftCommerceInventory.book_index(state,args.get("book")):
		return {}
	var book: Dictionary=state.data.books[int(args.book)] # 只读当前完整书目。
	var records: Variant=inscription(state,card,book,raw_index,target) # 与铁匠物料筛选共用的实际候选。
	if records==null:
		return {}
	return {"cost":policy.install_prices[RiftCommerceInventory.book_tier(state,book)],"target":target,"records":records,"consume_book":int(args.book)}

## [param state] 当前局，[param card] 工件，[param book] 已校验的书，[param index] 实际槽位或 -1 新增。
## 返回可镶入的独立记录。用于报价前的筛选及最终交易，不使用余额或总加工次数判定相容性。
static func inscription(state: RiftRunState,card: Dictionary,book: Dictionary,index: Variant,target: String="") -> Variant:
	if card.is_empty() or book.is_empty(): return null
	var records: Array=card.affixes.duplicate(true) # 空槽与覆盖都不会改写原卡。
	if index==-1:
		if records.size()>=int(card.affix_limit):
			return null
		records.append(book.duplicate(true))
	elif affix_index(card,index) and records[int(index)]!=book:
		records[int(index)]=book.duplicate(true) # 覆盖不返还旧书。
	else:
		return null
	if not legal_records(state,card,records,target):
		return null
	return records

## [param state] 当前局，[param action] 升背包书/已安装词条，[param target] 卡，[param card] 记录，[param args] 目标及可选材料书。
static func quality_plan(state: RiftRunState,action: String,target: String,card: Dictionary,args: Dictionary) -> Dictionary:
	var index: int=-1
	var book: Dictionary={}
	if action=="upgrade_book":
		if not RiftCommerceInventory.book_index(state,args.get("book")):
			return {}
		index=int(args.book)
		book=state.data.books[index]
	else:
		if not affix_index(card,args.get("affix")):
			return {}
		index=int(args.affix)
		book=card.affixes[index]
	var catalog: RiftAffixCatalog=state.rules.build_catalog.affix_catalog
	var next: int=catalog.next_quality(str(book.id),book.quality)
	if next<0:
		return {}
	var result: Dictionary={"id":str(book.id),"quality":next}
	var donor: Variant=args.get("donor_book",-1)
	if donor!=-1 and (not RiftCommerceInventory.book_index(state,donor) or (action=="upgrade_book" and int(donor)==index) or state.data.books[int(donor)]!=book):
		return {}
	var price: int=state.rules.commerce.quality_price(int(book.quality),int(state.data.floor),RiftCommerceInventory.book_tier(state,book),RiftCommerceInventory.book_tier(state,result),state.rules.economy,donor!=-1)
	if price<0:
		return {}
	var plan: Dictionary={"cost":price,"consume_book":int(donor)}
	if action=="upgrade_book":
		plan["book_index"]=index
		plan["book"]=result
	else:
		var records: Array=card.affixes.duplicate(true)
		records[index]=result
		if not legal_records(state,card,records,target):
			return {}
		plan["target"]=target
		plan["records"]=records
	return plan

## [param state] 当前局，[param target] 目标UID，[param index] 已装词条位置，[param attempt] 0起始本房洗炼序号。
## 只在同品阶的不同合法身份抽取，保留阶段品质先验；不依赖购买或其他操作次数。
static func reroll_candidate(state: RiftRunState,target: String,index: int,attempt: int) -> Dictionary:
	var draws=preload("res://scripts/rift/run/rift_forge_draw.gd")
	return draws.replay(state,target,index,attempt,draws.freeze(state,target,index))

## [param card] 卡记录，[param index] 实际已装词条索引。
static func affix_index(card: Dictionary,index: Variant) -> bool:
	return not card.is_empty() and PlantCardInstance.is_nonnegative_integer(index) and int(index)<card.affixes.size()

## [param state] 当前局，[param card] 目标记录，[param records] 待安装整组。
static func legal_records(state: RiftRunState,card: Dictionary,records: Array,target: String="") -> bool:
	var catalog: RiftAffixCatalog=state.rules.build_catalog.affix_catalog
	if not RiftBookRollPool.records_fit(catalog,card,records):
		return false
	for linked: Dictionary in linked_cards(state,target):
		if not RiftBookRollPool.records_fit(catalog,linked,records):
			return false
	return true

## 同组星级、词条共享；所有真实工件均必须能接受相同记录。
static func linked_cards(state: RiftRunState,target: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if target.is_empty():
		return result
	for uid: String in RiftEventMirrors.members(state.build.inventory,target):
		if uid!=target:
			result.append(state.build.inventory.card(uid))
	return result
