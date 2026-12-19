## 事件产生的永久实例改造。只存有限纯数据；静态品种目录始终只读。
extends RefCounted
class_name RiftEventCardMods

const CHAOS: Array = [["pea","fire_pea","ice_pea","melon"],["fire_pea","melon","electric","winter_melon"]]
const PORTABLE: Array[String]=["slow","fire","armor","butter","chain","slime","parasite","sunder","seed","leech","push"]

## 规范化持久数据。空改造与旧卡等价，未知字段一律拒绝。
static func normalize(catalog: RiftBuildCatalog,card: Dictionary,raw: Variant) -> Variant:
	if not raw is Dictionary:
		return null
	var out: Dictionary={}
	var base: bool=card.kind=="base"
	var slots: int=int(card.get("slot_count",0))
	for key: String in raw:
		var value: Variant=raw[key]
		match key:
			"capacity_delta":
				if not _integer(value,-100,100):
					return null
				out[key]=int(value)
			"repeat_slot":
				if not base or slots<2 or not value is Dictionary or value.size()!=2 or not _integer(value.get("slot"),0,slots-1) or not _integer(value.get("count"),3,8) or int(value.count) not in [3,5,8]:
					return null
				out[key]={"slot":int(value.slot),"count":int(value.count)}
			"attack_interval":
				if not base or slots==0 or not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.1 or float(value)>60.0:
					return null
				out[key]=float(value)
			"grafts":
				if base or not value is Array or value.size()>PORTABLE.size():
					return null
				var original: Array=catalog.projectiles[card.definition].get("effects",[])
				var seen: Dictionary={}
				var grafts: Array[Dictionary]=[]
				for item: Variant in value:
					if not item is Dictionary or item.size()!=2 or not catalog.projectiles.has(item.get("definition")):
						return null
					var effects: Array=catalog.projectiles[item.definition].get("effects",[])
					if not _integer(item.get("index"),0,effects.size()-1):
						return null
					var effect: Dictionary=effects[int(item.index)]
					var kind: String=str(effect.kind)
					if not kind in PORTABLE or seen.has(kind) or not RiftAmmoRules.find(original,kind).is_empty():
						return null
					seen[kind]=true
					grafts.append({"definition":str(item.definition),"index":int(item.index)})
				out[key]=grafts
			"chaos":
				if base or not _integer(value,0,CHAOS.size()-1):
					return null
				out[key]=int(value)
			"socket_affixes":
				if not base or slots<1 or not value is Dictionary or value.size()>slots:
					return null
				var marks: Dictionary={}
				for index: Variant in value:
					if not index is String or not index.is_valid_int() or str(int(index))!=index or not _integer(int(index),0,slots-1):
						return null
					var book: Variant=value[index]
					if not catalog.affix_catalog.valid_book(book) or catalog.affix_catalog.resolve([book],"projectile")==null:
						return null
					marks[index]={"id":str(book.id),"quality":int(book.quality)}
				out[key]=marks
			"mirror_root":
				if not value is String or value.length()<2 or not value.substr(1).is_valid_int() or not value.begins_with("B" if base else "P"):
					return null
				out[key]=value
			_:
				return null
	return out

## 将改造投影到独立定义，不改公共 Resource。
static func project(catalog: RiftBuildCatalog,card: Dictionary,data: Dictionary,resolved: Variant=null) -> void:
	var mods: Dictionary=card.get("event_mods",{})
	if card.kind=="base":
		RiftAffixCatalog.Magazine.project_base(data,RiftAffixCatalog.effect_map(resolved) if resolved is Array else book_effects(catalog,card))
	if mods.is_empty():
		return
	data["event_mods"]=mods.duplicate(true)
	if mods.has("attack_interval"):
		data["attack_interval"]=float(mods.attack_interval)
	if card.kind=="projectile":
		data["effects"]=effects(catalog,str(card.definition),mods)

## [param id] 本次真实发射的弹种；嫁接与其固有机制合并，不覆盖已有同种效果。
static func effects(catalog: RiftBuildCatalog,id: String,mods: Dictionary) -> Array:
	var result: Array=catalog.projectiles[id].get("effects",[]).duplicate(true)
	for graft: Dictionary in mods.get("grafts",[]):
		var effect: Dictionary=catalog.projectiles[graft.definition].effects[int(graft.index)]
		if RiftAmmoRules.find(result,str(effect.kind)).is_empty():
			result.append(effect.duplicate(true))
	return result

## 刻印属于物理槽而非卡实例。所有容量与发射读取同一份已解析记录。
static func slot_marks(catalog: RiftBuildCatalog,mods: Dictionary,slot: int) -> Array:
	var book: Dictionary=mods.get("socket_affixes",{}).get(str(slot),{})
	if book.is_empty():
		return []
	var resolved: Variant=catalog.affix_catalog.resolve([book],"projectile")
	return resolved if resolved is Array else []

## 事件、卡面与战斗读取同一份有效书目，不读取玩家文案。
static func book_effects(catalog: RiftBuildCatalog,card: Dictionary) -> Dictionary:
	var records: Variant=catalog.affix_catalog.resolve(card.get("affixes",[]),str(card.get("kind","")),int(card.get("slot_count",0)),str(card.get("fire_strategy","")))
	return RiftAffixCatalog.effect_map(records) if records is Array else {}

## 使用实际基座目录覆盖，否则读取原生组件默认值。原生默认1.5秒，卷心菜场景显式3秒。
static func interval(catalog: RiftBuildCatalog,card: Dictionary) -> float:
	var fixed: float=RiftAffixCatalog.Magazine.fixed_interval(book_effects(catalog,card))
	if fixed>0.0:
		return fixed
	var data: Dictionary=catalog.bases[card.definition]
	return float(card.get("event_mods",{}).get("attack_interval",data.get("attack_interval",3.0 if card.definition=="lob_probe" else 1.5)))

## 所有卡详情与事件回执复用的公开改造摘要。
static func summary(catalog: RiftBuildCatalog,mods: Dictionary,rules: Dictionary={}) -> Array[String]:
	var lines: Array[String]=[]
	if int(mods.get("capacity_delta",0))!=0:
		lines.append("容量 %+d"%int(mods.capacity_delta))
	if mods.has("attack_interval"):
		lines.append(("攻击间隔 %.2f秒"%float(mods.attack_interval))+("（暂不生效）" if RiftAffixCatalog.Magazine.fixed_interval(rules)>0.0 else ""))
	if mods.has("repeat_slot"):
		lines.append(("%d号槽额外取弹 %d次"%[int(mods.repeat_slot.slot)+1,int(mods.repeat_slot.count)])+("（暂不生效）" if RiftAffixCatalog.Magazine.overrides_slots(rules) else ""))
	if mods.has("chaos"):
		var names: PackedStringArray=[]
		for id: String in CHAOS[int(mods.chaos)]:
			names.append(str(catalog.projectiles[id].name))
		lines.append("混沌弹： "+" / ".join(names))
	for graft: Dictionary in mods.get("grafts",[]):
		var effect: Dictionary=catalog.projectiles[graft.definition].effects[int(graft.index)]
		lines.append("嫁接 · %s"%str(catalog.projectiles[graft.definition].name)+" / "+str(effect.kind))
	for slot: String in mods.get("socket_affixes",{}):
		lines.append("%d号槽 · %s"%[int(slot)+1,catalog.affix_catalog.book_label(mods.socket_affixes[slot])])
	if mods.has("mirror_root"):
		lines.append("共享培养 · "+str(mods.mirror_root))
	return lines

static func _integer(value: Variant,lo: int,hi: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and int(value)>=lo and int(value)<=hi
