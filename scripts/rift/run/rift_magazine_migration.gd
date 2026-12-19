## v3 -> v4 capability migration. Only records legal under the archived policy may be changed.
## Keep full-magazine mode; return incompatible books once per shared cultivation root.
extends RefCounted

const Archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
const Forge=preload("res://scripts/rift/run/rift_forge_draw.gd")
const REVISION: int=2
const Plan=preload("res://scripts/rift/run/rift_magazine_migration_plan.gd")

static func apply(rules: RiftRunRules,raw: Dictionary)->RiftRunState:
	var history:=RiftRunState.new()
	history.rules=rules
	history.data=raw.duplicate(true)
	history.build=RiftBuildCodec.decode(rules.build_catalog,raw.get("build"),REVISION)
	if history.build==null or not history.build.formation().is_empty() or not raw.get("books") is Array:
		return null
	var catalog: RiftAffixCatalog=rules.build_catalog.affix_catalog
	var candidate: Dictionary=raw.duplicate(true)
	var changed: bool=false
	var returned: Array[Dictionary]=[]
	for uid: String in history.build.base_ids():
		var card: Dictionary=history.build.inventory.card(uid)
		var current: Variant=catalog.resolve(card.affixes,"base",int(card.slot_count),str(card.fire_strategy))
		if current!=null:
			continue
		var previous: Array=history.build.affixes(uid)
		var effects: Dictionary=RiftAffixCatalog.effect_map(previous)
		if not effects.has("mag_full"):
			return null
		var plan: Dictionary=Plan.plan(catalog,previous)
		if plan.is_empty() or catalog.resolve(plan.keep,"base",int(card.slot_count),str(card.fire_strategy))==null:
			return null
		candidate.build.inventory.cards[uid].affixes=plan.keep
		if RiftEventMirrors.root(history.build.inventory,uid)==uid:
			returned.append_array(plan.returned)
		changed=true
	# A compound that is no longer legal is restored as its original constituent books.
	# Preserve existing bag indices for unaffected pending selections.
	for index: int in raw.books.size():
		var item: Variant=raw.books[index]
		if catalog.valid_book(item):
			continue
		if not catalog.valid_book(item,REVISION):
			return null
		var parts: Array[Dictionary]=Plan.parts(item,catalog)
		if parts.size()<2:
			return null
		candidate.books[index]=parts.pop_front()
		returned.append_array(parts)
		changed=true
	candidate.books.append_array(returned)
	var build: RiftBuildState=RiftBuildCodec.decode(rules.build_catalog,candidate.build)
	if build==null:
		return null
	var commerce: Variant=raw.get("commerce",{})
	if not commerce is Dictionary:
		return null
	var pending: Variant=commerce.get("pending",{})
	if not pending is Dictionary:
		return null
	if not pending.is_empty() and commerce.get("kind")=="blacksmith":
		pending=pending.duplicate(true)
		for key: String in ["before","after"]:
			var book: Variant=pending.get(key)
			if not book is Dictionary or book.size()!=2 or not catalog.valid_book(book,REVISION):
				return null
			pending[key]={"id":str(book.id),"quality":int(book.quality)}
		var view:=RiftRunState.new()
		view.rules=rules
		view.data=candidate
		view.build=build
		var verified: Dictionary=_paid_draw(history,pending)
		if verified.is_empty():
			return null
		# 原随机索引已经被 verified 冻结。依原书身份在新合法工件上定位。
		var migrated_card: Dictionary=build.inventory.card(str(pending.target))
		var mapped: int=migrated_card.get("affixes",[]).find(pending.before)
		if mapped>=0:
			pending["index"]=mapped
		if mapped>=0 and _can_accept(view,pending):
			pending["draw"]=verified
			candidate.commerce.pending=pending
		else:
			if not _refund(history,candidate,pending):
				return null
			changed=true
	if not changed:
		return null
	# Full current decoder validates unrelated state and normalizes the original historical commerce generation.
	return RiftRunState.decode(rules,candidate,3)

static func _can_accept(state: RiftRunState,pending: Dictionary)->bool:
	if not pending.get("target") is String or not PlantCardInstance.is_nonnegative_integer(pending.get("index")) or not state.valid_book(pending.get("after")):
		return false
	var card: Dictionary=state.build.inventory.card(pending.target)
	var index: int=int(pending.index)
	if not RiftForgePlan.affix_index(card,index) or card.affixes[index]!=pending.get("before"):
		return false
	var records: Array=card.affixes.duplicate(true)
	records[index]=pending.after
	return RiftForgePlan.legal_records(state,card,records,str(pending.target))

## Only a verified historical paid receipt may be cancelled/refunded. No reroll or replacement is fabricated.
static func _paid_draw(history: RiftRunState,pending: Dictionary)->Dictionary:
	var ledger: Dictionary=history.data.commerce
	if ledger.size()!=5 or pending.size()!=4 or not pending.get("target") is String or not PlantCardInstance.is_nonnegative_integer(pending.get("index")) or not PlantCardInstance.is_positive_integer(ledger.get("rerolls")) or not PlantCardInstance.is_positive_integer(ledger.get("used")) or not PlantCardInstance.is_nonnegative_integer(ledger.get("stars")) or not PlantCardInstance.is_nonnegative_integer(history.data.get("sun")):
		return {}
	if history.data.get("phase")!=RiftRunState.ROOM or history.rules.kind_of(str(history.data.get("selected","")))!="blacksmith":
		return {}
	var limits: Vector2i=history.rules.commerce.forge_limits(int(history.data.floor))
	if int(ledger.rerolls)>history.rules.commerce.reroll_count or int(ledger.used)>limits.x or int(ledger.stars)>limits.y or int(ledger.stars)+int(ledger.rerolls)>int(ledger.used):
		return {}
	var card: Dictionary=history.build.inventory.card(pending.target)
	var index: int=int(pending.index)
	if not RiftForgePlan.affix_index(card,index) or card.affixes[index]!=pending.get("before"):
		return {}
	var draw: Dictionary=Forge.freeze(history,str(pending.target),index,Archive.BEFORE_CAPABILITY_AUDIT)
	if Forge.replay(history,str(pending.target),index,int(ledger.rerolls)-1,draw)!=pending.get("after"):
		return {}
	return draw

## 仅对已由原发行版证明的付费候选退款，不允许二次发放。
static func _refund(history: RiftRunState,candidate: Dictionary,pending: Dictionary)->bool:
	var ledger: Dictionary=history.data.commerce
	var score: int=history.build.catalog.affix_catalog.book_score(str(pending.before.id),pending.before.quality,REVISION)
	var cost: int=history.rules.commerce.reroll_price(RiftRarity.tier(score),int(ledger.rerolls)-1)
	if cost<0 or int(candidate.sun)>PlantCardInstance.MAX_JSON_INTEGER-cost:
		return false
	candidate.sun=int(candidate.sun)+cost
	candidate.commerce.used=int(ledger.used)-1
	candidate.commerce.rerolls=int(ledger.rerolls)-1
	candidate.commerce.pending={}
	return true
