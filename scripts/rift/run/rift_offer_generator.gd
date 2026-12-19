## 冻结抽取器；独立随机流按 Run seed、层、节点和用途派生，不依赖战斗随机次数。
extends RefCounted
class_name RiftOfferGenerator

## [param rules] 房间池；[param seed_value] Run 种子；[param floor_index]、[param room_index]、[param theme_id] 确定主题内三选一。
static func routes(rules: RiftRunRules, seed_value: int, floor_index: int, room_index: int, theme_id: String = "") -> Array[String]:
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value, "route:%d:%d" % [floor_index, room_index]) # 路线随机流。
	var pool: Array[String] = [] # 排序消除字典枚举顺序差异。
	var room_ids: Array = rules.cycle.room_ids(theme_id if not theme_id.is_empty() else rules.cycle.initial_theme, rules.rooms) if rules.cycle != null else rules.rooms.keys() # 当前主题的公共/专属池。
	for id: String in room_ids: # 首层无精英；偶数节点仍只允许战斗。
		if rules.encounter_curve!=null and floor_index==1 and rules.kind_of(id)=="elite":
			continue
		if room_index % 2 == 1 or RiftRunRules.is_combat(rules.kind_of(id)):
			pool.append(id)
	pool.sort()
	var result: Array[String] = [] # 每个具体房间 ID 不重复。
	if rules.commerce!=null:
		var guaranteed: String=str(rules.commerce.route_guarantees.get(str(room_index),""))
		if not guaranteed.is_empty():
			var matches: Array[String]=[] # 保证的是一个选项，不强迫玩家进入。
			for id: String in pool:
				if rules.kind_of(id)==guaranteed:
					matches.append(id)
			if not matches.is_empty():
				var picked: String=matches[rng.randi_range(0,matches.size()-1)]
				result.append(picked)
				pool.erase(picked)
	while result.size() < RiftRunRules.CHOICES and not pool.is_empty():
		var groups: Dictionary = {} # 类型先按权重抽取，再从类型内均匀抽取内容。
		for id: String in pool: # 剩余候选归组。
			var kind: String = rules.kind_of(id) # 房间类型。
			if not groups.has(kind):
				groups[kind] = []
			groups[kind].append(id)
		var types: Array = groups.keys() # 固定类型排序。
		types.sort()
		var weights: Array[int] = [] # 每种类型只参与一次权重。
		for kind: String in types:
			weights.append(int(rules.weights[kind]))
		var index: int = RiftRandom.weighted_index(weights,rng) # 与卡牌抽取共享整数权重算法。
		if index < 0:
			break
		var choices: Array = groups[types[index]] # 已选类型的剩余具体房间。
		var selected: String = choices[rng.randi_range(0,choices.size()-1)] # 不放回抽取。
		result.append(selected)
		pool.erase(selected)
	return result

## [param rules] 等级候选；[param level] 即将取得的等级决定冻结选项。
static func levels(rules: RiftRunRules,seed_value: int,level: int,income: int=0) -> Array[String]:
	var ids: Array=rules.level_rewards.keys() # 资格与玩家阵容独立。
	if rules.level_curve!=null:
		ids=rules.level_curve.eligible(ids,level,income)
	return unique_ids(seed_value,"level:%d"%level,ids,RiftRunRules.CHOICES)

## [param seed_value]、[param scope] 独立随机流；[param ids] ID 池；[param count] 不放回选择数量。
static func unique_ids(seed_value: int, scope: String, ids: Array, count: int) -> Array[String]:
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value, scope) # 独立用途。
	var pool: Array = ids.duplicate() # 排序不改变共享定义。
	pool.sort()
	var result: Array[String] = [] # 不放回选择。
	while result.size() < count and not pool.is_empty():
		var index: int = rng.randi_range(0, pool.size() - 1) # 候选索引。
		result.append(str(pool.pop_at(index)))
	return result

## [param seed_value]、[param scope]、[param pool] 与 [param count] 生成冻结的具体奖励内容。
static func draw(seed_value: int, scope: String, pool: Array, count: int) -> Array:
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value, scope) # 奖励或洗炼专用随机。
	var result: Array = [] # 允许重复抽到独立卡。
	if pool.is_empty():
		return result
	for index: int in count: # 每次抽取形成独立记录。
		var choice: Variant = pool[rng.randi_range(0, pool.size() - 1)] # 确定的实际选择。
		result.append(choice.duplicate(true) if choice is Dictionary else choice)
	return result
