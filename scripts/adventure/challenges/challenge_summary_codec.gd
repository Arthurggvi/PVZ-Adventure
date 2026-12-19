## 本地战绩材料的纯值编解码，供主线程记录与加载校验共用。
extends RefCounted

## 双精度 JSON 数字可精确表示的安全整数范围。
const MAX_INTEGER := 9007199254740991
## 摘要覆盖本地规则和装配投影；没有外部签名。
const COVERAGE := "local-summary-v1"

## 固定 [param value] 的整型表示，排序对象键后计算摘要；数组保留顺序。
static func digest(value: Variant) -> String:
	return JSON.stringify(normalize(value), "", true, true).sha256_text()

## 递归重建 [param value] 的容器；只有处于精确范围的整数值浮点数转成整数。
static func normalize(value: Variant) -> Variant:
	if value is float and is_finite(value) and absf(value) <= MAX_INTEGER and value == floorf(value):
		return int(value)
	if value is Dictionary:
		var mapped: Dictionary = {} # 生成独立对象，避免改写外层输入。
		for key: Variant in value: # 记录与配置的键均已转换为文本。
			mapped[key] = normalize(value[key])
		return mapped
	if value is Array:
		var ordered: Array = [] # 保留选卡、规则条目的原次序。
		for entry: Variant in value: # 子容器按同一数字规则处理。
			ordered.append(normalize(entry))
		return ordered
	return value

## 校验 [param value] 的结构、大小和自摘要，返回独立规范副本；未知或损坏材料返回空。
static func verified(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() not in [15, 16] or value.get("schema") != 1 \
			or value.get("coverage") != COVERAGE or value.get("mode") not in ["adventure", "ladder", "rift"] \
			or value.get("event") not in ["start", "finish"] or not value.get("assisted") is bool:
		return {}
	for key: String in ["attempt_id", "ruleset_id", "result"]: # 开局没有战果；标识不可空或过长。
		var field: Variant = value.get(key) # 仅接受本版显式的文本协议。
		if not field is String or field.length() > 512 or (key != "result" and field.is_empty()):
			return {}
	if (value.event == "start") != value.result.is_empty():
		return {}
	var elapsed: Variant = value.get("elapsed_ms") # 往返 JSON 后时长可能是浮点表示的整数。
	if not (elapsed is int or elapsed is float) or not is_finite(elapsed) or elapsed < 0 or elapsed > MAX_INTEGER or elapsed != floor(elapsed):
		return {}
	for key: String in ["ruleset_digest", "config_digest", "assistance_digest", "evidence_digest"]: # 本版每次都编码这四个 SHA-256。
		if not SaveProfileIdentity.is_valid(value.get(key)):
			return {}
	for key: String in ["start_commit_id", "start_digest"]: # 无正式起点时保留显式空值。
		if value.get(key) != "" and not SaveProfileIdentity.is_valid(value.get(key)):
			return {}
	if value.size() == 16 and not SaveProfileIdentity.is_valid(value.get("final_config_digest")):
		return {}
	var record: Dictionary = normalize(value) # 前置字段检查限定了所有键，不会递归处理任意嵌套内容。
	var seal: String = record.evidence_digest # 不把校验值本身纳入自摘要。
	record.erase("evidence_digest")
	if digest(record) != seal or JSON.stringify(record).to_utf8_buffer().size() + 85 > 4096:
		return {}
	record["evidence_digest"] = seal
	return record
