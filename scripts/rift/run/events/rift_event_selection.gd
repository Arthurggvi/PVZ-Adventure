## 事件目标协议：按公开条件逐步选择纯身份，不抽取分支。
extends RefCounted
class_name RiftEventSelection

const FIELDS: Dictionary={
	"event_gear":["target","slot"],"event_clock":["target","donor"],
	"event_graft":["target","donor","effect"],"event_recycle":["target","donor"],
	"event_chaos":["target"],"event_stake":["stake"],
	"event_nail":["target","affix"],"event_mirror":["target"],
	"event_trial":["trial","second_trial"]
}
const TITLES: Dictionary={"target":"选择改造对象","donor":"选择第二张卡","slot":"选择物理弹槽","effect":"选择移植效果","affix":"选择要移植的词条","stake":"选择赌注","trial":"选择反转试炼","second_trial":"选择第二项试炼"}

static func supports(kind: String) -> bool:
	return FIELDS.has(kind)

## 公开可选身份；条件全部来自当前库存、未改变的卡牌与契约。
static func values(state: RiftRunState,kind: String,field: String,args: Dictionary) -> Array:
	var candidates: Array=_raw_values(state,kind,field,args)
	var depth: int=FIELDS.get(kind,[]).find(field)
	if depth<0 or depth+1>=FIELDS[kind].size():
		return candidates
	var result: Array=[]
	for value: Variant in candidates:
		var next: Dictionary=args.duplicate()
		next[field]=value
		if has_target(state,kind,next,depth+1):
			result.append(value)
	return result

## 未筛选的当前字段候选。递归只调用此入口，避免重复搜索整棵候选树。
static func _raw_values(state: RiftRunState,kind: String,field: String,args: Dictionary) -> Array:
	var result: Array=[]
	var build: RiftBuildState=state.build
	var target: String=str(args.get("target",""))
	var card: Dictionary=build.inventory.card(target)
	match field:
		"stake":
			for amount: int in range(50,351,50):
				if int(state.data.sun)>=amount:
					result.append(amount)
		"slot":
			for index: int in build.sockets(target).size():
				if not build.sockets(target)[index].is_empty():
					result.append(index)
		"effect":
			var donor: Dictionary=build.inventory.card(str(args.get("donor","")))
			if not donor.is_empty() and not card.is_empty():
				var original: Array=build.catalog.projectiles[donor.definition].get("effects",[])
				var installed: Array=build.projectile_definition(target).get("effects",[])
				for index: int in original.size():
					if str(original[index].kind) in RiftEventCardMods.PORTABLE and RiftAmmoRules.find(installed,str(original[index].kind)).is_empty():
						result.append(index)
		"affix":
			for index: int in card.get("affixes",[]).size():
				if build.catalog.affix_catalog.resolve([card.affixes[index]],"projectile")!=null:
					result.append(index)
		"trial","second_trial":
			for index: int in state.data.get("trials",[]).size():
				if index!=int(args.get("trial",-1)) and RiftEventRunPerks.can_reverse(state,index):
					result.append(index)
		"target","donor":
			for uid: String in build.base_ids()+build.projectile_ids():
				if field=="donor" and uid==target or not _card_allowed(state,kind,field,uid,args):
					continue
				result.append(uid)
	return result

static func _card_allowed(state: RiftRunState,kind: String,field: String,uid: String,args: Dictionary) -> bool:
	var build: RiftBuildState=state.build
	var card: Dictionary=build.inventory.card(uid)
	var mods: Dictionary=card.get("event_mods",{})
	if RiftEventMirrors.locked(build.inventory,uid):
		return false
	match kind:
		"event_gear":
			return card.kind=="base" and int(card.slot_count)>=2 and not mods.has("repeat_slot") and not build.needs_ammo(uid) and not RiftAffixCatalog.Magazine.overrides_slots(RiftAffixCatalog.effect_map(build.affixes(uid)))
		"event_clock":
			if card.kind!="base" or int(card.slot_count)<1 or mods.has("attack_interval") or RiftAffixCatalog.Magazine.fixed_interval(RiftAffixCatalog.effect_map(build.affixes(uid)))>0.0:
				return false
			if field=="donor":
				var other: Dictionary=build.inventory.card(str(args.target))
				return not is_equal_approx(RiftEventCardMods.interval(build.catalog,card),RiftEventCardMods.interval(build.catalog,other))
			return true
		"event_graft":
			if card.kind!="projectile" or mods.has("chaos"):
				return false
			if field=="donor":
				var next: Dictionary=args.duplicate()
				next["donor"]=uid
				return not values(state,kind,"effect",next).is_empty()
			return true
		"event_recycle":
			return field=="donor" or build.inventory.capacity(uid)>=2
		"event_chaos":
			var definition: Dictionary=build.catalog.projectiles.get(card.definition,{})
			return card.kind=="projectile" and int(definition.get("capacity",-1))==1 and int(definition.get("damage",-1))==20 and not mods.has("chaos")
		"event_nail":
			return card.kind=="projectile" and not card.affixes.is_empty() and RiftEventRunPerks.free_sockets(build)>=4
		"event_mirror":
			return not mods.has("mirror_root")
	return false

## 逐字段验证：不接受隐藏分支之外的额外参数决定结果。
static func valid(state: RiftRunState,kind: String,args: Dictionary) -> bool:
	if not supports(kind):
		return false
	var picked: Dictionary={}
	for field: String in FIELDS[kind]:
		var value: Variant=args.get(field)
		if value not in _raw_values(state,kind,field,picked):
			return false
		picked[field]=value
	return true

## 仅检查是否存在完整公开目标组合，找到一组即停止，不准备秘密奖励。
static func has_target(state: RiftRunState,kind: String,args: Dictionary={},depth: int=0) -> bool:
	if not supports(kind):
		return kind.is_empty()
	var fields: Array=FIELDS[kind]
	if depth==fields.size():
		return true
	var key: String=fields[depth]
	for value: Variant in _raw_values(state,kind,key,args):
		var next: Dictionary=args.duplicate()
		next[key]=value
		if has_target(state,kind,next,depth+1):
			return true
	return false
