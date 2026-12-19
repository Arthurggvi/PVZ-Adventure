## 事件取得渠道复用既有稀有度、品种与属性池；只生成冻结记录，选择提交后才分配UID。
extends RefCounted
class_name RiftEventDraw

## [param state] 房间候选，[param scope] 稳定用途，[param kind] 卡类或混合，[param count] 数量，
## [param enchant] 至少一个附魔上限，[param definition] 可选指定品种。
static func cards(state: RiftRunState,scope: String,kind: String,count: int,enchant: bool=false,definition: String="") -> Array[Dictionary]:
	var catalog: RiftBuildCatalog=state.rules.build_catalog
	var loot: RiftLootProfile=state.progression_profile("event").loot_for(catalog)
	if enchant:
		loot=loot.duplicate(true) as RiftLootProfile
		loot.affix_weights[0]=0
	var specs: Array=RiftCardRollPool.catalog_specs(catalog,kind) if definition.is_empty() else [{"kind":kind,"definition":definition}]
	var pool: RiftCardRollPool=RiftCardRollPool.compile(catalog,loot,specs)
	var result: Array[Dictionary]=[]
	if pool==null:
		return result
	for index: int in count:
		var record: Dictionary=pool.roll(int(state.data.seed),scope+":card:"+str(index))
		if record.is_empty():
			return []
		result.append(record)
	return result

## [param state] 房间候选，[param scope] 稳定用途，[param count] 数量，[param donor] 可选同档交换原书。
## 交换时排除旧身份及已选候选身份；不放回身份抽取。普通自然书保持原独立抽取。
static func books(state: RiftRunState,scope: String,count: int,donor: Dictionary={}) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	result.assign(preload("res://scripts/rift/run/events/rift_event_book_batch.gd").generate(state,scope,count,donor,preload("res://scripts/rift/run/rift_draw_archive.gd").CURRENT,false).get("items",[]))
	return result

## [param state] 当前局，[param record] 冻结卡。与商店共用发放身份。
static func grant_card(state: RiftRunState,record: Dictionary) -> String:
	var uid: String=RiftCommerceInventory.grant(state.build,record)
	return "" if uid.is_empty() else describe_card(state,record)

## [param state] 当前局，[param card] 实际冻结卡或库存卡。
static func describe_card(state: RiftRunState,card: Dictionary) -> String:
	var table: Dictionary=state.rules.build_catalog.bases if card.kind=="base" else state.rules.build_catalog.projectiles
	var text: String="%s · %s · 附魔上限%d"%[table[card.definition].name,RiftRarity.label(int(card.score)),int(card.affix_limit)]
	if card.kind=="base":
		text+=" · %d星 · %d槽"%[int(card.stars),int(card.slot_count)]
		if int(card.slot_count)>0:
			text+=" · "+RiftFireStrategy.label(str(card.fire_strategy))
	return text

## [param state] 候选，[param records] 冻结卡，[param receipt] 真实揭晓。
static func grant_cards(state: RiftRunState,records: Array,receipt: Array) -> bool:
	for record: Dictionary in records:
		var label: String=grant_card(state,record)
		if label.is_empty():
			return false
		receipt.append("获得："+label)
	return true

## [param state] 候选，[param records] 已验证书籍，[param receipt] 揭晓。
static func grant_books(state: RiftRunState,records: Array,receipt: Array) -> void:
	for book: Dictionary in records:
		state.data.books.append(book.duplicate(true))
		receipt.append("获得："+state.rules.build_catalog.affix_catalog.book_label(book))
