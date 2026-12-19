## 有界遭遇生成器。先按未选试炼的威胁账单组织阵容，再由真实试炼独立强化。
extends RefCounted
class_name RiftEncounterGenerator

## 每组阵容生成最多尝试次数；启用分路惩罚时另用独立随机流探索紧凑布局。
const ATTEMPTS: int=16

## [param curve] 生成规则，[param catalog] 权威构筑目录，[param seed_value] 独立房间随机种子，
## [param floor_index] 楼层，[param room] 房间，[param pattern] 路线，[param lanes] 主题合法行，[param elite] 是否精英。
## [param nominal] 试炼前威胁投影，[param theme] 主题规则，[param lane_penalty] 可选分路惩罚曲线。
## 返回通过威胁预算校验的遭遇；没有可用阵容时返回空。
static func generate(
	curve: RiftEncounterCurve, catalog: RiftBuildCatalog, seed_value: int, floor_index: int, room: int,
	pattern: String, lanes: Array, elite: bool, nominal: RiftTrialProjection,
	theme: Dictionary = {}, lane_penalty: RiftLanePenaltyCurve = null
) -> RiftEncounterDefinition:
	if floor_index < 1 or room < 1 or room > 10 or lanes.is_empty():
		return null
	var rng: RandomNumberGenerator = RiftRandom.stream(seed_value, "encounter:" + pattern) # 保持原路线候选的随机序列。
	var result := RiftEncounterDefinition.new() # 本房独立生成结果。
	result.encounter_id = StringName("curve:%d:%d:%s" % [floor_index, room, pattern])
	var band: Dictionary = RiftThemeRoster.adjust(curve.spec(floor_index, room, elite), theme) # 主题修正后的生成规格。
	var lane_penalty_weight: float = lane_penalty.weight_for(floor_index) if lane_penalty != null else 0.0 # 本层的集中出怪偏好。
	if floor_index == 1:
		result.enemies = _opening(curve.opening[room - 1], pattern, lanes, rng, lane_penalty_weight > 0.0)
		return result
	# 传入基础难度的快照，保留已选试炼与阵容生成的独立性。
	var candidates: Array[Dictionary] = RiftEnemyCandidatePool.compile(curve, catalog.enemy_threat, floor_index, band, nominal) # 合法物种、等阶与参考分。
	var target: int = int(band.budget) # 本房试炼前预算。
	var limits: RiftDifficultyProfile = curve.budget_limits(band) # 统一校验全场、单行和出场密度。
	var minimum_threat: int = ceili(target * curve.min_fill) # 足以通过生成校验的最低威胁。
	var converged_threat: int = ceili(target * 0.95) # 原路线搜索的提前收敛门槛。
	var max_rows: int = mini(lanes.size(), int(band.lanes)) # 主题与本房共同允许的出场行数。
	if pattern == "focus":
		max_rows = mini(max_rows, 2 + int(int(band.max) >= 8)) # 沿用集中进攻路线的行数上限。
	var compact_attempts: int = ATTEMPTS if lane_penalty_weight > 0.0 else 0 # 只在配置了惩罚的层探索紧凑候选。
	var compact_limits: RiftDifficultyProfile = limits # 无分路偏好时共用原路线预算。
	if compact_attempts > 0:
		compact_limits = curve.budget_limits(band, lane_penalty.compact_lane_budget_bonus * lane_penalty_weight)
	var first_row_limit: int = 1 # 紧凑搜索从预算允许的最少行数起步。
	if compact_limits.max_lane_threat > 0:
		first_row_limit = mini(max_rows, ceili(float(minimum_threat) / compact_limits.max_lane_threat))
	var compact_rng: RandomNumberGenerator = RiftRandom.stream(seed_value, "encounter_lanes:" + pattern) if compact_attempts > 0 else null # 紧凑搜索独立于原路线。
	var best: Array[Dictionary] = [] # 预算达标后按分路惩罚排序。
	var best_rank: float = -INF # 首个合法候选总能被接纳。
	var highest_threat: int = 0 # 记录最接近预算的合法候选，供生成失败时诊断。
	for attempt: int in range(compact_attempts + ATTEMPTS): # 先探索紧凑候选，再按原序列尝试路线候选。
		var compact: bool = attempt < compact_attempts # 当前是否使用紧凑布局与备用随机流。
		var candidate_rng: RandomNumberGenerator = compact_rng if compact else rng # 一次候选的出场与词条共用此流。
		var candidate_limits: RiftDifficultyProfile = compact_limits if compact else limits # 同一预算用于选怪、词条及最终校验。
		var row_limit: int = max_rows # 原路线可用的最大行数。
		if compact:
			# 在固定次数内从最窄的布局逐档尝试到路线允许的最大行数。
			row_limit = first_row_limit + floori(float(attempt * (max_rows - first_row_limit + 1)) / compact_attempts)
		var entries: Array[Dictionary] = _fill( # 本次生成的出场阵容。
			band, candidates, pattern, lanes, candidate_rng, row_limit, candidate_limits.max_lane_threat, compact
		)
		if entries.size() < int(band.min):
			continue
		_add_affixes(curve, catalog, entries, band, nominal, floor_index, candidate_rng, candidate_limits)
		var report: Dictionary = RiftEnemyThreatReport.evaluate(catalog.enemy_threat, catalog.enemy_affixes, entries, nominal) # 词条结算后的威胁账单。
		if not candidate_limits.threat_rejection(report).is_empty():
			continue
		var threat: int = int(report.total) # 原始威胁仅参与合法性核验与预算利用率计算。
		highest_threat = maxi(highest_threat, threat)
		if threat >= minimum_threat:
			var penalty: float = RiftLanePenaltyCurve.dispersion_penalty(entries, lane_penalty_weight) # 实际出场行的分散代价。
			var rank: float = float(threat) / target - penalty # 达标阵容的预算利用率减去分路惩罚。
			if rank > best_rank:
				best = entries
				best_rank = rank
		if not compact and threat >= converged_threat:
			break
	if best.is_empty():
		push_warning("Rift budget infeasible %d:%d target=%d best=%d" % [floor_index, room, target, highest_threat])
		return null
	result.enemies = best
	return result

## [param spec] 首层固定物种，[param pattern] 路线，[param lanes] 主题合法行，[param rng] 独立随机。
## [param compact] 是否选最紧凑的布局；固定开局免单行预算限制，一行即可容纳全场。
static func _opening(spec: Dictionary, pattern: String, lanes: Array, rng: RandomNumberGenerator, compact: bool) -> Array[Dictionary]:
	var count: int = 1 if compact else mini(int(spec.lanes), lanes.size()) # 固定阵容的出场行数。
	var rows: Array = RiftLanePenaltyCurve.sample_rows(lanes, count, rng) # 保留本场种子决定的具体行号。
	var result: Array[Dictionary] = [] # 按原物种顺序与路线间隔生成记录。
	for index: int in spec.species.size(): # 首层固定物种的出场顺序。
		var lane: int = int(rows[0 if pattern == "focus" else index % rows.size()]) # 本条记录的出场行。
		result.append({"species":int(spec.species[index]),"tier":"base","lane":lane,"offset":2 if pattern=="stagger" else 1,"time":float(index)* (3.0 if pattern=="stagger" else 1.5),"affixes":[]})
	return result

## [param band] 本房规格，[param pool] 已计价组合，[param pattern] 路线，[param lanes] 合法行，[param rng] 候选随机流。
## [param row_limit] 候选可用行数上限，[param lane_cap] 单行威胁上限，[param compact] 是否优先使用窄布局并预留同一行后续位置。
## 返回单次生成阵容，预算或行内空间不足时可能提前停止。
static func _fill(band: Dictionary, pool: Array[Dictionary], pattern: String, lanes: Array, rng: RandomNumberGenerator, row_limit: int, lane_cap: int, compact: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 由同一布局约束生成的敌人记录。
	var target: int = int(band.budget) # 词条结算后的总预算。
	var count: int = rng.randi_range(int(band.min), int(band.max)) # 本次计划的根实体数量。
	var rows: Array = RiftLanePenaltyCurve.sample_rows(lanes, mini(count, row_limit), rng, compact) # 分批轮转的实际出场行。
	var lane_cost: Dictionary = {} # 各行已安排的组合威胁。
	var total: int = 0 # 全场已安排的组合威胁。
	var budget: int = roundi(target * (1.0 - 0.16 * float(band.affix_percent) / 100.0)) # 留出固定词条的威胁余量。
	var minimum: int = 2147483647 # 合法组合的最低威胁，候选为空时不生成。
	for option: Dictionary in pool: # 当前候选池已冻结，可供各次出场复用。
		minimum = mini(minimum, int(option.cost))
	for index: int in count: # 在计划的行之间依序安排实体。
		var lane: int = int(rows[index % rows.size()]) # 本次允许使用的真实出场行。
		var remaining: int = count - index - 1 # 全场尚待安排的实体数。
		var lane_budget: int = lane_cap - int(lane_cost.get(lane, 0)) # 本行当前可用威胁。
		if compact:
			lane_budget -= floori(float(remaining) / rows.size()) * minimum # 轮转中后续回到当前行的实体保留最低配额。
		var ceiling: int = mini(budget - total - remaining * minimum, lane_budget) # 同时满足两种预算的单体上限。
		var affordable: Array[Dictionary] = [] # 当前行和整场都能容纳的组合。
		for option: Dictionary in pool: # 只提交可负担的候选供权威抽取器选择。
			if int(option.cost) <= ceiling:
				affordable.append(option)
		var choice: Dictionary = RiftEnemyCandidatePool.choose(affordable, float(budget - total) / float(remaining + 1), band.tiers, rng, band.get("theme", {})) # 保留路线原等阶与物种抽取规则。
		if choice.is_empty():
			break
		var offset: int = rng.randi_range(0, 2) # 最后一列及场外两列；闪现仍在真实格内。
		var spacing: float = 2.8 if pattern == "stagger" else 1.6 # 路线决定的基准出场间隔（战斗秒）。
		if count > int(band.window_entries):
			spacing = maxf(spacing, RiftEnemyThreatReport.DEFAULT_WINDOW / float(band.window_entries) + 0.05)
		var time: float = float(index) * spacing # 相对开战的出场时间（战斗秒）。
		result.append({"species":choice.species,"tier":choice.tier,"lane":lane,"offset":offset,"time":time,"affixes":[],"reinforcements":choice.reinforcements.duplicate(true)})
		if not str(choice.get("armor_form","")).is_empty():
			result.back()["armor_form"]=choice.armor_form
		if not band.get("theme",{}).is_empty() and int(choice.species) in RiftEnemySpawnTraits.FIXED_LANE_SPECIAL:
			result.back()["fixed_lane"]=true
			if int(choice.species)==40:
				result.back()["offset"]=0 # 运输舰停靠末列，真实位置由出生适配器使用。
		total+=int(choice.cost)
		lane_cost[lane]=int(lane_cost.get(lane,0))+int(choice.cost)
	return result

## [param curve] 生成规则，[param catalog] 目录，[param entries] 已选根实体，[param band] 规格，[param nominal] 基础投影，[param floor_index] 当前层，[param rng] 随机。
static func _add_affixes(curve: RiftEncounterCurve,catalog: RiftBuildCatalog,entries: Array[Dictionary],band: Dictionary,nominal: RiftTrialProjection,floor_index: int,rng: RandomNumberGenerator,limits: RiftDifficultyProfile) -> void:
	var ids: Array=curve.early_affixes.duplicate() if floor_index<4 else catalog.enemy_affixes.definitions.keys()
	ids.sort()
	for entry: Dictionary in entries:
		if rng.randi_range(1,100)>int(band.affix_percent):
			continue
		var count: int=rng.randi_range(1,maxi(1,int(band.max_affixes)))
		for index: int in count:
			var remaining: Array=ids.duplicate()
			while not remaining.is_empty():
				var id: String=remaining.pop_at(rng.randi_range(0,remaining.size()-1))
				if id in entry.affixes or (id=="blink" and not RiftThemeRoster.allows_shift(entry,band.get("theme",{}))):
					continue
				entry.affixes.append(id)
				var rules: Variant=catalog.enemy_affixes.resolve(entry.affixes)
				if rules!=null and RiftEnemySpawnTraits.compatible(int(entry.species),rules) and not _forbidden(entry.affixes):
					var report: Dictionary=RiftEnemyThreatReport.evaluate(catalog.enemy_threat,catalog.enemy_affixes,entries,nominal)
					if limits.threat_rejection(report).is_empty():
						break
				entry.affixes.pop_back()
			if entry.affixes.size()<=index:
				break

## [param ids] 单体实际词条；无合理解法的三件套直接禁止。
static func _forbidden(ids: Array) -> bool:
	return "blink" in ids and "martyr" in ids and "sanctuary" in ids
