## 稀有度优先的合法实例池。一次获取编译一次；按档位、卡种、品种、属性组合分层抽取。
extends RefCounted
class_name RiftCardRollPool

## 当前权威定义与获取配置。
var catalog: RiftBuildCatalog
var profile: RiftLootProfile
## 品阶索引 -> 卡种索引 -> 各独立品种的合法实例组合。
var _buckets: Array = []
## Immutable scoring input; historical shelf reconstruction uses the archived slot table.
var _slot_points: Array[int]=RiftRarity.SLOT_POINTS

## [param source] 定义目录，[param loot] 获取配置，[param specs] 允许取得的品种与可选预装词条。
## 全量编译而非随机反复试错；非法声明拒绝，零权重及不可达档位自然剔除。
static func compile(source: RiftBuildCatalog, loot: RiftLootProfile, specs: Array,slot_points: Array[int]=RiftRarity.SLOT_POINTS) -> RiftCardRollPool:
	if source == null or loot == null or not loot.is_valid(source.bases, source.projectiles,slot_points.size()-1) or specs.is_empty():
		return null
	var result := RiftCardRollPool.new() # 当前纯数据候选。
	result.catalog = source
	result.profile = loot
	result._slot_points=slot_points
	for index: int in RiftRarity.IDS.size(): # 各档位分别持有基座和弹药集合。
		result._buckets.append([[], []])
	var seen: Dictionary = {} # 不以重复品种条目隐式改变权重。
	var ordered: Array[Dictionary] = [] # 消除资源数组次序对结果的影响。
	for spec: Variant in specs: # 先验证输入结构。
		if not spec is Dictionary or not spec.get("kind") in ["base", "projectile"] or not spec.get("definition") is String:
			return null
		var key: String = str(spec.kind) + ":" + str(spec.definition) # 稳定品种身份。
		if seen.has(key):
			return null
		seen[key] = true
		ordered.append(spec.duplicate(true))
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.kind) + ":" + str(a.definition) < str(b.kind) + ":" + str(b.definition))
	for spec: Dictionary in ordered: # 每个品种一次权重，不乘其组合数量。
		if not result._add_spec(spec):
			return null
	return result if result.has_choices() else null

## [param spec] 具体品种约束，预装书仅允许合法实例组合。
func _add_spec(spec: Dictionary) -> bool:
	var kind: String = spec.kind # 基座/弹药身份。
	var category: int = 0 if kind == "base" else 1 # 共享卡种权重索引。
	var table: Dictionary = catalog.bases if category == 0 else catalog.projectiles # 单一资源目录。
	var definition: Dictionary = table.get(spec.definition, {}) # 禁止不存在的内容。
	var stars: Variant = spec.get("stars", 0) # 固定奖励指定星级，不参与分数。
	var records: Variant = spec.get("affixes", []) # 可选预装书，不能隐式抬升附魔上限。
	if definition.is_empty() or not PlantCardInstance.is_nonnegative_integer(stars) or int(stars) > PlantCardInstance.MAX_STARS or (category == 1 and int(stars) != 0) or not records is Array or records.size() > RiftRarity.MAX_AFFIX_LIMIT:
		return false
	var shooting: bool = category == 0 and RiftBaseTraits.shoots(definition) # 仅射击基座有物理槽。
	if not RiftRarity.valid_definition(definition, shooting):
		return false
	if not records.is_empty() and catalog.affix_catalog.resolve(records, kind, RiftBaseTraits.MAX_SLOTS if shooting else 0) == null:
		return false # 明显不兼容的奖励定义是配置错误，不当作低概率。
	var weight: int = profile.weight_of(kind, spec.definition, definition) # 档位内品种权重。
	if weight <= 0 or profile.kind_weights[category] <= 0:
		return true
	var groups: Array = [[], [], [], []] # 当前品种在各档位的合法属性组合。
	var low: int = RiftBaseTraits.MIN_SLOTS if shooting else 0 # 非射击/弹药只有0槽。
	var high: int = _slot_points.size()-1 if shooting else 0
	for slots: int in range(low, high + 1): # 完整有限属性空间。
		for limit: int in range(records.size(), RiftRarity.MAX_AFFIX_LIMIT + 1): # 预装词条不超过实例容量。
			var value: int = RiftRarity.instance_score(definition,slots,limit,_slot_points) # 唯一公式。
			var tier: int = RiftRarity.tier(value) # 计算后按品阶分桶。
			var chance: int = (profile.slot_weights[slots-RiftBaseTraits.MIN_SLOTS] if shooting else 1) * profile.affix_weights[limit] # 槽数与附魔先验，条件化于当前品阶。
			if tier < 0 or chance <= 0 or profile.rarity_weights[tier] <= 0:
				continue
			var strategies: Array[int] = _strategies(kind, records, slots) # 发射策略与评分独立；只过滤实际不兼容书目。
			if category == 0 and strategies.max() <= 0:
				continue
			groups[tier].append({"slots":slots, "limit":limit, "score":value, "weight":chance, "strategies":strategies})
	for tier: int in groups.size(): # 每个品种只在可达的档位登记一次。
		if not groups[tier].is_empty():
			_buckets[tier][category].append({"kind":kind, "definition":spec.definition, "stars":int(stars), "affixes":records.duplicate(true), "weight":weight, "variants":groups[tier]})
	return true

## [param kind]、[param records]、[param slots] 为实际组合。非基座不抽策略。
func _strategies(kind: String, records: Array, slots: int) -> Array[int]:
	var result: Array[int] = [] # 保留稳定策略索引，零表示不可用。
	if kind != "base":
		return result
	result.assign(profile.strategy_weights)
	if not records.is_empty():
		for index: int in RiftFireStrategy.IDS.size(): # 有序限定等使用原词条校验。
			if catalog.affix_catalog.resolve(records, kind, slots, RiftFireStrategy.IDS[index]) == null:
				result[index] = 0
	return result

## 当前可用档位的真实权重。只有合法候选存在时才参与归一化。
func tier_weights() -> Array[int]:
	var weights: Array[int] = [] # 与统一品阶索引一致。
	for index: int in _buckets.size(): # 剔除无法提供任何实例的档位。
		weights.append(profile.rarity_weights[index] if not _buckets[index][0].is_empty() or not _buckets[index][1].is_empty() else 0)
	return weights

## [param tier] 已校验的品阶索引。返回该档合法品种数，用于验证不放回抽取的容量。
func definition_count(tier: int) -> int:
	return _buckets[tier][0].size() + _buckets[tier][1].size()

## 当前是否有至少一项合法结果。
func has_choices() -> bool:
	return tier_weights().max() > 0

## [param seed_value] Run种子，[param scope] 稳定奖励身份。可提前只读预览，不消费任何UID。
func roll(seed_value: int,scope: String) -> Dictionary:
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value,"card:"+scope) # 实例主属性独立流。
	var strategy_rng: RandomNumberGenerator = RiftRandom.stream(seed_value,"strategy:"+scope) # 策略不依赖前序抽取次数。
	return draw(rng,strategy_rng)

## [param rng] 本次发卡独立随机流，[param strategy_rng] 发射策略独立随机流。
## 返回完整未分配UID的实例记录；空结果不消耗UID。
func draw(rng: RandomNumberGenerator, strategy_rng: RandomNumberGenerator) -> Dictionary:
	var tier: int = RiftRandom.weighted_index(tier_weights(), rng) # 品阶先抽。
	if tier < 0:
		return {}
	var kinds: Array[int] = [] # 仅启用该档位中有真实候选的卡种。
	for index: int in 2:
		kinds.append(profile.kind_weights[index] if not _buckets[tier][index].is_empty() else 0)
	var category: int = RiftRandom.weighted_index(kinds, rng) # 混合池不会被物种数量偏置。
	if category < 0:
		return {}
	var choices: Array = _buckets[tier][category] # 当前品阶、卡种的品种。
	var species_index: int = _pick(choices,rng) # 物种权重只消费一次。
	if species_index < 0:
		return {}
	var selected: Dictionary = choices[species_index] # 实际选择的品种。
	var variant_index: int = _pick(selected.variants,rng) # 合法组合条件抽取。
	if variant_index < 0:
		return {}
	var variant: Dictionary = selected.variants[variant_index] # 完整实例属性。
	var result: Dictionary = {"kind":selected.kind,"definition":selected.definition,"stars":selected.stars,"affixes":selected.affixes.duplicate(true),"progress":{},"affix_limit":variant.limit,"score":variant.score} # 不保存候选权重。
	if category == 0:
		result["slot_count"] = int(variant.slots)
		result["fire_strategy"] = RiftFireStrategy.IDS[RiftRandom.weighted_index(variant.strategies, strategy_rng)]
	return result

## [param choices] 含整数权重的已编译候选，[param rng] 同一抽取流。
func _pick(choices: Array, rng: RandomNumberGenerator) -> int:
	var weights: Array[int] = [] # 不从数据条数推导权重。
	for choice: Dictionary in choices:
		weights.append(int(choice.weight))
	return RiftRandom.weighted_index(weights, rng)

## [param source] 目录，[param kind] 可选限定卡种（空表示混合）。所有合法已注册品种，无第二份手工池。
static func catalog_specs(source: RiftBuildCatalog, kind: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 不加载原生素材。
	for category: String in ["base", "projectile"]: # 单独或混合取得。
		if not kind.is_empty() and kind != category:
			continue
		var table: Dictionary = source.bases if category == "base" else source.projectiles # 当前正式可用定义。
		for id: String in table:
			result.append({"kind":category, "definition":id})
	return result
