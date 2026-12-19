## 商店、铁匠、事件和成长共用候选事务；房间权限决定可执行动作。
extends RefCounted
class_name RiftRoomTransactions

## [param kind] 房间类型；[param action] 配置动作，非法权限不进入经济事务。
static func action_allowed(kind: String, action: Variant) -> bool:
	if not action is Dictionary or not action.get("label") is String or not PlantCardInstance.is_nonnegative_integer(action.get("cost", 0)):
		return false
	var op: String = str(action.get("op", "")) # 操作身份而不是界面按钮文本。
	if action.has("pricing") and (kind!="shop" or not action.pricing in ["card","book","star"] or (op!="upgrade" if action.pricing=="star" else op!="reward")):
		return false
	match kind:
		"shop":
			return op in ["reward", "upgrade"]
		"blacksmith":
			return op in ["enchant", "reroll", "fusion", "upgrade", "upgrade_affix", "upgrade_book"]
		"event", "level":
			return op == "reward" and int(action.get("cost", 0)) == 0
	return false

## [param state] 未提交候选；[param kind] 当前真实房间权限；[param action] 配置；[param args] 仅目标选择。
## 费用从配置读取，界面不能传入价格或任意奖励。
static func apply(state: RiftRunState, kind: String, action: Dictionary, args: Dictionary, scope: String) -> bool:
	if not action_allowed(kind, action):
		return false
	var cost: int=quote(state,kind,action,args,scope) # 权威确定报价。
	if cost<0:
		return false
	if int(state.data.sun) < cost:
		return false
	var target: String = str(args.get("target", "")) # 目标必须是库存 UID。
	var accepted: bool = false # 所有副作用只发生于独立候选。
	match str(action.op):
		"reward":
			accepted = action.get("effects") is Array and RiftRewardBundle.apply(state, action.effects, scope, kind)
		"upgrade":
			accepted = _upgrade(state, target, int(action.get("stars", 1)))
		"enchant":
			accepted = _enchant(state, target, args.get("book", -1))
		"reroll":
			accepted = _reroll(state, target, args.get("affix", -1), action.get("pool", []), scope)
		"fusion":
			accepted = _fusion(state, target, str(args.get("material", "")), action)
		"upgrade_affix":
			accepted = PlantCardInstance.is_nonnegative_integer(args.get("affix")) and state.build.inventory.upgrade_affix(target, int(args.affix))
		"upgrade_book":
			accepted = _upgrade_book(state, args.get("book"))
	if not accepted or state.build.used_capacity() > state.build.capacity_limit:
		return false
	state.data.sun = int(state.data.sun) - cost
	return true

## [param target] 基座 UID；[param increment] 配置的升星量。
static func _upgrade(state: RiftRunState, target: String, increment: int) -> bool:
	var card: Dictionary = state.build.inventory.card(target) # 独立基座身份及星级。
	return not card.is_empty() and card.kind == "base" and increment > 0 and state.build.inventory.set_stars(target, int(card.stars) + increment)

## [param index] 当前书目索引；附魔仅允许铁匠调用，库存统一限制实例上限，成功才消费一本。
static func _enchant(state: RiftRunState, target: String, index: Variant) -> bool:
	if not PlantCardInstance.is_nonnegative_integer(index) or int(index) >= state.data.books.size():
		return false
	var card: Dictionary = state.build.inventory.card(target) # 拒绝空目标及不适用词条。
	if card.is_empty():
		return false
	var records: Array = card.affixes # 候选记录副本。
	records.append(state.data.books[int(index)].duplicate(true))
	if not state.build.inventory.replace_affixes(target, records):
		return false
	state.data.books.remove_at(int(index))
	return true

## [param index] 待洗炼槽；[param pool] 配置允许的书目池；[param scope] 本房间动作独立随机。满附魔卡允许等量替换，不改变上限。
static func _reroll(state: RiftRunState, target: String, index: Variant, pool: Array, scope: String) -> bool:
	var card: Dictionary = state.build.inventory.card(target) # 已存在卡的词条快照。
	if card.is_empty() or not PlantCardInstance.is_nonnegative_integer(index) or int(index) >= card.affixes.size():
		return false
	var candidates: Array = [] # 过滤相同结果与不兼容词条，不消耗失败随机。
	for book: Variant in pool: # 只从配置池选择。
		if not state.valid_book(book) or book == card.affixes[int(index)]:
			continue
		var profile: RiftBookLootProfile=state.progression_profile("blacksmith").books # 洗炼也是获取新词条，不绕过未开放稀有度。
		if profile!=null and profile.rarity_weights[RiftRarity.tier(state.rules.build_catalog.affix_catalog.book_score(book.id,book.quality))]<=0:
			continue
		var next: Array = card.affixes.duplicate(true) # 不改变其余词条。
		next[int(index)] = book
		if state.rules.build_catalog.affix_catalog.resolve(next, card.kind, int(state.build.inventory.definition(target).get("slots", 0)), str(card.get("fire_strategy", ""))) != null:
			candidates.append(next)
	if candidates.is_empty():
		return false
	var rng: RandomNumberGenerator = RiftRandom.stream(int(state.data.seed), scope + ":" + target + ":" + str(index)) # 固定结果可重读。
	return state.build.inventory.replace_affixes(target, candidates[rng.randi_range(0, candidates.size() - 1)])

## [param index] 背包书目，固定或满品质时不消耗费用。正式升级费用由房间配置提供。
static func _upgrade_book(state: RiftRunState, index: Variant) -> bool:
	if not PlantCardInstance.is_nonnegative_integer(index) or int(index) >= state.data.books.size():
		return false
	var book: Dictionary = state.data.books[int(index)] # 仅升级实际持有书。
	var next: int = state.rules.build_catalog.affix_catalog.next_quality(book.id, book.quality) # 不重抽、不越级。
	if next < 0:
		return false
	book.quality = next
	return true

## [param target] 保留的基座；[param material] 独立被消费基座；[param action] 配置的融合要求。
static func _fusion(state: RiftRunState, target: String, material: String, action: Dictionary) -> bool:
	if target == material or not state.build.inventory.has_card(target, "base") or not state.build.inventory.has_card(material, "base"):
		return false
	var main: Dictionary = state.build.inventory.card(target) # 保留身份与词条。
	var donor: Dictionary = state.build.inventory.card(material) # 独立材料。
	if bool(action.get("same_definition", false)) and main.definition != donor.definition:
		return false
	if bool(action.get("same_stars", false)) and int(main.stars) != int(donor.stars):
		return false
	if not _upgrade(state, target, int(action.get("stars", 1))):
		return false
	return state.build.consume_base(material) # 装配解除，未消费的弹药仍在库存。

## [param state] 候选，[param kind] 房间权限，[param action] 动作，[param args] 目标，[param scope] 固定用途。
## 返回实际报价；非法或无可用结果为-1。
static func quote(state: RiftRunState,kind: String,action: Dictionary,args: Dictionary,scope: String) -> int:
	if not action.has("pricing"):
		return int(action.get("cost",0))
	var pricing: RiftEconomyProfile=state.rules.economy
	if pricing==null:
		return -1
	if action.pricing=="star":
		var card: Dictionary=state.build.inventory.card(str(args.get("target","")))
		return pricing.star_price(int(card.stars)) if card.get("kind")=="base" else -1
	var tier: int=RiftRewardBundle.quote_rarity(state,kind,action.get("effects",[]),scope)
	return pricing.item_price(str(action.pricing),tier)
