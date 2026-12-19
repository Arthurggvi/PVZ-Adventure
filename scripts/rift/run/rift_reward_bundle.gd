## 通用局内奖励。配置、概率、获取池编译统一；所有实际变化仍由原 CAS 候选事务提交。
extends RefCounted
class_name RiftRewardBundle

## 概率基点：10000表示必定发放；0不发放。
const CHANCE_SCALE: int = 10000
## 单项奖励最大抽取数量。
const MAX_DRAW: int = 32

## [param catalog] 权威目录，[param effects] 奖励声明。先校验结构和品种身份，不消耗随机。
## 使用中性全档权重校验结构；真正可达性在匹配实际掉率后再编译。
static func valid_effects(catalog: RiftBuildCatalog,effects: Array) -> bool:
	if effects.is_empty():
		return true
	var structural := RiftLootProfile.new() # 仅验证定义身份，不受某一来源禁用档位影响。
	structural.rarity_weights = [1,1,1,1]
	structural.kind_weights = [1,1]
	structural.slot_weights = [1,1,1,1]
	structural.affix_weights = [1,1,1,1,1,1]
	structural.strategy_weights = [1,1,1]
	# 目录权重为0的品种可由正式获取场景覆盖；结构校验允许完整合法实例空间。
	for kind: String in ["base","projectile"]: # 避免把权重禁用当作未知定义。
		var table: Dictionary = catalog.bases if kind == "base" else catalog.projectiles # 权威定义。
		for id: String in table:
			structural.definition_weights[kind+":"+id]=1
	return _compile(catalog,structural,effects)!=null

## [param catalog] 目录，[param loot] 当前实际权重，[param effects] 待兑现奖励；战前预检可达性。
static func can_apply(catalog: RiftBuildCatalog,loot: RiftLootProfile,effects: Array,books: RiftBookLootProfile=null) -> bool:
	return effects.is_empty() or _compile(catalog,loot,effects,books)!=null

## [param state] 未提交候选，[param effects] 配置奖励，[param scope] 稳定奖励用途，[param source] 真实来源。
## 所有有效项先编译再兑现；失败由原外部候选事务丢弃整份状态。
static func apply(state: RiftRunState,effects: Array,scope: String,source: String) -> bool:
	if effects.is_empty():
		return true
	var progression: RiftProgressionProfile=state.progression_profile(source)
	var profile: RiftLootProfile=progression.loot_for(state.rules.build_catalog) # 当前实际进度获取权重。
	var plan: Variant=_compile(state.rules.build_catalog,profile,effects,progression.books) # 已校验待执行纯数据，不先扣费用。
	if plan==null:
		return false
	for index: int in plan.size(): # 保持定义内顺序。
		var step: Dictionary=plan[index] # 已编译的一项奖励。
		var purpose: String=scope+":%d"%index # 每项稳定身份，不依赖库存或其他购买顺序。
		if not _chance(int(state.data.seed),purpose,int(step.chance_bp)):
			continue
		match str(step.op):
			"sun","capacity","bonus_sun","xp":
				var amount: int=int(step.amount) # 纯整数增量。
				if step.op=="capacity":
					state.build.capacity_limit+=amount
				else:
					state.data[step.op]=int(state.data[step.op])+amount
			"cards":
				for draw_index: int in int(step.count): # 同一编译池复用，允许独立实例重复。
					if state.build.grant_draw(step.pool,purpose+":card:"+str(draw_index)).is_empty():
						return false
			"books":
				var rng: RandomNumberGenerator=RiftRandom.stream(int(state.data.seed),purpose) # 原书籍随机用途独立。
				for draw_index: int in int(step.count): # 显式书目或目录身份池。
					var book: Dictionary # 冻结实际书目身份及品质。
					if step.has("book_pool"):
						book=step.book_pool.roll(int(state.data.seed),purpose+":book:"+str(draw_index),RiftBookRollPool.context(state.build))
						if book.is_empty():
							return false
					elif step.has("catalog_ids"):
						var ids: Array[String]=RiftBookRollPool.eligible_ids(state.rules.build_catalog.affix_catalog,RiftBookRollPool.context(state.build))
						if ids.is_empty():
							return false
						var id: String=ids[rng.randi_range(0,ids.size()-1)]
						book={"id":id,"quality":rng.randi_range(0,state.rules.build_catalog.affix_catalog.quality_count(id)-1)}
					else:
						book=step.books[rng.randi_range(0,step.books.size()-1)]
					state.data.books.append({"id":str(book.id),"quality":int(book.quality)})
	return true

## [param catalog]、[param loot]、[param effects] 实际配置。返回已编译奖励计划，非法返回null。
static func _compile(catalog: RiftBuildCatalog,loot: RiftLootProfile,effects: Array,book_profile: RiftBookLootProfile=null) -> Variant:
	var plan: Array[Dictionary]=[] # 所有奖励均通过该唯一结构入口。
	for effect: Variant in effects: # 保留配置顺序。
		if not effect is Dictionary or not effect.get("op") is String:
			return null
		var chance: Variant=effect.get("chance_bp",CHANCE_SCALE) # 默认保持历史必定发放。
		if not PlantCardInstance.is_nonnegative_integer(chance) or int(chance)>CHANCE_SCALE:
			return null
		var step: Dictionary={"op":effect.op,"chance_bp":int(chance)} # 规范编译项。
		match str(effect.op):
			"sun","capacity","bonus_sun","xp":
				if not PlantCardInstance.is_nonnegative_integer(effect.get("amount")):
					return null
				step["amount"]=int(effect.amount)
			"card","draw_cards":
				var count: Variant=1 if effect.op=="card" else effect.get("count") # 固定品种同样走合法实例池。
				var specs: Variant=_specs(catalog,effect) # 无限定时枚举整个实际目录。
				if not _valid_count(count) or not specs is Array:
					return null
				var pool: RiftCardRollPool=RiftCardRollPool.compile(catalog,loot,specs) # 当前匹配档位及合法属性。
				if pool==null:
					return null
				step.merge({"op":"cards","pool":pool,"count":int(count)},true)
			"book","draw_books","draw_catalog_books":
				var count: Variant=1 if effect.op=="book" else effect.get("count") # 显式书或独立抽书。
				if not _valid_count(count):
					return null
				step.merge({"op":"books","count":int(count)},true)
				var books_for_draw: RiftBookLootProfile=book_profile # 单项奖励可覆写品阶，不改变其他渠道。
				if effect.has("rarity_weights"):
					if effect.op!="draw_catalog_books" or not effect.rarity_weights is Array or not RiftRandom.valid_weights(effect.rarity_weights,4):
						return null
					if books_for_draw==null:
						books_for_draw=RiftBookLootProfile.new() # 结构校验使用可用全品质先验。
					books_for_draw=books_for_draw.with_rarity(effect.rarity_weights)
				if effect.op=="draw_catalog_books" and books_for_draw!=null:
					var book_pool: RiftBookRollPool=RiftBookRollPool.compile(catalog.affix_catalog,books_for_draw)
					if book_pool==null:
						return null
					step["book_pool"]=book_pool
				elif effect.op=="draw_catalog_books":
					var ids: Array[String]=catalog.affix_catalog.player_book_ids() # 书目独立于卡牌稀有度。
					if ids.is_empty():
						return null
					step["catalog_ids"]=ids
				else:
					var books: Variant=[effect] if effect.op=="book" else effect.get("pool") # 单张或限定书目池。
					if not books is Array or books.is_empty():
						return null
					for book: Variant in books: # 所有书目都必须合法，不能靠抽不中规避配置错误。
						if not catalog.affix_catalog.valid_book(book):
							return null
					step["books"]=books
			_:
				return null
		plan.append(step)
	return plan

## [param catalog] 当前权威目录，[param effect] 卡牌奖励声明。统一生成品种范围。
static func _specs(catalog: RiftBuildCatalog,effect: Dictionary) -> Variant:
	if effect.op=="card":
		return [effect] # 固定物种仍由同一实例池评分。
	if effect.has("pool"):
		return effect.pool
	var category: String=str(effect.get("kind","")) # 空表示混合卡种。
	return RiftCardRollPool.catalog_specs(catalog,category) if category in ["","base","projectile"] else null

## [param count] 每项抽取量；拒绝零、分数和异常数量。
static func _valid_count(count: Variant) -> bool:
	return PlantCardInstance.is_positive_integer(count) and int(count)<=MAX_DRAW

## [param seed_value] 局种子，[param scope] 确定奖励身份，[param chance_bp] 概率基点。
## 0和必定发放不额外消耗随机；其余使用独立流，失败重试不改变结果。
static func _chance(seed_value: int,scope: String,chance_bp: int) -> bool:
	if chance_bp<=0 or chance_bp>=CHANCE_SCALE:
		return chance_bp>=CHANCE_SCALE
	var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,"reward_chance:"+scope) # 独立掉落判定。
	return rng.randi_range(1,CHANCE_SCALE)<=chance_bp

## [param state] Run，[param source] 渠道，[param effects] 单件必发奖励，[param scope] 正式购买用途。
## 报价与发放共用编译池、种子和索引，不消费UID。
static func quote_rarity(state: RiftRunState,source: String,effects: Array,scope: String) -> int:
	if effects.size()!=1 or int(effects[0].get("chance_bp",CHANCE_SCALE))!=CHANCE_SCALE:
		return -1
	var catalog: RiftBuildCatalog=state.rules.build_catalog
	var profile: RiftProgressionProfile=state.progression_profile(source)
	var plan: Variant=_compile(catalog,profile.loot_for(catalog),effects,profile.books)
	if plan==null or plan.size()!=1 or int(plan[0].get("count",0))!=1:
		return -1
	var step: Dictionary=plan[0]
	var seed_value: int=int(state.data.seed)
	if step.op=="cards":
		var card: Dictionary=step.pool.roll(seed_value,scope+":0:card:0")
		return RiftRarity.tier(int(card.score)) if not card.is_empty() else -1
	if step.op=="books" and step.has("book_pool"):
		var book: Dictionary=step.book_pool.roll(seed_value,scope+":0:book:0",RiftBookRollPool.context(state.build))
		return RiftRarity.tier(catalog.affix_catalog.book_score(book.id,book.quality)) if not book.is_empty() else -1
	return -1
