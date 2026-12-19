## 稀有度优先的独立书池；同档每个身份只占一次权重。
extends RefCounted
class_name RiftBookRollPool

## 获取配置及档位到身份组。
var _profile: RiftBookLootProfile
var _buckets: Array=[[],[],[],[]]

## 当前库存可构筑的弹槽能力，独立于当前摆阵/装配。
const MULTI_SLOT: int=1
const ORDERED: int=2
const AMMO: int=4
const TWO_AMMO: int=8
const FOUR_SLOTS: int=16
const FOUR_AMMO: int=32
const CONTEXT_MASK: int=MULTI_SLOT|ORDERED|AMMO|TWO_AMMO|FOUR_SLOTS|FOUR_AMMO
const DrawTicket = preload("res://scripts/rift/build/rift_book_draw_ticket.gd")

static func valid_context(value: Variant)->bool:
	return PlantCardInstance.is_nonnegative_integer(value) and (int(value)&~CONTEXT_MASK)==0

static func context(build: RiftBuildState,revision: int=3) -> int:
	var result: int=0
	for uid: String in build.base_ids():
		var card: Dictionary=build.inventory.card(uid)
		var slots: int=int(card.get("slot_count",0))
		if revision>=2 and slots>=4:
			result|=FOUR_SLOTS
		if slots>=2:
			result|=MULTI_SLOT
		if slots>0 and (str(card.get("fire_strategy",""))!=RiftFireStrategy.RANDOM if revision==1 else RiftAffixCatalog.Magazine.ordered(RiftAffixCatalog.effect_map(build.affixes(uid)),str(card.get("fire_strategy","")))):
			result|=ORDERED
	var count: int=build.projectile_ids().size()
	if count>0:
		result|=AMMO
	if count>=2:
		result|=TWO_AMMO
	if revision>=2 and count>=4:
		result|=FOUR_AMMO
	return result

## 无实际构筑上下文时仅进行结构校验；真正获取使用当前能力快照。
static func eligible(id: String,mask: int) -> bool:
	if mask<0:
		return true
	if id=="magazine_max":
		return (mask&FOUR_SLOTS)!=0 and (mask&FOUR_AMMO)!=0
	if id in RiftAffixCatalog.Magazine.BOOKS:
		return (mask&MULTI_SLOT)!=0 and (mask&TWO_AMMO)!=0
	match id:
		"cycle": return (mask&ORDERED)!=0 and (mask&AMMO)!=0
		"blank","slot_rewrite": return (mask&MULTI_SLOT)!=0 and (mask&AMMO)!=0
		"slot_trigger": return (mask&MULTI_SLOT)!=0 and (mask&TWO_AMMO)!=0
	return true

static func eligible_ids(catalog: RiftAffixCatalog,mask: int) -> Array[String]:
	var result: Array[String]=[]
	for id: String in catalog.player_book_ids():
		if eligible(id,mask):
			result.append(id)
	return result

## [param catalog] 书籍定义，[param profile] 独立获取配置。
static func compile(catalog: RiftAffixCatalog,profile: RiftBookLootProfile,target: String="",card: Dictionary={},replace_index: int=-1,linked_cards: Array[Dictionary]=[],revision: int=3) -> RiftBookRollPool:
	if catalog==null or profile==null or not profile.is_valid(catalog) or not target in ["","base","projectile"]:
		return null
	if not card.is_empty() and (replace_index<0 or replace_index>=card.affixes.size()):
		return null
	var pool:=RiftBookRollPool.new()
	pool._profile=profile
	var ids: Array[String]=catalog.player_book_ids()
	ids.sort()
	for id: String in ids:
		var weight: int=int(profile.definition_weights.get(id,100))
		if weight<=0 or (not card.is_empty() and id==card.affixes[replace_index].id):
			continue
		var groups: Array=[[],[],[],[]]
		for quality: int in catalog.quality_count(id):
			var tier: int=RiftRarity.tier(catalog.book_score(id,quality))
			var chance: int=profile.quality_weights[quality] if catalog.quality_count(id)>1 else 1
			if tier>=0 and chance>0 and profile.rarity_weights[tier]>0 and _compatible(catalog,id,quality,target,card,replace_index,linked_cards,revision):
				groups[tier].append({"quality":quality,"weight":chance})
		for tier: int in groups.size():
			if not groups[tier].is_empty():
				pool._buckets[tier].append({"id":id,"weight":weight,"qualities":groups[tier]})
	return pool if pool.weights().max()>0 else null

## 实际可用稀有度权重，空档归一化。
func weights() -> Array[int]:
	var result: Array[int]=[]
	for tier: int in _buckets.size():
		result.append(_profile.rarity_weights[tier] if not _buckets[tier].is_empty() else 0)
	return result

## [param seed_value] Run种子，[param scope] 稳定取得用途。
func roll(seed_value: int,scope: String,mask: int=-1) -> Dictionary:
	var ticket: Dictionary=_draw_table(mask)
	return DrawTicket.draw(seed_value,scope,ticket) if not ticket.is_empty() else {}

## Freeze the actual eligible weighted choices, including their order and quality weights.
func frozen_draw(mask: int=-1) -> Dictionary:
	return _draw_table(mask).duplicate(true)

func _draw_table(mask: int) -> Dictionary:
	var buckets: Array=_buckets
	var chances: Array[int]=weights()
	if mask>=0:
		buckets=[[],[],[],[]]
		for index: int in _buckets.size():
			for candidate: Dictionary in _buckets[index]:
				if eligible(str(candidate.id),mask):
					buckets[index].append(candidate)
			if buckets[index].is_empty():
				chances[index]=0
	if chances.max()<=0:
		return {}
	return {"format":DrawTicket.FORMAT,"weights":chances,"buckets":buckets}

## [param catalog] 权威书目，[param id] 身份，[param quality] 品质，[param target] 理论用途，
## [param card] 实际目标，[param replace_index] 待替换位置；共用原附魔资格。
static func _compatible(catalog: RiftAffixCatalog,id: String,quality: int,target: String,card: Dictionary,replace_index: int,linked_cards: Array[Dictionary],revision: int) -> bool:
	var book: Dictionary={"id":id,"quality":quality}
	if card.is_empty():
		return target.is_empty() or catalog.resolve([book],target,RiftBaseTraits.MAX_SLOTS if target=="base" else 0,"",revision)!=null
	var records: Array=card.affixes.duplicate(true)
	records[replace_index]=book
	if not records_fit(catalog,card,records,revision):
		return false
	for linked: Dictionary in linked_cards:
		if not records_fit(catalog,linked,records,revision):
			return false
	return true

## 原工件与共享培养组统一使用该纯资格检查。
static func records_fit(catalog: RiftAffixCatalog,card: Dictionary,records: Array,revision: int=3) -> bool:
	return not card.is_empty() and records.size()<=int(card.affix_limit) and catalog.resolve(records,str(card.kind),int(card.get("slot_count",0)),str(card.get("fire_strategy","")),revision)!=null
