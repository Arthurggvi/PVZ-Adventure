## 不可变的发行版抽取数据。持久化随机证明绑定版本；即时掉落仍可查询正式目录。
extends RefCounted

const BEFORE_MAGAZINES: int=1
const BEFORE_CAPABILITY_AUDIT: int=2
const CURRENT: int=3
const CATALOGS: Dictionary={1:"res://resources/rift/archive/draw_v1/catalog.tres",2:"res://resources/rift/archive/draw_v2/catalog.tres",3:"res://resources/rift/archive/draw_v3/catalog.tres"}
const PROFILES: Dictionary={1:"res://resources/rift/archive/draw_v1/progression.tres",2:"res://resources/rift/archive/draw_v2/progression.tres",3:"res://resources/rift/archive/draw_v3/progression.tres"}
const PRICES: Dictionary={1:"res://resources/rift/archive/draw_v3/prices.tres",2:"res://resources/rift/archive/draw_v3/prices.tres",3:"res://resources/rift/archive/draw_v3/prices.tres"}
const LEGACY_SLOTS: Array[int]=[0,0,2,4,6,8,10]
const V2_SLOTS: Array[int]=[0,0,2,4,6]

static func versions()->Array[int]:
	var result:Array[int]=[]
	result.assign(CATALOGS.keys())
	result.sort()
	result.reverse()
	return result

static func version_for_schema(schema: int)->int:
	return BEFORE_MAGAZINES if schema<=2 else BEFORE_CAPABILITY_AUDIT

## 持久化随机来源的版本必须能独立于正式资源的改动复现。
static func valid_version(version: Variant)->bool:
	return PlantCardInstance.is_positive_integer(version) and CATALOGS.has(int(version)) and PROFILES.has(int(version)) and PRICES.has(int(version)) and not slot_points(int(version)).is_empty()

static func catalog(state: RiftRunState,version: int,archived: bool=false)->RiftBuildCatalog:
	if version==CURRENT and not archived:
		return state.rules.build_catalog
	return load(CATALOGS[version]) as RiftBuildCatalog if CATALOGS.has(version) else null

static func profile(state: RiftRunState,source: String,version: int,archived: bool=false)->RiftProgressionProfile:
	if version==CURRENT and not archived:
		return state.progression_profile(source)
	var history: RiftProgressionRules=load(PROFILES[version]) as RiftProgressionRules if PROFILES.has(version) else null
	return history.profile_for(int(state.data.floor),int(state.data.room),int(state.data.level),source) if history!=null else null

## 价格属于抽取版本，而非读档时的经济资源。后续改价须登记新版本。
static func price(version: int,kind: String,tier: int)->int:
	if not valid_version(version):
		return -1
	var policy: RiftEconomyProfile=load(PRICES[version])
	return policy.item_price(kind,tier) if policy!=null else -1

static func slot_points(version: int)->Array[int]:
	var result: Array[int]=[]
	# 旧版评分不可回退到实时评分表；未来新增版本必须显式注册。
	match version:
		1: result.assign(LEGACY_SLOTS)
		2, 3: result.assign(V2_SLOTS)
	return result

## 历史回执的只读身份：不能据此获得或装备任何当前不合法的书。
static func receipt_definition(state: RiftRunState,book: Dictionary)->Dictionary:
	if book.size()!=2:
		return {}
	var live: RiftAffixCatalog=state.rules.build_catalog.affix_catalog
	if live.valid_book(book):
		return live.definition_for(str(book.id))
	for version: int in versions():
		var archived: RiftBuildCatalog=catalog(state,version,true)
		if archived!=null and archived.affix_catalog.valid_book(book,version):
			return archived.affix_catalog.definition_for(str(book.id),version)
	return {}

## Old shelf cards have not been purchased. Retire their last two holes before publishing the current offer.
static func normalize_offer(state: RiftRunState,record: Dictionary)->Dictionary:
	var out: Dictionary=record.duplicate(true)
	if out.get("kind")=="base" and int(out.get("slot_count",0))>RiftBaseTraits.MAX_SLOTS:
		out.slot_count=RiftBaseTraits.MAX_SLOTS
		var data: Dictionary=state.build.catalog.bases.get(out.definition,{})
		if data.is_empty():
			return {}
		out.score=RiftRarity.instance_score(data,int(out.slot_count),int(out.affix_limit))
	return out
