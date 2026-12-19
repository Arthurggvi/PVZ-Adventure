## 天梯独立存档契约；仅处理 JSON 数据，不读取档案单例或场景。
extends RefCounted
class_name LadderCheckpoint

## 第三版移除旧领取字段，沿用挑战进度及冻结结算数据。
const SCHEMA: int = 3
## 每档案每日挑战上限。
const DAILY_LIMIT: int = 3
## 与时空裂隙一致的固定 UTC+8 换日规则。
const DAY_OFFSET_SECONDS: int = 28800
## 最近结算回执保留数量，旧成绩仍独立保存。
const HISTORY_LIMIT: int = 100
## 允许的正式结束原因。
const RESULTS: Array[String] = ["victory", "timeout", "breach", "abandoned", "interrupted"]
## 竞速评级的合法集合。
const GRADES: Array[String] = ["S", "A", "B", "C"]

## 空旧档首次进入的默认结构。
static func empty() -> Dictionary:
	return {"schema": SCHEMA, "highest": 0, "points": 0,
		"day": 0, "used": 0, "records": {}, "active": {}, "history": []}

## [param raw] 为独立存档子域；空字典是旧档，无效结构返回空字典，不覆盖原数据。
static func decode(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	if raw.is_empty():
		return empty()
	if not _integer(raw.get("schema")):
		return {}
	var saved_schema: int = int(raw.schema) # 原始存档子域版本。
	if saved_schema not in [1, 2, SCHEMA]:
		return {}
	# 第二版多写入一个已停用的字段，仅识别其结构，以便加载其余挑战数据。
	if saved_schema == 2:
		if raw.size() != 9 or not raw.get("milestone_claims") is Dictionary:
			return {}
	elif raw.size() != 8:
		return {}
	for key: String in ["highest", "points", "day", "used"]: # 四个有界非负整数。
		if not _integer(raw.get(key)):
			return {}
	if int(raw.highest) > LadderFloorCatalog.MAX_FLOOR or int(raw.used) > DAILY_LIMIT:
		return {}
	if not raw.get("records") is Dictionary or not raw.get("active") is Dictionary or not raw.get("history") is Array:
		return {}
	if raw.records.size() != int(raw.highest) or raw.history.size() > HISTORY_LIMIT:
		return {}
	for number: int in range(1, int(raw.highest) + 1): # 进度必须连续，不允许伪造跳层。
		if not _valid_record(raw.records.get(str(number))):
			return {}
	if not raw.active.is_empty() and not _valid_active(raw.active, int(raw.highest), int(raw.day)):
		return {}
	if not raw.active.is_empty() and int(raw.active.day) == int(raw.day) and int(raw.used) == 0:
		return {}
	var seen: Dictionary = {} # 回执身份用于拒绝重复结算。
	for row: Variant in raw.history:
		if not _valid_receipt(row) or seen.has(row.id):
			return {}
		seen[row.id] = true
	if not raw.active.is_empty() and seen.has(raw.active.id):
		return {}
	# JSON 数字可能被解析成 float；统一业务层整数类型，不改变原始存档。
	var result: Dictionary = raw.duplicate(true) # 供挑战和保存事务使用的独立快照。
	result.schema = SCHEMA
	result.erase("milestone_claims")
	_normalize_fields(result, ["highest", "points", "day", "used"])
	for record: Dictionary in result.records.values():
		_normalize_fields(record, ["first_at", "first_ms", "best_ms", "clears"])
	if not result.active.is_empty():
		_normalize_fields(result.active, ["floor", "day", "limit_ms", "base_points", "started_at"])
		if result.active.has("reward_policy"):
			result.active.reward_policy = int(result.active.reward_policy)
	for receipt: Dictionary in result.history:
		_normalize_fields(receipt, ["floor", "elapsed_ms", "points", "ended_at"])
		if receipt.has("day"):
			receipt.day = int(receipt.day)
	return result

static func _normalize_fields(target: Dictionary, keys: Array[String]) -> void:
	for key: String in keys:
		target[key] = int(target[key])

## [param now_seconds] 为 UTC Unix 秒；时钟回拨不恢复次数。
static func advance_day(data: Dictionary, now_seconds: int) -> void:
	var day: int = floori(float(now_seconds + DAY_OFFSET_SECONDS) / 86400.0) # 与乱流同一换日规则。
	if day > int(data.day):
		data.day = day
		data.used = 0

## [param value] 为 JSON 可精确保存的非负整数。
static func _integer(value: Variant) -> bool:
	return PlantCardInstance.is_nonnegative_integer(value)

## [param value] 为某一已通关楼层的紧凑纪录。
static func _valid_record(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 6:
		return false
	for key: String in ["first_at", "first_ms", "best_ms", "clears"]: # 首通、最快及通关次数。
		if not _integer(value.get(key)) or int(value[key]) < 1:
			return false
	return int(value.best_ms) <= int(value.first_ms) and value.get("grade") in GRADES \
		and value.get("revision") is String and not value.revision.is_empty()

## [param value] 为进入时的挑战凭证，[param highest] 和 [param day] 为持久边界。
static func _valid_active(value: Dictionary, highest: int, day: int) -> bool:
	if value.size() != (8 if value.has("reward_policy") else 7) or not SaveProfileIdentity.is_valid(value.get("id")):
		return false
	if value.has("reward_policy") and (not _integer(value.reward_policy) or int(value.reward_policy) != 1 or not _integer(value.get("base_points")) or int(value.base_points) not in [5,10,25,100,150]):
		return false
	for key: String in ["floor", "day", "limit_ms", "base_points", "started_at"]: # 冻结入场参数。
		if not _integer(value.get(key)):
			return false
	return int(value.floor) >= 1 and int(value.floor) <= mini(highest + 1, LadderFloorCatalog.MAX_FLOOR) \
		and int(value.day) <= day and int(value.limit_ms) > 10000 and int(value.limit_ms) <= 3600000 \
		and int(value.base_points) > 0 and int(value.base_points) <= 1000000 \
		and int(value.started_at) > 0 and value.get("revision") is String and not value.revision.is_empty()

## [param value] 为已完成的唯一结算回执。
static func _valid_receipt(value: Variant) -> bool:
	if not value is Dictionary or value.size() != (9 if value.has("day") else 8) or not SaveProfileIdentity.is_valid(value.get("id")):
		return false
	if value.has("day") and (not _integer(value.day) or not _integer(value.get("ended_at")) or int(value.day) > floori(float(int(value.ended_at) + DAY_OFFSET_SECONDS) / 86400.0)):
		return false
	for key: String in ["floor", "elapsed_ms", "points", "ended_at"]: # 回执只保存结果事实。
		if not _integer(value.get(key)):
			return false
	if int(value.floor) < 1 or int(value.floor) > LadderFloorCatalog.MAX_FLOOR or value.get("result") not in RESULTS:
		return false
	if not value.get("revision") is String or value.revision.is_empty():
		return false
	return value.get("grade") in GRADES if value.result == "victory" else value.get("grade") == ""
