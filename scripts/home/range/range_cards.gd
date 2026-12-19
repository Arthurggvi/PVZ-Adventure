## 单场临时卡组。图鉴决定可试种的物种，转职定义决定可兼容的组合，星级独立设置。
extends RefCounted

## 维持卡栏快捷键顺序，在小屏幕上给工具和人物技能保留空间。
const CAPACITY := 8
## 只读图鉴物种与展示身份。
const Almanac = preload("res://scripts/adventure/ui/almanac_data.gd")
## 首次入场绑定的档案，仅用于核对收录。
var state: AdventureState
## 草稿始终独立于场上已经种下的植物。
var draft: Array[PlantCardInstance] = []
## 当前编辑位置，恰好等于长度时表示追加。
var slot := 0
## 单场递减的安全临时编号，防止换卡后旧植株的回馈转移到新卡。
var _next_id := PlantCardInstance.MAX_JSON_INTEGER - 1

## 从 [param battle] 复制当前卡栏，打开时保留原有卡片和本场冷却。
func edit(battle: CardSlotBattle) -> void:
	draft.clear()
	for card: Card in battle.curr_cards: # 临时卡只从卡栏读取，不读取真实背包。
		draft.append(PlantCardInstance.from_dict(card.plant_spawn_profile.snapshot()))
	slot = mini(slot, mini(draft.size(), CAPACITY - 1))

## 过滤 [param query] 后只返回图鉴已收录且有原生战斗身份的植物。
func rows(query: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 始终按图鉴原顺序。
	for row: Dictionary in Almanac.rows(state, "plant", query): # 模仿模板没有独立试种身份。
		if _available(row.type_id):
			result.append(row)
	return result

## [param species] 必须属于本档案图鉴。查验与实际用卡分离，避免通过过期界面注入物种。
func _available(species: int) -> bool:
	return state != null and state.almanac_discoveries.get("plant:%d" % species, false) \
		and PlantCardInstance.is_plant_type(species) and AllCards.is_battle_card(Almanac.card_reference("plant", species))

## 当前编辑对象，新槽返回空引用。
func current() -> PlantCardInstance:
	return draft[slot] if slot >= 0 and slot < draft.size() else null

## 以 [param species] 替换选中位置或追加。相同物种可在多个槽上独立搭配。
func choose(species: int) -> void:
	if slot < 0 or slot > draft.size() or slot >= CAPACITY or not _available(species):
		return
	var card := PlantCardInstance.new() # 临时编号永不写入卡库。
	card.plant_type = species
	card.uid = _issue_id()
	if slot == draft.size():
		draft.append(card)
	elif draft[slot].plant_type != species:
		card.stars = draft[slot].stars
		draft[slot] = card

## 删除选中的试种卡并将焦点留在相邻位置。
func erase() -> void:
	if current() != null:
		draft.remove_at(slot)
		slot = mini(slot, draft.size())

## 给本次练习配方发放唯一的临时身份。
func _issue_id() -> String:
	var result := "PC%d" % _next_id # 与其他临时派发卡也分开计数。
	_next_id -= 1
	return result

## [param rank] 取 1 至 4。显示该阶全部分支，选中较高阶时再补足合规的前置。
func books(rank: int) -> Array[String]:
	var ids: Array[String] = [] # 按研究室书目顺序显示，避免用译名反查。
	if current() == null:
		return ids
	for id: String in AdventurePromotionCatalog.BOOKS: # 每本书都有唯一稳定身份。
		var book: Dictionary = AdventurePromotionCatalog.BOOKS[id] # 不改写共享定义。
		if book.plant_type == current().plant_type and book.tier == rank:
			ids.append(id)
	return ids

## [param rank] 为希望达到的转数，零表示原始形态。[param branch] 指定分支，空值优先沿用现有选择。
## 切换低阶时保留仍合法的后续选择。点击已选分支可退回上一阶。
func promote(rank: int, branch := "") -> void:
	var card := current() # 高阶快捷操作与手动修改都走同一前置约束。
	if card == null:
		return
	var previous := PlantCardInstance.from_dict(card.to_dict()) # 搜索时只改草稿副本。
	if not branch.is_empty() and card.get_promotion(rank) == branch:
		rank -= 1
		branch = ""
	var total := rank # 手动换路线时依次补齐原有的连续阶数。
	if not branch.is_empty():
		while total < 4 and not card.get_promotion(total + 1).is_empty():
			total += 1
	for field: String in PlantCardInstance.PROMOTION_FIELDS: # 重新建立合法的连续前缀。
		card.set(field, "")
	while total > 0: # 部分植物只有较少转职，满阶操作取实际可达上限。
		if _complete(card, previous, total, rank, branch):
			return
		total -= 1
		if not branch.is_empty() and total < rank:
			draft[slot] = previous
			return

## 为 [param card] 递归选到 [param total] 转，优先匹配 [param previous]。第 [param rank] 转若指定 [param branch] 必须采用。
## 最多遍历四层二选一，失败时清空本层试选，绝不拼接互斥技能。
func _complete(card: PlantCardInstance, previous: PlantCardInstance, total: int, rank: int, branch: String) -> bool:
	var tier := AdventurePromotionCatalog.next_tier(card) # 完成四转时下一阶为零。
	if tier == 0 or tier > total:
		return true
	var choices: Array[String] = [] # 只查询满足当前前缀的下一转。
	for option: Dictionary in AdventurePromotionCatalog.options(card): # 旧选择优先，其次采用目录次序。
		if tier == rank and not branch.is_empty() and option.id != branch:
			continue
		if previous.get_promotion(tier) == option.id:
			choices.push_front(option.id)
		else:
			choices.append(option.id)
	for id: String in choices: # 含跨阶依赖的分支必要时回溯更早的选择。
		card.set_promotion(tier, id)
		if _complete(card, previous, total, rank, branch):
			return true
		card.set(PlantCardInstance.PROMOTION_FIELDS[tier - 1], "")
	return false

## 把合法草稿交给 [param battle]。先在树外构造全部新卡，任何失败都保留原栏；未改动的卡保留冷却与临时效果。
func apply(battle: CardSlotBattle) -> bool:
	if draft.is_empty() or draft.size() > CAPACITY:
		return false
	var keep: Array[Card] = [] # 依照草稿顺序组装，已在原栏的实例继续使用。
	var fresh: Array[Card] = [] # 校验失败时统一回收尚未入树的对象。
	for record: PlantCardInstance in draft: # 只接受本档案收录且完整通过出战适配器的卡。
		var card: Card = battle.find_plant_card_by_uid(record.uid) # 曾经编辑过的同一实例。
		if not _available(record.plant_type):
			break
		if card == null or card.plant_spawn_profile.snapshot() != record.to_dict():
			record.uid = _issue_id()
			var profile := AdventureBattleAdapter.profile_for(record.to_dict()) # 真实星级、分支和战斗效果。
			if profile == null:
				break
			card = AllCards.create_card(Almanac.card_reference("plant", record.plant_type), Card.CardContext.Selection)
			if card == null:
				break
			card.plant_spawn_profile = profile
			fresh.append(card)
		keep.append(card)
	if keep.size() != draft.size():
		for unused: Card in fresh: # 尚未入树的新卡无宿主。
			unused.free()
		return false
	var old: Array[Card] = battle.curr_cards.duplicate() # 不替换与快捷键共享的数组对象。
	for used: Card in old: # 先从槽位索引卸下，再依最终次序重排。
		battle.remove_card(used)
		if not keep.has(used):
			used.queue_free()
	for card: Card in keep: # 容量由靶场固定，免槽亦计入八张上限。
		var parent := battle.append_card(card) # 使用原生占位及快捷键索引。
		if card.get_parent() == null:
			parent.add_child(card)
		elif card.get_parent() != parent:
			card.reparent(parent, false)
		card.position = Vector2.ZERO
	battle.main_game_refresh_card()
	return true
