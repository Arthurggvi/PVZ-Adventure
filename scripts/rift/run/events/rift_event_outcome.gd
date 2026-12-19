## 从同一次已完成的事件事务记录玩家实际看得到的变化。只用于显示，不作为发奖依据。
extends RefCounted

## 单个事件回执允许的最多展示件数。
const MAX_ENTRIES: int = 32

## [param state] 即将接受一个事件动作的候选。仅捕获用来比较的库存和数字。
static func capture(state: RiftRunState) -> Dictionary:
	return {
		"sun":int(state.data.sun), "life":int(state.data.lives), "capacity":state.build.capacity_limit,
		"books":state.data.books.duplicate(true), "cards":_cards(state),
		"contracts":state.data.event_contracts.duplicate(true),"perks":state.data.get("event_perks",{}).duplicate(true),
	}

## [param before] 同一动作执行前的快照，[param state] 动作成功后的候选。
static func changes(before: Dictionary,state: RiftRunState) -> Array:
	var after: Dictionary = capture(state) # 奖励、消耗和强化直接读成功后的数值。
	var result: Array = [] # 按资源、实物、后续规则的阅读顺序排列。
	for key: String in ["sun","life","capacity"]: # 固定三类可加减资源。
		var delta: int = int(after[key])-int(before[key]) # 真实净变化。
		if delta!=0:
			result.append({"key":key,"amount":delta})
	_card_changes(result,before.cards,after.cards)
	_mod_changes(result,state,before,after)
	_book_changes(result,before.books,after.books)
	var contracts: Dictionary = after.contracts # 已生效的胜利结算及暂停回执。
	for income: Dictionary in contracts.income.slice(before.contracts.income.size()): # 本次新增的收益。
		result.append({"key":"income","amount":int(income.amount),"turns":int(income.left)})
	if not contracts.loan.is_empty() and contracts.loan!=before.contracts.loan:
		result.append({"key":"loan","amount":-int(contracts.loan.amount),"turns":int(contracts.loan.left)})
	for paused: Dictionary in contracts.suspended.slice(before.contracts.suspended.size()): # 真实暂停的是试炼历史索引。
		result.append({"key":"trial","index":int(paused.index),"turns":int(paused.left)})
	return result

## 额外改造的真实前后变化，与普通卡书回执同一事务。
static func _mod_changes(result: Array,state: RiftRunState,before: Dictionary,after: Dictionary) -> void:
	for uid: String in after.cards:
		var current: Dictionary=after.cards[uid].get("event_mods",{})
		var previous: Dictionary=before.cards.get(uid,{}).get("event_mods",{})
		if current==previous:
			continue
		var summary: Array[String]=RiftEventCardMods.summary(state.build.catalog,current,RiftEventCardMods.book_effects(state.build.catalog,after.cards[uid]))
		if not summary.is_empty():
			var original: Dictionary=before.cards.get(uid,{})
			var old_capacity: int=state.build.inventory.capacity(uid)
			var old_interval: float=0.0
			if not original.is_empty():
				var kind: String=str(original.kind)
				var table: Dictionary=state.build.catalog.bases if kind=="base" else state.build.catalog.projectiles
				var affixes: Variant=state.build.catalog.affix_catalog.resolve(original.affixes,kind,int(original.get("slot_count",0)),str(original.get("fire_strategy","")))
				old_capacity=maxi(0,RiftAffixCatalog.capacity_for(affixes,int(table[original.definition].capacity))+int(previous.get("capacity_delta",0)))
				if kind=="base" and int(original.get("slot_count",0))>0:
					old_interval=RiftEventCardMods.interval(state.build.catalog,original)
			result.append({"key":"event_mod","title":RiftCardText.name_for(state.build,after.cards[uid]),"detail":"；".join(summary),"uid":uid,"before":previous.duplicate(true),"before_capacity":old_capacity,"before_interval":old_interval})
	var a: Dictionary=after.perks
	var b: Dictionary=before.perks
	if a.get("stasis",{})!=b.get("stasis",{}) and not a.get("stasis",{}).is_empty():
		result.append({"key":"event_mod","title":"时停","detail":"每8秒停 %.1f秒 · 3场"%float(a.stasis.seconds)})
	if a.get("trial_edits",{})!=b.get("trial_edits",{}):
		for index: String in a.trial_edits:
			if a.trial_edits[index]==b.get("trial_edits",{}).get(index,""):
				continue
			var trial: Dictionary=state.data.trials[int(index)]
			result.append({"key":"event_mod","title":"试炼改写","detail":str(trial.id)+" · "+("反转" if a.trial_edits[index]=="reverse" else "抹除")})
	if int(a.get("branch_passes",0))>int(b.get("branch_passes",0)):
		result.append({"key":"event_mod","title":"支路通行权","detail":"+%d 次"%(int(a.branch_passes)-int(b.get("branch_passes",0)))})
	if int(a.get("rewinds",0))>int(b.get("rewinds",0)):
		result.append({"key":"event_mod","title":"回溯权限","detail":"+%d 次"%(int(a.rewinds)-int(b.get("rewinds",0)))})

## [param state] 当前事件库存；键保留副本身份，避免同名卡互相覆盖。
static func _cards(state: RiftRunState) -> Dictionary:
	var records: Dictionary = {} # 冻结当前全部物品记录。
	for uid: String in state.build.base_ids()+state.build.projectile_ids(): # 不包含战中生成的临时体。
		records[uid]=state.build.inventory.card(uid)
	return records

## [param result] 输出，[param before] 动作前卡，[param after] 动作后卡。
static func _card_changes(result: Array,before: Dictionary,after: Dictionary) -> void:
	for uid: String in before: # 交换先展示交出、再展示收入。
		if not after.has(uid):
			result.append(_card("card",uid,before[uid],-1))
	for uid: String in after: # 以稳定 UID 对照获取、升星、策略和已装附魔。
		var item: Dictionary = after[uid] # 实际新物件或变更后的实例。
		if not before.has(uid):
			result.append(_card("card",uid,item,1))
			continue
		var previous: Dictionary = before[uid] # 同一副本的原属性。
		if int(item.stars)>int(previous.stars):
			result.append(_card("star",uid,item,int(item.stars)))
		if item.get("fire_strategy","")!=previous.get("fire_strategy",""):
			var strategy: Dictionary = _card("strategy",uid,item,1) # 只记录真实生效的模式。
			strategy["mode"]=str(item.fire_strategy)
			result.append(strategy)
		for affix: Dictionary in item.affixes: # 高阶实际生效时记录新档位。
			if affix not in previous.affixes:
				result.append({"key":"affix","id":str(affix.id),"quality":int(affix.quality),"amount":1})

## [param key] 变化类别，[param uid] 实例键，[param item] 已校验卡牌，[param amount] 件数或升至的星级。
static func _card(key: String,uid: String,item: Dictionary,amount: int) -> Dictionary:
	return {"key":key,"uid":uid,"kind":str(item.kind),"id":str(item.definition),"amount":amount}

## [param result] 输出，[param before] 原书目，[param after] 新书目。相同书的多份副本也分别计入。
static func _book_changes(result: Array,before: Array,after: Array) -> void:
	var removed: Array = before.duplicate() # 只对比同档同名的可见书。
	var added: Array = [] # 交换与选书不会丢失同名多份收益。
	for book: Dictionary in after: # 从原书目中匹配同档位副本。
		var index: int = removed.find(book) # 不存在意味着新增或品质变化。
		if index<0:
			added.append(book)
		else:
			removed.remove_at(index)
	for book: Dictionary in removed: # 被送出的书保留自己的图鉴身份。
		result.append({"key":"book","id":str(book.id),"quality":int(book.quality),"amount":-1})
	for book: Dictionary in added: # 实际收入的书。
		result.append({"key":"book","id":str(book.id),"quality":int(book.quality),"amount":1})

## [param state] 只用于查找已登记卡牌和书目，[param entries] 新版可选展示回执。
static func valid(state: RiftRunState,entries: Variant) -> bool:
	if not entries is Array or entries.size()>MAX_ENTRIES:
		return false
	for item: Variant in entries: # 拒绝 UI 无法解读的意外结果类型。
		if not item is Dictionary or not _valid_row(state,item):
			return false
	return true

## [param state] 合法目录与历史，[param item] 单个显示结果。
static func _valid_row(state: RiftRunState,item: Dictionary) -> bool:
	var key: String = str(item.get("key","")) # 没有 UI 认识的键时不接受。
	if key=="event_mod":
		if not item.get("title") is String or not item.get("detail") is String or str(item.title).length()>128 or str(item.detail).length()>2048:
			return false
		if item.has("uid"):
			var card: Dictionary=state.build.inventory.card(str(item.uid))
			if card.is_empty() or RiftEventCardMods.normalize(state.build.catalog,card,item.get("before"))==null or not PlantCardInstance.is_nonnegative_integer(item.get("before_capacity")):
				return false
			item.before=RiftEventCardMods.normalize(state.build.catalog,card,item.before)
			item.before_capacity=int(item.before_capacity)
			var interval: Variant=item.get("before_interval")
			if not (interval is int or interval is float) or not is_finite(float(interval)) or float(interval)<0.0 or float(interval)>60.0:
				return false
		return true
	if key in ["income","loan","trial"] and (not PlantCardInstance.is_positive_integer(item.get("turns")) or int(item.turns)>6):
		return false
	if key=="trial":
		return PlantCardInstance.is_nonnegative_integer(item.get("index")) and int(item.index)<state.data.trials.size()
	var amount: Variant = item.get("amount") # JSON 载入允许整数值的浮点数。
	if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount)!=floor(float(amount)) or absf(amount)>1000000000.0:
		return false
	match key:
		"sun","life","capacity","income","loan":
			return int(amount)!=0
		"book","affix":
			# 只读回执可能记录已经退役的旧合法书；不得改变当前物品授予校验。
			var archive=preload("res://scripts/rift/run/rift_draw_archive.gd")
			return int(amount) in [-1,1] and not archive.receipt_definition(state,{"id":item.get("id"),"quality":item.get("quality")}).is_empty()
		"card","star","strategy":
			var kind: String = str(item.get("kind","")) # 记录的卡种决定可能使用的目录。
			var definitions: Dictionary = state.rules.build_catalog.bases if kind=="base" else state.rules.build_catalog.projectiles # 只校验静态身份，消耗的卡可以不在库存。
			if kind not in ["base","projectile"] or not item.get("uid") is String or str(item.uid).is_empty() or not definitions.has(item.get("id")):
				return false
			if key=="star":
				return kind=="base" and int(amount) in range(1,PlantCardInstance.MAX_STARS+1)
			if key=="strategy":
				return kind=="base" and RiftFireStrategy.is_valid(item.get("mode"))
			return int(amount) in [-1,1]
	return false
