## 每日试炼独立 JSON 子域；保留旧日直到该日活跃挑战结算。
extends RefCounted
class_name DailyTrialCheckpoint

## 初版存档协议。
const SCHEMA: int = 1

## [param raw] 为空表示旧档；非法域返回空，不可重置为未领取。
static func decode(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {"schema": SCHEMA, "offer": {}, "claimed": false, "active": {}, "last": {}}
	if raw.size() != 5 or raw.get("schema") != SCHEMA or not raw.get("claimed") is bool:
		return {}
	if not raw.get("offer") is Dictionary or not raw.get("active") is Dictionary or not raw.get("last") is Dictionary:
		return {}
	if not valid_offer(raw.offer):
		return {}
	if not raw.active.is_empty() and (raw.active.size() != 2 or not SaveProfileIdentity.is_valid(raw.active.get("id")) \
			or not PlantCardInstance.is_positive_integer(raw.active.get("started_at"))):
		return {}
	if not raw.last.is_empty() and not _valid_receipt(raw.last, raw.claimed):
		return {}
	if not raw.active.is_empty() and raw.active.get("id") == raw.last.get("id"):
		return {}
	return raw.duplicate(true)

## [param offer] 是不可变的当日奖励和 Boss 身份快照。
## 只校验持久格式；目录被改版时不能把已领取日重置。
static func valid_offer(offer: Dictionary) -> bool:
	# 同时兼容七字段旧快照及九字段新快照，不改变已领取状态。
	if (offer.size() != 7 and offer.size() != 9) or not PlantCardInstance.is_positive_integer(offer.get("day")):
		return false
	if offer.size() == 9:
		for key: String in ["growth_agents", "fertilizers"]: # 新快照冻结两种五级道具数量。
			if not PlantCardInstance.is_positive_integer(offer.get(key)):
				return false
	for key: String in ["boss", "revision"]: # 内容身份和版本。
		if not offer.get(key) is String or str(offer[key]).is_empty():
			return false
	for key: String in ["plant", "pots", "coins"]: # 冻结数值均为正整数。
		if not PlantCardInstance.is_positive_integer(offer.get(key)):
			return false
	if not offer.get("books") is Array or offer.books.size() != 4:
		return false
	var seen: Dictionary = {} # 防止重复书目形成异常发放。
	for id: Variant in offer.books: # 按阶保存的稳定物品 ID。
		if not id is String or id.is_empty() or seen.has(id):
			return false
		seen[id] = true
	return true

## [param row] 为最近一次结算，[param claimed] 为当日已领取标记。
static func _valid_receipt(row: Dictionary, claimed: bool) -> bool:
	return row.size() == 4 and SaveProfileIdentity.is_valid(row.get("id")) \
		and row.get("victory") is bool and row.get("awarded") is bool \
		and (not row.awarded or (row.victory and claimed)) \
		and (not row.victory or claimed) \
		and PlantCardInstance.is_nonnegative_integer(row.get("elapsed_ms"))

## [param now] 为统一时钟逻辑 UTC 秒；固定 UTC+8 经济日。
static func day_at(now: int) -> int:
	return floori(float(now + GameTimeService.DAY_OFFSET_SECONDS) / 86400.0) if now > 0 else -1
