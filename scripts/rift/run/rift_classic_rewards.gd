## 房间胜利的经典收益事务；只在原 CAS 候选中修改永久经济及卡成长。
extends RefCounted
class_name RiftClassicRewards

## [param state] 仍是房间开始的合法库存，[param receipt] 实际战斗结算事实。拒绝非法、不存在或重复身份。
static func valid(state: RiftRunState,receipt: Dictionary) -> bool:
	if receipt.is_empty():
		return true # 旧独立测试无此奖励。
	if not receipt.get("survivors") is Array:
		return false
	for key: String in ["bounty","kills","interest_count"]:
		if not PlantCardInstance.is_nonnegative_integer(receipt.get(key)):
			return false
	if int(receipt.interest_count)>state.build.base_ids().size() or float(receipt.bounty)>float(receipt.kills)*5.0:
		return false
	var has_bounty: bool=false
	var has_interest: bool=false
	for uid: String in state.build.base_ids():
		var records: Array=state.build.affixes(uid)
		has_bounty=has_bounty or RiftAffixCatalog.sum_effect(records,"bounty")>0.0
		has_interest=has_interest or RiftAffixCatalog.sum_effect(records,"interest")>0.0
	if (int(receipt.bounty)>0 and not has_bounty) or (int(receipt.interest_count)>0 and not has_interest):
		return false
	var seen: Dictionary={}
	for uid: Variant in receipt.survivors:
		if not uid is String or seen.has(uid) or not state.build.inventory.has_card(uid,"base"):
			return false
		var records: Array=state.build.affixes(uid)
		if RiftAffixCatalog.sum_effect(records,"veteran")<=0.0 and RiftAffixCatalog.sum_effect(records,"treasure")<=0.0:
			return false
		seen[uid]=true
	return true

## [param state] 胜利候选，[param receipt] 已完整校验的真实事实。只提交一次，不改变附魔上限。
static func apply(state: RiftRunState,receipt: Dictionary) -> void:
	if receipt.is_empty():
		return
	var interest: int=mini(50,floori(int(state.data.sun)*0.1))*int(receipt.interest_count)
	state.data.sun=int(state.data.sun)+int(receipt.bounty)+interest
	var catalog: RiftAffixCatalog=state.rules.build_catalog.affix_catalog
	for uid: String in receipt.survivors:
		if state.build.inventory.advance_progress(uid,"classic_veteran"):
			var stars: int=int(state.build.inventory.card(uid).stars)
			state.build.inventory.set_stars(uid,mini(PlantCardInstance.MAX_STARS,stars+1))
		if state.build.inventory.advance_progress(uid,"classic_treasure"):
			var profile: RiftBookLootProfile=state.progression_profile(str(state.room_definition().kind)).books
			var scope: String="classic_treasure:%d:%d:%s"%[int(state.data.floor),int(state.data.room),uid]
			if profile!=null:
				var pool: RiftBookRollPool=RiftBookRollPool.compile(catalog,profile)
				if pool!=null:
					var book: Dictionary=pool.roll(int(state.data.seed),scope,RiftBookRollPool.context(state.build))
					if not book.is_empty():
						state.data.books.append(book)
				continue
			var ids: Array[String]=RiftBookRollPool.eligible_ids(catalog,RiftBookRollPool.context(state.build))
			if ids.is_empty():
				continue
			var rng: RandomNumberGenerator=RiftRandom.stream(int(state.data.seed),"classic_treasure:%d:%d:%s"%[int(state.data.floor),int(state.data.room),uid])
			var id: String=ids[rng.randi_range(0,ids.size()-1)]
			state.data.books.append({"id":id,"quality":rng.randi_range(0,catalog.quality_count(id)-1)})

## [param build] 战前永久账本。保守上界允许吞噬复制遗产/涅槃，不修改实际奖励来源。
static func death_sun_bound(build: RiftBuildState) -> int:
	var maximum: int=0
	var highest: int=0
	var inheritance: bool=false
	var replay: bool=false
	var summons: bool=false
	for uid: String in build.base_ids():
		var records: Array=build.affixes(uid)
		var reward: int=int(RiftAffixCatalog.sum_effect(records,"death_sun"))
		maximum+=reward*(2 if RiftAffixCatalog.sum_effect(records,"revive")>0.0 else 1)
		highest=maxi(highest,reward)
		inheritance=inheritance or RiftAffixCatalog.sum_effect(records,"swallow")>0.0 or RiftAffixCatalog.sum_effect(records,"will_transfer")>0.0
		summons=summons or RiftAffixCatalog.sum_effect(records,"breed")>0.0 or RiftAffixCatalog.sum_effect(records,"reserve")>0.0
		replay=replay or RiftAffixCatalog.sum_effect(records,"death_repeat")>0.0 or RiftAffixCatalog.sum_effect(records,"requiem")>0.0
	var total: int=build.base_ids().size()*(3 if summons else 1) # 上界不改变实际亡语次数；至多每卡两次真实死亡、每次邻接重放、每卡一次安魂。
	return highest*total*(2*(total+1)+1) if replay else (highest*2*total if inheritance or summons else maximum)
