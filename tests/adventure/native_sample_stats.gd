## 有界毫秒样本统计；总数、最大值与阈值计数始终完整，分位数截断时明确报告。
extends RefCounted

## 单窗口最多保留262144个分位数样本，超额不影响总量和最坏帧计数。
const LIMIT: int = 262144
## 严格大于这些毫秒阈值才计入对应卡顿桶。
const THRESHOLDS: Array[float] = [20.0, 25.0, 33.33, 50.0]
## JSON使用固定名称，避免小数点在字段中产生歧义。
const KEYS: Array[String] = ["over_20_ms", "over_25_ms", "over_33_33_ms", "over_50_ms"]
## 被接受的有效样本总数，可能大于保留的分位数样本数。
var count: int = 0
## 实际读到零值的次数；视口计时时零值不作为零成本加入分位数。
var zero_reads: int = 0
## 负值或非有限值的读数次数。
var invalid_reads: int = 0
## 有效样本的完整累计值，单位毫秒。
var _sum: float = 0.0
## 有效样本的完整最大值，单位毫秒。
var _maximum: float = 0.0
## 各阈值的完整超时次数。
var _over: PackedInt64Array = PackedInt64Array([0, 0, 0, 0])
## 仅供结束窗口时排序的有界分位数样本。
var _values: PackedFloat64Array = PackedFloat64Array()

## 加入 [param milliseconds]；[param positive_only] 用于把无法判定的视口零读数排除出成本分布。
func add(milliseconds: float, positive_only: bool = false) -> void:
	if not is_finite(milliseconds) or milliseconds < 0.0:
		invalid_reads += 1
		return
	if milliseconds == 0.0:
		zero_reads += 1
		if positive_only:
			return
	count += 1
	_sum += milliseconds
	_maximum = maxf(_maximum, milliseconds)
	for index: int in range(THRESHOLDS.size()): # 四个互相独立的累计超时桶。
		if milliseconds > THRESHOLDS[index]:
			_over[index] += 1
	if _values.size() < LIMIT:
		_values.append(milliseconds)

## 只在阶段边界排序；无有效读数时返回null分位数和不可用原因，不伪造零成本。
func summary() -> Dictionary:
	var result: Dictionary = {"available": count > 0, "samples": count, "zero_reads": zero_reads, "invalid_reads": invalid_reads, "retained_samples": _values.size(), "discarded_for_percentiles": count - _values.size(), "percentile_method": "nearest_rank", "percentile_population": "all_samples" if count == _values.size() else "retained_prefix", "mean_ms": null, "p50_ms": null, "p95_ms": null, "p99_ms": null, "max_ms": null} # 不含原始逐帧大数组。
	for index: int in range(KEYS.size()): # 即便分位数样本达到上限，超时次数仍完整。
		result[KEYS[index]] = _over[index]
	if count == 0:
		result["unavailable_reason"] = "zero_or_invalid_only" if zero_reads + invalid_reads > 0 else "no_samples"
		return result
	var ordered: PackedFloat64Array = _values.duplicate() # 只排序副本，不修改原始采样顺序。
	ordered.sort()
	result["mean_ms"] = _sum / float(count)
	result["max_ms"] = _maximum
	result["p50_ms"] = _percentile(ordered, 0.50)
	result["p95_ms"] = _percentile(ordered, 0.95)
	result["p99_ms"] = _percentile(ordered, 0.99)
	return result

## 从已排序的 [param ordered] 读取最近秩 [param fraction]，返回毫秒值。
func _percentile(ordered: PackedFloat64Array, fraction: float) -> float:
	return ordered[clampi(int(ceilf(float(ordered.size()) * fraction)) - 1, 0, ordered.size() - 1)]
