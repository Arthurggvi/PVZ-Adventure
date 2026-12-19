## 时空乱流生成用的分路惩罚曲线。提供紧凑候选的单行预算余量，并对实际计划出场行评分。
extends Resource
class_name RiftLanePenaltyCurve

## 每层的惩罚权重，第一个值对应首层。零和未配置的楼层均关闭惩罚。
@export var floor_weights: PackedFloat32Array = PackedFloat32Array()
## 每单位惩罚权重为紧凑候选增加的单行预算比例，取值 0 至 1。零沿用基础比例。
@export var compact_lane_budget_bonus: float = 0.0

## 校验有限的非负权重及单行预算增量比例。
func is_valid() -> bool:
	if not is_finite(compact_lane_budget_bonus) or compact_lane_budget_bonus < 0.0 or compact_lane_budget_bonus > 1.0:
		return false
	for weight: float in floor_weights: # 单层独立权重。
		if not is_finite(weight) or weight < 0.0:
			return false
	return true

## [param floor_index] 从 1 开始的真实楼层。配置范围之外返回零。
func weight_for(floor_index: int) -> float:
	return floor_weights[floor_index - 1] if floor_index >= 1 and floor_index <= floor_weights.size() else 0.0

## [param entries] 已排定的敌军根实体，[param weight] 本层权重。
## 多开一行按平方增加惩罚，行间空隙进一步扣分。结果用于与候选的预算利用率比较。
static func dispersion_penalty(entries: Array[Dictionary], weight: float) -> float:
	if weight <= 0.0 or entries.size() < 2:
		return 0.0
	var occupied: Dictionary = {} # 去重后的实际出场行。
	var first: int = int(entries[0].lane) # 覆盖区域的上边界。
	var last: int = first # 覆盖区域的下边界。
	for entry: Dictionary in entries: # 只统计根实体计划出场行。
		var lane: int = int(entry.lane) # 本条记录的实际出场行。
		occupied[lane] = true
		first = mini(first, lane)
		last = maxi(last, lane)
	var extra_rows: int = occupied.size() - 1 # 第一行无额外分路代价。
	var gaps: int = last - first - extra_rows # 覆盖区间内的空行数量。
	return weight * (float(extra_rows * extra_rows) + float(gaps) / float(gaps + 1))

## [param lanes] 主题合法行，[param count] 需要的行数（1 至合法行数），[param rng] 候选随机流。
## [param compact] 启用时在跨度最小的合法行区间中抽样。返回无重复的随机出场顺序。
static func sample_rows(lanes: Array, count: int, rng: RandomNumberGenerator, compact: bool = false) -> Array:
	var source: Array = lanes.duplicate() # 只在候选自己的行列表中排序和抽取。
	if compact and count > 1 and count < source.size():
		source.sort()
		var starts: Array[int] = [] # 同为最窄的所有窗口起点。
		var best_span: int = int(source.back()) - int(source.front()) # 窗口跨度的初始上界。
		for start: int in range(source.size() - count + 1): # 枚举合法行中的连续窗口。
			var span: int = int(source[start + count - 1]) - int(source[start]) # 该窗口覆盖的实际行跨度。
			if span < best_span:
				best_span = span
				starts.clear()
			if span == best_span:
				starts.append(start)
		var chosen_start: int = starts[rng.randi_range(0, starts.size() - 1)] # 用房间种子打破等宽窗口的平局。
		source = source.slice(chosen_start, chosen_start + count)
	var result: Array = [] # 选定行的出场顺序。
	for _index: int in count: # 每次抽取一个此前未选的行。
		result.append(source.pop_at(rng.randi_range(0, source.size() - 1)))
	return result
