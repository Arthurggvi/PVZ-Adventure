## 活动旅程存储协议。正常提交与异常隔离共用同一命名空间，绝不清空乱流子域。
extends RefCounted
class_name RiftRunStorage

const ENVELOPE_VERSION: int = 4
const DEVELOPMENT: String = "development"
const PRODUCTION: String = "production"
const PROMOTED_ID: String = "DEV_RIFT_SETTLEMENT_V1_16"
const RECOVERY: String = "recovery_v1"

static func supports(version: Variant) -> bool:
	return PlantCardInstance.is_positive_integer(version) and int(version) in [1, 2, 3, ENVELOPE_VERSION]

static func _domains(rules: RiftRunRules) -> Array[String]:
	if rules.development_only:
		return [DEVELOPMENT]
	var result: Array[String] = [PRODUCTION]
	if rules.content_id == PROMOTED_ID:
		result.append(DEVELOPMENT)
	return result

## null 表示真正没有活动局；空字典表示存储结构异常，不能无提示覆盖。
static func envelope(checkpoint: Dictionary, rules: RiftRunRules) -> Variant:
	for key: String in _domains(rules):
		var result: Variant = _find(checkpoint, key, rules.content_id)
		if result != null:
			return result
	return null

static func can_write(checkpoint: Dictionary, rules: RiftRunRules) -> bool:
	for key: String in _domains(rules):
		var domain: Variant = checkpoint.get(key, {})
		if not domain is Dictionary or not domain.get("runs_by_content", {}) is Dictionary or _invalid_formal_legacy(key, domain):
			return false
	return true

## 正常事务仅更新本内容 ID。正式接管时移出同 ID 的旧开发活动局。
static func put(checkpoint: Dictionary, rules: RiftRunRules, value: Dictionary) -> bool:
	if not can_write(checkpoint, rules):
		return false
	var key: String = DEVELOPMENT if rules.development_only else PRODUCTION
	var domain: Dictionary = checkpoint.get(key, {})
	var versions: Dictionary = domain.get("runs_by_content", {})
	versions[rules.content_id] = value
	domain["runs_by_content"] = versions
	# 同域旧单局不能成为新记录删除后的幽灵活动局。
	if _matches_legacy(domain, rules.content_id):
		domain.erase("active_run")
		domain.erase("schema_version")
	checkpoint[key] = domain
	if not rules.development_only and rules.content_id == PROMOTED_ID:
		_take_domain(checkpoint, DEVELOPMENT, rules.content_id)
	return true

static func _find(checkpoint: Dictionary, key: String, id: String) -> Variant:
	var domain: Variant = checkpoint.get(key, {})
	if not domain is Dictionary:
		return {}
	var versions: Variant = domain.get("runs_by_content", {})
	if not versions is Dictionary:
		return {}
	if versions.has(id):
		return versions[id] if versions[id] != null else {}
	if _matches_legacy(domain, id):
		return domain
	return {} if _invalid_formal_legacy(key, domain) else null

static func _matches_legacy(domain: Dictionary, id: String) -> bool:
	var old: Variant = domain.get("active_run")
	return old is Dictionary and old.get("content_id") == id

## 正式旧单局没有可寻址内容 ID 时是异常而非空局。开发域的其他模板则不得猜测归属。
static func _invalid_formal_legacy(key: String, domain: Dictionary) -> bool:
	if key != PRODUCTION or not domain.has("active_run"):
		return false
	var old: Variant = domain.active_run
	return not old is Dictionary or not old.get("content_id") is String or str(old.content_id).is_empty()

## 捕获规范 JSON 文本用于比较，避免深层损坏数据触发引擎容器递归相等限制。
static func capture(checkpoint: Dictionary, rules: RiftRunRules) -> String:
	return snapshot_json(detach(checkpoint.duplicate(true), rules))

static func snapshot_json(removed: Dictionary) -> String:
	return "" if removed.is_empty() else JSON.stringify(removed, "", true, true)

## 显式处置候选：只移出当前内容 ID 的两种旧格式及不可寻址的异常节点。
static func detach(checkpoint: Dictionary, rules: RiftRunRules) -> Dictionary:
	var removed: Dictionary = {}
	for key: String in _domains(rules):
		var part: Dictionary = _take_domain(checkpoint, key, rules.content_id)
		if not part.is_empty():
			removed[key] = part
	return removed

static func _take_domain(checkpoint: Dictionary, key: String, id: String) -> Dictionary:
	if not checkpoint.has(key):
		return {}
	var domain: Variant = checkpoint[key]
	if not domain is Dictionary:
		checkpoint.erase(key)
		return {"invalid_domain": domain}
	var removed: Dictionary = {}
	var versions: Variant = domain.get("runs_by_content", {})
	if not versions is Dictionary:
		removed["invalid_versions"] = versions
		domain.erase("runs_by_content")
	elif versions.has(id):
		removed["envelope"] = versions[id]
		versions.erase(id)
		if versions.is_empty():
			domain.erase("runs_by_content")
	if _matches_legacy(domain, id) or _invalid_formal_legacy(key, domain):
		var legacy: Dictionary = {"active_run": domain.active_run}
		if domain.has("schema_version"):
			legacy["schema_version"] = domain.schema_version
		removed["legacy"] = legacy
		domain.erase("active_run")
		domain.erase("schema_version")
	if domain.is_empty():
		checkpoint.erase(key)
	return removed

## 每个内容 ID 最多保留最近一次迁移与放弃的原始记录，不生成无限日志或可重领的活动局。
## 归档采用独立 JSON 文本；原档已接近主存档嵌套上限时，隔离操作仍可写盘。
static func archive(checkpoint: Dictionary, id: String, snapshot: String, reason: String, discarded: bool) -> void:
	var raw: Variant = checkpoint.get(RECOVERY, {})
	var archive_data: Dictionary = raw if raw is Dictionary else {"invalid_previous_json": JSON.stringify(raw, "", true, true)}
	var entry: Variant = archive_data.get(id, {})
	var records: Dictionary = entry if entry is Dictionary else {"invalid_previous_json": JSON.stringify(entry, "", true, true)}
	records["last_discard" if discarded else "last_repair"] = {"reason": reason, "snapshot_json": snapshot}
	archive_data[id] = records
	checkpoint[RECOVERY] = archive_data

## 仅为既有正式入口保留访问资格，不证明胜利、成绩或奖励资格。
static func has_recovered_formal(checkpoint: Dictionary) -> bool:
	var raw: Variant = checkpoint.get(RECOVERY)
	if not raw is Dictionary or not raw.get(PROMOTED_ID) is Dictionary:
		return false
	var entry: Dictionary = raw[PROMOTED_ID]
	for key: String in ["last_discard", "last_repair"]:
		var record: Variant = entry.get(key)
		if record is Dictionary and record.get("snapshot_json") is String and not str(record.snapshot_json).is_empty():
			return true
	return false
