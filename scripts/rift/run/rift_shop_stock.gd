## 房间货架权威：一代只抽一次，已展示和已付订购的商品不随目录更新或读档改变。
extends RefCounted
class_name RiftShopStock

const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const FORMAT: int=2

## [param slot] 实际货位，售出后仍指向购买时的代次。
static func item(state: RiftRunState,slot: int)->Dictionary:
	var kinds: Array[String]=state.rules.commerce.slots(int(state.data.floor))
	if slot<0 or slot>=kinds.size():
		return {}
	var ledger: Dictionary=state.data.commerce
	var generation: int=int(ledger.sold.get(str(slot),ledger.refresh))
	var offers: Array=ledger.get("stock",{}).get(str(generation),{}).get("offers",[])
	if slot>=offers.size():
		return {}
	var result: Dictionary=offers[slot].duplicate(true)
	result["sold"]=ledger.sold.has(str(slot))
	return result

## Generate a complete new shelf before committing the room or charging a refresh.
static func freeze_generation(state: RiftRunState,generation: int,context: int,version: int=Archive.CURRENT,order: Dictionary={})->Dictionary:
	var offers: Array[Dictionary]=[]
	var kinds: Array[String]=state.rules.commerce.slots(int(state.data.floor))
	for slot: int in kinds.size():
		var ordered: bool=int(order.get("generation",-1))==generation and int(order.get("slot",-1))==slot
		var offer: Dictionary=draw(state,kinds[slot],slot,generation,str(order.definition) if ordered else "",int(order.get("version",version)) if ordered else version,context)
		if offer.is_empty():
			return {}
		offers.append(offer)
	return {"format":FORMAT,"version":version,"offers":offers}

## Only previews or generation use live draw inputs. Historical generation explicitly selects archive data.
static func draw(state: RiftRunState,slot_kind: String,slot: int,generation: int,requested: String="",version: int=Archive.CURRENT,context: int=-1)->Dictionary:
	var catalog: RiftBuildCatalog=Archive.catalog(state,version,true)
	var profile: RiftProgressionProfile=Archive.profile(state,"shop",version,true)
	if catalog==null or profile==null:
		return {}
	var scope: String=RiftRunFlow.action_scope(state,"shelf:%d:%d:%s"%[slot,generation,requested])
	var record: Dictionary={}
	var kind: String="book" if slot_kind.begins_with("book_") else "card"
	var tier: int=-1
	if kind=="book":
		var target: String=slot_kind.trim_prefix("book_") if slot_kind!="book_common" else ""
		var books: RiftBookLootProfile=profile.books
		if books==null:
			return {}
		if slot_kind=="book_common":
			books=books.with_rarity([1,0,0,0])
		var pool: RiftBookRollPool=RiftBookRollPool.compile(catalog.affix_catalog,books,target,{},-1,[],version)
		if pool==null:
			return {}
		var mask: int=context if context>=0 else int(state.data.commerce.get("book_context",{}).get(str(generation),RiftBookRollPool.context(state.build,version)))
		record=pool.roll(int(state.data.seed),scope,mask)
		tier=RiftRarity.tier(catalog.affix_catalog.book_score(record.get("id",""),record.get("quality",-1),version))
	else:
		var category: String="base" if slot_kind.begins_with("base") else "projectile"
		if not requested.is_empty() and category!="base":
			return {}
		var loot: RiftLootProfile=profile.loot_for(catalog)
		if slot_kind.ends_with("_enchant"):
			loot=loot.duplicate(true) as RiftLootProfile
			loot.affix_weights[0]=0
		var specs: Array=RiftCardRollPool.catalog_specs(catalog,category) if requested.is_empty() else [{"kind":category,"definition":requested}]
		var pool: RiftCardRollPool=RiftCardRollPool.compile(catalog,loot,specs,Archive.slot_points(version))
		if pool==null:
			return {}
		record=Archive.normalize_offer(state,pool.roll(int(state.data.seed),scope))
		tier=RiftRarity.tier(int(record.get("score",-1)))
	var price: int=Archive.price(version,kind,tier)
	if record.is_empty() or price<=0:
		return {}
	return {"slot":slot,"slot_kind":slot_kind,"kind":kind,"record":record,"price":price}

## 以已存原始结果为事实，精确回放其不可变发行版验证来源；绝不使用现行价格和掉率替换结果。
## 旧格式1只在某个已归档版本能精确复现完整货架时升级格式。
static func validate_generation(state: RiftRunState,raw: Variant,generation: int,context: int,order: Dictionary)->Dictionary:
	if not _normalize_generation(state,raw):
		return {}
	var versions: Array[int]=[]
	if int(raw.format)==FORMAT:
		if not Archive.valid_version(raw.get("version")):
			return {}
		versions.append(int(raw.version))
	else:
		versions=Archive.versions()
	var ordered: bool=int(order.get("generation",-1))==generation
	for version: int in versions:
		var order_versions: Array[int]=[version]
		if ordered:
			if order.has("version"):
				order_versions.assign([int(order.version)])
			else:
				order_versions=Archive.versions()
		for order_version: int in order_versions:
			var proof: Dictionary=order.duplicate(true)
			if ordered:
				proof["version"]=order_version
			var expected: Dictionary=freeze_generation(state,generation,context,version,proof)
			if not expected.is_empty() and _normalize_generation(state,expected) and JSON.stringify(expected.offers,"",true,true)==JSON.stringify(raw.offers,"",true,true):
				if ordered:
					order["version"]=order_version
				return expected
	return {}

## 规范化 JSON 数值及卡片结构；语义有效不代表由该货架真实抽出。
static func _normalize_generation(state: RiftRunState,raw: Variant)->bool:
	var kinds: Array[String]=state.rules.commerce.slots(int(state.data.floor))
	if not raw is Dictionary or not PlantCardInstance.is_positive_integer(raw.get("format")) or not int(raw.format) in [1,FORMAT] or raw.size()!=(3 if int(raw.format)==FORMAT else 2) or not raw.get("offers") is Array or raw.offers.size()!=kinds.size():
		return false
	for slot: int in kinds.size():
		var offer: Variant=raw.offers[slot]
		if not offer is Dictionary or offer.size()!=5 or not PlantCardInstance.is_nonnegative_integer(offer.get("slot")) or int(offer.slot)!=slot or offer.get("slot_kind")!=kinds[slot] or not offer.get("record") is Dictionary or not PlantCardInstance.is_positive_integer(offer.get("price")):
			return false
		var record: Dictionary=offer.record
		var tier: int=-1
		if kinds[slot].begins_with("book_"):
			if offer.get("kind")!="book" or record.size()!=2 or not state.valid_book(record):
				return false
			var target: String=kinds[slot].trim_prefix("book_")
			if target!="common" and state.build.catalog.affix_catalog.resolve([record],target,RiftBaseTraits.MAX_SLOTS if target=="base" else 0)==null:
				return false
			tier=RiftCommerceInventory.book_tier(state,record)
			if target=="common" and tier!=0:
				return false
			offer.record={"id":str(record.id),"quality":int(record.quality)}
		else:
			var category: String="base" if kinds[slot].begins_with("base") else "projectile"
			if offer.get("kind")!="card" or record.get("kind")!=category or (kinds[slot].ends_with("_enchant") and int(record.get("affix_limit",0))<1):
				return false
			var normalized: Dictionary=RiftCardRecord.resolve(state.build.catalog,"B1" if category=="base" else "P1",record,false)
			if normalized.is_empty() or normalized.card.size()!=record.size():
				return false
			for key: String in normalized.card:
				if not record.has(key):
					return false
			offer.record=normalized.card
			tier=RiftRarity.tier(int(record.score))
		offer.slot=slot
		offer.price=int(offer.price)
	return true
