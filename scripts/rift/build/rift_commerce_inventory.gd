## 非战斗交易与原卡实例、装配账本的薄适配；不拥有库存或生成属性。
extends RefCounted
class_name RiftCommerceInventory

## [param build] 候选构筑，[param record] 冻结货架实例；只在成功购买时分配UID。
static func grant(build: RiftBuildState,record: Dictionary) -> String:
	var uid: String=build.inventory.grant_frozen(record)
	if build.inventory.has_card(uid,"base"):
		build.initialize_slots(uid)
	return uid

## [param build] 未部署候选，[param uid] 被出售的独立卡。通过原装配事务解绑。
static func consume(build: RiftBuildState,uid: String) -> bool:
	if not build.formation().is_empty() or RiftEventMirrors.locked(build.inventory,uid):
		return false
	if build.inventory.has_card(uid,"base"):
		return build.consume_base(uid)
	if not build.inventory.has_card(uid,"projectile"):
		return false
	for base: String in build.base_ids():
		var index: int=build.sockets(base).find(uid) # 全局同一弹药仅能装一次。
		if index>=0 and not build.try_equip(base,index,""):
			return false
	return build.inventory.consume(uid)

## [param state] 当前局，[param index] 背包书目索引。
static func book_index(state: RiftRunState,index: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(index) and int(index)<state.data.books.size()

## [param state] 当前局，[param book] 权威书目；返回实际评分品阶。
static func book_tier(state: RiftRunState,book: Dictionary) -> int:
	return RiftRarity.tier(state.rules.build_catalog.affix_catalog.book_score(str(book.id),book.quality))
