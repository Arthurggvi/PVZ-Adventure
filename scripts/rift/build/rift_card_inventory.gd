## 独立卡实例账本；保存定义 ID、星级、冻结评分、弹槽、策略、附魔上限及词条，不拥有抽取权重或战斗状态。
extends RefCounted
class_name RiftCardInventory

## 静态构筑目录。
var catalog: RiftBuildCatalog
## 本局独立发放种子；不随战斗或换装改变，JSON 精确整数。
var strategy_seed: int
## UID -> 纯数据卡记录。
var _cards: Dictionary = {}
## 单卡已校验词条的派生缓存。
var _resolved: Dictionary = {}
## 下一个基座与弹药序号；消费后不复用身份。
var _next_base: int = 1
var _next_projectile: int = 1

## [param source] 只读静态目录；[param seed_value] 稳定卡牌发放种子。
func _init(source: RiftBuildCatalog, seed_value: int) -> void:
	catalog = source
	strategy_seed = seed_value

## [param uid] 是否存在指定 [param kind] 的实例。
func has_card(uid: String, kind: String) -> bool:
	return _cards.has(uid) and _cards[uid].kind == kind

## [param kind] 的稳定 UID 列表。
func ids(kind: String) -> Array[String]:
	var result: Array[String] = [] # 保持发放顺序。
	for uid: String in _cards:
		if has_card(uid, kind):
			result.append(uid)
	result.sort_custom(func(left: String, right: String) -> bool: return int(left.substr(1)) < int(right.substr(1))) # JSON 键排序不改变 UID 发放顺序。
	return result

## [param uid] 独立实例快照，非法返回空。
func card(uid: String) -> Dictionary:
	return _cards.get(uid, {}).duplicate(true)

## [param uid] 当前真实卡的物种身份，只读、不复制配置。
func definition_id(uid: String) -> String:
	return str(_cards.get(uid,{}).get("definition",""))

## [param uid] 已解析词条的独立副本。
func affixes(uid: String) -> Array:
	return _resolved.get(uid, []).duplicate(true)

## [param uid] 当前有效容量成本；不复制静态目录或已解析词条供频繁候选查询。
func capacity(uid: String) -> int:
	if not _cards.has(uid):
		return 0
	var entry: Dictionary = _cards[uid] # 当前独立卡。
	var table: Dictionary = catalog.bases if entry.kind == "base" else catalog.projectiles # 权威目录。
	return maxi(0,RiftAffixCatalog.capacity_for(_resolved[uid], int(table[entry.definition].capacity))+int(entry.get("event_mods",{}).get("capacity_delta",0)))

## 仅取指定物理槽刻印；未刻印时不复制基座或解析整张卡。
func slot_marks(base: String,slot: int) -> Array:
	if not _cards.has(base):
		return []
	return RiftEventCardMods.slot_marks(catalog,_cards[base].get("event_mods",{}),slot)

## 装入物理槽后的真实容量。虚拟弹不占容量，也不改写弹药自身的属性。
func socket_capacity(base: String,slot: int,ammo: String) -> int:
	if ammo.is_empty() or not _cards.has(ammo):
		return 0
	var marks: Array=slot_marks(base,slot)
	if marks.is_empty():
		return capacity(ammo)
	var entry: Dictionary=_cards[ammo]
	var effective: Array=RiftAffixCatalog.merge_effective(_resolved[ammo],marks)
	return maxi(0,RiftAffixCatalog.capacity_for(effective,int(catalog.projectiles[entry.definition].capacity))+int(entry.get("event_mods",{}).get("capacity_delta",0)))

## 装配容量唯一口径：永久卡词条、真实候选弹槽和原有刻印费用。
## [param replacement] 可选已解析铁匠候选，仅读预览、不修改卡账本。
func loadout_capacity(uid: String, slots: Array, replacement: Variant=null) -> Dictionary:
	var records: Array = _resolved.get(uid,[]) if replacement==null else replacement
	var base_cost: int = capacity(uid)
	if replacement!=null and _cards.has(uid):
		var entry: Dictionary = _cards[uid]
		base_cost=maxi(0,RiftAffixCatalog.capacity_for(records,int(catalog.bases[entry.definition].capacity))+int(entry.get("event_mods",{}).get("capacity_delta",0)))
	var ammo_cost: int = 0
	for index: int in slots.size():
		ammo_cost+=socket_capacity(uid,index,str(slots[index]))
	var discount: int = RiftAffixCatalog.Magazine.discount(RiftAffixCatalog.effect_map(records),slots,base_cost+ammo_cost)
	return {"base":base_cost,"ammo":ammo_cost,"discount":discount,"total":base_cost+ammo_cost-discount,"used":slots.size()-slots.count(""),"slots":slots.size()}

## [param uid] 静态定义副本，附加纯数据实例身份。
func definition(uid: String) -> Dictionary:
	if not _cards.has(uid):
		return {}
	var entry: Dictionary = _cards[uid] # 已校验实例。
	var table: Dictionary = catalog.bases if entry.kind == "base" else catalog.projectiles # 共用定义目录。
	var data: Dictionary = table[entry.definition].duplicate(true) # 纯静态定义副本。
	data["affix_limit"] = int(entry.affix_limit) # 两种卡共用实例上限投影，不写回目录。
	data["score"] = int(entry.score) # 获得时冻结的实际评分。
	if entry.kind == "base":
		data["slots"] = int(entry.slot_count) # 唯一实例槽数投影，不写回目录。
	RiftEventCardMods.project(catalog,entry,data,_resolved[uid])
	return data

## [param pool] 已编译的合法获取候选，[param scope] 固定奖励用途。失败不消耗任何 UID。
func grant_draw(pool: RiftCardRollPool, scope: String) -> String:
	if pool == null or pool.catalog != catalog or _next_base >= PlantCardInstance.MAX_JSON_INTEGER or _next_projectile >= PlantCardInstance.MAX_JSON_INTEGER:
		return ""
	var identity: String = "direct:%d:%d" % [_next_base,_next_projectile] if scope.is_empty() else scope # 显式奖励身份不依赖其他购买顺序。
	var entry: Dictionary = pool.roll(strategy_seed,identity) # 纯预览与实际取得共用同一完整实例生成。
	if entry.is_empty():
		return ""
	return grant_frozen(entry)

## [param entry] 已冻结的合法卡，成功才分配UID，沿用唯一实例校验。
func grant_frozen(entry: Dictionary) -> String:
	if not entry.get("kind") in ["base","projectile"] or _next_base>=PlantCardInstance.MAX_JSON_INTEGER or _next_projectile>=PlantCardInstance.MAX_JSON_INTEGER:
		return ""
	var uid: String = "B%d" % _next_base if entry.kind == "base" else "P%d" % _next_projectile # 待提交的唯一身份。
	if not _install(uid,entry):
		return ""
	if entry.kind == "base":
		_next_base += 1
	else:
		_next_projectile += 1
	return uid

## [param uid] 的星级只在外部房间候选事务中调用。
func set_stars(uid: String, stars: int) -> bool:
	if not has_card(uid, "base") or stars < 0 or stars > PlantCardInstance.MAX_STARS:
		return false
	for other: String in RiftEventMirrors.members(self,uid):
		_cards[other].stars=stars
	return true

## [param uid] 替换整组 [param records]；统一校验数量上限、品质及目标。满额仍可等量洗炼，失败保持原账本。
func replace_affixes(uid: String, records: Array) -> bool:
	if not _cards.has(uid):
		return false
	var checked: Dictionary={}
	for other: String in RiftEventMirrors.members(self,uid):
		var candidate: Dictionary=card(other)
		candidate.affixes=records.duplicate(true)
		var result: Dictionary=RiftCardRecord.resolve(catalog,other,candidate,true)
		if result.is_empty():
			return false
		checked[other]=result
	for other: String in checked:
		_cards[other]=checked[other].card
		_resolved[other]=checked[other].resolved
	return true
## [param uid] 的第 [param index] 个已附魔词条提升一档；固定品质或满级拒绝，不改变占用数量。
func upgrade_affix(uid: String, index: int) -> bool:
	var entry: Dictionary = card(uid) # 独立卡候选。
	if entry.is_empty() or index < 0 or index >= entry.affixes.size():
		return false
	var record: Dictionary = entry.affixes[index] # 只升级指定附魔。
	var next: int = catalog.affix_catalog.next_quality(record.id, record.quality) # 固定及满级均拒绝。
	if next < 0:
		return false
	record.quality = next
	return replace_affixes(uid, entry.affixes)
## [param uid] 消费实例；装配及部署引用由上层先撤销。
func consume(uid: String) -> bool:
	if RiftEventMirrors.locked(self,uid) or not _cards.erase(uid):
		return false
	_resolved.erase(uid)
	return true
## 可精确往返 JSON 的实例账本；不保存派生缓存。
func to_dict() -> Dictionary:
	return {"cards": _cards.duplicate(true), "next_base": _next_base, "next_projectile": _next_projectile, "strategy_seed": strategy_seed}
## [param source] 静态目录；[param raw] 已解析 JSON。拒绝未知、重复、越界身份。
static func decode(source: RiftBuildCatalog,raw: Variant,revision: int=3) -> RiftCardInventory:
	if not raw is Dictionary or not raw.get("cards") is Dictionary:
		return null
	if not PlantCardInstance.is_positive_integer(raw.get("next_base")) or not PlantCardInstance.is_positive_integer(raw.get("next_projectile")):
		return null
	if not PlantCardInstance.is_nonnegative_integer(raw.get("strategy_seed")):
		return null # 旧测试快照不猜测实例策略。
	var inventory := RiftCardInventory.new(source, int(raw.strategy_seed)) # 只发布完整解码候选。
	inventory._next_base = int(raw.next_base)
	inventory._next_projectile = int(raw.next_projectile)
	for uid: Variant in raw.cards: # 校验每个实例及其递增序号。
		if not uid is String or not raw.cards[uid] is Dictionary:
			return null
		if not inventory._install(uid,raw.cards[uid],false,revision):
			return null
		var limit: int = inventory._next_base if uid.begins_with("B") else inventory._next_projectile # 下一 ID 必须大于旧 ID。
		if int(uid.substr(1)) >= limit:
			return null
	return inventory if RiftEventMirrors.valid(inventory) else null
## [param uid]、[param raw]、[param replace] 统一规范化；只有合法记录才发布。
func _install(uid: String,raw: Dictionary,replace: bool=false,revision: int=3) -> bool:
	if _cards.has(uid) != replace:
		return false
	var checked: Dictionary = RiftCardRecord.resolve(catalog,uid,raw,replace,revision) # 同一验证入口覆盖发卡、培养与解码。
	if checked.is_empty():
		return false
	_cards[uid] = checked.card
	_resolved[uid] = checked.resolved
	return true
## [param uid] 本场幸存卡，[param id] 永久词条。推进一次胜利；达到三次消费进度并返回 true。
func advance_progress(uid: String,id: String) -> bool:
	if not _cards.has(uid) or not id in RiftClassicProgress.IDS:
		return false
	var entry: Dictionary=_cards[uid] # 永久卡实例，临时继承不能写入。
	for record: Dictionary in entry.affixes:
		if record.id==id:
			var count: int=int(entry.progress.get(id,0))+1
			if count>=3:
				entry.progress.erase(id)
				return true
			entry.progress[id]=count
			return false
	return false

## [param uid] 射击基座，[param strategy] 合法新发射策略。共用完整实例/词条验证，不改评分或槽位。
func set_strategy(uid: String,strategy: String) -> bool:
	var entry: Dictionary=card(uid)
	if entry.get("kind")!="base" or int(entry.get("slot_count",0))<=0 or not RiftFireStrategy.is_valid(strategy):
		return false
	entry.fire_strategy=strategy
	# 未来共享培养必须在两端都合法，禁止用策略变化使同组词条失配。
	return _install(uid,entry,true)

## 事件永久改造统一入口；只修改实例，不绕过完整记录校验。
func apply_event_mods(uid: String,changes: Dictionary) -> bool:
	var entry: Dictionary=card(uid)
	if entry.is_empty():
		return false
	var mods: Dictionary=entry.get("event_mods",{}).duplicate(true)
	mods.merge(changes,true)
	entry["event_mods"]=mods
	return _install(uid,entry,true)
