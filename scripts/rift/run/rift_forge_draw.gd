## 洗炼确定性证明：冻结发行版、原工件和镜像约束，回放不可变随机源验证权重表。
extends RefCounted

const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Ticket=preload("res://scripts/rift/build/rift_book_draw_ticket.gd")
const Migration=preload("res://scripts/rift/run/rift_magazine_migration_plan.gd")
const LEGACY_PROVENANCE:int=2
const FORMAT:int=3

## 最小编译输入；不复制与随机资格无关的血量、星级或局内货币。
static func _card_input(card: Dictionary)->Dictionary:
	if card.is_empty():
		return {}
	return {"kind":card.kind,"slot_count":int(card.get("slot_count",0)),"fire_strategy":str(card.get("fire_strategy","")),"affix_limit":int(card.affix_limit),"affixes":card.affixes.duplicate(true)}

static func _input(state: RiftRunState,target: String,version: int)->Dictionary:
	var linked: Array[Dictionary]=[]
	for card: Dictionary in RiftForgePlan.linked_cards(state,target):
		linked.append(_card_input(card))
	return {"card":_card_input(state.build.inventory.card(target)),"linked":linked,"mask":RiftBookRollPool.context(state.build,version)}

static func freeze(state: RiftRunState,target: String,index: int,version: int=Archive.CURRENT)->Dictionary:
	return _compile(state,_input(state,target,version),index,version)

static func _compile(state: RiftRunState,input: Dictionary,index: int,version: int)->Dictionary:
	var card: Dictionary=input.card
	if not RiftForgePlan.affix_index(card,index):
		return {}
	var catalog: RiftBuildCatalog=Archive.catalog(state,version,true)
	var profile: RiftProgressionProfile=Archive.profile(state,"blacksmith",version,true)
	if catalog==null or profile==null or profile.books==null:
		return {}
	var before: Dictionary=card.affixes[index]
	var tier: int=RiftRarity.tier(catalog.affix_catalog.book_score(str(before.id),before.quality,version))
	if tier<0:
		return {}
	var weights: Array[int]=[0,0,0,0]
	weights[tier]=1
	var source: RiftBookLootProfile=profile.books.with_rarity(weights)
	source.definition_weights={}
	var linked: Array[Dictionary]=[]
	linked.assign(input.linked)
	var pool: RiftBookRollPool=RiftBookRollPool.compile(catalog.affix_catalog,source,str(card.kind),card,index,linked,version)
	var table: Dictionary=pool.frozen_draw(int(input.mask)) if pool!=null else {}
	return {} if table.is_empty() else {"format":FORMAT,"version":version,"source_index":index,"input":input.duplicate(true),"ticket":table}

static func replay(state: RiftRunState,target: String,index: int,attempt: int,draw: Dictionary)->Dictionary:
	# 源索引决定原随机流；迁移后的安装位置不参与随机抽取。
	var source_index: int=int(draw.get("source_index",index))
	var scope: String=RiftRunFlow.action_scope(state,"reroll:%d:%s:%d"%[attempt,target,source_index])
	return Ticket.replay(int(state.data.seed),scope,draw.get("ticket",draw))

## 历史输入先按历史目录合法化，再证明其仅发生了已声明的迁移变化。
static func _normalize_card(raw: Variant,catalog: RiftAffixCatalog,version: int)->Dictionary:
	if not raw is Dictionary or raw.size()!=5 or not raw.get("kind") in ["base","projectile"] or not PlantCardInstance.is_nonnegative_integer(raw.get("slot_count")) or int(raw.slot_count)>RiftBaseTraits.MAX_SLOTS or not raw.get("fire_strategy") is String or not RiftRarity.valid_affix_limit(raw.get("affix_limit")) or not raw.get("affixes") is Array or raw.affixes.size()>int(raw.affix_limit):
		return {}
	if raw.kind=="base" and not RiftFireStrategy.is_valid(raw.fire_strategy):
		return {}
	if raw.kind=="projectile" and (int(raw.slot_count)!=0 or not raw.fire_strategy.is_empty()):
		return {}
	var resolved: Variant=catalog.resolve(raw.affixes,str(raw.kind),int(raw.slot_count),str(raw.fire_strategy),version)
	if resolved==null:
		return {}
	var clean: Array[Dictionary]=[]
	for book: Dictionary in resolved:
		clean.append({"id":book.id,"quality":book.quality})
	return {"kind":raw.kind,"slot_count":int(raw.slot_count),"fire_strategy":raw.fire_strategy,"affix_limit":int(raw.affix_limit),"affixes":clean}

static func _matches_current(state: RiftRunState,old: Dictionary,current: Dictionary,version: int)->bool:
	if old==current:
		return true
	if version!=Archive.BEFORE_CAPABILITY_AUDIT or old.kind!="base":
		return false
	var catalog: RiftAffixCatalog=state.build.catalog.affix_catalog
	var resolved: Variant=catalog.resolve(old.affixes,"base",int(old.slot_count),str(old.fire_strategy),version)
	if resolved==null or catalog.resolve(old.affixes,"base",int(old.slot_count),str(old.fire_strategy))!=null:
		return false
	var plan: Dictionary=Migration.plan(catalog,resolved)
	if plan.is_empty():
		return false
	var projected: Dictionary=old.duplicate(true)
	projected.affixes=plan.keep
	return projected==current

static func _validated_input(state: RiftRunState,target: String,raw: Variant,version: int)->Dictionary:
	if not raw is Dictionary or raw.size()!=3 or not RiftBookRollPool.valid_context(raw.get("mask")) or not raw.get("linked") is Array:
		return {}
	var current: Dictionary=_input(state,target,version)
	if int(raw.mask)!=int(current.mask) or raw.linked.size()!=current.linked.size():
		return {}
	var archived: RiftBuildCatalog=Archive.catalog(state,version,true)
	if archived==null:
		return {}
	var card: Dictionary=_normalize_card(raw.get("card"),archived.affix_catalog,version)
	if card.is_empty() or not _matches_current(state,card,current.card,version):
		return {}
	var linked: Array[Dictionary]=[]
	for index: int in raw.linked.size():
		var member: Dictionary=_normalize_card(raw.linked[index],archived.affix_catalog,version)
		if member.is_empty() or not _matches_current(state,member,current.linked[index],version):
			return {}
		linked.append(member)
	return {"card":card,"linked":linked,"mask":int(raw.mask)}

## 旧格式1/2精确校验后升级；格式3同时验证原抽取身份和现安装身份。
static func _verify(state: RiftRunState,target: String,index: int,draw: Variant,schema: int)->Dictionary:
	if draw==null and schema<RiftRunStorage.ENVELOPE_VERSION:
		return freeze(state,target,index,Archive.version_for_schema(schema))
	if not draw is Dictionary:
		return {}
	if draw.get("format")==Ticket.FORMAT:
		var old: Dictionary=Ticket.canonical(draw)
		if old.is_empty():
			return {}
		for version: int in Archive.versions():
			var candidate: Dictionary=freeze(state,target,index,version)
			if not candidate.is_empty() and candidate.ticket==old:
				return candidate
		return {}
	if not PlantCardInstance.is_positive_integer(draw.get("format")) or not Archive.valid_version(draw.get("version")):
		return {}
	var format: int=int(draw.format)
	var source_index: int=index
	match format:
		LEGACY_PROVENANCE:
			if draw.size()!=4:
				return {}
		FORMAT:
			if draw.size()!=5 or not PlantCardInstance.is_nonnegative_integer(draw.get("source_index")):
				return {}
			source_index=int(draw.source_index)
		_:
			return {}
	var version: int=int(draw.version)
	var input: Dictionary=_validated_input(state,target,draw.get("input"),version)
	if input.is_empty() or not RiftForgePlan.affix_index(input.card,source_index):
		return {}
	# 同一完整书目身份在合法卡片中唯一。旧索引与新索引必须指向同一本原书。
	var current: Dictionary=state.build.inventory.card(target)
	if not RiftForgePlan.affix_index(current,index) or current.affixes[index]!=input.card.affixes[source_index]:
		return {}
	if source_index!=index and version!=Archive.BEFORE_CAPABILITY_AUDIT:
		return {}
	var expected: Dictionary=_compile(state,input,source_index,version)
	return expected if not expected.is_empty() and expected.ticket==Ticket.canonical(draw.get("ticket")) else {}

static func validate(state: RiftRunState,pending: Dictionary,attempt: int,schema: int)->bool:
	var target: String=str(pending.target)
	var card: Dictionary=state.build.inventory.card(target)
	var index: int=int(pending.index)
	if not RiftForgePlan.affix_index(card,index) or card.affixes[index]!=pending.before or pending.before.id==pending.after.id:
		return false
	if RiftCommerceInventory.book_tier(state,pending.before)!=RiftCommerceInventory.book_tier(state,pending.after):
		return false
	var records: Array=card.affixes.duplicate(true)
	records[index]=pending.after
	if not RiftForgePlan.legal_records(state,card,records,target):
		return false
	var draw: Dictionary=_verify(state,target,index,pending.get("draw"),schema)
	if draw.is_empty() or replay(state,target,index,attempt,draw)!=pending.after:
		return false
	pending["draw"]=draw
	return true
