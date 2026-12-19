## 最终构筑估值：原卡评分+星级+已装书；按永久容量和30实体约束精确0-1背包。
extends RefCounted
class_name RiftBuildValuation

## [param build] 最终合法库存与装配，[param profile] 结算政策。返回两倍估值整数，保留半分精度。
static func calculate(build: RiftBuildState,profile: RiftSettlementProfile) -> int:
	var groups: Dictionary={} # 同成本仅需保留价值最高的30个；不会改变最优解。
	var cap: int=build.capacity_limit
	for uid: String in build.base_ids():
		var slots: Array[String]=build.sockets(uid)
		var cost: int=int(build.inventory.loadout_capacity(uid,slots).total)
		var value: int=_value(build,uid,profile)
		for index: int in slots.size():
			var projectile: String=slots[index]
			if not projectile.is_empty():
				value+=_value(build,projectile,profile)
		cost=maxi(1,cost) # 零容量机制不能无限放大结算构筑。
		if cost>cap:
			continue
		var group: Array=groups.get(cost,[])
		group.append(value)
		group.sort()
		if group.size()>profile.unit_limit:
			group.pop_front()
		groups[cost]=group
	var units: Array[Vector2i]=[] # 实际需要参与背包的有限候选。
	var costs: Array[int]=[]
	for cost: int in groups:
		for value: int in groups[cost]:
			units.append(Vector2i(cost,value))
			costs.append(cost)
	if units.is_empty():
		return 0
	costs.sort()
	var bound: int=0 # 容量不超过30个最大单位总成本，防止巨大永久容量导致内存浪费。
	for index: int in mini(profile.unit_limit,costs.size()):
		bound+=costs[costs.size()-1-index]
	cap=mini(cap,bound)
	var count: int=mini(profile.unit_limit,mini(units.size(),cap))
	if cap<=count:
		return _capacity_only(units,cap)
	var rows: Array[PackedInt64Array]=[] # 精确计数、精确容量；-1为不可达。
	for index: int in count+1:
		var row:=PackedInt64Array()
		row.resize(cap+1)
		row.fill(-1)
		if index==0:
			row[0]=0
		rows.append(row)
	var processed: int=0
	var best: int=0
	for unit: Vector2i in units:
		processed+=1
		for size: int in range(mini(count,processed),0,-1):
			var row: PackedInt64Array=rows[size]
			var previous: PackedInt64Array=rows[size-1]
			for weight: int in range(cap,unit.x-1,-1):
				if previous[weight-unit.x]>=0:
					row[weight]=maxi(row[weight],previous[weight-unit.x]+unit.y)
					best=maxi(best,row[weight])
			rows[size]=row
	return best

## [param units] 所有合法组合，[param cap] 容量小于实体上限时无需第二维。
static func _capacity_only(units: Array[Vector2i],cap: int) -> int:
	var values:=PackedInt64Array()
	values.resize(cap+1)
	for unit: Vector2i in units:
		for weight: int in range(cap,unit.x-1,-1):
			values[weight]=maxi(values[weight],values[weight-unit.x]+unit.y)
	return values[cap]

## [param build] 合法库存，[param uid] 独立身份，[param profile] 估值策略。未安装书不参与。
static func _value(build: RiftBuildState,uid: String,profile: RiftSettlementProfile) -> int:
	var card: Dictionary=build.inventory.card(uid)
	var result: int=2*(int(card.score)+int(card.stars)*profile.star_value)
	for book: Dictionary in card.affixes:
		result+=build.catalog.affix_catalog.book_score(str(book.id),book.quality)
	return result
