## 卡实例的只读显示投影；名称、属性、稀有度、词条说明均来自权威目录。
extends RefCounted
class_name RiftCardText

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## [param build] 当前构筑，[param record] 已冻结卡牌实例。
static func name_for(build: RiftBuildState,record: Dictionary) -> String:
	var table: Dictionary=build.catalog.bases if record.kind=="base" else build.catalog.projectiles
	return str(table[record.definition].name)

## [param build] 当前构筑，[param record] 卡实例；只给玩家有意义的属性。
static func detail(build: RiftBuildState,record: Dictionary,full: bool=false) -> String:
	var rarity: String=RiftAssemblyTheme.source_rarity(int(record.score))
	var resolved: Variant=build.catalog.affix_catalog.resolve(record.affixes,str(record.kind),int(record.get("slot_count",0)),str(record.get("fire_strategy","")))
	var text: String="%s · 附魔 %d/%d"%[rarity,record.affixes.size(),int(record.affix_limit)]
	if record.kind=="base":
		text+="\n%d 星 · %d 弹槽"%[int(record.stars),int(record.slot_count)]
		if int(record.slot_count)>0:
			var mode: String=RiftAffixCatalog.Magazine.mode_label(RiftAffixCatalog.effect_map(resolved)) if resolved is Array else ""
			text+=" · "+(mode if not mode.is_empty() else RiftFireStrategy.label(str(record.fire_strategy)))
	var table: Dictionary=build.catalog.bases if record.kind=="base" else build.catalog.projectiles
	var definition: Dictionary=table[record.definition].duplicate(true)
	RiftEventCardMods.project(build.catalog,record,definition,resolved)
	var capacity: int=RiftAffixCatalog.capacity_for(resolved,int(definition.capacity)) if resolved is Array else int(definition.capacity)
	capacity=maxi(0,capacity+int(record.get("event_mods",{}).get("capacity_delta",0)))
	if record.kind=="projectile" and not full:
		text+="\n基础伤害 %d · 容量 %d"%[int(definition.damage),capacity]
	for line: String in RiftEventCardMods.summary(build.catalog,record.get("event_mods",{}),RiftAffixCatalog.effect_map(resolved) if resolved is Array else {}):
		text+="\n"+line
	if not full:
		return text
	text+="\n容量 %d"%capacity
	var facts: String=RiftCardFacts.base(definition) if record.kind=="base" else RiftCardFacts.ammo(definition)
	if not facts.is_empty():
		text+="\n"+facts
	var description: PackedStringArray=[] # 只读实际已安装词条。
	for book: Dictionary in record.affixes:
		description.append(_book_identity(build.catalog.affix_catalog,book))
	if not description.is_empty():
		text+="\n"+" · ".join(description)
	return text

## [param state] 当前Run，[param book] 真正书目；品质和说明直接查询目录。
static func book_name(state: RiftRunState,book: Dictionary) -> String:
	return _book_identity(state.rules.build_catalog.affix_catalog,book)

## 玩家看到词条身份、品质档位与稀有度；内部评分从不输出。
static func _book_identity(catalog: RiftAffixCatalog,book: Dictionary,localized: bool = false) -> String:
	var id: String=str(book.id)
	var name: String=str(catalog.definition_for(id).name)
	if localized:
		name = RiftText.affix_name(id, name)
	var score: int = catalog.book_score(id, int(book.quality))
	var tier: String = RiftAssemblyTheme.rarity(score) if localized else RiftAssemblyTheme.source_rarity(score)
	return name+(" "+RiftAssemblyPopover.roman(int(book.quality)) if catalog.quality_count(id)>1 else "")+" · "+tier

## [param state] 当前Run，[param book] 真正书目。
static func book_detail(state: RiftRunState,book: Dictionary) -> String:
	return str(state.rules.build_catalog.affix_catalog.definition_for(book.id).description)

## [param record] 实例；品质色不改变稀有度。
static func accent(record: Dictionary) -> Color:
	return RiftUiStyle.TIER[clampi(RiftRarity.tier(int(record.score)),0,3)]

## [param state] 当前Run，[param book] 真实书籍。
static func book_accent(state: RiftRunState,book: Dictionary) -> Color:
	return RiftUiStyle.TIER[clampi(RiftCommerceInventory.book_tier(state,book),0,3)]

## [param record] UI 实例；不改变原 name_for 的权威源文及收据语义。
static func display_name_for(build: RiftBuildState, record: Dictionary) -> String:
	return RiftText.card_name(str(record.kind), str(record.definition), name_for(build, record))

## [param book] UI 书目，保留实际品质及原格式。
static func display_book_name(state: RiftRunState, book: Dictionary) -> String:
	return _book_identity(state.rules.build_catalog.affix_catalog, book, true)

static func display_book_detail(state: RiftRunState, book: Dictionary) -> String:
	return RiftText.catalog_description(str(book.id), book_detail(state, book))
