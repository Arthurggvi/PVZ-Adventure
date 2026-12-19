## 已揭晓事件书堆与铁匠共用冻结权重协议；普通批次共享一份表，交换按不放回逐次冻结。
extends RefCounted
const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Ticket=preload("res://scripts/rift/build/rift_book_draw_ticket.gd")
const FORMAT: int=2

static func generate(state: RiftRunState,scope: String,count: int,donor: Dictionary,version: int=Archive.CURRENT,freeze: bool=true)->Dictionary:
	var source: RiftBuildCatalog=Archive.catalog(state,version,freeze)
	var progression: RiftProgressionProfile=Archive.profile(state,"event",version,freeze)
	if source==null or progression==null or progression.books==null or count<1:
		return {}
	var catalog: RiftAffixCatalog=source.affix_catalog
	var profile: RiftBookLootProfile=progression.books
	var exchanging: bool=not donor.is_empty()
	if exchanging:
		# 已支付的历史书目按实际抽取版本校验，不能用当前相容性取消旧选择。
		if donor.size()!=2 or not catalog.valid_book(donor,version):
			return {}
		var tier: int=RiftRarity.tier(catalog.book_score(str(donor.id),donor.quality,version))
		if tier<0:
			return {}
		var weights: Array[int]=[0,0,0,0]
		weights[tier]=1
		profile=profile.with_rarity(weights)
		# 动态复合魔典从不进入自然抽取表；无需向静态权重表注入其身份。
		if catalog.definitions.has(donor.id):
			profile.definition_weights[donor.id]=0
	var items: Array[Dictionary]=[]
	var draws: Array[Dictionary]=[]
	var pool: RiftBookRollPool
	var mask: int=RiftBookRollPool.context(state.build,version)
	for index: int in count:
		if pool==null:
			pool=RiftBookRollPool.compile(catalog,profile,"",{},-1,[],version)
			if pool==null:
				return {}
			if freeze:
				draws.append({"format":FORMAT,"version":version,"mask":mask,"ticket":pool.frozen_draw(mask)})
		var book: Dictionary=pool.roll(int(state.data.seed),scope+":book:"+str(index),mask)
		if book.is_empty():
			return {}
		items.append(book)
		if exchanging:
			profile.definition_weights[book.id]=0
			pool=null
	return {"items":items,"draws":draws}

## 已揭晓结果只接受可由原发行版和本房真实资格精确复现的权重表。
static func restore(state: RiftRunState,scope: String,items: Array,donor: Dictionary,draws: Variant,schema: int)->Variant:
	if draws==null:
		if schema>=RiftRunStorage.ENVELOPE_VERSION:
			return null
		var legacy: Dictionary=generate(state,scope,items.size(),donor,Archive.version_for_schema(schema))
		return legacy.draws if not legacy.is_empty() and legacy.items==items else null
	var exchanging: bool=not donor.is_empty()
	if not draws is Array or draws.size()!=(items.size() if exchanging else 1) or draws.is_empty() or not draws[0] is Dictionary:
		return null
	var versions: Array[int]=[]
	if draws[0].get("format")==FORMAT:
		if not Archive.valid_version(draws[0].get("version")):
			return null
		versions.append(int(draws[0].version))
	elif draws[0].get("format")==Ticket.FORMAT:
		versions=Archive.versions()
	else:
		return null
	for version: int in versions:
		var expected: Dictionary=generate(state,scope,items.size(),donor,version)
		if expected.is_empty() or expected.items!=items or expected.draws.size()!=draws.size():
			continue
		var matches: bool=true
		for index: int in draws.size():
			if not _matches(draws[index],expected.draws[index]):
				matches=false
				break
		if matches:
			return expected.draws
	return null

static func _matches(raw: Variant,expected: Dictionary)->bool:
	if not raw is Dictionary:
		return false
	if raw.get("format")==Ticket.FORMAT:
		return Ticket.canonical(raw)==expected.ticket
	if raw.size()!=4 or raw.get("format")!=FORMAT or not Archive.valid_version(raw.get("version")) or int(raw.version)!=int(expected.version) or not RiftBookRollPool.valid_context(raw.get("mask")) or int(raw.mask)!=int(expected.mask):
		return false
	return Ticket.canonical(raw.get("ticket"))==expected.ticket
